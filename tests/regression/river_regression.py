"""Ledger, coverage and hot-start checks for the published RS-hydro cases."""
from __future__ import annotations

import array
from datetime import timedelta
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from compare_regression import RegressionFailure, compare_files


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RegressionFailure(message)


def close(actual: float, expected: float, *, absolute: float = 1.0, relative: float = 1.e-5) -> bool:
    return math.isclose(actual, expected, abs_tol=absolute, rel_tol=relative)


def ledger(path: Path, assimilation: bool) -> dict[tuple, tuple[float, ...]]:
    result = {}
    for number, line in enumerate(path.read_text().splitlines(), 1):
        fields = line.split()
        if not fields or fields[0].startswith('#'):
            continue
        require(len(fields) == (8 if assimilation else 7), f'{path}:{number}: invalid ledger row')
        try:
            step = int(fields[0])
            cell = int(fields[2]) if assimilation else 0
            values = tuple(map(float, fields[3:] if assimilation else fields[2:]))
        except ValueError as exc:
            raise RegressionFailure(f'{path}:{number}: invalid ledger value') from exc
        key = (step, fields[1], cell)
        require(key not in result and step > 0, f'{path}:{number}: duplicate or invalid ledger identity')
        require(all(map(math.isfinite, values)), f'{path}:{number}: nonfinite ledger')
        requested, accepted, unmet, positive, negative = values
        require(positive >= 0 and negative >= 0, f'{path}:{number}: negative gross volume')
        require(close(requested, accepted + unmet, absolute=1.e-6, relative=1.e-11),
                f'{path}:{number}: requested != accepted + unmet')
        require(close(accepted, positive - negative, absolute=1.e-6, relative=1.e-11),
                f'{path}:{number}: inconsistent gross volumes')
        result[key] = values
    return result


def compare_ledgers(actual: dict, expected: dict, label: str, dt: int) -> None:
    require(actual.keys() == expected.keys(), f'{label}: ledger identities differ')
    for key, values in actual.items():
        # Fixed hourly-average flow ceiling, consistent with binary Q's 0.01 m3/s.
        # Internal accounting identities have separate, much tighter bounds.
        require(all(abs(a-b) <= .01*dt for a, b in zip(values, expected[key])),
                f'{label}: ledger volume differs at {key}')


def records(path: Path) -> list[list[str]]:
    return [line.split() for line in path.read_text().splitlines()
            if line.strip() and not line.lstrip().startswith('#')]


def samples(path: Path, start, dt: int) -> dict[int, float]:
    from datetime import datetime
    result = {}
    for row in records(path):
        if len(row) == 4 or row[4].lower() == 'na':
            continue
        elapsed = (datetime(*map(int, row[:4]))-start).total_seconds()
        require(elapsed % dt == 0, f'{path}: sample does not align with model timestep')
        step = int(elapsed/dt)
        require(step not in result, f'{path}: duplicate sample time')
        result[step] = float(row[4])
    return result


def check_inputs(root: Path, stations: list, shape: dict, method: str) -> None:
    start, dt, n = shape['simulation_start'], shape['timestep_seconds'], shape['catchment_count']
    regular = set(range(24)) | set(range(48,72,6)) | set(range(72,96))
    for series, cell, condition, _ in stations:
        values = samples(root/'input/assimilation_series'/f'{series}.txt', start, dt)
        require(set(values) <= regular, f'{series}: observation supplied in gap or after forecast cutoff')
        if series == 'cold_missing':
            require(not values, 'Cold series contains an observation')
        elif series.startswith('isolated_'):
            require(set(values) == {12}, 'Isolated series timing')
        elif series.startswith(('headwater_', 'confluence_', 'stage_')):
            require(set(values) == regular, f'{series}: controlled availability pattern')
        if method == 'muskingum':
            require(condition == 'discharge' and all(v >= 0 for v in values.values()), 'Unsupported Muskingum observation')
    downstream = [int(row[11]) for row in records(root/'input/mini.gtp')[1:]]
    require(downstream.count(1) == 0 and downstream.count(2894) == 2, 'Headwater/confluence topology differs')
    if method != 'inertial':
        return
    for name in ('stage_gap','signed_q'):
        values = samples(root/'input/boundary_series'/f'{name}.txt', start, dt)
        require(not set(values).intersection(range(24,48)), f'{name}: hydraulic fallback gap missing')
        require(23 in values and 48 in values, f'{name}: hydraulic forcing return missing')
    wind = records(root/'input/wind_parameters.txt')
    require(len(wind) < n and all(len(row) == 4 for row in wind), 'Wind mapping is not sparse/four-column')
    zero = [row for row in wind if float(row[2]) == 0]
    require(bool(zero) and all(not (root/'input/wind_direction'/f'{row[3]}.txt').exists() for row in zero),
            'Zero wind coefficient does not exercise an absent direction file')
    probe = next(row for row in wind if row[3] == 'probe')
    direction = samples(root/'input/wind_direction/probe.txt', start, dt)
    require(direction[0] == 360 and all(direction[h] == 0 for h in range(6,12))
            and all(direction[h] == 180 for h in range(12,18)), 'Wind direction controls differ')
    transverse = (float(probe[1])+90)%360
    require(all(abs(direction[h]-transverse) < 1.e-8 for h in range(18,24)), 'Transverse wind control differs')
    speed = binary(root/'input/wind_speed.bin', 'f')
    require(len(speed) == n*168 and all(map(math.isfinite, speed)), 'Binary wind shape/values')
    require(all(v == 0 for v in speed[:6*n]) and any(v > 0 for v in speed[6*n:18*n]), 'Calm/nonzero wind controls differ')


def controllers(path: Path) -> dict[tuple[str, int, str], float]:
    rows = records(path)
    require(bool(rows) and rows[0] == ['MGB_ASSIMILATION_STATE_V1'], f'{path}: checkpoint header')
    result = {}
    for row in rows[1:]:
        require(len(row) == 4, f'{path}: checkpoint field count')
        key = (row[0], int(row[1]), row[2])
        value = float(row[3])
        require(key not in result and math.isfinite(value), f'{path}: invalid checkpoint flow or identity')
        result[key] = value
    return result


def binary(path: Path, kind: str) -> array.array:
    result = array.array(kind)
    result.frombytes(path.read_bytes())
    if sys.byteorder != 'little':
        result.byteswap()
    return result


def check_checkpoint(root: Path, stamp: str, stations: list, volumes: dict, step: int,
                     dt: int, expected: Path | None = None) -> None:
    path = root/'hotstart'/f'assimilation_state_{stamp}.txt'
    actual = controllers(path)
    keys = {(r[0], int(r[1]), r[2]) for r in stations}
    require(actual.keys() == keys, f'{path}: configured checkpoint identities differ')
    reference = controllers(expected/path.name) if expected else None
    for key, value in actual.items():
        request = volumes[(step, key[0], key[1])][0]/dt
        require(abs(value-request) <= .01, f'{path}: retained rate differs from gap ledger')
        if reference:
            require(abs(value-reference[key]) <= .01, f'{path}: reference flow differs')


def check_connections(root: Path, stamp: str, n: int, expected: Path | None = None,
                      require_activity: bool = True) -> None:
    path = root/'hotstart'/f'connection_state_{stamp}.txt'
    rows = records(path)
    require(bool(rows) and rows[0] == ['MGB_CONNECTION_STATE_V1'], f'{path}: checkpoint header')
    rows = rows[1:]
    reference = {r[0]: r for r in records(expected/path.name)[1:]} if expected else None
    definitions = {r[0]: r for r in records(root/'input/floodplain_connections.txt')}
    require({r[0] for r in rows} == definitions.keys() and len(rows) == len(definitions), f'{path}: connection IDs')
    neighbor = [0.0]*n
    signs = set()
    for row in rows:
        require(len(row) == 9, f'{path}: connection record length')
        ident, first, last, mode = row[:4]
        definition = definitions[ident]
        require([first, last] == definition[1:3], f'{path}: connection endpoints')
        require(int(mode) == (1 if definition[3] == 'open' else 2), f'{path}: connection mode')
        require(list(map(float, row[4:8])) == list(map(float, definition[4:8])), f'{path}: connection geometry')
        q = float(row[8])
        require(math.isfinite(q), f'{path}: nonfinite connection flow')
        if reference:
            require(abs(q-float(reference[ident][8])) <= .01, f'{path}: reference face flow')
        neighbor[int(first)-1] -= q
        neighbor[int(last)-1] += q
        if abs(q) > 1.e-8:
            signs.add((int(mode), q > 0))
        if ident == '1':
            require(q == 0, f'{path}: dry sill carries water')
    state = binary(root/'hotstart'/f'inertial_state_{stamp}.bin', 'd')
    require(len(state) == 9*n and all(map(math.isfinite, state)), f'{path}: hydraulic checkpoint shape/values')
    require(all(close(q, stored, absolute=1.e-7, relative=1.e-10)
                for q, stored in zip(neighbor, state[8*n:9*n])), f'{path}: neighbor reconstruction')
    require(abs(sum(neighbor)) < 1.e-7, f'{path}: connection transfers do not cancel')
    require(all(v >= 0 for v in state[3*n:5*n]), f'{path}: negative channel storage')
    if require_activity:
        require(signs == {(1, False), (1, True), (2, False), (2, True)}, f'{path}: missing connection modes or signs')


def set_setting(text: str, name: str, value: str) -> str:
    pattern = rf'(?im)^(\s*{name}\s*=\s*)(?:"[^"]*"|\S+?)(?=\s|,|$)'
    updated, count = re.subn(pattern, lambda m: m[1]+value, text)
    require(count == 1, f'Expected one {name} setting, got {count}')
    return updated


def slice_binary(source: Path, destination: Path, first: int, count: int, n: int) -> None:
    with source.open('rb') as src, destination.open('wb') as dst:
        src.seek(first*n*4)
        data = src.read(count*n*4)
        require(len(data) == count*n*4, f'{source}: incomplete restart forcing')
        dst.write(data)


def validate(root: Path, expected: Path, manifest: dict, shape: dict, results: dict, exe: Path) -> None:
    method = manifest['river_regression']['method']
    n, dt, steps = shape['catchment_count'], shape['timestep_seconds'], shape['timestep_count']
    stations = records(root/'input/assimilation.txt')
    check_inputs(root, stations, shape, method)
    actual = ledger(root/'output/assimilation_fluxes.txt', True)
    compare_ledgers(actual, ledger(expected/'assimilation_fluxes.txt', True), 'Assimilation', dt)
    require(len(actual) == steps*len(stations), 'Assimilation ledger record count')
    require(any(v[1] > 0 for v in actual.values()) and any(v[1] < 0 for v in actual.values()), 'Both correction signs required')
    require(any(abs(v[2]) > 0 for v in actual.values()), 'Assimilation withdrawal limit not exercised')
    for series, cell, _, _ in stations:
        cell = int(cell)
        values = [actual[(i, series, cell)] for i in range(1, steps+1)]
        for first, last in ((25, 48), (97, 168)):
            require(all(close(values[i-1][0], values[first-1][0], absolute=.01, relative=1.e-10)
                        for i in range(first, last+1)), f'{series}/{cell}: missing-period memory changed')
        if series == 'cold_missing':
            require(all(all(x == 0 for x in v) for v in values), 'Cold missing series changed water')
        if series.startswith('isolated_'):
            require(all(v[0] == 0 for v in values[:12]) and values[12][0] != 0, 'Isolated observation timing')
            require(all(close(v[0], values[13][0], absolute=.01, relative=1.e-10) for v in values[13:]), 'Isolated gap memory')
        if series.startswith(('headwater_', 'confluence_')):
            require(values[0][0] != 0, f'{series}: first reading did not update')
    require(actual[(13, 'feed_7951', 7951)][0] < 0, 'Valid zero discharge did not request withdrawal')
    require(actual[(2, 'feed_8337', 8337)] != actual[(2, 'feed_8337', 8336)], 'Shared observations lost independent responses')
    returning = [(series,int(cell)) for series,cell,_,_ in stations if series.startswith(('headwater_','stage_'))]
    require(any(abs(actual[(49,series,cell)][0]-actual[(48,series,cell)][0]) > .01
                for series,cell in returning), 'Returning observation did not immediately update the correction')
    closing = shape['simulation_start']+timedelta(seconds=steps*dt)
    stamp = closing.strftime('%Y%m%d%H')
    check_checkpoint(root, stamp, stations, actual, steps, dt, expected)
    for name in ('runoff_state', 'inertial_state'):
        p = root/'hotstart'/f'{name}_{stamp}.bin'
        require(p.is_file() and p.stat().st_size == (expected/p.name).stat().st_size, f'{p}: hot-start layout')
    if method == 'inertial':
        boundary = ledger(root/'output/boundary_fluxes.txt', False)
        compare_ledgers(boundary, ledger(expected/'boundary_fluxes.txt', False), 'Boundary', dt)
        require(len(boundary) == steps*8, 'Boundary record count')
        for i in range(1, steps+1):
            imported = boundary[(i, 'out_8649', 0)]
            require(close(imported[0], -10*dt, absolute=1.e-5, relative=1.e-11), 'Constant import integral')
            h = i-1
            ramp = .5*((10+5*(h%24)/24)+(10+5*((h+1)%24)/24))*dt
            require(close(boundary[(i, 'out_7374', 0)][0], ramp, absolute=1.e-5, relative=1.e-11), 'Interpolated Q integral')
        tide = [v[1] for k,v in boundary.items() if k[1] == 'out_6422']
        require(min(tide) < 0 < max(tide), 'Tidal exchange did not reverse')
        require(close(boundary[(73, 'out_7475', 0)][0], 1.e7*dt, absolute=.001, relative=1.e-11),
                'Outlet shortage request integral')
        require(boundary[(73, 'out_7475', 0)][2] > 0, 'Outlet shortage not exercised')
        for i in range(25,49):
            require(boundary[(i,'out_6819',0)][2] == 0 and boundary[(i,'out_7475',0)][2] == 0,
                    'Fallback interval has an unmet prescribed request')
        check_connections(root, stamp, n, expected)
        start_faces = {r[0]:float(r[-1]) for r in records(root/'hotstart'/f'connection_state_{shape["simulation_start"]:%Y%m%d%H}.txt')[1:]}
        final_faces = records(root/'hotstart'/f'connection_state_{stamp}.txt')[1:]
        require(any(start_faces[r[0]]*float(r[-1]) < 0 for r in final_faces), 'No connection reversal from initial state')
    replay(root, manifest, shape, results, exe, stations, actual, method)
    print(f'RS-hydro {method}: ledgers, missing periods, connection/state and restart checks passed')


def replay(root: Path, manifest: dict, shape: dict, results: dict, exe: Path,
           stations: list, volumes: dict, method: str) -> None:
    n, dt = shape['catchment_count'], shape['timestep_seconds']
    first, count = 26, 24
    base = root/'restart'
    for label, offset, length in (('prefix', 0, first), ('resumed', first, count)):
        child = base/label
        shutil.copytree(root/'input', child/'input')
        (child/'output').mkdir()
        (child/'hotstart').mkdir()
        start = shape['simulation_start']+timedelta(seconds=offset*dt)
        stamp = start.strftime('%Y%m%d%H')
        seed = root/'hotstart' if offset == 0 else base/'prefix/hotstart'
        for path in seed.glob(f'*_{stamp}.*'):
            shutil.copy2(path, child/'hotstart'/path.name)
        config = (child/'input/config.nml').read_text()
        config = set_setting(config, 'simulation_start', f'"{start:%Y-%m-%d %H:%M}"')
        config = set_setting(config, 'simulation_end', f'"{start+timedelta(seconds=(length-1)*dt):%Y-%m-%d %H:%M}"')
        (child/'input/config.nml').write_text(config)
        for name in ('precipitation.bin', 'wind_speed.bin'):
            slice_binary(root/'input'/name, child/'input'/name, offset, length, n)
        completed = subprocess.run([str(exe.resolve())], cwd=child,
                                   env=dict(os.environ, MGB_NONINTERACTIVE='1'),
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        (child/'console.log').write_text(completed.stdout)
        require(completed.returncode == 0, f'Restart model failed: {child}/console.log')
        expected_dir = child/'expected'
        expected_dir.mkdir()
        child_shape = dict(shape, timestep_count=length, simulation_start=start,
                           simulation_end=start+timedelta(seconds=(length-1)*dt))
        for entry in manifest['comparisons']:
            name = entry['path']
            values = results[name]['actual_values'][offset*n:(offset+length)*n]
            if sys.byteorder != 'little': values.byteswap()
            (expected_dir/name).write_bytes(values.tobytes())
            check = compare_files(expected_dir/name, child/'output'/name, entry, child_shape)
            require(check['passed'], f'{label}: restart differs for {name}; max_abs={check["max_abs"]:.8g}')
        child_ledger = ledger(child/'output/assimilation_fluxes.txt', True)
        reference = {(step-offset,series,cell):v for (step,series,cell),v in volumes.items()
                     if offset < step <= offset+length}
        compare_ledgers(child_ledger, reference, label+' assimilation', dt)
        end = start+timedelta(seconds=length*dt)
        # Both checkpoint instants fall in a missing interval of the full run.
        check_checkpoint(child, end.strftime('%Y%m%d%H'), stations, volumes, offset+length+1, dt)
        if method == 'inertial':
            reference_boundary = ledger(root/'output/boundary_fluxes.txt', False)
            reference_boundary = {(step-offset,series,cell):v for (step,series,cell),v in reference_boundary.items()
                                  if offset < step <= offset+length}
            compare_ledgers(ledger(child/'output/boundary_fluxes.txt',False),reference_boundary,label+' boundary',dt)
            check_connections(child, end.strftime('%Y%m%d%H'), n, require_activity=False)
