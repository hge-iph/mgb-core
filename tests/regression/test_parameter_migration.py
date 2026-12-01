"""Check explicit input preparation, field precision, and one-time execution."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
from run_regression import stage_case
from migrate_parameter_inputs import (
    MigrationFailure, RECORD_NAME, float32, format_field, parse_field, prepare_effective_parameters,
)


class ParameterMigration(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.source = self.root / 'raw'
        self.source.mkdir()
        (self.source / 'config.nml').write_text('&model hru_count=1, climate_region_count=1, subbasin_count=1 /\n')
        self.write_parameters()

    def tearDown(self):
        self.temporary.cleanup()

    def write_parameters(self, resistance=95, wc=.3, kint=30):
        row = f'{"land":10}'+f'{resistance:5.2f}'*12+'\n'
        (self.source / 'vegetation.par').write_text('header\n'*13+row)
        soil = f'{"land":10}'+''.join(f'{value:8.3f}' for value in (100, .3, 1, kint, .2, 0, wc, 0))+'\n'
        (self.source / 'soil.par').write_text('header\n'*2+soil+'routing\n'*4)

    def test_effective_values_and_fingerprints(self):
        originals = {name: (self.source / name).read_bytes() for name in ('vegetation.par', 'soil.par')}
        report = prepare_effective_parameters(self.source)
        vegetation = (self.source / 'vegetation.par').read_text().splitlines()[13]
        soil = (self.source / 'soil.par').read_text().splitlines()[2]
        self.assertEqual(len(vegetation), 70)
        self.assertEqual(vegetation[:10], 'land      ')
        self.assertEqual(parse_field(vegetation[10:15], 2), 142.5)
        self.assertEqual(struct.pack('<f', parse_field(soil[58:66], 3)), struct.pack('<f', .1))
        self.assertEqual(parse_field(soil[66:74], 3), 20)
        for name, before in originals.items():
            self.assertEqual(report['files'][name]['source_sha256'], hashlib.sha256(before).hexdigest())
            self.assertEqual(report['files'][name]['prepared_sha256'],
                             hashlib.sha256((self.source / name).read_bytes()).hexdigest())
        self.assertEqual(json.loads((self.source / RECORD_NAME).read_text()), report)
        with self.assertRaisesRegex(MigrationFailure, 'already has a migration record'):
            prepare_effective_parameters(self.source)

    def test_additional_decimal_precision_fits_existing_field_width(self):
        target = float32(float32(.01)*float32(1.5))
        field = format_field(target, 5, 2)
        self.assertEqual(len(field), 5)
        self.assertIn('.', field)
        self.assertEqual(struct.pack('<f', parse_field(field, 2)), struct.pack('<f', target))

    def test_unrepresentable_values_fail_before_any_write(self):
        self.write_parameters(resistance=95.1)
        before = {path.name: path.read_bytes() for path in self.source.iterdir()}
        with self.assertRaisesRegex(MigrationFailure, 'Cannot represent.*F5.2'):
            prepare_effective_parameters(self.source)
        self.assertEqual(before, {path.name: path.read_bytes() for path in self.source.iterdir()})

    def test_below_ceiling_and_low_derived_rate(self):
        self.write_parameters(wc=.05, kint=2)
        prepare_effective_parameters(self.source)
        soil = (self.source / 'soil.par').read_text().splitlines()[2]
        self.assertEqual(parse_field(soil[58:66], 3), float32(.05))
        self.assertEqual(parse_field(soil[66:74], 3), 2)

    def test_implied_decimals_and_exponent_notation(self):
        for field, decimals, expected in [('  123', 2, 1.23), ('  123', 3, .123),
                                           ('0    0.2', 3, .2), (' 12E1', 2, 1.2), (' 1.D1', 2, 10), ('     ', 2, 0)]:
            with self.subTest(field=field, decimals=decimals):
                self.assertEqual(parse_field(field, decimals), float32(expected))
        for field in ('1+2', '1_0', '12x', 'NaN'):
            with self.subTest(field=field):
                with self.assertRaisesRegex(MigrationFailure, 'Unsupported numeric field'):
                    parse_field(field, 2)

    def test_preserves_labels_headers_and_line_endings(self):
        for name in ('vegetation.par', 'soil.par'):
            data = (self.source / name).read_bytes().replace(b'header', b'h\xe9ader\x85').replace(b'\n', b'\r\n')
            (self.source / name).write_bytes(data)
        before = {name: (self.source / name).read_bytes().splitlines(keepends=True)
                  for name in ('vegetation.par', 'soil.par')}
        prepare_effective_parameters(self.source)
        for name, lines in before.items():
            after = (self.source / name).read_bytes().splitlines(keepends=True)
            self.assertEqual(len(after), len(lines))
            for old, new in zip(lines, after):
                self.assertEqual(old[:10], new[:10])
                self.assertEqual(old.endswith(b'\r\n'), new.endswith(b'\r\n'))
                if old.startswith(b'h\xe9ader'):
                    self.assertEqual(old, new)

    def test_declared_preparation_follows_configuration_overrides(self):
        case = self.root / 'case'
        case.mkdir()
        correct = (self.source / 'config.nml').read_bytes()
        (case / 'config.nml').write_bytes(correct)
        (self.source / 'config.nml').write_bytes(correct.replace(b'climate_region_count=1',
                                                               b'climate_region_count=2'))
        manifest = {'input_dir': '../raw', 'input_overrides': ['config.nml'],
                    'input_preparation': 'effective-parameters-v1'}
        staged = self.root / 'staged'
        stage_case(case, manifest, staged)
        self.assertEqual((staged / 'input/config.nml').read_bytes(), correct)
        self.assertTrue((staged / 'input' / RECORD_NAME).exists())
        self.assertFalse((self.source / RECORD_NAME).exists())
        manifest['input_preparation'] = 'unknown-preparation'
        with self.assertRaisesRegex(ValueError, 'Unknown declared input preparation'):
            stage_case(case, manifest, self.root / 'unknown')

    def test_cli_preserves_source_and_rejects_repeat(self):
        script = Path(__file__).resolve().parents[2] / 'scripts/migrate_parameter_inputs.py'
        output = self.root / 'prepared'
        originals = {path.name: path.read_bytes() for path in self.source.iterdir()}
        arguments = [sys.executable, str(script), '--source-dir', str(self.source), '--output-dir', str(output)]
        first = subprocess.run(arguments, capture_output=True, text=True)
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertEqual(originals, {path.name: path.read_bytes() for path in self.source.iterdir()})
        repeat = subprocess.run(arguments, capture_output=True, text=True)
        self.assertNotEqual(repeat.returncode, 0)
        self.assertIn('one-time', repeat.stderr)


if __name__ == '__main__':
    unittest.main()
