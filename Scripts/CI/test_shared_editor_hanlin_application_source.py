#!/usr/bin/env python3
"""Focused editor API and source controls; no SDK or native acceptance.

CommittedApplicationAPIControls uses real local Git and exact committed adapter
bytes. The UNBOUND control retains the exact original contract as a fixture, so
a later genuine producer handoff can bind the production contract independently.
Installation and producer evidence in SharedApplicationSourceControls is explicitly
doubled. No installer, compiler, fetch, mirror, restoration or signing is exercised.
"""
import ast
from contextlib import contextmanager, ExitStack
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import patch

SOURCE = Path(os.environ.get('SHARED_EDITOR_SOURCE_ROOT', Path(__file__).resolve().parents[2])).resolve()
CI = SOURCE / 'Scripts/CI'
READER_NAME = 'original_editor_hanlin_application_source.py'
PENDING = CI / 'fixtures/shared-editor-unbound-original.inputs.json'
UNBOUND_SHA256 = '6ee662a02a5bd8d09151e1353217bf6d9a1e478840e4bdd65b9a240faa0a9002'
REVISION, TREE = 'a' * 40, 'b' * 40
PRODUCER, PRODUCER_TREE = 'c' * 40, 'd' * 40


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def require(value, message):
    if not value:
        raise RuntimeError(message)


def module_at(path):
    name = 'shared_application_consumer_control'
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def function_namespace(path, names, values):
    """Execute exact selected function ASTs; unrelated top-level loaders stay out."""
    tree = ast.parse(path.read_bytes(), filename=str(path))
    selected = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in names]
    if {node.name for node in selected} != set(names):
        raise RuntimeError('Missing exact original control entrypoint')
    namespace = dict(values)
    exec(compile(ast.Module(body=selected, type_ignores=[]), str(path), 'exec'), namespace)
    return namespace


class Fixture:
    """Clearly synthetic owner/installation; exact consumer code and physical files."""
    def __init__(self, test):
        self.test = test
        self.temporary = tempfile.TemporaryDirectory(prefix='shared-application-consumer-')
        test.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        self.commit = {}
        self.calls = []
        for name in (READER_NAME, 'original_editor_hanlin_equivalence.py',
                     'original_editor_shared_runtime.py', 'runtime27_hanlin_source.py'):
            self.put('Scripts/CI/' + name, (CI / name).read_bytes())
        self.api = runpy.run_path(str(CI / 'runtime27_hanlin_source.py'))
        self.reader = test.reader
        self.host = {'hanlin_source_mode': 'application-v1', 'hanlin_gitlink': REVISION}
        self.put(self.api['INPUTS'], self.encoded(self.host))
        self.config = {
            'schema': 3, 'repository': 'davidpovarsky/anytype-swift',
            'producer_kind': 'github-actions', 'source_sha': PRODUCER,
            'source_tree': PRODUCER_TREE, 'run_id': 123, 'run_attempt': 1,
            'archive_sha256': '1' * 64, 'distribution_manifest_sha256': '2' * 64,
            'qualification_sha256': '3' * 64, 'original_source_sha256': '4' * 64,
            'hanlin_source_sha256': '5' * 64,
            'shared_runtime': {'hanlin_source_mode': 'application-v1',
                'hanlin_revision': REVISION, 'swift_ai_revision': 'e' * 40,
                'clang_manifest_sha256': '6' * 64,
                'host_products': ['SYNTHETIC_SHARED_MODULE'],
                'host_pod_versions': {'SyntheticPod': '1'},
                'clang_roots': {'module_maps': ['synthetic.modulemap'],
                                'header_search_paths': ['synthetic/include']}}
        }
        self.files = {}
        self.inventory = {}
        for name, raw in {
            'Packages/HanlinAgentSDK/Sources/Shared/Bridge.swift': b'SYNTHETIC SOURCE ONLY\n',
            'Packages/HanlinPresentationSDK/Package.swift': b'SYNTHETIC MANIFEST ONLY\n',
            'Packages/AdditionalSDK/Sources/Additional.swift': b'SYNTHETIC NON-SHARED FILE\n',
        }.items():
            path = self.root / 'Vendor/HanlinSDK' / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
            self.inventory[name] = {'kind': 'file', 'mode': 0o644, 'bytes': len(raw), 'sha256': digest(raw)}
            if not name.startswith('Packages/AdditionalSDK/'):
                self.files[name] = digest(raw)
        self.profile = {'fixture': 'EXPLICIT_POSITIVE_PROFILE_DOUBLE', 'selected_products': ['SyntheticShared']}
        self.selection = {
            'selector': 'source-v1', 'schema': 'maktabah-hanlin-original-application-source-v1',
            'contract': {'path': 'Scripts/CI/hanlin-original-application-source.inputs.json', 'sha256': '7' * 64},
            'revision': REVISION, 'tree': TREE,
            'profileQualificationSHA256': self.reader.canonical_sha256(self.profile),
            'vendorReview': {'manifest': 'Scripts/CI/SYNTHETIC-APPLICATION-REVIEW.json', 'sha256': '8' * 64}}
        self.proof = {
            'schema': self.selection['schema'], 'mode': 'application-v1',
            'repository': 'davidpovarsky/hanlin-ai', 'revision': REVISION, 'tree': TREE,
            'contractSHA256': self.selection['contract']['sha256'],
            'profileQualification': copy.deepcopy(self.profile),
            'originalInstallationSHA256': '9' * 64,
            'originalNativeInstallationSHA256': 'a' * 64,
            'inventory': copy.deepcopy(self.inventory),
            'nativeManagedSourceSHA256': 'b' * 64,
            'nativeAcceptance': False, 'originalAppAdmission': False,
            'fixtureScope': 'INSTALLATION_AND_NATIVE_METADATA_DOUBLE_ONLY'}
        self.owner = {
            'producer': {'source_sha': PRODUCER, 'run_id': '123', 'run_attempt': '1'},
            'hanlin_source_revision': REVISION, 'hanlin_package_files': copy.deepcopy(self.files),
            'shared_module_declarations': {'SyntheticShared': {'declaration': 'c' * 64}},
            'binary_identity': {'SyntheticShared': {'sha256': 'd' * 64}},
            'retained_owner_field': {'no_projection': True}}
        self.review = json.loads(PENDING.read_bytes())
        self.review.update(bindingStatus=self.reader.BOUND, remainingBindings=[],
            consumerAPI={'path': self.reader.API_PATH, 'sha256': self.reader.API_SHA256},
            application=copy.deepcopy(self.selection),
            applicationProofSHA256=self.reader.canonical_sha256(self.proof),
            producer=self.reader.producer_binding(self.config),
            compiledSourceInventory=self.reader.inventory_identity(self.files),
            producerOwnershipSHA256=self.reader.canonical_sha256(self.owner),
            originalPackageLockSHA256='e' * 64)
        self.bind(self.review)

    @staticmethod
    def encoded(value):
        return (json.dumps(value, sort_keys=True, indent=2) + '\n').encode()

    def put(self, name, raw):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
        self.commit[name] = raw
        return path

    def bind(self, review):
        self.review = copy.deepcopy(review)
        raw = self.encoded(review)
        self.put(self.reader.CONTRACT, raw)
        self.config['shared_runtime'][self.reader.FIELD] = {'path': self.reader.CONTRACT, 'sha256': digest(raw)}
        self.admission_path = 'Scripts/CI/SYNTHETIC-ORIGINAL-PRODUCER.inputs.json'
        self.put(self.admission_path, self.encoded(self.config))

    def git(self, root, *argv):
        self.test.assertEqual(Path(root), self.root)
        self.test.assertEqual(len(argv), 2)
        self.test.assertEqual(argv[0], 'show')
        self.test.assertTrue(argv[1].startswith('HEAD:'))
        return self.commit[argv[1][5:]]

    def check_output(self, argv, *, cwd, **kwargs):
        self.test.assertEqual(argv[:2], ['git', 'show'])
        return self.git(cwd, *argv[1:])

    def admitted(self):
        pinned = {'pin': copy.deepcopy(self.config['shared_runtime'][self.reader.FIELD]),
                  'review': copy.deepcopy(self.review)}
        return {'admission_path': self.admission_path,
                'admission_sha256': digest(self.commit[self.admission_path]),
                'hanlin_source': {'revision': REVISION, 'files': copy.deepcopy(self.files)},
                'original_package_lock_sha256': 'e' * 64,
                'shared_runtime': {'hanlin_source_mode': 'application-v1',
                    self.reader.FIELD: pinned, 'hanlin_revision': REVISION,
                    'swift_ai_revision': 'e' * 40, 'ownership': copy.deepcopy(self.owner),
                    'producer_identity': copy.deepcopy(self.owner['producer'])}}

    def report(self):
        return {'hanlin_source_mode': 'application-v1', 'hanlin_application_contract': 'source-v1',
                'hanlin_sdk_source': copy.deepcopy(self.proof)}

    @contextmanager
    def committed_reads(self):
        with patch.object(self.reader.original, 'git', side_effect=self.git), \
             patch.object(subprocess, 'check_output', side_effect=self.check_output), \
             patch.object(subprocess, 'Popen', side_effect=AssertionError('No child process is allocated')):
            yield

    @contextmanager
    def qualified_metadata_double(self):
        # Original source/installation/producer acceptance is NOT exercised here.
        with self.committed_reads(), patch.object(self.reader, 'application_selection',
                return_value=copy.deepcopy(self.selection)):
            yield

    @contextmanager
    def installed_observation_double(self, proof=None):
        actual_api = self.reader.original_api
        observed = self.report()
        if proof is not None:
            observed['hanlin_sdk_source'] = copy.deepcopy(proof)
        def api(root):
            result = actual_api(root)
            def observe(got_root, config):
                self.test.assertEqual(got_root, self.root)
                self.test.assertEqual(config, self.host)
                self.calls.append('ORIGINAL_INSTALLED_OBSERVATION_DOUBLE')
                return copy.deepcopy(observed)
            result['verify_application_source'] = observe
            return result
        with self.qualified_metadata_double(), patch.object(self.reader, 'original_api', side_effect=api):
            yield


class SharedApplicationSourceControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.dont_write_bytecode = True
        sys.path.insert(0, str(CI))
        cls.reader = module_at(CI / READER_NAME)

    def fixture(self):
        return Fixture(self)

    def early_select(self, f):
        base = {'Path': Path, 'require': require, 'runpy': runpy, 'subprocess': subprocess,
                'original': self.reader.original}
        shared = function_namespace(CI / 'original_editor_shared_runtime.py',
            ['application_reader', 'application_preflight'], base)
        sdk = function_namespace(CI / 'hq-original-editor-distribution.py',
            ['preflight_hanlin_source'], {**base, 'owned_path': lambda root, name: Path(root) / name})
        hosted = function_namespace(CI / 'original_editor_hosted_admission.py',
            ['select_admission'], {**base,
                'relative_path': lambda name: PurePosixPath(name),
                'validate_configuration': lambda value: self.assertEqual(value, f.config)})
        original_run_path = runpy.run_path
        def dispatch(path, *args, **kwargs):
            path = Path(path)
            if path == f.root / 'Scripts/CI/original_editor_shared_runtime.py':
                return shared
            if path == f.root / 'Scripts/CI' / READER_NAME:
                return vars(self.reader)
            return original_run_path(str(path), *args, **kwargs)
        api = {'owned_path': lambda root, name: Path(root) / name,
               'read_json': lambda path: json.loads(path.read_bytes()),
               'preflight_hanlin_source': sdk['preflight_hanlin_source']}
        return hosted['select_admission'], api, dispatch

    def test_pending_original_contract_refuses_before_any_transfer(self):
        f = self.fixture()
        pending_bytes = PENDING.read_bytes()
        self.assertEqual(digest(pending_bytes), UNBOUND_SHA256)
        f.bind(json.loads(pending_bytes))
        # Preserve the actual pending JSON bytes, not a generated equivalent.
        f.put(self.reader.CONTRACT, pending_bytes)
        f.config['shared_runtime'][self.reader.FIELD]['sha256'] = digest(pending_bytes)
        f.put(f.admission_path, f.encoded(f.config))
        self.assertEqual((f.root / self.reader.CONTRACT).read_bytes(), pending_bytes)
        select, api, dispatch = self.early_select(f)
        transfer, mirror = [], []
        self.last_early_effects = {'mirror': mirror, 'transfer': transfer, 'installed': f.calls}
        with f.committed_reads(), patch.object(runpy, 'run_path', side_effect=dispatch):
            with self.assertRaisesRegex(RuntimeError, 'producer contract is unbound'):
                select(f.root, f.admission_path, api)
                # The unchanged restorer calls select before these boundaries.
                mirror.append('WOULD_START_MIRROR')
                transfer.append('WOULD_START_TRANSFER')
        self.assertEqual((mirror, transfer, f.calls), ([], [], []))

    def test_unknown_mixed_missing_and_downgraded_selection_refuse_early(self):
        expected = {
            'unknown': 'Unknown shared Hanlin source mode',
            'mixed': 'cannot mix historical equivalence or composition',
            'missing-contract': 'Missing exact shared application source contract selector',
            'host-downgrade': 'source modes differ',
            'both-mode-keys-removed': 'Application contract cannot use the legacy shared source mode',
        }
        for case, message in expected.items():
            with self.subTest(case=case):
                f = self.fixture()
                shared = f.config['shared_runtime']
                if case == 'unknown': shared['hanlin_source_mode'] = 'future-unknown'
                if case == 'mixed': shared['host_source_equivalence'] = {'path': 'historical.json', 'sha256': '0' * 64}
                if case == 'missing-contract': shared.pop(self.reader.FIELD)
                if case == 'host-downgrade': f.host['hanlin_source_mode'] = 'packages-v1'
                if case == 'both-mode-keys-removed':
                    shared.pop('hanlin_source_mode')
                    f.host.pop('hanlin_source_mode')
                f.put(f.api['INPUTS'], f.encoded(f.host))
                with f.committed_reads(), patch.object(self.reader, 'application_selection',
                        side_effect=AssertionError('Selection must refuse before graph or installed observation')):
                    with self.assertRaisesRegex(RuntimeError, message):
                        self.reader.preflight(f.root, f.config)
                self.assertEqual(f.calls, [])

    def test_complete_selection_and_producer_bindings_cannot_drift(self):
        for role, field in [('selection', 'tree'), ('selection', 'selector'),
                            ('selection', 'profileQualificationSHA256'), ('producer', 'source_sha'),
                            ('producer', 'run_attempt'), ('producer', 'hanlin_source_sha256')]:
            with self.subTest(role=role, field=field):
                f = self.fixture()
                if role == 'selection': f.selection[field] = 'different-authenticated-observation-double'
                else: f.config[field] = 2 if field == 'run_attempt' else 'f' * len(str(f.config[field]))
                with f.qualified_metadata_double(), self.assertRaisesRegex(RuntimeError, 'selected source or producer'):
                    self.reader.preflight(f.root, f.config)
                self.assertEqual(f.calls, [])

    def test_shared_revision_cannot_drift_with_matching_producer_fields(self):
        f = self.fixture()
        f.config['shared_runtime']['hanlin_revision'] = 'f' * 40
        review = copy.deepcopy(f.review)
        review['producer'] = self.reader.producer_binding(f.config)
        f.bind(review)
        with f.qualified_metadata_double(), self.assertRaisesRegex(RuntimeError, 'actual selected source or producer'):
            self.reader.preflight(f.root, f.config)
        self.assertEqual(f.calls, [])

    def test_producer_and_compiled_source_bindings_remain_required(self):
        expected = {'null-producer': 'actual selected source or producer',
                    'missing-source': 'producer source or artifact identities are incomplete',
                    'empty-compiled-map': 'compiled-source and ownership bindings are missing'}
        for case, message in expected.items():
            with self.subTest(case=case):
                f = self.fixture()
                review = copy.deepcopy(f.review)
                if case == 'null-producer': review['producer'] = None
                if case == 'missing-source': f.config.pop('source_sha')
                if case == 'empty-compiled-map': review['compiledSourceInventory']['files'] = 0
                f.bind(review)
                with f.qualified_metadata_double(), self.assertRaisesRegex(RuntimeError, message):
                    self.reader.preflight(f.root, f.config)
                self.assertEqual(f.calls, [])

    def test_legacy_enrichment_and_owner_comparison_remain_value_identical(self):
        f = self.fixture()
        f.config['shared_runtime'].pop('hanlin_source_mode')
        f.config['shared_runtime'].pop(self.reader.FIELD)
        f.config['shared_runtime']['host_source_equivalence'] = {'pin': 'SYNTHETIC_OLD_REFERENCE'}
        f.host.pop('hanlin_source_mode')
        f.put(f.api['INPUTS'], f.encoded(f.host))
        before = copy.deepcopy(f.config)
        with f.committed_reads():
            actual = self.reader.producer_shared_configuration(f.root, f.config)
        expected = {name: value for name, value in before['shared_runtime'].items()
                    if name != 'host_source_equivalence'}
        self.assertEqual(actual, expected)
        self.assertEqual(f.config, before)
        runtime = function_namespace(CI / 'original_editor_shared_runtime.py', ['hanlin_source_enrichment'],
            {'require': require, 'application_reader': lambda root: self.fail('Legacy cannot call application enrichment')})
        source, report, admitted = {'hanlin_files': 959}, {'hanlin_sdk_source': {'sha': '9' * 40}}, {
            'shared_runtime': {}, 'hanlin_source': {'revision': '9' * 40}}
        expected = {'files': 959, 'maktabah_revision': '9' * 40, 'framework_revision': '9' * 40,
                    'comparison': 'EXACT_COMPLETE_PACKAGE_SOURCES_RESOURCES_MANIFESTS_AND_OPERATIVE_LOCKS'}
        self.assertEqual(runtime['hanlin_source_enrichment'](f.root, source, report, admitted), expected)

    def test_whole_proof_complete_compiled_map_and_same_typed_builder(self):
        f = self.fixture()
        admitted, report = f.admitted(), f.report()
        before = copy.deepcopy((admitted, report, f.review))
        with f.installed_observation_double():
            regular, source = self.reader.verify_application_sources(f.root, admitted, report)
        self.assertEqual(regular, f.inventory)
        self.assertEqual(source['original_hanlin_application'], f.proof)
        self.assertEqual(source['compiled_source_inventory'], f.review['compiledSourceInventory'])
        self.assertNotIn('git_blobs', source)
        self.assertNotIn('sha', source['original_hanlin_application'])
        self.assertEqual((admitted, report, f.review), before)
        runtime = function_namespace(CI / 'original_editor_shared_runtime.py', ['hanlin_source_enrichment'],
            {'require': require, 'application_reader': lambda root: vars(self.reader)})
        prepare = runtime['hanlin_source_enrichment'](f.root, source, report, admitted)
        later = runtime['hanlin_source_enrichment'](f.root, copy.deepcopy(source), copy.deepcopy(report), copy.deepcopy(admitted))
        self.assertEqual(prepare, later)
        self.assertEqual(prepare['original_hanlin_application'], f.proof)
        self.assertFalse(prepare['new_sdk_or_native_acceptance'])
        self.assertEqual(f.calls, ['ORIGINAL_INSTALLED_OBSERVATION_DOUBLE'])

    def test_full_application_proof_changes_refuse_without_rewriting_report(self):
        for field in ('originalInstallationSHA256', 'originalNativeInstallationSHA256',
                      'nativeManagedSourceSHA256', 'profileQualification', 'inventory'):
            with self.subTest(field=field):
                f = self.fixture()
                altered = copy.deepcopy(f.proof)
                altered[field] = {} if isinstance(altered[field], dict) else 'f' * 64
                report = f.report()
                before = copy.deepcopy(report)
                with f.installed_observation_double(altered), self.assertRaisesRegex(RuntimeError, 'Complete original application proof'):
                    self.reader.verify_application_sources(f.root, f.admitted(), report)
                self.assertEqual(report, before)
        # Even matching fresh/build doubles cannot replace the contract's whole proof.
        f = self.fixture()
        altered = copy.deepcopy(f.proof)
        altered['originalInstallationSHA256'] = 'f' * 64
        report = f.report()
        report['hanlin_sdk_source'] = altered
        with f.installed_observation_double(altered), self.assertRaisesRegex(RuntimeError, 'Complete original application proof'):
            self.reader.verify_application_sources(f.root, f.admitted(), report)

    def test_complete_owner_membership_and_physical_shared_bytes_refuse_drift(self):
        for case in ('missing', 'extra', 'hash', 'ownership', 'snapshot', 'lock', 'physical-bytes', 'physical-alias'):
            with self.subTest(case=case):
                f = self.fixture()
                admitted = f.admitted()
                owner = admitted['shared_runtime']['ownership']
                name = next(iter(f.files))
                if case == 'missing': owner['hanlin_package_files'].pop(name)
                if case == 'extra': owner['hanlin_package_files']['Packages/Extra.swift'] = 'f' * 64
                if case == 'hash': owner['hanlin_package_files'][name] = 'f' * 64
                if case == 'ownership': owner['retained_owner_field']['no_projection'] = False
                if case == 'snapshot': admitted['hanlin_source']['files'].pop(name)
                if case == 'lock': admitted['original_package_lock_sha256'] = 'f' * 64
                path = f.root / 'Vendor/HanlinSDK' / name
                if case == 'physical-bytes': path.write_bytes(b'CHANGED SYNTHETIC SOURCE\n')
                if case == 'physical-alias':
                    target = path.with_suffix('.retained')
                    path.rename(target)
                    path.symlink_to(target.name)
                before = copy.deepcopy(admitted)
                with f.installed_observation_double(), self.assertRaisesRegex(RuntimeError,
                        'compiled-source membership or ownership|differs from original compiled shared member'):
                    self.reader.verify_application_sources(f.root, admitted, f.report())
                self.assertEqual(admitted, before)

    def test_owner_provider_and_consumer_annotation_scope_stay_exact(self):
        f = self.fixture()
        admitted = f.admitted()
        qualification = {'shared_runtime_ownership': copy.deepcopy(f.owner)}
        before = copy.deepcopy((f.config, qualification, admitted))
        with f.qualified_metadata_double():
            pinned = self.reader.validate_provider(f.root, f.config, qualification, admitted)
            original_fields = self.reader.producer_shared_configuration(f.root, f.config)
        self.assertEqual(pinned, admitted['shared_runtime'][self.reader.FIELD])
        self.assertEqual(original_fields, {name: value for name, value in f.config['shared_runtime'].items()
            if name not in ('hanlin_source_mode', self.reader.FIELD)})
        self.assertEqual((f.config, qualification, admitted), before)
        hosted = function_namespace(CI / 'original_editor_hosted_admission.py',
            ['producer_shared_configuration'], {'require': require})
        api = {'preflight_hanlin_source': self.reader.producer_shared_configuration}
        with f.qualified_metadata_double():
            self.assertEqual(hosted['producer_shared_configuration'](f.root, f.config, api), original_fields)
        with self.assertRaisesRegex(RuntimeError, 'actual consumer root'):
            hosted['producer_shared_configuration'](None, f.config, api)
        legacy = copy.deepcopy(f.config)
        legacy['shared_runtime'].pop('hanlin_source_mode')
        legacy['shared_runtime'].pop(self.reader.FIELD)
        legacy['shared_runtime']['host_source_equivalence'] = {'pin': 'OLD_REVIEW_DOUBLE'}
        self.assertEqual(hosted['producer_shared_configuration'](None, legacy, {}), original_fields)
        qualification['shared_runtime_ownership']['binary_identity']['SyntheticShared']['sha256'] = 'f' * 64
        with f.qualified_metadata_double(), self.assertRaisesRegex(RuntimeError, 'full membership, ownership or lock'):
            self.reader.validate_provider(f.root, f.config, qualification, admitted)
        f.config['shared_runtime']['host_source_equivalence'] = None
        with f.committed_reads(), self.assertRaisesRegex(RuntimeError, 'cannot mix historical'):
            self.reader.producer_shared_configuration(f.root, f.config)


class CommittedApplicationAPIControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.dont_write_bytecode = True
        sys.path.insert(0, str(CI))
        cls.reader = module_at(CI / READER_NAME)

    def repository(self, adapter):
        temporary = tempfile.TemporaryDirectory(prefix='editor-api-committed-control-')
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name).resolve()
        for name, raw in {
            'Scripts/CI/original_editor_hanlin_equivalence.py':
                (CI / 'original_editor_hanlin_equivalence.py').read_bytes(),
            self.reader.API_PATH: adapter,
        }.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
        def git(*args):
            return subprocess.check_output(['git', *args], cwd=root,
                                           stderr=subprocess.PIPE, timeout=20)
        git('init', '--quiet')
        git('add', '--', 'Scripts/CI')
        git('-c', 'user.name=Original editor API controls',
            '-c', 'user.email=editor-api-control@example.invalid',
            'commit', '--quiet', '-m', 'Exact source guard fixture; no native acceptance')
        return root

    def test_actual_committed_api_retains_editor_contract(self):
        api = self.reader.original_api(SOURCE)
        for name in ('committed_bytes', 'read_config', 'source_mode', 'proof_pin',
                     'verify_application_source'):
            self.assertTrue(callable(api[name]), name)
        self.assertEqual(api['source_mode']({}), 'packages-v1')
        config = api['read_config'](SOURCE)
        self.assertEqual(api['source_mode'](config), 'application-v1')
        self.assertEqual(api['proof_pin']({'hanlin_sdk_source': {'sha': REVISION}}), REVISION)
        for selection, schema in api['APPLICATION_SCHEMAS'].items():
            with self.subTest(selection=selection):
                # Schema/pin validation only; no installed SDK proof is supplied.
                proof = {'hanlin_source_mode': 'application-v1',
                         'hanlin_application_contract': selection,
                         'hanlin_sdk_source': {'schema': schema, 'mode': 'application-v1',
                             'revision': REVISION, 'nativeAcceptance': False,
                             'originalAppAdmission': False}}
                self.assertEqual(api['proof_pin'](proof), REVISION)

    def test_other_committed_adapter_bytes_are_rejected(self):
        raw = (CI / 'runtime27_hanlin_source.py').read_bytes() + b'\n# Non-reviewed adapter source.\n'
        root = self.repository(raw)
        with self.assertRaisesRegex(RuntimeError, 'reviewed committed bytes'):
            self.reader.original_api(root)

    def test_reviewed_disk_bytes_must_also_equal_git_head(self):
        raw = (CI / 'runtime27_hanlin_source.py').read_bytes()
        root = self.repository(raw + b'\n# Different committed source.\n')
        (root / self.reader.API_PATH).write_bytes(raw)
        with self.assertRaisesRegex(RuntimeError, 'reviewed committed bytes'):
            self.reader.original_api(root)

    def test_reviewed_adapter_alias_is_rejected(self):
        root = self.repository((CI / 'runtime27_hanlin_source.py').read_bytes())
        path = root / self.reader.API_PATH
        target = path.with_suffix('.retained')
        path.rename(target)
        path.symlink_to(target.name)
        with self.assertRaisesRegex(RuntimeError, 'missing or aliased'):
            self.reader.original_api(root)

    def test_legacy_producer_mode_cannot_enter_actual_application_host(self):
        config = json.loads((CI / 'original-editor-debug-saved-body-75a98ba.inputs.json').read_bytes())
        config['shared_runtime']['hanlin_source_mode'] = 'packages-v1'
        config['shared_runtime'].pop(self.reader.FIELD, None)
        with self.assertRaisesRegex(RuntimeError, 'source modes differ'):
            self.reader.preflight(SOURCE, config)


if __name__ == '__main__':
    unittest.main(verbosity=2)
