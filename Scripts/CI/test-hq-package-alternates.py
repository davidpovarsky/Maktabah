#!/usr/bin/env python3
"""Original helper, real disposable Git/filesystem; no Apple or native acceptance.

Only the fixed hosted prefix is mapped into a disposable fixture for same-root
cases. Archive identity metadata is explicitly synthetic; Git objects, pins,
read-only modes, byte readback and source cleanliness use the real helper/tools.
"""
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import tempfile
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location('original_hq_alternates', HERE / 'hq-stage2-focused-apple.py')
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)
LEGACY = '/Users/runner/work/Maktabah/Maktabah/build/SourcePackages/repositories'


class PackageAlternates(unittest.TestCase):
    def setUp(self):
        self.assertNotEqual(os.geteuid(), 0, 'Read-only filesystem controls must run as a normal user')
        self.temp = tempfile.TemporaryDirectory(prefix='otz-hq-alternates-')
        self.root = Path(self.temp.name).resolve()
        self.packages = self.root / 'build/SourcePackages'
        self.repositories = self.packages / 'repositories'
        self.repository = self.repositories / 'SwiftSoup-fixture'
        self.checkout = self.packages / 'checkouts/SwiftSoup'
        self.out = self.root / 'build/hq-stage2'
        self.out.mkdir(parents=True)
        self.repository.parent.mkdir(parents=True)
        self.git('init', '--bare', '-q', str(self.repository))
        tree = self.git('--git-dir', str(self.repository), 'mktree', data=b'')
        self.head = self.git('-c', 'user.name=Otzaria fixture', '-c', 'user.email=fixture@example.invalid',
                             '--git-dir', str(self.repository), 'commit-tree', tree, data=b'Exact disposable fixture\n')
        self.git('init', '-q', str(self.checkout))
        self.head_file = self.checkout / '.git/HEAD'
        self.head_file.write_bytes((self.head + '\n').encode())
        self.alternate = self.checkout / '.git/objects/info/alternates'
        self.canonical = (str(self.repository / 'objects') + '\n').encode()
        self.alternate.write_bytes(self.canonical)
        self.report = {'artifact_inputs': [{'tar': 'SourcePackages.tar', 'sha256': 'a' * 64,
                                           'verified_sha256': 'a' * 64}],
                       'package_pins': {'swiftsoup': self.head}}

    def tearDown(self):
        self.temp.cleanup()

    def git(self, *args, data=None):
        done = subprocess.run(['git', *args], cwd=self.root, input=data, capture_output=True, check=True)
        return done.stdout.decode().strip()

    def observed(self, path):
        state = path.lstat()
        return (path.read_bytes(), *(getattr(state, 'st_' + key) for key in
                ('dev', 'ino', 'mode', 'uid', 'gid', 'nlink', 'size', 'mtime_ns', 'ctime_ns')))

    def run_original(self, *, same_hosted_root=True):
        def fixture_prefix(value):
            return PurePosixPath(self.repositories if str(value) == LEGACY and same_hosted_root else value)
        with mock.patch.object(MOD, 'ROOT', self.root), mock.patch.object(MOD, 'OUT', self.out), \
                mock.patch.object(MOD, 'PurePosixPath', side_effect=fixture_prefix):
            MOD.relocate_verified_package_alternates(self.report)
        return json.loads((self.out / 'package-alternates-relocation.json').read_bytes())

    def test_already_canonical_readonly_bytes_are_true_noop_with_metadata_preserved(self):
        self.alternate.chmod(0o444)
        before, head = self.observed(self.alternate), self.observed(self.head_file)
        result = self.run_original()
        self.assertEqual(self.observed(self.alternate), before)
        self.assertEqual(self.observed(self.head_file), head)
        self.assertEqual((result['legacy_path_alternates'], result['relocated_alternates']), (1, 0))
        row = result['packages'][0]
        self.assertIs(row['relocated'], True)
        for key in ('write_required', 'write_attempted', 'write_performed'):
            self.assertIs(row[key], False)
        self.assertEqual(row['alternate_before_sha256'], row['alternate_after_sha256'])
        self.assertEqual(row['verified_head'], self.head)
        self.assertEqual(self.git('-C', str(self.checkout), 'status', '--porcelain'), '')

    def test_writable_already_canonical_file_is_not_rewritten(self):
        before = self.observed(self.alternate)
        self.assertEqual(self.run_original()['relocated_alternates'], 0)
        self.assertEqual(self.observed(self.alternate), before)

    def test_crlf_is_not_misreported_as_byte_equal_by_text_normalization(self):
        original = self.canonical[:-1] + b'\r\n'
        self.alternate.write_bytes(original)
        result = self.run_original()
        row = result['packages'][0]
        self.assertEqual(row['alternate_before_sha256'], hashlib.sha256(original).hexdigest())
        self.assertTrue(row['write_required'] and row['write_attempted'] and row['write_performed'])
        self.assertEqual(self.alternate.read_bytes(), self.canonical)
        self.assertEqual(result['relocated_alternates'], 1)

    def test_genuine_legacy_relocation_preserves_original_pin_and_clean_source(self):
        self.alternate.write_bytes((LEGACY + '/SwiftSoup-fixture/objects\n').encode())
        head = self.observed(self.head_file)
        result = self.run_original(same_hosted_root=False)
        self.assertEqual(self.alternate.read_bytes(), self.canonical)
        self.assertEqual(self.observed(self.head_file), head)
        self.assertEqual(result['relocated_alternates'], 1)
        self.assertEqual(result['packages'][0]['status'], 'CLEAN')

    def test_nonlegacy_current_reference_keeps_original_no_write_behavior(self):
        before = self.observed(self.alternate)
        result = self.run_original(same_hosted_root=False)
        self.assertEqual((result['legacy_path_alternates'], result['relocated_alternates']), (0, 0))
        self.assertEqual(self.observed(self.alternate), before)

    def test_required_readonly_relocation_refuses_without_permission_workaround(self):
        self.alternate.write_bytes((LEGACY + '/SwiftSoup-fixture/objects\n').encode())
        self.alternate.chmod(0o444)
        before = self.observed(self.alternate)
        with self.assertRaises(PermissionError):
            self.run_original(same_hosted_root=False)
        self.assertEqual(self.observed(self.alternate), before)
        result = json.loads((self.out / 'package-alternates-relocation-failure.json').read_bytes())
        self.assertEqual(result['operation'], 'write-required-alternate')
        row = result['packages'][0]
        self.assertTrue(row['write_required'] and row['write_attempted'])
        self.assertIsNone(row['write_performed'])
        self.assertFalse((self.out / 'package-alternates-relocation.json').exists())

    def test_unverified_archive_refuses_before_any_update(self):
        self.report['artifact_inputs'][0]['verified_sha256'] = 'b' * 64
        before = self.observed(self.alternate)
        with self.assertRaisesRegex(RuntimeError, 'archive was not verified'):
            self.run_original()
        self.assertEqual(self.observed(self.alternate), before)

    def test_wrong_detached_pin_refuses_before_any_update(self):
        self.report['package_pins']['swiftsoup'] = 'b' * 40
        before = self.observed(self.alternate)
        with self.assertRaisesRegex(RuntimeError, 'pinned detached'):
            self.run_original()
        self.assertEqual(self.observed(self.alternate), before)

    def test_foreign_object_store_is_not_admitted(self):
        self.alternate.write_bytes((str(self.root / 'foreign/objects') + '\n').encode())
        before = self.observed(self.alternate)
        with self.assertRaisesRegex(RuntimeError, 'escaped its owned root'):
            self.run_original()
        self.assertEqual(self.observed(self.alternate), before)

    def test_symlink_alternate_is_refused_without_following_it(self):
        foreign = self.root / 'foreign-alternate'
        self.alternate.rename(foreign)
        self.alternate.symlink_to(foreign)
        before = foreign.read_bytes()
        with self.assertRaisesRegex(RuntimeError, 'contains a symlink'):
            self.run_original()
        self.assertEqual(foreign.read_bytes(), before)

    def test_nested_repository_reference_is_refused(self):
        (self.repository / 'objects/info/alternates').write_text('/foreign/objects\n')
        with self.assertRaisesRegex(RuntimeError, 'Nested or symlinked'):
            self.run_original()

    def after_original_commit_probe(self, change):
        original, called = MOD.capture, False
        def capture(*args):
            nonlocal called
            result = original(*args)
            if 'cat-file' in args and not called:
                called = True
                change()
            return result
        return mock.patch.object(MOD, 'capture', side_effect=capture)

    def test_captured_alternate_drift_is_refused(self):
        with self.after_original_commit_probe(lambda: self.alternate.write_bytes(b'changed\n')):
            with self.assertRaisesRegex(RuntimeError, 'Captured package alternate changed'):
                self.run_original()
        self.assertEqual(self.alternate.read_bytes(), b'changed\n')
        self.assertIs(self.report['package_alternates_relocation_failure']['packages'][0]['write_attempted'], False)

    def test_captured_head_drift_is_refused(self):
        with self.after_original_commit_probe(lambda: self.head_file.write_bytes(('b' * 40 + '\n').encode())):
            with self.assertRaisesRegex(RuntimeError, 'Captured package HEAD changed'):
                self.run_original()
        self.assertEqual(self.alternate.read_bytes(), self.canonical)

    def test_captured_alternate_alias_drift_is_refused(self):
        foreign = self.root / 'foreign'
        foreign.write_bytes(self.canonical)
        def replace():
            self.alternate.unlink()
            self.alternate.symlink_to(foreign)
        with self.after_original_commit_probe(replace):
            with self.assertRaisesRegex(RuntimeError, 'contains a symlink'):
                self.run_original()
        self.assertEqual(foreign.read_bytes(), self.canonical)

    def test_new_nested_foreign_reference_after_capture_is_refused(self):
        def replace():
            (self.repository / 'objects/info/alternates').write_text('/foreign/objects\n')
        with self.after_original_commit_probe(replace):
            with self.assertRaisesRegex(RuntimeError, 'gained a foreign reference'):
                self.run_original()
        self.assertEqual(self.alternate.read_bytes(), self.canonical)

    def test_dirty_package_is_still_refused_by_original_postflight(self):
        (self.checkout / 'untracked.txt').write_text('fixture source drift\n')
        with self.assertRaisesRegex(RuntimeError, 'package source is dirty'):
            self.run_original()
        self.assertEqual(self.alternate.read_bytes(), self.canonical)


if __name__ == '__main__':
    unittest.main(verbosity=2)
