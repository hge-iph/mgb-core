#!/usr/bin/env python3
"""Convert an explicitly supplied local RS dataset into a routing-only test bundle.

The bundle is local evidence, not a published/pinned regression fixture. Source
files and existing destinations are never overwritten.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from datetime import datetime, timedelta
from pathlib import Path
import shutil
import struct
import subprocess

REPOSITORY = Path(__file__).resolve().parents[2]
NC = 8649
FIRST_RECORD = 2712
START = datetime(2025, 10, 21, 23)
CASES = ('natural', 'discharge', 'stage', 'wind', 'open', 'overbank', 'combined')


def digest(path: Path) -> str:
    hasher = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            hasher.update(block)
    return hasher.hexdigest()


def saved_records(path: Path, first: int, count: int) -> list[tuple[float, ...]]:
    with path.open('rb') as stream:
        stream.seek((first - 1) * NC * 4)
        data = stream.read(count * NC * 4)
    if len(data) != count * NC * 4:
        raise ValueError(f'Incomplete saved output: {path}')
    values = struct.unpack(f'<{count * NC}f', data)
    if not all(math.isfinite(v) for v in values):
        raise ValueError(f'Nonfinite saved output: {path}')
    return [values[i * NC:(i + 1) * NC] for i in range(count)]


def write_series(path: Path, values: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(''.join(f'{START + timedelta(hours=i):%Y %m %d %H} {v:.17g}\n' for i, v in enumerate(values)))


def prepare(source: Path, destination: Path, hours: int) -> None:
    if destination.exists():
        raise ValueError('Destination exists; choose a fresh local bundle directory')
    if not 2 <= hours <= 48:
        raise ValueError('Use 2 through 48 hourly intervals')
    inputs = source / 'Input'
    outputs = source / 'Output'
    read = lambda name: (inputs / name).read_text(encoding='latin1').splitlines()
    cells = [line.split() for line in read('Cell.hig')[1:]]
    if len(cells) != NC or [int(c[1]) for c in cells] != list(range(1, NC + 1)):
        raise ValueError('Unexpected RS catchment ordering')
    q_rows = [line.split() for line in read('QSUBST_hora_comDadosONS.PRN')[1:]]
    q_window = q_rows[FIRST_RECORD - 1:FIRST_RECORD + hours]
    wind_rows = [list(map(float, line.split())) for line in read('vento.txt')]
    wind_window = wind_rows[FIRST_RECORD - 1:FIRST_RECORD + hours]
    if len(q_window) != hours + 1 or len(wind_window) != hours + 1:
        raise ValueError('Missing closing forcing samples')
    for i, row in enumerate(q_window):
        day, month, year, hour = map(int, row[:4])
        if datetime(year, month, day, hour) != START + timedelta(hours=i):
            raise ValueError('Discharge source clock is not contiguous')
        if len(row) != 26 or any(not math.isfinite(float(v)) or float(v) < 0 for v in row[4:]):
            raise ValueError('Invalid ONS discharge sample')
    if any(len(row) != 2 or any(not math.isfinite(v) for v in row) or row[0] < 0 or not 0 <= row[1] <= 360
           for row in wind_window):
        raise ValueError('Invalid numeric wind sample')
    parhig = read('PARHIG.hig')
    day, month, year, hour = map(int, parhig[5].split())
    origin = datetime(year, month, day, hour)
    _, timestep = map(float, parhig[8].split())
    if timestep != 3600 or origin + timedelta(seconds=(FIRST_RECORD - 1)*timestep) != START:
        raise ValueError('Positional wind clock mismatch')
    q_cells = [int(line.split()[0]) for line in read('PARHIG.hig')[37:59]]
    if len(q_cells) != 22 or len(set(q_cells)) != 22:
        raise ValueError('Unexpected prescribed discharge mapping')
    saved = {key: saved_records(outputs / name, FIRST_RECORD - 1, hours + 1)
             for key, name in [('q', 'QTUDO_Inercial_Atual.MGB'), ('stage', 'YTUDO.MGB'), ('volume', 'VTUDO.MGB')]}
    if any(v <= 0 for v in saved['volume'][0]):
        raise ValueError('Seed volumes must be positive')
    common = destination / 'common'
    common.mkdir(parents=True)
    (common / 'mini.gtp').write_text('\n'.join(read('Cell.hig')) + '\n')
    (common / 'vegetation.par').write_text('RS vegetation\nRegion 1\n' + '\n'.join(read('albiaf.hig')) + '\n')
    (common / 'climate.reg').write_text('Mini Region\n' + ''.join(f'{i:6d}{1:6d}\n' for i in range(1, NC + 1)))
    soil = read('paruso.hig')
    if len(soil) != 135 * 15:
        raise ValueError('Unexpected soil parameter records')
    for offset in range(0, len(soil), 15):
        for i in range(offset + 2, offset + 11):
            soil[i] = soil[i].ljust(66) + f'{0.:8.3f}'
    (common / 'soil.par').write_text('\n'.join(soil) + '\n')
    beds, counts = [None] * NC, [0] * NC
    with (common / 'flood_area.bin').open('wb') as stream:
        for record, line in enumerate(read('COTA_AREA.FLP')[1:]):
            catchment, bed, level, area = line.split()
            i = int(catchment) - 1
            counts[i] += 1
            if i != record // 100 or float(level) != int(bed) + counts[i] or float(area) < 0:
                raise ValueError('Unexpected stage-area source grid')
            beds[i] = int(bed)
            stream.write(struct.pack('<d', float(area)))
    if counts != [100] * NC:
        raise ValueError('Incomplete stage-area source grid')
    (common / 'flood_stage.bin').write_bytes(struct.pack(f'<{NC}i', *beds))
    (common / 'seed.txt').write_text(''.join(f'{i + 1} {v:.17g} {q:.17g}\n'
                                               for i, (v, q) in enumerate(zip(saved['volume'][0], saved['q'][0]))))
    legacy = destination / 'legacy'
    legacy.mkdir()
    for name, rows in saved.items():
        (legacy / f'{name}.bin').write_bytes(struct.pack(f'<{len(rows) * NC}d', *(v for row in rows for v in row)))
    azimuth = [line.split() for line in read('Azimute_Mini.txt')[1:]]
    sparse = [row for row in azimuth if float(row[3]) > 0]
    if len(sparse) != 317:
        raise ValueError('Unexpected sparse wind inventory')
    connections, rejected = [], []
    for line in read('face.con'):
        fields = line.split()
        source_id, a, unused_a, b, unused_b = map(int, fields[:5])
        distance = float(fields[5])
        if a == b:
            rejected.append(source_id)
            continue
        if not 1 <= a <= NC or not 1 <= b <= NC or not math.isfinite(distance) or distance <= 0:
            raise ValueError('Invalid source connection')
        connections.append((source_id, a, b, distance))
    if len(connections) != 1031 or len(rejected) != 36:
        raise ValueError('Unexpected lateral source inventory')
    outlets = [int(c[1]) for c in cells if int(c[11]) < 0]
    case_metadata = {}
    for case in CASES:
        root = destination / case
        target = root / 'input'
        shutil.copytree(common, target)
        (root / 'output').mkdir()
        (root / 'hotstart').mkdir()
        use_q = case in ('discharge', 'combined')
        use_stage = case in ('stage', 'combined')
        use_wind = case in ('wind', 'combined')
        use_faces = case in ('open', 'overbank', 'combined')
        boundary_rows = []
        if use_q:
            for column, catchment in enumerate(q_cells):
                series = f'q_{catchment}'
                boundary_rows.append(f'{series} {catchment} discharge instantaneous {series}\n')
                write_series(target / 'boundary_series' / f'{series}.txt', [float(row[4 + column]) for row in q_window])
        if use_stage:
            for catchment in outlets:
                series = f'stage_{catchment}'
                boundary_rows.append(f'{series} {catchment} stage instantaneous {series}\n')
                # Controlled low/high external stages force both outlet signs, in the source datum.
                write_series(target / 'boundary_series' / f'{series}.txt',
                             [saved['stage'][0][catchment - 1] + (-5 if i % 2 == 0 else 5) for i in range(hours + 1)])
        (target / 'boundaries.txt').write_text(''.join(boundary_rows))
        if use_wind:
            (target / 'wind_parameters.txt').write_text(''.join(
                f'{row[0]} {row[2]} {float(row[3]) * 1e-6:.17g} shared\n' for row in sparse))
            write_series(target / 'wind_direction/shared.txt', [row[1] for row in wind_window])
        modes = []
        if use_faces:
            rows = []
            for i, (source_id, a, b, distance) in enumerate(connections):
                mode = 'overbank' if case == 'overbank' or (case == 'combined' and i % 2) else 'open'
                sill = max(beds[a - 1] - float(cells[a - 1][15]), beds[b - 1] - float(cells[b - 1][15]))
                # Alternate high/bed sills to test closed/open controlled structures.
                if mode == 'overbank' and i % 4 == 1:
                    sill = max(saved['stage'][0][a - 1], saved['stage'][0][b - 1]) + 50
                rows.append(f'rs_{source_id} {a} {b} {mode} 50 {distance:.17g} 0.03 {sill:.17g}\n')
                modes.append(mode)
            (target / 'floodplain_connections.txt').write_text(''.join(rows))
        # Deliberately controlled positive runoff only in combined; all vertical depths are zero.
        (target / 'exchange.txt').write_text(''.join(
            f'{i + 1} {(0.001 * (1 + i % 3) if case == "combined" else 0):.17g} {wind_window[i][0]:.17g}\n'
            for i in range(hours)))
        end = START + timedelta(hours=hours - 1)
        (target / 'config.nml').write_text(f'''&model
 simulation_start = "{START:%Y-%m-%d %H:%M}", simulation_end = "{end:%Y-%m-%d %H:%M}"
 model_timestep = 3600, catchment_count = {NC}, hru_count = 9, subbasin_count = 135
 climate_region_count = 1, first_subbasin = 1, last_subbasin = 135
 hotstart_read_mode = 0, hotstart_write_mode = 3
/
&forcing
 monthly_radiation_option = 0
/
&routing
 routing_mode = 1, thread_count = 1, courant_alpha = 0.3
 downstream_boundary_slope = 0.0, boundaries_enabled = {int(use_q or use_stage)}
 wind_stress_enabled = {int(use_wind)}, lateral_connections_enabled = {int(use_faces)}
/
&output
/
''')
        case_metadata[case] = {'connections': len(connections) if use_faces else 0, 'boundary_count': len(boundary_rows),
                               'connection_modes': modes, 'runoff_m3_s_per_catchment': '0.001*(1+global_interval_index%3)' if case == 'combined' else 0,
                               'throughfall_mm': 0, 'open_water_et_mm': 0, 'floodplain_infiltration_mm': 0}
    names = ['Cell.hig', 'albiaf.hig', 'paruso.hig', 'COTA_AREA.FLP', 'PARHIG.hig', 'QSUBST_hora_comDadosONS.PRN',
             'QSUBST_hora.PRN', 'vento.txt', 'Azimute_Mini.txt', 'face.con']
    patch = subprocess.check_output(['git', 'diff', 'HEAD'], cwd=REPOSITORY)
    git_status = subprocess.check_output(['git', 'status', '--porcelain'], cwd=REPOSITORY, text=True).splitlines()
    provenance = destination / 'provenance'
    provenance.mkdir()
    for filename in ('prepare_rs_routing.py', 'rs_routing_driver.f90', 'run_rs_routing.py'):
        shutil.copyfile(Path(__file__).with_name(filename), provenance / filename)
    (provenance / 'tracked-source.patch').write_bytes(patch)
    metadata = {'schema': 'local-rs-routing-v1', 'scope': 'routing with prescribed land exchange; no land/ET equivalence',
                'source_root': str(source.resolve()), 'hours': hours, 'catchments': NC, 'cases': case_metadata,
                'active_PARHIG_origin': origin.isoformat(), 'active_PARHIG_timestep_seconds': timestep,
                'source_clock_start': START.isoformat(), 'clock_timezone': 'source model clock; timezone unspecified',
                'forcing_first_record_1based': FIRST_RECORD, 'forcing_last_record_1based': FIRST_RECORD + hours,
                'seed_record_1based': FIRST_RECORD - 1, 'seed_authority': 'exact float32 saved volume promoted to real64; saved Q retained; lateral Q=0',
                'wind_qualification': 'recorded numeric speed as controlled forcing; source height unverified; FROM bearing; coefficient*1e-6',
                'discharge_support': 'explicit ONS alternative, instantaneous linear interpolation; active all-missing file not used',
                'rejected_self_connection_ids': rejected, 'parallel_and_channel_neighbour_connections': 'preserved',
                'source_connection_threshold_columns': 'unused; source width=50m, n=0.03, sill=max(COTA Z0 - endpoint bankfull_depth)',
                'controlled_perturbations': ['stage alternates saved outlet stage +/-5m hourly',
                    'overbank mode is controlled; every fourth lateral record has sill above both seed stages by 50m',
                    'combined runoff is spatially uniform and varies every hour; all vertical depths zero'],
                'source_inputs': {name: digest(inputs / name) for name in names},
                'source_outputs': {name: digest(outputs / name) for name in ['QTUDO_Inercial_Atual.MGB', 'YTUDO.MGB', 'VTUDO.MGB']},
                'converter_sha256': digest(Path(__file__)),
                'driver_sha256': digest(Path(__file__).with_name('rs_routing_driver.f90')),
                'runner_sha256': digest(Path(__file__).with_name('run_rs_routing.py')),
                'tracked_worktree_diff_sha256': hashlib.sha256(patch).hexdigest(),
                'core_commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=REPOSITORY, text=True).strip(),
                'core_tree_dirty': bool(git_status), 'source_git_status': git_status,
                'core_commit_role': 'base commit; source snapshots and tracked patch identify uncommitted implementation' if git_status else 'implementation commit',
                'source_snapshot': 'provenance/ stores converter, driver, runner and tracked-source.patch',
                'focused_contract_pairing': {'zero_shortage_signed_discharge': 'river_extensions_contracts + muskingum_boundary_contracts',
                    'zero_reverse_quarter_turn_wind': 'wind_contracts + river_extensions_contracts; RS numeric forcing unchanged'},
                'byte_order': 'little endian source float32; native-endian local real64 driver outputs',
                'local_only': True}
    (destination / 'manifest.json').write_text(json.dumps(metadata, indent=2) + '\n')
    inventory = {str(path.relative_to(destination)): digest(path) for path in destination.rglob('*') if path.is_file()}
    (destination / 'inventory.json').write_text(json.dumps(inventory, indent=2) + '\n')
    print(destination)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True, help='local directory containing Input and Output')
    parser.add_argument('--destination', type=Path, required=True)
    parser.add_argument('--hours', type=int, default=6)
    args = parser.parse_args()
    prepare(args.source, args.destination, args.hours)


if __name__ == '__main__':
    main()
