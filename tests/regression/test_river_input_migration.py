"""The input migration previews all changes and makes explicit any change of response time."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location('migrate_river_inputs',
    Path(__file__).resolve().parents[2] / 'scripts/migrate_river_inputs.py')
MIGRATION = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MIGRATION)


class RiverInputMigration(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'config.nml').write_text('&model model_timestep=3600 /\n'
            '&routing boundaries_enabled=1, assimilation_min_consecutive_observations=3 /\n')
        (self.root / 'boundaries.txt').write_text(
            '# boundary_id catchment role condition mode series_id timescale_seconds kp\n'
            'same 1 downstream stage interpolated shared slope 0.1\n'
            'same 1 prescription discharge instantaneous shared 900 2\n')
        (self.root / 'boundary_series').mkdir()
        (self.root / 'boundary_series/shared.txt').write_text('2001 1 1 0 20\n2001 1 1 1 NA\n')
        (self.root / 'unrelated.bin').write_bytes(b'unchanged')

    def snapshot(self):
        return {p.relative_to(self.root): p.read_bytes() for p in self.root.rglob('*') if p.is_file()}

    def test_preview_then_apply_with_backup_and_shared_series(self):
        before = self.snapshot()
        report = MIGRATION.migrate(self.root)
        self.assertTrue(any('0.25' in line for line in report))
        self.assertEqual(self.snapshot(), before)
        MIGRATION.migrate(self.root, apply=True)
        config = (self.root / 'config.nml').read_text()
        self.assertIn('assimilation_enabled=1', config)
        self.assertIn('assimilation_timescale_fraction=0.25', config)
        self.assertIn('boundaries_enabled=1', config)
        self.assertIn('same 1 discharge instantaneous shared 2', (self.root / 'assimilation.txt').read_text())
        self.assertIn('same 1 downstream stage interpolated shared slope 0.1',
                      (self.root / 'boundaries.txt').read_text())
        self.assertEqual((self.root / 'assimilation_series/shared.txt').read_bytes(),
                          before[Path('boundary_series/shared.txt')])
        backup = next(self.root.glob('river-input-backup-*'))
        for name in ('config.nml', 'boundaries.txt'):
            self.assertEqual((backup / name).read_bytes(), before[Path(name)])
        self.assertEqual((self.root / 'unrelated.bin').read_bytes(), b'unchanged')
        with self.assertRaisesRegex(ValueError, 'already contain'):
            MIGRATION.migrate(self.root, apply=True)

    def test_heterogeneous_timescales_require_explicit_global_choice(self):
        with (self.root / 'boundaries.txt').open('a') as stream:
            stream.write('other 2 prescription stage instantaneous shared 1800 0\n')
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, 'same=900s, other=1800s'):
            MIGRATION.migrate(self.root, apply=True)
        self.assertEqual(self.snapshot(), before)
        report = MIGRATION.migrate(self.root, fraction=.25)
        self.assertIn('Changed response time: other: 1800s -> 900s', report)
        self.assertEqual(self.snapshot(), before)

    def test_disabled_inputs_stay_disabled_and_defaults_are_preserved(self):
        path = self.root / 'config.nml'
        path.write_text(path.read_text().replace('boundaries_enabled=1', 'boundaries_enabled=0'))
        (self.root / 'boundaries.txt').write_text('site 1 discharge instantaneous shared\n')
        MIGRATION.migrate(self.root, apply=True)
        self.assertIn('assimilation_enabled=0', path.read_text())
        self.assertIn('boundaries_enabled=0', path.read_text())
        self.assertIn('site 1 discharge instantaneous shared 4', (self.root / 'assimilation.txt').read_text())

    def test_namelist_end_and_comment_settings_remain_intact(self):
        path = self.root / 'config.nml'
        path.write_text('&model model_timestep=3600 &end\n'
            '! boundaries_enabled=0 / old comment\n'
            '&routing ! assimilation_enabled=0 / comment\n'
            ' boundaries_enabled=1 ! boundaries_enabled=0\n&end\n')
        MIGRATION.migrate(self.root, apply=True)
        config = path.read_text()
        self.assertIn('! assimilation_enabled=0 / comment', config)
        self.assertIn('! boundaries_enabled=0 / old comment', config)
        self.assertIn(' boundaries_enabled=1 ! boundaries_enabled=0', config)
        self.assertEqual(config.count('&end'), 2)

    def test_failed_preflight_never_partially_writes(self):
        for invalid in ('bad 2 prescription discharge instantaneous ../shared',
                        'bad 2 prescription discharge instantaneous missing',
                        'bad 2 prescription discharge instantaneous shared 0 1',
                        'bad 2 prescription stage instantaneous shared 900 1'):
            path = self.root / 'boundaries.txt'
            original = path.read_text()
            path.write_text(original + invalid + '\n')
            before = self.snapshot()
            with self.assertRaises(ValueError):
                MIGRATION.migrate(self.root, apply=True)
            self.assertEqual(self.snapshot(), before)
            path.write_text(original)
        (self.root / 'assimilation_series').mkdir()
        (self.root / 'assimilation_series/shared.txt').write_text('unrelated')
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, 'Existing target series differs'):
            MIGRATION.migrate(self.root, apply=True)
        self.assertEqual(self.snapshot(), before)
