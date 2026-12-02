from array import array
import json
from pathlib import Path
import tempfile
import unittest

from prepare_rs_routing import digest
from run_rs_routing import compare, verify_inventory


class LocalRSContracts(unittest.TestCase):
    def bundle(self, root):
        path = root / 'input/seed.txt'
        path.parent.mkdir()
        path.write_text('1 2 3\n')
        (root / 'manifest.json').write_text(json.dumps({'schema': 'local-rs-routing-v1', 'catchments': 8649}))
        self.inventory(root)
        return path

    def inventory(self, root):
        (root / 'inventory.json').write_text(json.dumps({str(p.relative_to(root)): digest(p)
            for p in root.rglob('*') if p.is_file() and p.name != 'inventory.json'}))

    def test_inventory_and_corruption(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            seed = self.bundle(root)
            verify_inventory(root)
            seed.write_text('changed\n')
            with self.assertRaisesRegex(ValueError, 'integrity'):
                verify_inventory(root)

    def test_exact_inventory_missing_and_extra(self):
        for missing in (True, False):
            with self.subTest(missing=missing), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                seed = self.bundle(root)
                if missing:
                    seed.unlink()
                else:
                    (root / 'extra').write_text('unexpected')
                with self.assertRaisesRegex(ValueError, 'inventory changed'):
                    verify_inventory(root)

    def test_traversal_and_links(self):
        for variant in ('traversal', 'file_link', 'directory_link'):
            with self.subTest(variant=variant), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary) / 'bundle'
                root.mkdir()
                seed = self.bundle(root)
                outside = Path(temporary) / 'outside'
                outside.mkdir()
                (outside / 'seed.txt').write_text('1 2 3\n')
                if variant == 'traversal':
                    inventory = json.loads((root / 'inventory.json').read_text())
                    inventory['../outside/seed.txt'] = digest(outside / 'seed.txt')
                    (root / 'inventory.json').write_text(json.dumps(inventory))
                elif variant == 'file_link':
                    seed.unlink()
                    seed.symlink_to(outside / 'seed.txt')
                else:
                    seed.unlink()
                    seed.parent.rmdir()
                    seed.parent.symlink_to(outside, target_is_directory=True)
                with self.assertRaises(ValueError):
                    verify_inventory(root)

    def test_expected_outputs_are_exact_and_shape_checked(self):
        self.assertEqual(compare(array('d', [1]), array('d', [1]), 'same')['max_absolute_difference'], 0)
        with self.assertRaisesRegex(ValueError, 'fail'):
            compare(array('d', [1 + 1e-15]), array('d', [1]), 'changed')
        with self.assertRaisesRegex(ValueError, 'shape'):
            compare(array('d', [1]), array('d'), 'shape')


if __name__ == '__main__':
    unittest.main()
