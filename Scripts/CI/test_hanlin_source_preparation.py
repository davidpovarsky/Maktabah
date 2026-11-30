#!/usr/bin/env python3
"""Real local-Git boundary controls; no GitHub, SDK or Apple execution."""
import argparse
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
HELPER = ROOT / 'Scripts/CI/prepare_hanlin_source_composition.py'
API = runpy.run_path(str(HELPER))
PACKAGES = ('Packages/HanlinAgentSDK', 'Packages/HanlinPlatform',
            'Packages/HanlinPresentationSDK', 'Packages/HanlinMiniAppsBridge')
DEPENDENCIES = (API['PREPARER'],
                'Scripts/CI/original_editor_hanlin_source_composition.py',
                'Scripts/CI/original_editor_hanlin_equivalence.py', API['INPUTS'],
                'Scripts/CI/miniapps-source-equivalence-9565-9bcdecfc.json')
COMMANDS = []


def git(root, *args, input=None, check=True):
    result = subprocess.run(['git', *args], cwd=root, input=input,
        env={**os.environ, 'GIT_TERMINAL_PROMPT': '0', 'GIT_NO_LAZY_FETCH': '1',
             'GIT_OPTIONAL_LOCKS': '0'}, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    COMMANDS.append({'cwd': str(root), 'arguments': list(args), 'returncode': result.returncode,
                     'stdout_sha256': hashlib.sha256(result.stdout).hexdigest(),
                     'stderr': result.stderr.decode('utf-8', 'replace')})
    if check:
        result.check_returncode()
    return result.stdout


def initialize(root):
    root.mkdir(parents=True)
    git(root, 'init', '--quiet')
    git(root, 'config', 'user.name', 'Local source preparation control')
    git(root, 'config', 'user.email', 'local-control@example.invalid')


class SourcePreparation(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='hanlin-object-control-')
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        upstream = self.base / 'upstream'
        initialize(upstream)
        (upstream / 'UnneededHistory.txt').write_text('unique prior history must not be fetched\n')
        git(upstream, 'add', '.')
        git(upstream, 'commit', '-qm', 'Unneeded real historical ancestor')
        self.ancestor = git(upstream, 'rev-parse', 'HEAD').decode().strip()
        self.ancestor_blob = git(upstream, 'rev-parse', 'HEAD:UnneededHistory.txt').decode().strip()
        (upstream / 'UnneededHistory.txt').unlink()
        for i, package in enumerate(PACKAGES):
            path = upstream / package
            path.mkdir(parents=True)
            (path / 'Package.swift').write_text('// exact local fixture package ' + str(i) + '\n')
            (path / 'Source.swift').write_text('// original ' + str(i) + '\n')
        (upstream / 'HistoricalOutsidePackages.txt').write_text('historical complete-tree object\n')
        git(upstream, 'add', '-A')
        git(upstream, 'commit', '-qm', 'Real local historical source')
        self.producer = git(upstream, 'rev-parse', 'HEAD').decode().strip()
        self.missing_blob = git(upstream, 'rev-parse', 'HEAD:HistoricalOutsidePackages.txt').decode().strip()
        (upstream / PACKAGES[-1] / 'Source.swift').write_text('// current original picker patch\n')
        (upstream / 'HistoricalOutsidePackages.txt').unlink()
        (upstream / 'CurrentOutsidePackages.txt').write_text('current source\n')
        git(upstream, 'add', '-A')
        git(upstream, 'commit', '-qm', 'Real local current consumer')
        self.consumer = git(upstream, 'rev-parse', 'HEAD').decode().strip()
        self.origin = self.base / 'origin.git'
        git(self.base, 'clone', '--bare', '--quiet', str(upstream), str(self.origin))
        self.url = self.origin.as_uri()
        self.root = self.base / 'app'
        initialize(self.root)
        self.sdk = self.root / 'Vendor/HanlinSDK'
        self.sdk.parent.mkdir()
        git(self.root, 'clone', '--quiet', '--depth=1', '--no-local', self.url, str(self.sdk))
        git(self.sdk, 'checkout', '--quiet', '--detach', self.consumer)
        for relative in DEPENDENCIES:
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, path)
        git(self.root, 'add', 'Scripts')
        git(self.root, 'update-index', '--add', '--cacheinfo', '160000,' + self.consumer + ',Vendor/HanlinSDK')
        git(self.root, 'commit', '-qm', 'Real local app gitlink and exact preparation executables')
        self.preparer = runpy.run_path(str(self.root / API['PREPARER']))
        self.source = self.preparer['verify'](self.consumer)
        self.trees = {PACKAGES[-1]: git(upstream, 'rev-parse', self.producer + ':' + PACKAGES[-1]).decode().strip()}
        self.upstream = upstream

    def prepare(self, **kwargs):
        return API['prepare_objects'](self.root, self.source, self.consumer, self.producer,
                                      self.trees, origin=self.url, **kwargs)

    def witness(self):
        files = {str(p.relative_to(self.sdk)): hashlib.sha256(p.read_bytes()).hexdigest()
                 for p in self.sdk.rglob('*') if p.is_file() and '.git' not in p.relative_to(self.sdk).parts}
        return {'head': git(self.sdk, 'rev-parse', 'HEAD'),
                'parent_head': git(self.root, 'rev-parse', 'HEAD'),
                'index': git(self.root, 'ls-files', '--stage', '-z'),
                'sdk_index': git(self.sdk, 'ls-files', '--stage', '-z'),
                'status': git(self.sdk, 'status', '--porcelain=v1', '--untracked-files=all'),
                'files': files}

    def absent(self):
        return API['available_objects'](self.sdk, self.producer, self.trees) is None

    def test_01_real_shallow_checkout_hydrates_full_history_without_source_changes(self):
        self.assertEqual(git(self.sdk, 'rev-parse', '--is-shallow-repository').strip(), b'true')
        self.assertTrue(self.absent())
        before = self.witness()
        result = self.prepare()
        self.assertTrue(result['explicit_fetch_performed'])
        self.assertFalse(result['sdk_or_native_acceptance_granted'])
        self.assertFalse(self.absent())
        self.assertEqual(git(self.sdk, 'cat-file', '-t', self.missing_blob).strip(), b'blob')
        self.assertEqual(self.witness(), before)
        self.assertEqual(self.preparer['verify'](self.consumer), self.source)

    def test_02_complete_local_objects_are_reused_with_origin_offline(self):
        self.prepare()
        self.origin.rename(self.base / 'offline-origin.git')
        before = self.witness()
        result = self.prepare()
        self.assertFalse(result['explicit_fetch_performed'])
        self.assertEqual(self.witness(), before)

    def test_03_verification_does_not_fetch_missing_history(self):
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'verification cannot fetch'):
            self.prepare(verify_only=True)
        self.assertTrue(self.absent())
        self.assertEqual(self.witness(), before)

    def test_04_dirty_tracked_source_is_preserved_and_refused(self):
        (self.sdk / PACKAGES[0] / 'Source.swift').write_text('unsaved real change\n')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Preserve changed'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_05_untracked_source_is_preserved_and_refused(self):
        (self.sdk / PACKAGES[0] / 'New.swift').write_text('new real source\n')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Preserve changed'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_06_changed_committed_parent_gitlink_is_refused(self):
        git(self.root, 'update-index', '--cacheinfo', '160000,' + self.producer + ',Vendor/HanlinSDK')
        git(self.root, 'commit', '-qm', 'Different real gitlink')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Committed Hanlin gitlink'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_07_changed_staged_gitlink_is_preserved_and_refused(self):
        git(self.root, 'update-index', '--cacheinfo', '160000,' + self.producer + ',Vendor/HanlinSDK')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Staged Hanlin gitlink'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_08_wrong_checkout_refused_without_reset(self):
        git(self.sdk, 'fetch', '--quiet', 'origin', self.producer)
        git(self.sdk, 'checkout', '--quiet', '--detach', self.producer)
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Preserve changed'):
            self.prepare()
        self.assertEqual(self.witness(), before)

    def test_09_wrong_origin_refused_before_fetch(self):
        git(self.sdk, 'remote', 'set-url', 'origin', (self.base / 'unreviewed.git').as_uri())
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Unexpected Hanlin object origin'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_10_missing_blob_in_present_commit_requires_explicit_refetch(self):
        # Materialize genuine historical commit/tree objects while leaving one
        # genuine blob outside the Host package set absent. No fake object IDs.
        objects = git(self.upstream, 'rev-list', '--objects', self.producer).decode().splitlines()
        for line in objects:
            oid = line.split(' ', 1)[0]
            if oid == self.missing_blob:
                continue
            kind = git(self.upstream, 'cat-file', '-t', oid).decode().strip()
            raw = git(self.upstream, 'cat-file', kind, oid)
            self.assertEqual(git(self.sdk, 'hash-object', '-w', '-t', kind, '--stdin', input=raw).decode().strip(), oid)
        self.assertEqual(git(self.sdk, 'cat-file', '-t', self.producer).strip(), b'commit')
        self.assertTrue(self.absent())
        with self.assertRaisesRegex(RuntimeError, 'verification cannot fetch'):
            self.prepare(verify_only=True)
        before = self.witness()
        result = self.prepare()
        self.assertTrue(result['explicit_fetch_performed'])
        self.assertFalse(self.absent())
        self.assertEqual(self.witness(), before)

    def test_11_forged_original_source_proof_is_refused(self):
        self.source = copy.deepcopy(self.source)
        self.source['verified_files'] += 1
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'original complete preparation proof'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_12_real_fetch_failure_preserves_source_and_failure(self):
        self.origin.rename(self.base / 'unavailable-origin.git')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'command failed: fetch'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_13_wrong_reviewed_tree_is_refused(self):
        self.prepare()
        self.trees = {PACKAGES[-1]: git(self.sdk, 'rev-parse', self.consumer + ':' + PACKAGES[-1]).decode().strip()}
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'package tree differs'):
            self.prepare()
        self.assertEqual(self.witness(), before)

    def test_14_assume_unchanged_does_not_hide_changed_actual_bytes(self):
        name = PACKAGES[0] + '/Source.swift'
        git(self.sdk, 'update-index', '--assume-unchanged', name)
        (self.sdk / name).write_text('changed despite a clean status\n')
        self.assertEqual(git(self.sdk, 'status', '--porcelain=v1'), b'')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'Actual SDK bytes differ'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_15_original_preparer_mutation_is_refused(self):
        path = self.root / API['PREPARER']
        path.write_bytes(path.read_bytes() + b'\n# uncommitted mutation\n')
        before = self.witness()
        with self.assertRaisesRegex(RuntimeError, 'differs from its committed source'):
            self.prepare()
        self.assertEqual(self.witness(), before)
        self.assertTrue(self.absent())

    def test_16_unreviewed_explicit_composition_pin_is_refused(self):
        selected = {'pin': {'path': API['INPUTS'], 'sha256': '0' * 64}, 'review': {}}
        with self.assertRaisesRegex(RuntimeError, 'Unreviewed explicit Hanlin'):
            API['prepare'](self.root, {'host_source_equivalence': selected,
                'hanlin_revision': '9bcdecfc829d446a773a78b249e894e204b1bcaa'}, self.source)
        self.assertTrue(self.absent())

    def test_17_committed_review_cannot_be_replaced_in_working_tree(self):
        composition = runpy.run_path(str(self.root / 'Scripts/CI/original_editor_hanlin_source_composition.py'))
        pin = {'path': API['INPUTS'], 'sha256': composition['INPUT_SHA256']}
        selected = composition['read_source_review'](self.root, pin, composition['SDK_REVISION'])
        path = self.root / API['INPUTS']
        path.write_bytes(path.read_bytes() + b'\n')
        with self.assertRaises(RuntimeError):
            API['prepare'](self.root, {'host_source_equivalence': selected,
                'hanlin_revision': composition['SDK_REVISION']}, self.source)
        self.assertTrue(self.absent())

    def test_18_legacy_routes_do_not_touch_git_or_network(self):
        nonexistent = self.base / 'not-a-repository'
        self.assertIsNone(API['prepare'](nonexistent, {}, {}))
        self.assertIsNone(API['prepare'](nonexistent,
            {'host_source_equivalence': {'pin': {'path': 'Scripts/CI/old-review.json'}}}, {}))
        self.assertFalse(nonexistent.exists())

    def test_19_complete_producer_tree_does_not_fetch_its_ancestors(self):
        before = self.witness()
        for oid in (self.ancestor, self.ancestor_blob):
            self.assertNotEqual(API['git'](self.sdk, 'cat-file', '-e', oid, check=False).returncode, 0)
        result = self.prepare()
        self.assertEqual(result['fetch_depth'], 1)
        self.assertFalse(self.absent())
        self.assertIn(('parent ' + self.ancestor + '\n').encode(),
                      git(self.sdk, 'cat-file', 'commit', self.producer))
        self.assertEqual(git(self.sdk, 'rev-list', self.producer).decode().splitlines(), [self.producer])
        for oid in (self.ancestor, self.ancestor_blob):
            self.assertNotEqual(API['git'](self.sdk, 'cat-file', '-e', oid, check=False).returncode, 0)
        self.assertEqual(self.witness(), before)


class RecordingResult(unittest.TextTestResult):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.cases = []

    def addSuccess(self, test):
        super().addSuccess(test)
        self.cases.append({'id': test.id(), 'status': 'PASS'})

    def addFailure(self, test, error):
        super().addFailure(test, error)
        self.cases.append({'id': test.id(), 'status': 'FAIL'})

    def addError(self, test, error):
        super().addError(test, error)
        self.cases.append({'id': test.id(), 'status': 'ERROR'})


if __name__ == '__main__':
    os.environ['GIT_ALLOW_PROTOCOL'] = 'file'
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument('--evidence-dir', required=True, type=Path)
    args = parser.parse_args()
    args.evidence_dir.mkdir(parents=True, exist_ok=False)
    stream = io.StringIO()
    result = unittest.TextTestRunner(stream=stream, verbosity=2, resultclass=RecordingResult).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(SourcePreparation))
    (args.evidence_dir / 'unittest.log').write_text(stream.getvalue())
    (args.evidence_dir / 'git-commands.json').write_text(json.dumps(COMMANDS, indent=2) + '\n')
    inputs = {p: {'bytes': (ROOT / p).stat().st_size,
                  'sha256': hashlib.sha256((ROOT / p).read_bytes()).hexdigest()}
              for p in (*DEPENDENCIES, 'Scripts/CI/prepare_hanlin_source_composition.py',
                        'Scripts/CI/test_hanlin_source_preparation.py',
                        'Scripts/CI/hq-original-editor-distribution.py')}
    receipt = {'status': 'PASS' if result.wasSuccessful() else 'FAIL',
        'scope': 'REAL_LOCAL_GIT_OBJECT_PREPARATION_CONTROLS',
        'tests': result.testsRun, 'failures': len(result.failures), 'errors': len(result.errors),
        'skipped': len(result.skipped), 'cases': result.cases, 'inputs': inputs,
        'git': subprocess.check_output(['git', '--version'], text=True).strip(),
        'transport': 'Real file:// Git origins only; synthetic source commits with genuine Git objects.',
        'github_requests': 0, 'apple_or_native_tests': 0, 'sdk_acceptance_granted': False}
    (args.evidence_dir / 'RESULT.json').write_text(json.dumps(receipt, indent=2, sort_keys=True) + '\n')
    print(json.dumps({key: value for key, value in receipt.items() if key not in {'cases', 'inputs'}}))
    raise SystemExit(0 if result.wasSuccessful() else 1)
