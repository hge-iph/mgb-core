"""Run the six-hour RS regression and restart against a prepared regional input bundle."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

import numpy as np


def simulate(executable, sample, directory, start, end, checkpoint):
    inputs = directory / 'input'
    inputs.mkdir(parents=True)
    (directory / 'output').mkdir()
    shutil.copytree(checkpoint, directory / 'hotstart')
    for source in (sample / 'input').iterdir():
        target = inputs / source.name
        if source.name == 'config.nml':
            config = source.read_text()
            for key, hour in [('simulation_start', start), ('simulation_end', end)]:
                config = re.sub(rf'({key}\s*=\s*)"[^"]+"', rf'\g<1>"2026-02-20 {hour:02}:00"', config)
            target.write_text(re.sub(r'(hotstart_write_mode\s*=\s*)0', r'\g<1>1', config))
        elif source.name in ('wind_speed.bin', 'precipitation.bin'):
            with source.open('rb') as stream:
                stream.seek(4 * 8649 * start)
                target.write_bytes(stream.read(4 * 8649 * (end - start + 1)))
        elif source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copyfile(source, target)
    with (directory / 'stdout.log').open('w') as log:
        subprocess.run([executable], cwd=directory, env={**os.environ, 'MGB_NONINTERACTIVE': '1'},
                       stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, check=True)


def output(directory, field):
    values = np.fromfile(directory / 'output' / (field + '.bin'), dtype='=f4').reshape(-1, 8649)
    if not np.isfinite(values).all():
        raise ValueError(f'Nonfinite {field} in {directory}')
    return values


def outlet_checks(executable, sample, directory):
    # Keep the regional geometry and meteorology for the outlet experiments.
    local = directory / 'outlet-sample'
    shutil.copytree(sample / 'input', local / 'input')
    shutil.copytree(sample / 'hotstart', local / 'hotstart')
    inputs = local / 'input'
    boundary = inputs / 'boundaries.txt'
    series = inputs / 'boundary_series/test.txt'
    original = [line for line in boundary.read_text().splitlines() if '8529' not in line]

    def scenario(name, records, samples):
        boundary.write_text('\n'.join(original + records) + '\n')
        series.write_text(samples)
        result = directory / name
        simulate(executable, local, result, 0, 5, local / 'hotstart')
        flux = [line.split()[2:] for line in (result / 'output/outlet_fluxes.txt').read_text().splitlines()
                if line.split()[1] == 'sea']
        return np.array(flux, dtype=float), output(result, 'level')

    fallback, level = scenario('fallback', ['sea 8529 downstream bankfull 0.25'], '')
    empty, missing_level = scenario('missing', ['sea 8529 downstream stage instantaneous test bankfull 0.25'], '')
    np.testing.assert_array_equal(fallback, empty)
    np.testing.assert_array_equal(level, missing_level)
    slope, _ = scenario('slope', ['sea 8529 downstream slope 0.12'], '')
    slope_gap, _ = scenario('slope-gap', ['sea 8529 downstream discharge instantaneous test slope 0.12'], '')
    np.testing.assert_array_equal(slope, slope_gap)
    if np.array_equal(slope, fallback):
        raise ValueError('Outlet slope and bankfull offset gave identical hydrographs')
    tide, _ = scenario('tide', ['sea 8529 downstream stage interpolated test slope 0.1'],
                       '2026 2 20 0 18\n2026 2 20 2 23\n2026 2 20 6 16\n')
    if not (np.any(tide[:, 3] > 0) and np.any(tide[:, 4] > 0)):
        raise ValueError('Tidal stage must drive both import and export')
    flow, _ = scenario('flux', ['sea 8529 downstream discharge instantaneous test',
                                'gauge 8529 prescription stage interpolated stage20'],
                       '2026 2 20 0 -100\n2026 2 20 1 100000000\n')
    np.testing.assert_allclose(flow[0, 1], -360000)
    if flow[1, 2] <= 0 or flow[1, 1] < 0:
        raise ValueError('Oversized export must have an unmet volume')
    assimilated = (directory / 'flux/output/boundary_fluxes.txt').read_text()
    if ' gauge ' not in assimilated or ' sea ' in assimilated:
        raise ValueError('Hydraulic and local observations require separate ledgers')

    # Restart during simultaneous gaps, then resume PI at two connected discharge sites with distinct gains.
    entries = [line for line in original if ' downstream ' in line]
    entries += ['sea 8529 downstream stage interpolated stage20',
                'gauge 8529 prescription stage instantaneous test',
                'gauge_up 7929 prescription discharge instantaneous gap 3600 0.25',
                'gauge_down 7966 prescription discharge instantaneous gap 3600 4']
    header = '# boundary_id catchment role condition mode series_id timescale_seconds kp\n'
    boundary.write_text(header + '\n'.join(entries) + '\n')
    series.write_text('2026 2 20 0 20\n2026 2 20 1 20\n2026 2 20 2 20\n')
    (inputs / 'boundary_series/gap.txt').write_text('2026 2 20 0 45\n2026 2 20 1 47\n2026 2 20 2 50\n2026 2 20 5 60\n')
    full, first, second = [directory / n for n in ('gap-full', 'gap-first', 'gap-second')]
    simulate(executable, local, full, 0, 5, local / 'hotstart')
    simulate(executable, local, first, 0, 2, local / 'hotstart')
    checkpoint = first / 'hotstart/assimilation_state_2026022003.txt'
    restored = checkpoint.read_text()
    checkpoint.write_text('\n'.join(reversed(restored.splitlines())) + '\n')
    simulate(executable, local, second, 3, 5, first / 'hotstart')
    for site in ('gauge', 'gauge_up', 'gauge_down'):
        state = next(line.split() for line in restored.splitlines() if line.split()[0] == site)
        held = float(state[2])
        if abs(held) < 1e-8:
            raise ValueError(f'Missing correction at restart for {site}')
        if site != 'gauge' and (len(state) != 4 or abs(float(state[3])) < 1e-8):
            raise ValueError(f'Missing proportional history at restart for {site}')
        records = [line.split() for line in (second / 'output/boundary_fluxes.txt').read_text().splitlines()[1:]
                   if line.split()[1] == site]
        gap_records = records if site == 'gauge' else records[:2]
        np.testing.assert_allclose([float(row[2]) for row in gap_records], held*3600, atol=1e-6)
        if site != 'gauge' and abs(float(records[2][2]) - held*3600) < 1e-6:
            raise ValueError(f'Restored observations did not update PI at {site}')
    for field in ('level', 'discharge'):
        np.testing.assert_allclose(output(second, field), output(full, field)[3:], rtol=2e-5, atol=.03)


def verify(executable, sample, directory):
    full, first, second = [directory / n for n in ('full', 'first', 'second')]
    simulate(executable, sample, full, 0, 5, sample / 'hotstart')
    simulate(executable, sample, first, 0, 2, sample / 'hotstart')
    simulate(executable, sample, second, 3, 5, first / 'hotstart')
    baseline = json.loads(Path(__file__).with_name('expected.json').read_text())
    for field, tolerance in [('level', 0.001), ('discharge', 0.03)]:
        actual = output(full, field)
        np.testing.assert_allclose(output(second, field), actual[3:], rtol=2e-5, atol=tolerance)
        sites = np.array(baseline['catchments']) - 1
        np.testing.assert_allclose(actual[:, sites], baseline[field], rtol=2e-5, atol=tolerance)
    for filename in ('boundary_fluxes.txt', 'outlet_fluxes.txt'):
        fluxes = np.loadtxt(full / 'output' / filename, usecols=[3])
        if not np.any(fluxes):
            raise ValueError(f'No accepted water in {filename}')
    state = np.loadtxt(first / 'hotstart/connection_state_2026022003.txt', skiprows=1, usecols=[8])
    if not (np.any(state > 0) and np.any(state < 0)):
        raise ValueError('Expected flow in both face directions at restart')
    outlet_checks(executable, sample, directory)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('executable', type=Path)
    parser.add_argument('sample', type=Path, help='Directory containing input/ and hotstart/')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='rs-regression-') as tmp:
        verify(args.executable.resolve(), args.sample.resolve(), Path(tmp))
    print('RS field, flux and restart checks passed.')
