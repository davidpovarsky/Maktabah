"""Actual local ZIP controls with synthetic metadata; no network, SDK or admission credit."""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import stat
import tempfile
import unittest
import warnings
import zipfile

M = runpy.run_path(str(Path(__file__).with_name('mirror_qualified_sdk.py')))


class Metadata(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-small-sdk-metadata-')
        self.root = Path(self.temporary.name).resolve()
        self.directory = self.root / 'source'
        (self.directory / 'assets').mkdir(parents=True)
        self.output = self.root / 'retained'
        self.output.mkdir()
        self.raw = {M['SMALL_MEMBERS'][0]: b'{"synthetic_clang_metadata": true}\n',
                    M['SMALL_MEMBERS'][1]: b'{"pins": []}\n'}
        self.files = {name: {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
                      for name, raw in self.raw.items()}
        self.qualification = {'original_clang_declarations': {'manifest_sha256':
            self.files[M['SMALL_MEMBERS'][0]]['sha256']}}
        self.archive = self.root / 'source.zip'
        self.write_zip()
        self.refresh_sidecars()

    def tearDown(self):
        self.temporary.cleanup()

    def write_zip(self, *, missing=None, duplicate=None, symlink=None, altered=None):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.archive, 'w', zipfile.ZIP_DEFLATED) as output:
                for name, raw in self.raw.items():
                    if name == missing:
                        continue
                    if name == symlink:
                        entry = zipfile.ZipInfo(name)
                        entry.create_system = 3
                        entry.external_attr = (stat.S_IFLNK | 0o777) << 16
                        output.writestr(entry, raw)
                    else:
                        output.writestr(name, raw if name != altered else raw.replace(b'true', b'null'))
                    if name == duplicate:
                        output.writestr(name, raw)
                output.writestr('Frameworks/Unrelated.framework/private-binary', b'never-extracted')

    def asset(self, number, name, raw):
        pin = {'id': number, 'name': name, 'size': len(raw),
               'digest': 'sha256:' + hashlib.sha256(raw).hexdigest(), 'state': 'uploaded'}
        (self.directory / 'assets' / (str(number) + '-' + name)).write_bytes(raw)
        return pin

    def refresh_sidecars(self):
        archive = {'id': 1, 'name': 'framework.zip', 'size': self.archive.stat().st_size,
                   'digest': 'sha256:' + M['sha'](self.archive), 'state': 'uploaded'}
        distribution = self.asset(2, 'distribution.json', json.dumps({'files': self.files}).encode())
        qualification = self.asset(3, 'qualification.json', json.dumps(self.qualification).encode())
        self.handoff = {'variants': {'debug-simulator': {'roles': {'framework_archive': archive,
            'framework_distribution': distribution, 'qualification': qualification}}}}
        self.entry = {'framework': True, 'source': archive,
                      'uses': [{'variant': 'debug-simulator', 'role': 'framework_archive'}]}

    def retain(self):
        return M['retain_exact_framework_metadata'](self.archive, self.entry, self.handoff,
                                                   self.directory, self.output)

    def test_exact_two_members_retained_without_extracting_binary(self):
        result = self.retain()
        self.assertEqual(len(result), 2)
        self.assertEqual({r['member'] for r in result}, set(self.raw))
        for row in result:
            self.assertEqual((self.output / row['local_path']).read_bytes(), self.raw[row['member']])
            self.assertEqual(row['scope'], 'EXACT_SMALL_MEMBER_RETENTION_ONLY_NO_ADMISSION')
            self.assertEqual(row['archive_source_asset'], self.entry['source'])
        self.assertEqual(len([p for p in self.output.rglob('*') if p.is_file()]), 2)
        self.assertTrue(self.archive.exists())

    def test_missing_duplicate_and_symlink_members_refused(self):
        for key in ('missing', 'duplicate', 'symlink'):
            with self.subTest(kind=key):
                self.write_zip(**{key: M['SMALL_MEMBERS'][0]})
                self.refresh_sidecars()
                with self.assertRaises(RuntimeError):
                    self.retain()

    def test_actual_member_hash_drift_refused(self):
        self.write_zip(altered=M['SMALL_MEMBERS'][0])
        self.refresh_sidecars()
        with self.assertRaisesRegex(RuntimeError, 'differs from its distribution'):
            self.retain()

    def test_qualification_clang_digest_must_match_exact_member(self):
        self.qualification['original_clang_declarations']['manifest_sha256'] = '0' * 64
        self.refresh_sidecars()
        with self.assertRaisesRegex(RuntimeError, 'actual qualification'):
            self.retain()

    def test_unbounded_manifest_is_refused_before_reading_member(self):
        self.files[M['SMALL_MEMBERS'][0]]['bytes'] = M['SMALL_MEMBER_LIMIT'] + 1
        self.refresh_sidecars()
        with self.assertRaisesRegex(RuntimeError, 'bounded exact distribution'):
            self.retain()

    def test_variant_may_not_read_another_original_archive(self):
        self.entry['source'] = copy.deepcopy(self.entry['source'])
        self.entry['source']['id'] = 999
        with self.assertRaisesRegex(RuntimeError, 'another original archive'):
            self.retain()

    def test_changed_authenticated_sidecar_is_refused(self):
        pin = self.handoff['variants']['debug-simulator']['roles']['framework_distribution']
        path = self.directory / 'assets' / (str(pin['id']) + '-' + pin['name'])
        path.write_bytes(path.read_bytes() + b' ')
        with self.assertRaisesRegex(RuntimeError, 'exact source asset'):
            self.retain()


if __name__ == '__main__':
    unittest.main(verbosity=2)
