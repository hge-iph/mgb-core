"""Compare production executables using full regressions and short timestep controls.

The main results directory contains inertial/{input,output} and
muskingum/{input,output}, staged by the existing regression runner using the
unmodified main executable. Main uses raw inputs; branch uses explicitly migrated absolute parameters.
This check never changes source formulas.
"""
from __future__ import annotations

import argparse
import array
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
from migrate_parameter_inputs import RECORD_NAME, prepare_effective_parameters


def hashes(directory: Path) -> dict[str, str]:
    return {str(path.relative_to(directory)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(directory.rglob('*')) if path.is_file()}


def run(executable: Path, inputs: Path, runtime: Path, prepare: bool = False) -> None:
    runtime.mkdir(parents=True, exist_ok=False)
    shutil.copytree(inputs, runtime / 'input')
    if prepare:
        prepare_effective_parameters(runtime / 'input')
    (runtime / 'output').mkdir()
    environment = dict(os.environ, MGB_NONINTERACTIVE='1')
    result = subprocess.run([str(executable)], cwd=runtime, env=environment,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (runtime / 'stdout.txt').write_text(result.stdout)
    if result.returncode:
        raise RuntimeError(f'{executable} failed in {runtime}:\n{result.stdout}')


def preparation_record(raw: Path, prepared: Path) -> dict:
    source = hashes(raw)
    absolute = hashes(prepared)
    record = json.loads((prepared / RECORD_NAME).read_text())
    changed_files = {'vegetation.par', 'soil.par'}
    if set(absolute) != set(source) | {RECORD_NAME}:
        raise AssertionError('Unexpected migrated file inventory')
    for name, fingerprint in source.items():
        if name not in changed_files and absolute[name] != fingerprint:
            raise AssertionError(f'Migration altered unrelated input: {name}')
    for name in changed_files:
        if (record['files'][name]['source_sha256'] != source[name] or
                record['files'][name]['prepared_sha256'] != absolute[name]):
            raise AssertionError(f'Migration fingerprint mismatch: {name}')
    return {'source_input_sha256': source, 'prepared_input_sha256': absolute,
            'preparation': record}


def compare(main: Path, branch: Path) -> dict[str, dict]:
    expected = sorted(path.name for path in main.glob('*.bin'))
    actual = sorted(path.name for path in branch.glob('*.bin'))
    if not expected or actual != expected:
        raise AssertionError(f'Binary output sets differ: {expected} / {actual}')
    records = {}
    for name in expected:
        before = (main / name).read_bytes()
        after = (branch / name).read_bytes()
        if not before or before != after:
            raise AssertionError(f'Output byte mismatch: {main / name} / {branch / name}')
        records[name] = {'bytes': len(before), 'sha256': hashlib.sha256(before).hexdigest()}
    return records


def make_control(inputs: Path, destination: Path, timestep: int) -> None:
    shutil.copytree(inputs, destination)
    configuration = destination / 'config.nml'
    text = configuration.read_text()
    end = '1979-01-01 03:00' if timestep == 3600 else '1979-01-04 00:00'
    text = re.sub(r'(simulation_end\s*=\s*)"[^"]+"', rf'\g<1>"{end}"', text)
    text = re.sub(r'(model_timestep\s*=\s*)[\d.]+', rf'\g<1>{timestep}.0', text)
    text = re.sub(r'(\bwrite_\w+\s*=\s*)[01]\b', r'\g<1>1', text)
    configuration.write_text(text)
    hru_count = int(re.search(r'\bhru_count\s*=\s*(\d+)', text)[1])
    subbasins = int(re.search(r'\bsubbasin_count\s*=\s*(\d+)', text)[1])
    catchments = int(re.search(r'\bcatchment_count\s*=\s*(\d+)', text)[1])
    soil_path = destination / 'soil.par'
    soil = soil_path.read_text().splitlines()
    for subbasin in range(subbasins):
        for hru in range(hru_count):
            index = subbasin*(hru_count+6)+2+hru
            row = soil[index]
            if float(row[10:18]) > .001:
                # Exercise the WC ceiling and both sides of min(Kint, 20).
                row = row[:34] + f'{10 if hru % 2 else 30:8.3f}' + row[42:]
                row = row[:58] + f'{.3:8.3f}' + row[66:]
                soil[index] = row
    soil_path.write_text('\n'.join(soil)+'\n')
    rain = array.array('f', [10.0]*(4*catchments))
    (destination / 'precipitation.bin').write_bytes(rain.tobytes())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--main-exe', required=True, type=Path)
    parser.add_argument('--branch-exe', required=True, type=Path)
    parser.add_argument('--main-results-dir', required=True, type=Path)
    parser.add_argument('--results-dir', required=True, type=Path)
    arguments = parser.parse_args()
    main_exe = arguments.main_exe.resolve()
    branch_exe = arguments.branch_exe.resolve()
    output = arguments.results_dir.resolve()
    output.mkdir(parents=True, exist_ok=False)
    report = {'main_executable_sha256': hashlib.sha256(main_exe.read_bytes()).hexdigest(),
              'branch_executable_sha256': hashlib.sha256(branch_exe.read_bytes()).hexdigest(),
              'cases': {}}
    for routing in ('inertial', 'muskingum'):
        baseline = arguments.main_results_dir.resolve() / routing
        branch = output / routing
        run(branch_exe, baseline / 'input', branch, prepare=True)
        report['cases'][routing] = preparation_record(baseline / 'input', branch / 'input')
        report['cases'][routing]['outputs'] = compare(baseline / 'output', branch / 'output')
        for timestep in (3600, 86400):
            name = f'{routing}-{timestep}'
            inputs = output / f'{name}-inputs'
            make_control(baseline / 'input', inputs, timestep)
            main_run = output / f'{name}-main'
            branch_run = output / f'{name}-branch'
            run(main_exe, inputs, main_run)
            run(branch_exe, inputs, branch_run, prepare=True)
            if not any(array.array('f', (main_run / 'output/interception_evaporation.bin').read_bytes())):
                raise AssertionError('Short control did not exercise interception')
            report['cases'][name] = preparation_record(main_run / 'input', branch_run / 'input')
            report['cases'][name]['outputs'] = compare(main_run / 'output', branch_run / 'output')
            shutil.rmtree(inputs)
            shutil.rmtree(main_run / 'input')
            shutil.rmtree(branch_run / 'input')
        shutil.rmtree(branch / 'input')
    (output / 'byte-parity.json').write_text(json.dumps(report, indent=2)+'\n')
    print(f'Byte-identical outputs in all {len(report["cases"])} cases: {output / "byte-parity.json"}')


if __name__ == '__main__':
    main()
