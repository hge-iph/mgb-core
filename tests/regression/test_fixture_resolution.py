from __future__ import annotations

import copy
import hashlib
import http.client
import io
import json
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import urllib.error
import urllib.request

from resolve_fixtures import (
    FixtureFailure, ReleaseRedirectHandler, extract_archive, load_metadata,
    resolve_fixtures, sha256,
)
from run_regression import run_case


class FixtureResolutionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.cache = self.root / 'cache'
        self.metadata_path = self.root / 'fixtures.json'
        self.files = {
            'magdalena_inertial/input/rain.bin': b'rain data',
            'magdalena_inertial/expected/output.bin': b'\0' * 16,
            'magdalena_muskingum/expected/empty.bin': b'',
        }
        self.archive = self.make_archive(list(self.files.items()))
        self.metadata = {
            'layout_version': 1, 'repository': 'owner/repo',
            'release_tag': 'regression-data-v1', 'asset_name': 'fixtures.tar.gz',
            'sha256': hashlib.sha256(self.archive).hexdigest(),
            'files': {name: {'sha256': hashlib.sha256(data).hexdigest(), 'size': len(data)}
                      for name, data in self.files.items()},
        }
        self.write_metadata()

    def make_archive(self, entries):
        buffer = io.BytesIO()
        with tarfile.open(fileobj=buffer, mode='w:gz') as tar:
            for name, data in entries:
                member = tarfile.TarInfo(name)
                if data is None:
                    member.type = tarfile.SYMTYPE
                    member.linkname = '/tmp/outside'
                    tar.addfile(member)
                else:
                    member.size = len(data)
                    tar.addfile(member, io.BytesIO(data))
        return buffer.getvalue()

    def write_metadata(self):
        self.metadata_path.write_text(json.dumps(self.metadata), encoding='utf-8')

    def seed_cache(self, data=None):
        path = self.cache / self.metadata['sha256'] / self.metadata['asset_name']
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(self.archive if data is None else data)
        return path

    def seed_offline(self):
        offline = self.root / 'offline'
        for name, data in self.files.items():
            path = offline / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        return offline

    def test_cold_download_then_cache_hit(self):
        with patch('resolve_fixtures.urllib.request.build_opener') as build:
            build.return_value.open.return_value = io.BytesIO(self.archive)
            with resolve_fixtures(self.metadata_path, cache_dir=self.cache) as root:
                self.assertEqual((root / next(iter(self.files))).read_bytes(), b'rain data')
                extracted = root
            self.assertFalse(extracted.exists())
            build.return_value.open.assert_called_once()
        with patch('resolve_fixtures.download_archive') as download:
            with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                pass
            download.assert_not_called()
        self.assertEqual(sha256(self.seed_cache()), self.metadata['sha256'])

    def test_offline_directory_does_not_use_cache_or_network(self):
        offline = self.seed_offline()
        with patch('resolve_fixtures.download_archive') as download:
            with resolve_fixtures(self.metadata_path, offline, self.cache) as root:
                self.assertEqual(root, offline)
            download.assert_not_called()
            self.assertFalse(self.cache.exists())

    def test_offline_missing_corrupt_and_symlink_files(self):
        offline = self.seed_offline()
        target = offline / next(iter(self.files))
        target.unlink()
        for kind in ('missing', 'corrupt', 'symlink'):
            with self.subTest(kind=kind):
                if kind == 'corrupt':
                    target.write_bytes(b'bad')
                elif kind == 'symlink':
                    target.unlink()
                    target.symlink_to(self.metadata_path)
                with self.assertRaises(FixtureFailure):
                    with resolve_fixtures(self.metadata_path, offline):
                        pass

    def test_offline_rejects_unlisted_files_and_directories(self):
        offline = self.seed_offline()
        extra = offline / 'magdalena_inertial/input/extra.bin'
        for kind in ('file', 'symlink', 'directory'):
            with self.subTest(kind=kind):
                if kind == 'file':
                    extra.write_bytes(b'unverified')
                elif kind == 'symlink':
                    extra.symlink_to(self.metadata_path)
                else:
                    extra.mkdir()
                with self.assertRaises(FixtureFailure):
                    with resolve_fixtures(self.metadata_path, offline):
                        pass
                if extra.is_dir():
                    extra.rmdir()
                else:
                    extra.unlink()

    def test_results_directory_cannot_damage_offline_fixtures(self):
        offline = self.seed_offline()
        case = self.root / 'case'
        case.mkdir()
        (case / 'manifest.json').write_text('{"expected_dir": "expected"}')
        for results in (offline, offline.parent, offline / 'magdalena_inertial'):
            with self.subTest(results=results), patch('run_regression.subprocess.run') as model:
                with self.assertRaises(ValueError):
                    run_case(case, self.root / 'model', results, fixtures_dir=offline)
                model.assert_not_called()
                self.assertTrue((offline / next(iter(self.files))).exists())

    def test_corrupt_cache_fails_without_download(self):
        self.seed_cache(b'bad')
        with patch('resolve_fixtures.download_archive') as download:
            with self.assertRaisesRegex(FixtureFailure, 'Cached.*SHA-256'):
                with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                    pass
            download.assert_not_called()

    def test_wrong_download_digest_is_never_cached(self):
        with patch('resolve_fixtures.urllib.request.build_opener') as build:
            build.return_value.open.return_value = io.BytesIO(b'bad')
            with self.assertRaisesRegex(FixtureFailure, 'Downloaded.*SHA-256'):
                with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                    pass
        self.assertEqual(list(self.cache.rglob('*.part')), [])
        self.assertFalse(any(self.cache.rglob('*.tar.gz')))

    def test_network_failures_are_clean_and_hide_credentials(self):
        secret = 'token-must-not-appear'
        errors = [urllib.error.HTTPError('https://'+secret, code, secret, {}, None)
                  for code in (401, 403, 404)]
        errors += [urllib.error.URLError(secret), http.client.IncompleteRead(b'partial', 100)]
        for error in errors:
            with self.subTest(error=type(error).__name__):
                with patch('resolve_fixtures.urllib.request.build_opener') as build:
                    build.return_value.open.side_effect = error
                    with self.assertRaises(FixtureFailure) as caught:
                        with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                            pass
                self.assertNotIn(secret, str(caught.exception))
                self.assertEqual(list(self.cache.rglob('*.part')), [])
                self.assertFalse(any(self.cache.rglob('*.tar.gz')))

    def test_interrupted_stream_leaves_no_partial_archive(self):
        class Interrupted(io.BytesIO):
            def read(self, size=-1):
                raise http.client.IncompleteRead(b'partial', 100)
        with patch('resolve_fixtures.urllib.request.build_opener') as build:
            build.return_value.open.return_value = Interrupted()
            with self.assertRaises(FixtureFailure):
                with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                    pass
        self.assertEqual(list(self.cache.rglob('*.part')), [])
        self.assertFalse(any(self.cache.rglob('*.tar.gz')))

    def test_archive_rejects_traversal_links_duplicates_and_unknown_files(self):
        name = next(iter(self.files))
        entries = [('../outside', b'x'), ('/tmp/outside', b'x'),
                   ('unexpected/file.bin', b'x'), ('magdalena_inertial/input/extra.bin', b'x'),
                   ('magdalena_inertial/input/../../outside', b'x'),
                   (name, None), (name, self.files[name])]
        for entry in entries:
            with self.subTest(entry=entry):
                archive = self.root / 'bad.tar.gz'
                archive.write_bytes(self.make_archive([(name, self.files[name]), entry]))
                with tempfile.TemporaryDirectory(dir=self.root) as directory:
                    with self.assertRaises(FixtureFailure):
                        extract_archive(archive, Path(directory), self.metadata)
        self.assertFalse((self.root / 'outside').exists())

    def test_archive_checks_size_hash_missing_files_and_format(self):
        name = next(iter(self.files))
        examples = [b'not a tar', self.make_archive([]),
                    self.make_archive([(name, b'x')]),
                    self.make_archive([(name, b'wrong dat')])]
        for data in examples:
            with self.subTest(size=len(data)):
                archive = self.root / 'bad.tar.gz'
                archive.write_bytes(data)
                with tempfile.TemporaryDirectory(dir=self.root) as directory:
                    with self.assertRaises(FixtureFailure):
                        extract_archive(archive, Path(directory), self.metadata)

    def test_metadata_requires_file_digests_and_safe_paths(self):
        original = copy.deepcopy(self.metadata)
        for alteration in ('digest', 'path', 'version'):
            self.metadata = copy.deepcopy(original)
            if alteration == 'digest':
                del self.metadata['files'][next(iter(self.files))]['sha256']
            elif alteration == 'path':
                self.metadata['files']['../outside'] = next(iter(self.metadata['files'].values()))
            else:
                self.metadata['layout_version'] = 2
            self.write_metadata()
            with self.assertRaises(FixtureFailure):
                load_metadata(self.metadata_path)

    def test_public_download_needs_no_token(self):
        with patch.dict('os.environ', {}, clear=True), patch('resolve_fixtures.urllib.request.build_opener') as build:
            build.return_value.open.return_value = io.BytesIO(self.archive)
            with resolve_fixtures(self.metadata_path, cache_dir=self.cache):
                pass
            request = build.return_value.open.call_args.args[0]
            self.assertFalse(request.has_header('Authorization'))

    def test_redirect_drops_authentication(self):
        request = urllib.request.Request('https://github.com/owner/repo', headers={'Authorization': 'Bearer secret'})
        redirected = ReleaseRedirectHandler().redirect_request(
            request, None, 302, 'Found', {}, 'https://release-assets.githubusercontent.com/asset')
        self.assertFalse(redirected.has_header('Authorization'))
        with self.assertRaises(FixtureFailure):
            ReleaseRedirectHandler().redirect_request(request, None, 302, 'Found', {}, 'http://example.com/asset')

    def test_fixture_failures_prevent_model_execution(self):
        case = self.root / 'case'
        case.mkdir()
        manifest = {
            'expected_dir': 'expected', 'comparisons': [{'path': 'output.bin'}],
            'fixtures': {'metadata': '../fixtures.json', 'input_dir': 'magdalena_inertial/input',
                         'expected_dir': 'magdalena_inertial/expected'},
        }
        (case / 'manifest.json').write_text(json.dumps(manifest))
        offline = self.seed_offline()
        failures = ('extra_file', 'missing_file', 'missing_digest', 'bad_cache', 'download')
        for failure in failures:
            with self.subTest(failure=failure), patch('run_regression.subprocess.run') as model:
                with patch('resolve_fixtures.download_archive', side_effect=FixtureFailure('download failed')):
                    if failure == 'extra_file':
                        (offline / 'magdalena_inertial/input/extra.bin').write_bytes(b'extra')
                    elif failure == 'missing_file':
                        (offline / 'magdalena_inertial/input/extra.bin').unlink()
                        (offline / next(iter(self.files))).unlink()
                    elif failure == 'missing_digest':
                        del self.metadata['files']['magdalena_inertial/expected/output.bin']
                        self.write_metadata()
                    elif failure == 'bad_cache':
                        self.metadata['files']['magdalena_inertial/expected/output.bin'] = {
                            'sha256': hashlib.sha256(b'\0' * 16).hexdigest(), 'size': 16}
                        self.write_metadata()
                        cached = self.seed_cache(b'bad')
                    else:
                        cached.unlink()
                    with self.assertRaises(SystemExit):
                        run_case(case, self.root / 'model', self.root / 'results',
                                 fixtures_dir=offline if failure in ('missing_file', 'extra_file') else None,
                                 cache_dir=self.cache)
                model.assert_not_called()


if __name__ == '__main__':
    unittest.main()
