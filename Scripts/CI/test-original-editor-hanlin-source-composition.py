#!/usr/bin/env python3
"""Real-Git source controls; the retained SDK donor failed qualification.

Uses the exact 9bc/9565 objects and complete failed65 source snapshot. A small
new Git repository represents only the Host's source gate, not an app build.
No compiler, binary SDK, native UI, signing or release acceptance is granted.
"""
import argparse
import copy
from contextlib import contextmanager
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import unittest

ARGS = None
MODULE = None
SNAPSHOT_SHA256 = '1f997b1fe7fae6715e80f752656d63f314cd2c9f3c3abfa67cdc85af07ecdc5c'
ORIGINAL_RUNTIME_SHA256 = '2055d7087b8b46aa9203d3e1539948fb3e9e22099bba1c3da09841401b65b903'


def git(root, *args, data=None):
    result = subprocess.run(['git', '-C', str(root), *args], input=data,
                            capture_output=True, timeout=60,
                            env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors='replace')[-1500:])
    return result.stdout


@contextmanager
def replaced(path, value):
    before = path.read_bytes()
    try:
        path.write_bytes(value)
        yield
    finally:
        path.write_bytes(before)


class CompositionControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.output = ARGS.output.resolve()
        if cls.output.exists():
            raise RuntimeError('Control output must be a new owned directory')
        cls.output.mkdir(parents=True)
        cls.root = cls.output / 'host-source-fixture'
        cls.root.mkdir()
        cls.sdk = cls.root / 'Vendor/HanlinSDK'
        cls.sdk.parent.mkdir()
        raw = ARGS.hanlin_snapshot.read_bytes()
        if len(raw) != 843237 or hashlib.sha256(raw).hexdigest() != SNAPSHOT_SHA256:
            raise RuntimeError('Controls require the exact actual failed65 Hanlin source receipt')
        cls.snapshot = json.loads(raw)
        if cls.snapshot['revision'] != MODULE.SDK_REVISION or len(cls.snapshot['files']) != 5162:
            raise RuntimeError('Failed donor snapshot does not have its observed original source scope')
        # A shared clone reads the real immutable object database, never mutates it.
        git(cls.output, 'clone', '--quiet', '--shared', '--no-checkout',
            str(ARGS.hanlin_git_dir.resolve()), str(cls.sdk))
        git(cls.sdk, 'config', 'core.sparseCheckout', 'true')
        git(cls.sdk, 'config', 'core.sparseCheckoutCone', 'false')
        roots = [*MODULE.original.SHARED_ROOTS, MODULE.original.BRIDGE_ROOT]
        (cls.sdk / '.git/info/sparse-checkout').write_text(
            ''.join('/' + path + '/\n' for path in roots))
        git(cls.sdk, 'checkout', '--quiet', '--detach', MODULE.SDK_REVISION)
        git(cls.sdk, 'cat-file', '-e', MODULE.MINIAPPS_REVISION + '^{commit}')
        git(cls.root, 'init', '--quiet')
        git(cls.root, 'config', 'user.name', 'Otzaria source controls')
        git(cls.root, 'config', 'user.email', 'source-controls@example.invalid')
        names = [MODULE.ORIGINAL_PATH, MODULE.INPUTS,
                 'Scripts/CI/miniapps-source-equivalence-9565-9bcdecfc.json']
        for name in names:
            path = cls.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ARGS.source_root / name, path)
        git(cls.root, 'add', '--', *names)
        git(cls.root, 'update-index', '--add', '--cacheinfo',
            '160000,' + MODULE.SDK_REVISION + ',Vendor/HanlinSDK')
        git(cls.root, 'commit', '--quiet', '-m', 'Mechanical source-only fixture, no app build')
        cls.pin = {'path': MODULE.INPUTS, 'sha256': MODULE.INPUT_SHA256}
        cls.review = MODULE.read_source_review(cls.root, cls.pin, MODULE.SDK_REVISION)
        cls.files = MODULE.original.leaves(cls.sdk, MODULE.SDK_REVISION, roots)
        cls.base_source = {'sha': MODULE.SDK_REVISION, 'layout': roots,
                           'verified_files': len(cls.files), 'git_blobs': cls.files}
        cls.base_shared = {
            'hanlin_revision': MODULE.SDK_REVISION,
            'ownership': {'hanlin_source_revision': MODULE.SDK_REVISION,
                          'hanlin_package_files': cls.snapshot['files']},
            'host_source_equivalence': cls.review,
        }
        actual_shared = {name: hashlib.sha256((cls.sdk / name).read_bytes()).hexdigest()
                         for name in MODULE.shared_projection(cls.files)}
        if (actual_shared != MODULE.shared_projection(cls.snapshot['files'])
                or MODULE.map_identity(actual_shared)['canonical_sha256']
                   != cls.review['review']['shared_sha256_map_digest']):
            raise RuntimeError('Actual checked out shared source differs from failed donor snapshot')
        cls.source_observation = {
            'sdk_and_host_hanlin_revision': MODULE.SDK_REVISION,
            'actual_miniapps_producer_revision': MODULE.MINIAPPS_REVISION,
            'host_files': len(cls.files), 'shared_files': len(actual_shared),
            'full_failed_sdk_snapshot_files': len(cls.snapshot['files']),
            'snapshot_sha256': SNAPSHOT_SHA256,
            'shared_sha256_inventory': MODULE.map_identity(actual_shared),
            'failed_sdk_source_sha': '65d60dfdcf876f0bdc529fcfdb19708d9b1e3f44',
            'failed_sdk_run_id': 46277782420, 'failed_sdk_run_attempt': 1,
            'failed_sdk_asset_id': 808918167,
            'source_only_host_fixture_commit': git(cls.root, 'rev-parse', 'HEAD').decode().strip(),
            'producer_qualification': False, 'native_acceptance': False,
        }
        (cls.output / 'SOURCE_OBSERVATION.json').write_text(
            json.dumps(cls.source_observation, indent=2, sort_keys=True) + '\n')

    def setUp(self):
        self.shared = copy.deepcopy(self.base_shared)
        self.source = copy.deepcopy(self.base_source)

    def verify(self):
        return MODULE.verify_source_composition(self.root, self.shared, self.source)

    def test_complete_sdk_and_host_preserved_with_distinct_miniapps_producer(self):
        before = copy.deepcopy((self.shared, self.source))
        files, proof = self.verify()
        self.assertEqual(files, self.files)
        self.assertEqual(len(files), 959)
        self.assertEqual(proof['shared_hanlin_files'], 943)
        self.assertEqual(proof['additional_miniapps_files'], 16)
        self.assertEqual(proof['miniapps_producer_revision'], MODULE.MINIAPPS_REVISION)
        projection = proof['explicit_projection']
        self.assertEqual(projection['sdk_complete_sha256_inventory']['files'], 5162)
        self.assertEqual(projection['sdk_non_host_shared_files_preserved'], 4219)
        self.assertFalse(proof['new_sdk_or_native_acceptance'])
        self.assertFalse(proof['original_miniapps_verification']['new_native_acceptance'])
        self.assertEqual((self.shared, self.source), before)
        (self.output / 'POSITIVE_SOURCE_PROOF.json').write_text(
            json.dumps(proof, indent=2, sort_keys=True) + '\n')

    def test_wrong_sdk_role_rejected_before_projection(self):
        with self.assertRaisesRegex(RuntimeError, 'producer, scope or verifier'):
            MODULE.read_source_review(self.root, self.pin, MODULE.MINIAPPS_REVISION)

    def test_miniapps_producer_cannot_be_relabelled_as_host(self):
        self.shared['host_source_equivalence']['review']['miniapps_producer_revision'] = MODULE.SDK_REVISION
        with self.assertRaisesRegex(RuntimeError, 'composition changed'):
            self.verify()

    def test_wrong_host_source_identity_rejected(self):
        self.source['sha'] = MODULE.MINIAPPS_REVISION
        with self.assertRaisesRegex(RuntimeError, 'Actual Host source'):
            self.verify()

    def test_modified_contract_rejected(self):
        path = self.root / MODULE.INPUTS
        with replaced(path, path.read_bytes() + b' '):
            with self.assertRaisesRegex(RuntimeError, 'review bytes differ'):
                self.verify()

    def test_original_verifier_disk_change_rejected(self):
        path = self.root / MODULE.ORIGINAL_PATH
        with replaced(path, path.read_bytes() + b'\n# changed\n'):
            with self.assertRaisesRegex(RuntimeError, 'exact committed input'):
                self.verify()

    def test_original_verifier_is_authenticated_before_execution(self):
        directory = self.output / 'tampered-import-fixture'
        directory.mkdir()
        current = Path(MODULE.__file__)
        helper = directory / current.name
        helper.write_bytes(current.read_bytes())
        marker = directory / 'UNTRUSTED_MODULE_EXECUTED'
        payload = ('from pathlib import Path\nPath(' + repr(str(marker)) + ').write_text("executed")\n').encode()
        (directory / 'original_editor_hanlin_equivalence.py').write_bytes(payload)
        spec = importlib.util.spec_from_file_location('tampered_import_control', helper)
        test_module = importlib.util.module_from_spec(spec)
        with self.assertRaisesRegex(RuntimeError, 'changed before import'):
            spec.loader.exec_module(test_module)
        self.assertFalse(marker.exists())

    def test_shared_source_byte_change_rejected(self):
        name = next(name for name in self.files if name.startswith('Packages/HanlinAgentSDK/') and name.endswith('.swift'))
        path = self.sdk / name
        with replaced(path, path.read_bytes() + b'\n// actual working-byte mutation\n'):
            with self.assertRaisesRegex(RuntimeError, 'different Hanlin package bytes'):
                self.verify()

    def test_extra_actual_host_file_rejected(self):
        path = self.sdk / MODULE.original.BRIDGE_ROOT / 'unreviewed-control.swift'
        self.assertFalse(path.exists())
        try:
            path.write_text('// unreviewed source\n')
            with self.assertRaisesRegex(RuntimeError, 'missing or additional files'):
                self.verify()
        finally:
            path.unlink()

    def test_missing_host_inventory_file_rejected(self):
        del self.source['git_blobs'][next(iter(self.source['git_blobs']))]
        with self.assertRaisesRegex(RuntimeError, 'full original four-package inventory'):
            self.verify()

    def test_changed_git_blob_identity_rejected(self):
        self.source['git_blobs'][next(iter(self.source['git_blobs']))] = '0' * 40
        with self.assertRaisesRegex(RuntimeError, 'actual Git objects'):
            self.verify()

    def test_changed_sdk_shared_digest_rejected(self):
        name = next(iter(MODULE.shared_projection(self.shared['ownership']['hanlin_package_files'])))
        self.shared['ownership']['hanlin_package_files'][name] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'exact shared package projection'):
            self.verify()

    def test_missing_sdk_shared_file_rejected(self):
        name = next(iter(MODULE.shared_projection(self.shared['ownership']['hanlin_package_files'])))
        del self.shared['ownership']['hanlin_package_files'][name]
        with self.assertRaisesRegex(RuntimeError, 'exact shared package projection'):
            self.verify()

    def test_picker_change_beyond_original_review_rejected(self):
        path = self.sdk / MODULE.original.PICKER_PATH
        with replaced(path, path.read_bytes() + b'\n// additional unreviewed picker edit\n'):
            with self.assertRaisesRegex(RuntimeError, 'Actual MiniApps shared package bytes differ'):
                self.verify()

    def test_missing_genuine_9565_objects_fails_closed_without_lazy_fetch(self):
        # Store only actual 9bc commit, ancestor trees and four-package objects.
        # The original 9565 commit is deliberately absent, with no remote/promisor.
        subset = self.output / 'nine-only-objects.git'
        git(self.output, 'init', '--quiet', '--bare', str(subset))
        objects = {MODULE.SDK_REVISION,
                   git(self.sdk, 'rev-parse', MODULE.SDK_REVISION + '^{tree}').decode().strip(),
                   git(self.sdk, 'rev-parse', MODULE.SDK_REVISION + ':Packages').decode().strip()}
        rows = git(self.sdk, 'ls-tree', '-r', '-t', '-z', MODULE.SDK_REVISION,
                   '--', *self.source['layout'])
        for row in rows.split(b'\0'):
            if row:
                objects.add(row.split(b'\t', 1)[0].decode().split()[2])
        pack = self.output / 'nine-only-source.pack'
        with pack.open('xb') as output:
            process = subprocess.run(['git', '-C', str(self.sdk), 'pack-objects', '--stdout'],
                                     input=('\n'.join(sorted(objects)) + '\n').encode(),
                                     stdout=output, stderr=subprocess.PIPE, timeout=60,
                                     env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})
        self.assertEqual(process.returncode, 0, process.stderr.decode(errors='replace'))
        with pack.open('rb') as source:
            process = subprocess.run(['git', '-C', str(subset), 'index-pack', '--stdin'],
                                     stdin=source, capture_output=True, timeout=60)
        self.assertEqual(process.returncode, 0, process.stderr.decode(errors='replace'))
        git(subset, 'cat-file', '-e', MODULE.SDK_REVISION + '^{commit}')
        with self.assertRaises(RuntimeError):
            git(subset, 'cat-file', '-e', MODULE.MINIAPPS_REVISION + '^{commit}')
        alternates = self.sdk / '.git/objects/info/alternates'
        with replaced(alternates, (str(subset / 'objects') + '\n').encode()):
            # The current four package objects are all available in this store.
            self.assertEqual(MODULE.original.leaves(self.sdk, MODULE.SDK_REVISION,
                                                   self.source['layout']), self.files)
            with self.assertRaisesRegex(RuntimeError, 'Cannot verify original Hanlin Git objects'):
                self.verify()

    def test_old_unscoped_three_package_route_remains_exact(self):
        shared = copy.deepcopy(self.shared)
        shared.pop('host_source_equivalence')
        shared['ownership']['hanlin_package_files'] = MODULE.shared_projection(
            shared['ownership']['hanlin_package_files'])
        source = {**self.source, 'layout': list(MODULE.original.SHARED_ROOTS),
                  'verified_files': 943, 'git_blobs': MODULE.shared_projection(self.files)}
        self.assertEqual(MODULE.verify_source_composition(self.root, shared, source),
                         MODULE.original.verify_hanlin_sources(self.root, shared, source))

    def test_old_route_still_rejects_implicit_four_package_or_full_sdk_projection(self):
        self.shared.pop('host_source_equivalence')
        with self.assertRaisesRegex(RuntimeError, 'memberships differ'):
            self.verify()

    def test_only_two_dispatch_calls_and_import_changed_in_shared_runtime(self):
        raw = (ARGS.source_root / 'Scripts/CI/original_editor_shared_runtime.py').read_text()
        changes = [
            ('from original_editor_hanlin_source_composition import read_source_review, verify_source_composition',
             'from original_editor_hanlin_equivalence import read_review, verify_hanlin_sources'),
            ("equivalence = read_source_review(root, equivalence, shared['hanlin_revision'])",
             "equivalence = read_review(root, equivalence, shared['hanlin_revision'])"),
            ("host_files, hanlin_identity = verify_source_composition(root, shared, report['hanlin_sdk_source'])",
             "host_files, hanlin_identity = verify_hanlin_sources(root, shared, report['hanlin_sdk_source'])"),
        ]
        for after, before in changes:
            self.assertEqual(raw.count(after), 1)
            raw = raw.replace(after, before, 1)
        self.assertEqual(hashlib.sha256(raw.encode()).hexdigest(), ORIGINAL_RUNTIME_SHA256)


def main():
    global ARGS, MODULE
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, required=True)
    parser.add_argument('--hanlin-git-dir', type=Path, required=True)
    parser.add_argument('--hanlin-snapshot', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    ARGS = parser.parse_args()
    os.environ['GIT_NO_LAZY_FETCH'] = '1'
    path = ARGS.source_root / 'Scripts/CI/original_editor_hanlin_source_composition.py'
    spec = importlib.util.spec_from_file_location('source_composition_under_test', path)
    MODULE = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(MODULE)
    started = time.monotonic()
    result = unittest.TextTestRunner(verbosity=2).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(CompositionControls))
    if ARGS.output.exists():
        receipt = {
            'schema': 'otzaria.hanlin-source-composition-controls/1',
            'status': 'PASS' if result.wasSuccessful() else 'FAIL',
            'tests': result.testsRun, 'failures': len(result.failures),
            'errors': len(result.errors), 'skipped': len(result.skipped),
            'seconds': round(time.monotonic() - started, 3),
            'source_gate_fixture_only': True, 'native_build_count': 0,
            'failed_sdk_donor_promoted': False,
            'source_observation': getattr(CompositionControls, 'source_observation', None),
            'tested_files': {name: hashlib.sha256((ARGS.source_root / name).read_bytes()).hexdigest()
                             for name in [MODULE.ORIGINAL_PATH, MODULE.INPUTS,
                                          'Scripts/CI/original_editor_hanlin_source_composition.py',
                                          'Scripts/CI/original_editor_shared_runtime.py',
                                          'Scripts/CI/test-original-editor-hanlin-source-composition.py']},
        }
        (ARGS.output / 'RESULT.json').write_text(json.dumps(receipt, indent=2, sort_keys=True) + '\n')
        print(json.dumps(receipt, sort_keys=True))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
