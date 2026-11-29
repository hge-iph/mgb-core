"""Prepare v1 using an explicitly supplied model executable; never called by normal tests."""
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/regression'))
from compare_regression import case_shape, compare_files, load_manifest

WORK = ROOT / 'build/fixture-release'
FIXTURES = WORK / 'fixtures'
SOURCE_COMMIT = '51e3813a7a9dc417ecb96ead0948670abe5c7445'


def main():
    executable = Path(sys.argv[1]).resolve()
    if FIXTURES.exists():
        shutil.rmtree(FIXTURES)
    FIXTURES.mkdir(parents=True)
    summaries = {}
    preserved = []
    for name in ('magdalena_inertial', 'magdalena_muskingum'):
        case = ROOT / 'tests/regression' / name
        manifest = load_manifest(case / 'manifest.json')
        runtime = WORK / name
        if runtime.exists():
            shutil.rmtree(runtime)
        shutil.copytree(case / manifest['input_dir'], runtime / 'input')
        for override in manifest.get('input_overrides', []):
            shutil.copy2(case / override, runtime / 'input' / Path(override).name)
        (runtime / 'output').mkdir()
        with (runtime / 'console.txt').open('w') as log:
            subprocess.run([str(executable)], cwd=runtime,
                           env={**os.environ, 'MGB_NONINTERACTIVE': '1'},
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        shape = case_shape(manifest, runtime / 'input/config.nml')
        summaries[name] = {}
        for entry in manifest['comparisons']:
            result = compare_files(case / 'expected' / entry['path'],
                                   runtime / 'output' / entry['path'], entry, shape)
            summaries[name][entry['path']] = {
                k: v for k, v in result.items() if k not in ('expected_values', 'actual_values')
            }
        expected = FIXTURES / name / 'expected'
        expected.mkdir(parents=True)
        for old in sorted((case / 'expected').iterdir()):
            generated = runtime / 'output' / old.name
            if generated.exists():
                shutil.copy2(generated, expected / old.name)
            elif old.name not in {entry['path'] for entry in manifest['comparisons']}:
                shutil.copy2(old, expected / old.name)
                preserved.append(f'{name}/expected/{old.name}')
            else:
                raise RuntimeError(f'Missing nonempty expected product: {old.name}')
    inputs = FIXTURES / 'magdalena_inertial/input'
    shutil.copytree(ROOT / 'tests/regression/magdalena_inertial/input', inputs)
    (inputs / 'config.nml').unlink()  # configurations remain in source control
    files = {}
    archive = WORK / 'magdalena-fixtures-v1.tar.gz'
    with archive.open('wb') as raw:
        with gzip.GzipFile(fileobj=raw, mode='wb', filename='', mtime=0) as gz:
            with tarfile.open(fileobj=gz, mode='w', format=tarfile.USTAR_FORMAT) as tar:
                for path in sorted(FIXTURES.rglob('*')):
                    if not path.is_file():
                        continue
                    relative = path.relative_to(FIXTURES).as_posix()
                    data = path.read_bytes()
                    files[relative] = {'sha256': hashlib.sha256(data).hexdigest(), 'size': len(data)}
                    info = tarfile.TarInfo(relative)
                    info.size = len(data)
                    info.mode = 0o644
                    with path.open('rb') as handle:
                        tar.addfile(info, handle)
    metadata = {
        'layout_version': 1,
        'repository': 'hge-iph/mgb-core',
        'release_tag': 'regression-data-v1',
        'asset_name': archive.name,
        'sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
        'source_commit': SOURCE_COMMIT,
        'baseline_environment': 'Debian GNU/Linux 13 x64; Intel ifx 2026.2.0; CMake 3.31.6; Release; OpenMP',
        'preserved_legacy_expected_files': preserved,
        'files': files,
    }
    (ROOT / 'tests/regression/fixtures.json').write_text(json.dumps(metadata, indent=2) + '\n')
    (ROOT / '.dev/pr/baseline-drift.json').write_text(json.dumps(summaries, indent=2, default=str) + '\n')
    print(f'{archive}: {metadata["sha256"]}')


if __name__ == '__main__':
    main()
