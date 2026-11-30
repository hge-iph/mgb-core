#!/usr/bin/env python3
"""Run a verified LOCAL RS routing bundle, audit budgets and exercise real hotstarts.

No download, release upload, fixture pin, whole-model or cross-model oracle is
implied. Expectations are created explicitly in a new local directory.
"""
from __future__ import annotations

import argparse
from array import array
from datetime import datetime, timedelta
import hashlib
import html
import json
import math
import platform
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time

from prepare_rs_routing import CASES, NC, digest

FORCING_ROUND_OFF = 32 * sys.float_info.epsilon


def verify_inventory(bundle: Path) -> dict:
    inventory = json.loads((bundle / 'inventory.json').read_text())
    actual_files = set()
    for path in bundle.rglob('*'):
        if path.is_symlink():
            raise ValueError(f'Links are forbidden in local bundle: {path}')
        if path.is_file() and path != bundle / 'inventory.json':
            actual_files.add(str(path.relative_to(bundle)))
    if actual_files != set(inventory):
        raise ValueError('Local bundle file inventory changed')
    for name, expected in inventory.items():
        relative = Path(name)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError('Invalid local inventory path')
        path = bundle / relative
        if path.is_symlink() or not path.is_file() or digest(path) != expected:
            raise ValueError(f'Local bundle integrity failure: {name}')
    manifest = json.loads((bundle / 'manifest.json').read_text())
    if manifest.get('schema') != 'local-rs-routing-v1' or manifest.get('catchments') != NC:
        raise ValueError('Unsupported local RS bundle')
    return manifest


def values(path: Path) -> array:
    result = array('d')
    with path.open('rb') as stream:
        result.fromfile(stream, path.stat().st_size // 8)
    if path.stat().st_size % 8 or not all(math.isfinite(v) for v in result):
        raise ValueError(f'Invalid real64 output: {path}')
    return result


def compare(actual: array, expected: array, label: str, exact: bool = True) -> dict:
    if not all(math.isfinite(value) for value in actual) or not all(math.isfinite(value) for value in expected):
        raise ValueError(f'{label}: nonfinite comparison value')
    if len(actual) != len(expected):
        raise ValueError(f'{label}: inconsistent output shape')
    max_error = max((abs(a - b) for a, b in zip(actual, expected)), default=0)
    failures = sum(a != b if exact else abs(a - b) > FORCING_ROUND_OFF * max(1, abs(a), abs(b)) for a, b in zip(actual, expected))
    if failures:
        raise ValueError(f'{label}: {failures} values fail; max absolute difference {max_error}')
    return {'values': len(actual), 'max_absolute_difference': max_error, 'exact': exact}


def execute(exe: Path, root: Path, first: int, last: int, mode: str, expect_failure: bool = False, origin_shift: int = 0, expected_diagnostic: str | None = None) -> float:
    start = time.perf_counter()
    with (root / f'{mode}-{first}-{last}.log').open('w') as log:
        process = subprocess.run([str(exe), str(first), str(last), mode, str(origin_shift)], cwd=root, stdout=log, stderr=subprocess.STDOUT)
    elapsed = time.perf_counter() - start
    if bool(process.returncode) != expect_failure:
        raise ValueError(f'Unexpected driver exit {process.returncode}: {root}, {mode}, {first}:{last}')
    if expected_diagnostic and expected_diagnostic not in (root / f'{mode}-{first}-{last}.log').read_text():
        raise ValueError(f'Checkpoint rejection did not diagnose {expected_diagnostic}: {root}')
    return elapsed


def clone_inputs(source: Path, target: Path) -> None:
    shutil.copytree(source / 'input', target / 'input')
    (target / 'output').mkdir()
    (target / 'hotstart').mkdir()


def suffix(full: Path, name: str, first: int, hours: int) -> array:
    data = values(full / 'output' / name)
    if len(data) % hours:
        raise ValueError(f'Unexpected record shape: {name}')
    return data[(first - 1) * (len(data) // hours):]


def independent_forcing(inputs: Path, actual: array, split: int, origin: datetime) -> dict:
    """Analytic hourly samples/integrals from timestamped scenario rows, independent of Fortran evaluators."""
    start = origin + timedelta(hours=split)
    end = start + timedelta(hours=1)
    def series(path):
        rows = [line.split() for line in path.read_text().splitlines()]
        return {datetime(*map(int, row[:4])): float(row[4]) for row in rows}
    expected = array('d', [0.0]) * (4 * NC)
    q_integrals = {}
    for row in (inputs / 'boundaries.txt').read_text().splitlines():
        identifier, catchment, condition, mode, name = row.split()
        samples = series(inputs / 'boundary_series' / f'{name}.txt')
        index = int(catchment) - 1
        if condition == 'discharge':
            integral = 1800 * (samples[start] + samples[end])
            expected[index] = integral / 3600
            q_integrals[identifier] = integral
        else:
            expected[NC + index] = samples[start]
    forcing = (inputs / 'exchange.txt').read_text().splitlines()[split].split()
    runoff, speed = map(float, forcing[1:])
    speed = struct.unpack('=f', struct.pack('=f', speed))[0]
    wind_parameters = inputs / 'wind_parameters.txt'
    if wind_parameters.exists():
        for row in wind_parameters.read_text().splitlines():
            catchment, azimuth, coefficient, identifier = row.split()
            direction = series(inputs / 'wind_direction' / f'{identifier}.txt')[start]
            expected[2 * NC + int(catchment) - 1] = -float(coefficient) * speed * speed * math.cos(
                math.radians(direction - float(azimuth)))
    expected[3 * NC:] = array('d', [runoff]) * NC
    check = compare(actual[:4 * NC], expected, 'Independent first-resumed physical forcing', exact=False)
    return {'source_clock_interval_start': start.isoformat(), 'source_clock_interval_end': end.isoformat(),
            'source_forcing_record_1based': 2712 + split, 'q_integrals_m3': q_integrals, 'check': check,
            'method': 'analytic trapezoid Q integral, start stage, timestamped FROM projection with float32 numeric speed'}

def restart_case(exe: Path, source: Path, full: Path, target: Path, case: str, split: int, hours: int,
                 origin: datetime, rebased: bool = False) -> dict:
    clone_inputs(source, target)
    prefix_seconds = execute(exe, target, 1, split, 'seed')
    # Keep actual serialized main state and geometry-bound accepted connection momentum.
    expected_loaded = suffix(target, 'state.bin', split, split)
    expected_checkpoint = values(next((target / 'hotstart').glob('inertial_state_*.bin')))
    expected_checkpoint.extend(expected_loaded[5 * NC:])
    nonzero_momentum = sum(q != 0 for q in expected_loaded[5 * NC:])
    if case in ('open', 'overbank', 'combined') and nonzero_momentum == 0:
        raise ValueError(f'{case}: sample does not retain connection momentum at checkpoint')
    if rebased:
        config = target / 'input/config.nml'
        start = origin + timedelta(hours=split)
        config.write_text(config.read_text().replace(f'{origin:%Y-%m-%d %H:%M}', f'{start:%Y-%m-%d %H:%M}', 1))
        exchange = target / 'input/exchange.txt'
        rows = [line.split() for line in exchange.read_text().splitlines()][split:]
        exchange.write_text(''.join(f'{i+1} {row[1]} {row[2]}\n' for i, row in enumerate(rows)))
        first, last = 1, hours - split
    else:
        first, last = split + 1, hours
    resumed_seconds = execute(exe, target, first, last, 'restart')
    loaded = compare(values(target / 'output/loaded_state.bin'), expected_loaded, f'{case} loaded checkpoint', exact=True)
    payload = compare(values(target / 'output/loaded_checkpoint.bin'), expected_checkpoint,
                      f'{case} all nine hydraulic checkpoint fields plus connection history', exact=True)
    forcing_alignment = independent_forcing(source / 'input', values(target / 'output/forcing.bin'), split, origin)
    comparison_full = full
    origin_effect = None
    if rebased:
        comparison_full = target.parent / f'{target.name}_origin_control'
        clone_inputs(source, comparison_full)
        execute(exe, comparison_full, 1, hours, 'origin_control', origin_shift=split)
        origin_effect = {}
        for name in ('state.bin', 'flux.bin', 'forcing.bin', 'boundary.bin'):
            original = suffix(full, name, split + 1, hours)
            shifted = suffix(comparison_full, name, split + 1, hours)
            differences = [abs(a-b) for a, b in zip(original, shifted)]
            origin_effect[name] = {'changed_values': sum(d != 0 for d in differences),
                                   'max_absolute_difference': max(differences, default=0),
                                   'max_scaled_difference': max((abs(a-b)/max(1, abs(a), abs(b)) for a,b in zip(original, shifted)), default=0),
                                   'qualification': 'uninterrupted origin-reload control; floating point time-coordinate arithmetic'}
    checks = {name: compare(values(target / 'output' / name), suffix(comparison_full, name, split + 1, hours),
                            f'{case} restart {name}', exact=True)
              for name in ('state.bin', 'flux.bin', 'forcing.bin', 'boundary.bin')}
    return {'split_after_intervals': split, 'clock': 'new resumed origin, reloaded/rebased production series, step 1' if rebased
            else 'original series origin retained; global interval indices continue in new process',
            'nonzero_connection_momentum_at_checkpoint': nonzero_momentum, 'prefix_seconds': prefix_seconds, 'resume_seconds': resumed_seconds, 'loaded_checkpoint': loaded, 'all_inertial_checkpoint_fields': payload,
            'independent_first_resumed_forcing': forcing_alignment, 'origin_arithmetic_effect': origin_effect, 'checks': checks}


def reject_checkpoints(exe: Path, valid: Path, destination: Path, hours: int, split: int) -> dict:
    results = {}
    for failure in ('missing_connection', 'malformed_connection', 'incompatible_geometry', 'malformed_main', 'missing_main', 'nonfinite_main', 'malformed_runoff', 'nonfinite_runoff', 'missing_runoff'):
        target = destination / failure
        clone_inputs(valid, target)
        shutil.copytree(valid / 'hotstart', target / 'hotstart', dirs_exist_ok=True)
        companion = next((target / 'hotstart').glob('connection_state_*.txt'))
        main = next((target / 'hotstart').glob('inertial_state_*.bin'))
        runoff = next((target / 'hotstart').glob('runoff_state_*.bin'))
        if failure == 'missing_connection':
            companion.unlink()
        elif failure == 'malformed_connection':
            companion.write_text('MGB_CONNECTION_STATE_V1\nbroken\n')
        elif failure == 'incompatible_geometry':
            geometry = target / 'input/floodplain_connections.txt'
            rows = geometry.read_text().splitlines()
            fields = rows[0].split()
            fields[4] = '51'
            rows[0] = ' '.join(fields)
            geometry.write_text('\n'.join(rows) + '\n')
        elif failure == 'missing_main':
            main.unlink()
        elif failure == 'malformed_runoff':
            runoff.write_bytes(b'broken')
        elif failure == 'nonfinite_runoff':
            payload = bytearray(runoff.read_bytes())
            payload[:4] = struct.pack('=f', math.nan)
            runoff.write_bytes(payload)
        elif failure == 'missing_runoff':
            runoff.unlink()
        elif failure == 'nonfinite_main':
            payload = bytearray(main.read_bytes())
            payload[:8] = struct.pack('=d', math.nan)
            main.write_bytes(payload)
        else:
            main.write_bytes(b'broken')
        diagnostic = {'missing_connection': 'Missing lateral connection restart companion',
                      'malformed_connection': 'Connection restart records require nine columns',
                      'incompatible_geometry': 'Connection restart geometry does not match configured connection',
                      'malformed_main': 'Invalid inertial_state hotstart file size',
                      'missing_main': 'Missing inertial_state hotstart file',
                      'nonfinite_main': 'Nonfinite inertial_state hotstart payload',
                      'malformed_runoff': 'Invalid runoff_state hotstart file size',
                      'nonfinite_runoff': 'Nonfinite runoff_state hotstart payload',
                      'missing_runoff': 'Missing water balance hotstart file'}[failure]
        execute(exe, target, split + 1, hours, 'restart', expect_failure=True, expected_diagnostic=diagnostic)
        results[failure] = 'rejected by production read path'
    return results


def statistics(actual, expected) -> dict:
    pairs = list(zip(actual, expected))
    differences = [a - b for a, b in pairs]
    first = next((i for i, difference in enumerate(differences) if difference != 0), None)
    return {'count': len(pairs), 'bias': math.fsum(differences) / len(pairs),
            'rmse': math.sqrt(math.fsum(d * d for d in differences) / len(pairs)),
            'maximum_absolute_difference': max(map(abs, differences)),
            'maximum_relative_difference_with_floor_1': max(abs(a - b) / max(1, abs(b)) for a, b in pairs),
            'first_difference_flat_index': first}


def case_report(root: Path, legacy: Path, case: str, count: int, hours: int) -> dict:
    state = values(root / 'output/state.bin')
    flux = values(root / 'output/flux.bin')
    if len(state) != hours * (5 * NC + count) or len(flux) != hours * (2 * NC + 2 * count):
        raise ValueError('Unexpected routing product dimensions')
    records = [state[i * (5 * NC + count):(i + 1) * (5 * NC + count)] for i in range(hours)]
    forward, reverse, lateral_forward, lateral_reverse = [], [], [], []
    outlets = [int(row.split()[0])-1 for row in (root / 'output/topology.txt').read_text().splitlines() if int(row.split()[1]) < 0]
    external_forward = external_reverse = 0
    for i in range(hours):
        row = flux[i * (2 * NC + 2 * count):(i + 1) * (2 * NC + 2 * count)]
        if min(row, default=0) < 0:
            raise ValueError('Negative directional volume')
        external_forward += math.fsum(row[i] for i in outlets)
        external_reverse += math.fsum(row[NC+i] for i in outlets)
        forward.extend(row[:NC])
        reverse.extend(row[NC:2 * NC])
        lateral_forward.extend(row[2 * NC:2 * NC + count])
        lateral_reverse.extend(row[2 * NC + count:])
    comparison = {}
    for product, column in (('q', 0), ('stage', 1), ('volume', 2)):
        reference = values(legacy / f'{product}.bin')[NC:]  # Saved record 2711 is the seed; 2712 is the first advanced end.
        actual = [v for row in records for v in row[column * NC:(column + 1) * NC]]
        comparison[product] = statistics(actual, reference)
        first = comparison[product]['first_difference_flat_index']
        comparison[product]['first_difference'] = None if first is None else {
            'interval_1based': first // NC + 1, 'catchment_1based': first % NC + 1}
    budget = [line.split() for line in (root / 'output/budget.txt').read_text().splitlines() if not line.startswith('#')]
    boundary_count = sum(not row.startswith('#') for row in (root / 'output/boundary_index.txt').read_text().splitlines())
    boundary = values(root / 'output/boundary.bin')
    if len(boundary) != hours * 3 * boundary_count:
        raise ValueError('Invalid boundary diagnostic dimensions')
    requested = math.fsum(boundary[t*3*boundary_count+i] for t in range(hours) for i in range(boundary_count))
    accepted = math.fsum(boundary[t*3*boundary_count+boundary_count+i] for t in range(hours) for i in range(boundary_count))
    unmet = math.fsum(boundary[t*3*boundary_count+2*boundary_count+i] for t in range(hours) for i in range(boundary_count))
    return {'seconds': None, 'boundary_requested_m3': requested, 'boundary_accepted_m3': accepted,
            'boundary_absolute_unmet_m3': unmet, 'max_catchment_budget_residual_m3': max(abs(float(row[1])) for row in budget),
            'max_domain_budget_residual_m3': max(abs(float(row[2])) for row in budget),
            'max_external_domain_budget_residual_m3': max(abs(float(row[6])) for row in budget),
            'max_sum_absolute_catchment_residual_m3': max(float(row[5]) for row in budget),
            'largest_residual_catchment': int(max(budget, key=lambda row: abs(float(row[1])))[4]),
            'external_forward_m3': external_forward, 'external_reverse_m3': external_reverse,
            'channel_forward_m3': math.fsum(forward), 'channel_reverse_m3': math.fsum(reverse),
            'lateral_forward_m3': math.fsum(lateral_forward), 'lateral_reverse_m3': math.fsum(lateral_reverse),
            'active_lateral_faces': sum(any(row[5 * NC + i] != 0 for row in records) for i in range(count)),
            'inactive_lateral_faces': sum(all(row[5 * NC + i] == 0 for row in records) for i in range(count)),
            'legacy_comparison_only': comparison}


def write_html(destination: Path, report: dict, runs: Path, bundle: Path) -> None:
    # Compact interactive plots for representative catchments; full binary records remain beside the report.
    selected = sorted({1, 658, 738, 6500, 6884, 7457, 7742, 8082, 8337, 8434, 8468, 8496, 8529})
    hours = report['hours']
    data = {}
    for case in CASES:
        count = report['case_inventory'][case]['connections']
        state = values(runs / case / 'output/state.bin')
        flux = values(runs / case / 'output/flux.bin')
        data[case] = {str(i): {name: [state[t * (5 * NC + count) + offset * NC + i - 1] for t in range(hours)]
                             for name, offset in [('Q', 0), ('stage', 1), ('storage', 2)]} for i in selected}
        for i in selected:
            for name, offset in [('forward m3', 0), ('reverse m3', 1)]:
                data[case][str(i)][name] = [flux[t * (2 * NC + 2 * count) + offset * NC + i - 1] for t in range(hours)]
    for product, name in [('q', 'Q'), ('stage', 'stage'), ('volume', 'storage')]:
        legacy = values(bundle / 'legacy' / f'{product}.bin')
        data.setdefault('legacy comparison', {})
        for i in selected:
            data['legacy comparison'].setdefault(str(i), {})[name] = [legacy[(t + 1) * NC + i - 1] for t in range(hours)]
    connection_labels = []
    for case in ('open', 'overbank', 'combined'):
        mapping = [row.split() for row in (runs / case / 'output/lateral_index.txt').read_text().splitlines() if not row.startswith('#')]
        count = len(mapping)
        state = values(runs / case / 'output/state.bin')
        flux = values(runs / case / 'output/flux.bin')
        for index, row in enumerate(mapping[:12]):
            label = f'{row[0]} ({row[1]} to {row[2]})'
            if label not in connection_labels:
                connection_labels.append(label)
            data[case][label] = {
                'connection Q': [state[t*(5*NC+count)+5*NC+index] for t in range(hours)],
                'lateral forward m3': [flux[t*(2*NC+2*count)+2*NC+index] for t in range(hours)],
                'lateral reverse m3': [flux[t*(2*NC+2*count)+2*NC+count+index] for t in range(hours)]}
    rows = ''.join(f'<tr><td>{case}</td><td>{result["seconds"]:.3f}</td><td>{result["max_catchment_budget_residual_m3"]:.3g}</td>'
                   f'<td>{result["active_lateral_faces"]}</td></tr>' for case, result in report['cases'].items())
    page = '''<!doctype html><meta charset="utf-8"><title>Local RS routing regression</title>
<style>body{font:16px system-ui;max-width:1100px;margin:30px auto;padding:15px}svg{width:100%;height:400px;border:1px solid #ccc}table{border-collapse:collapse}td,th{padding:8px;border:1px solid #ddd}</style>
<h1>Local RS routing regression</h1><p>Routing with prescribed land exchange. Legacy trajectories are a comparison, not acceptance expectations. This does not establish whole-model land/ET restart equivalence.</p>
<p>Entity <select id="catchment"></select> Product <select id="product"><option>Q</option><option>stage</option><option>storage</option><option>forward m3</option><option>reverse m3</option><option>connection Q</option><option>lateral forward m3</option><option>lateral reverse m3</option></select></p>
<svg id="plot" viewBox="0 0 1000 400"></svg><div id="legend"></div><p id="range"></p>
<table><tr><th>Case</th><th>Route seconds</th><th>Max catchment budget residual m3</th><th>Active lateral faces</th></tr>ROWS</table>
<p>All catchment and domain budgets, both directional volumes, seed audit, legacy bias/RMSE and fresh-process restart comparisons are in <a href="report.json">report.json</a>. Full real64 products and exact production checkpoint files remain in each case directory. Source inputs and controls are identified in the bundle manifest.</p>
<script>const data=DATA;const ids=IDS;const colors=['#2563eb','#db2777','#059669','#d97706','#7c3aed','#0891b2','#dc2626','#6b7280'];
for(const id of ids){catchment.add(new Option(id,id))}catchment.value='8529';
function draw(){const curves=Object.entries(data).map(([name,cells])=>[name,cells[catchment.value]?.[product.value]]).filter(x=>x[1]);const all=curves.flatMap(x=>x[1]);if(!all.length){plot.innerHTML='';legend.textContent='Choose a product for this entity';return}const lo=Math.min(...all),hi=Math.max(...all);const span=hi-lo||1;plot.innerHTML='<line x1="50" x2="970" y1="350" y2="350" stroke="black"/>';
curves.forEach(([name,y],i)=>{const points=y.map((v,t)=>`${50+t*920/Math.max(1,y.length-1)},${350-(v-lo)*300/span}`).join(' ');plot.innerHTML+=`<polyline fill="none" stroke="${colors[i]}" stroke-width="2" points="${points}"><title>${name}: ${y.join(', ')}</title></polyline>`});legend.innerHTML=curves.map(([name],i)=>`<span style="color:${colors[i]};margin-right:12px">${name}</span>`).join('');range.textContent=`${product.value}: ${lo} to ${hi}; interval ends 1–${all.length/curves.length} hours after source-clock start.`}catchment.onchange=product.onchange=draw;draw();</script>'''
    destination.write_text(page.replace('ROWS', rows).replace('DATA', json.dumps(data)).replace('IDS', json.dumps(selected + connection_labels)))


def expectations(path: Path, runs: Path, write: bool, identity: dict) -> dict:
    products = ('state.bin', 'flux.bin', 'forcing.bin', 'boundary.bin', 'topology.txt', 'lateral_index.txt', 'boundary_index.txt')
    if write:
        if path.exists():
            raise ValueError('Expected-output destination exists')
        for case in CASES:
            (path / case).mkdir(parents=True)
            for name in products:
                shutil.copyfile(runs / case / 'output' / name, path / case / name)
        (path / 'manifest.json').write_text(json.dumps(identity, indent=2) + '\n')
        inventory = {str(p.relative_to(path)): digest(p) for p in path.rglob('*') if p.is_file()}
        (path / 'inventory.json').write_text(json.dumps(inventory, indent=2) + '\n')
        return {'created': str(path), 'local_review_required': True}
    inventory = json.loads((path / 'inventory.json').read_text())
    if json.loads((path / 'manifest.json').read_text()) != identity:
        raise ValueError('Local expectations belong to another bundle or product layout')
    if digest(path / 'manifest.json') != inventory['manifest.json']:
        raise ValueError('Changed expected-output metadata')
    checks = {}
    for case in CASES:
        checks[case] = {}
        for name in products:
            expected = path / case / name
            if digest(expected) != inventory[f'{case}/{name}']:
                raise ValueError('Changed local expected output')
            actual = runs / case / 'output' / name
            if name.endswith('.txt'):
                if actual.read_bytes() != expected.read_bytes():
                    raise ValueError('Changed topology map')
            else:
                checks[case][name] = compare(values(actual), values(expected), f'{case} local expectation {name}')
    return checks


def run(args) -> None:
    bundle, runs, exe = args.bundle.resolve(), args.runs.resolve(), args.exe.resolve()
    manifest = verify_inventory(bundle)
    if runs.exists():
        raise ValueError('Run destination exists; retain results and use a fresh directory')
    runs.mkdir(parents=True)
    hours = manifest['hours']
    origin = datetime.fromisoformat(manifest['source_clock_start'])
    build_flags = {}
    for target in ('mgb_core', 'rs_routing_driver'):
        flags_file = exe.parent / 'CMakeFiles' / f'{target}.dir/flags.make'
        if flags_file.is_file():
            build_flags[target] = [line for line in flags_file.read_text().splitlines() if line.startswith('Fortran_')]
    repository = Path(__file__).resolve().parents[2]
    implementation = {'commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=repository, text=True).strip(),
                      'dirty': bool(subprocess.check_output(['git', 'status', '--porcelain'], cwd=repository)),
                      'tracked_diff_sha256': hashlib.sha256(subprocess.check_output(['git', 'diff', 'HEAD'], cwd=repository)).hexdigest(),
                      'driver_sha256': digest(Path(__file__).with_name('rs_routing_driver.f90')),
                      'runner_sha256': digest(Path(__file__))}
    report = {'implementation': implementation, 'platform': platform.platform(), 'machine': platform.machine(), 'byte_order': sys.byteorder, 'build_flags': build_flags,
              'scope': manifest['scope'], 'hours': hours, 'case_inventory': manifest['cases'], 'cases': {}, 'restarts': {},
              'executable': str(exe), 'executable_sha256': digest(exe), 'bundle_manifest_sha256': digest(bundle / 'manifest.json'),
              'compiler': subprocess.check_output([str(args.compiler), '--version'], text=True).splitlines()[0] if args.compiler else 'see executable build',
              'clock_contract': 'Global runs preserve original origin and global interval index. Rebased combined run reloads production series against resumed origin with local step 1.',
              'equivalence_limit': 'routing + prescribed exchange only; no whole-model/land/ET executable restart claim',
              'expected_output_policy': 'exact local output equality; no cross-compiler trajectory tolerance selected',
              'forcing_audit_roundoff_limit': f'{FORCING_ROUND_OFF} * max(1, abs(actual), abs(expected))'}
    for case in CASES:
        target = runs / case
        clone_inputs(bundle / case, target)
        seconds = execute(exe, target, 1, hours, 'seed')
        report['cases'][case] = case_report(target, bundle / 'legacy', case, manifest['cases'][case]['connections'], hours)
        report['cases'][case]['seconds'] = seconds
        split = hours // 2
        report['restarts'][case] = restart_case(exe, bundle / case, target, runs / 'restart' / case, case, split, hours, origin)
    for split in sorted({1, hours // 2}):
        report['restarts'][f'combined_rebased_{split}'] = restart_case(exe, bundle / 'combined', runs / 'combined',
            runs / 'restart' / f'combined_rebased_{split}', 'combined', split, hours, origin, rebased=True)
    # Rejections use the first split checkpoint (not the completed resumed output checkpoint).
    valid = runs / 'rejection_seed'
    clone_inputs(bundle / 'combined', valid)
    execute(exe, valid, 1, hours // 2, 'seed')
    report['checkpoint_rejections'] = reject_checkpoints(exe, valid, runs / 'rejections', hours, hours // 2)
    geometry = values(runs / 'natural/output/seed_geometry.bin')
    seed_stage = values(bundle / 'legacy/stage.bin')[:NC]
    seed_volume = values(bundle / 'legacy/volume.bin')[:NC]
    seed_q = values(bundle / 'legacy/q.bin')[:NC]
    compare(geometry[:NC], seed_volume, 'V-authoritative seed', exact=True)
    compare(geometry[NC:2 * NC], seed_q, 'Saved Q seed', exact=True)
    report['seed_audit'] = {'volume_exact': True, 'q_exact': True, 'floor_activations': sum(v <= 0.001 for v in geometry[3*NC:4*NC]),
                            'production_stage_vs_saved': statistics(geometry[2*NC:3*NC], seed_stage),
                            'aggregate_saved_volume_m3': math.fsum(seed_volume), 'minimum_depth_m': min(geometry[3*NC:4*NC])}
    control = values(runs / 'natural/output/state.bin')
    for case in CASES[1:]:
        count = manifest['cases'][case]['connections']
        candidate = values(runs / case / 'output/state.bin')
        channel = array('d', (candidate[t*(5*NC+count)+i] for t in range(hours) for i in range(5*NC)))
        if channel == control:
            raise ValueError(f'{case} has no observable feature response')
    for case in ('open', 'overbank', 'combined'):
        if report['cases'][case]['active_lateral_faces'] == 0:
            raise ValueError(f'{case} did not activate lateral exchange')
    for case in ('stage', 'combined'):
        if report['cases'][case]['external_reverse_m3'] == 0 or report['cases'][case]['external_forward_m3'] == 0:
            raise ValueError(f'{case} did not exercise both external outlet directions')
    if report['cases']['overbank']['inactive_lateral_faces'] == 0:
        raise ValueError('Overbank case did not retain a closed gate')
    report['output_bytes'] = sum(p.stat().st_size for p in runs.rglob('*') if p.is_file())
    report['bundle_bytes'] = sum(p.stat().st_size for p in bundle.rglob('*') if p.is_file())
    identity = {'bundle_manifest_sha256': report['bundle_manifest_sha256'], 'hours': hours, 'catchments': NC,
                'case_connections': {case: manifest['cases'][case]['connections'] for case in CASES},
                'dtype': 'native float64, no record markers', 'state': 'per interval Q, stage, volume, depth, area, connection Q',
                'flux': 'per interval channel forward/reverse then lateral forward/reverse m3',
                'forcing': 'per interval Q mean, start stage, wind projection, prescribed runoff',
                'boundary': 'per interval signed requested/accepted then absolute unmet m3; actual boundary_index.txt ordering',
                'acceptance': 'exact output equality; expectations require local scientific review'}
    if args.write_expected:
        report['expectations'] = expectations(args.write_expected.resolve(), runs, True, identity)
    if args.expected:
        report['expectations'] = expectations(args.expected.resolve(), runs, False, identity)
    (runs / 'report.json').write_text(json.dumps(report, indent=2) + '\n')
    write_html(runs / 'report.html', report, runs, bundle)
    print(json.dumps({'report': str(runs / 'report.json'), 'case_seconds': {c: r['seconds'] for c, r in report['cases'].items()},
                      'hotstart_restarts': len(report['restarts']), 'rejections': report['checkpoint_rejections']}, indent=2))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bundle', type=Path, required=True)
    parser.add_argument('--runs', type=Path, required=True)
    parser.add_argument('--exe', type=Path, required=True)
    parser.add_argument('--compiler', type=Path)
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--write-expected', type=Path)
    group.add_argument('--expected', type=Path)
    run(parser.parse_args())


if __name__ == '__main__':
    main()
