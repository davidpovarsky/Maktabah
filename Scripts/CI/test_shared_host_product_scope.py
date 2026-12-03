#!/usr/bin/env python3
"""Source/Git/metadata/symbol controls; no SDK, compiler, UI or release credit.

The symbol command is a deterministic synthetic double. The exact failed a0e
analysis is used only to bind the observed thirteen-product inventory. Its
failure, and all original compiled/native receipts, remain unchanged.
"""
import argparse
import copy
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import subprocess
import sys
import time
import unittest
from unittest.mock import patch

BASE = 'c28c7fd6e3bd06ee8576649d3f035b0b8937f70c'
BASE_RUNTIME_SHA256 = '34403e169ff0dcff9b08cf28a85ad0013e99ce8d89e617f64aed4d20a8ea309c'
BASE_GENERATOR_SHA256 = '6610305c9591ef8fd6aa082026ef5a37196c590f54340bbec610085dd415986b'
CANONICAL = '54365005d203732bbb3d92d309cdb4ad2ba61e6b'
CANONICAL_RUNTIME_SHA256 = '1627bc0de7718ae9c25950ef3463b801c92ec8e24b8b5441fa8904055d5dd68e'
# Exact application-consumer delta only; the historical canonical proof stays bound.
APPLICATION_RUNTIME_SHA256 = 'c4052b2d0af6bee867cf7d57f37319d289a38915990749c18231a126796f42bb'
APPLICATION_RUNTIME_INVERSE = (
    (b"import plistlib\nimport re\nimport shlex\nimport runpy\n\nfrom original_editor_host_clang_context import bounded_file, digest, host_module_inventory, modules, require\nfrom original_editor_clang_imports import read_clang_imports\nfrom original_editor_hanlin_source_composition import read_source_review, verify_source_composition, original\nimport original_editor_current_hosted_ownership as current_ownership\n\nRUNTIME = 'OriginalEditorSharedFirebase'\n",
     b"import plistlib\nimport re\nimport shlex\n\nfrom original_editor_host_clang_context import bounded_file, digest, host_module_inventory, modules, require\nfrom original_editor_clang_imports import read_clang_imports\nfrom original_editor_hanlin_source_composition import read_source_review, verify_source_composition\nimport original_editor_current_hosted_ownership as current_ownership\n\nRUNTIME = 'OriginalEditorSharedFirebase'\n"),
    (b'HANLIN_ROOTS = (\'Packages/HanlinAgentSDK/\', \'Packages/HanlinPlatform/\', \'Packages/HanlinPresentationSDK/\')\nPOD_XCCONFIG = \'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.debug.xcconfig\'\nSWIFT_POD_MODULES = (\'FirebaseCoreInternal\', \'Promises\')\n\n\ndef application_reader(root):\n    """Authenticate the new consumer reader using the existing committed-byte route."""\n    root = Path(root).resolve(strict=True)\n    name = \'Scripts/CI/original_editor_hanlin_application_source.py\'\n    path = root / name\n    require(path.is_file() and not path.is_symlink() and path.resolve() == path,\n            \'Shared application reader is missing or aliased\')\n    require(path.read_bytes() == original.git(root, \'show\', \'HEAD:\' + name),\n            \'Shared application reader differs from its committed source\')\n    return runpy.run_path(str(path))\n\n\ndef application_preflight(root, config):\n    return application_reader(root)[\'producer_shared_configuration\'](root, config)\n\n\ndef hanlin_source_enrichment(root, source, report, admitted):\n    mode = admitted[\'shared_runtime\'].get(\'hanlin_source_mode\', \'packages-v1\')\n    require(mode in (\'packages-v1\', \'application-v1\'), \'Unknown admitted shared Hanlin source mode\')\n    if mode == \'application-v1\':\n        return application_reader(root)[\'enrichment\'](source, report, admitted)\n    require(\'host_application_source_contract\' not in admitted[\'shared_runtime\']\n            and report[\'hanlin_sdk_source\'].get(\'mode\') != \'application-v1\'\n            and \'revision\' not in report[\'hanlin_sdk_source\'],\n            \'Application proof cannot use legacy shared enrichment\')\n    return {\'files\': source[\'hanlin_files\'],\n            \'maktabah_revision\': report[\'hanlin_sdk_source\'][\'sha\'],\n            \'framework_revision\': admitted[\'hanlin_source\'][\'revision\'],\n            \'comparison\': \'EXACT_COMPLETE_PACKAGE_SOURCES_RESOURCES_MANIFESTS_AND_OPERATIVE_LOCKS\'}\n\n\ndef validate_provider(root, config, qualification, admitted):\n',
     b"HANLIN_ROOTS = ('Packages/HanlinAgentSDK/', 'Packages/HanlinPlatform/', 'Packages/HanlinPresentationSDK/')\nPOD_XCCONFIG = 'Pods/Target Support Files/Pods-Maktabah-iOS/Pods-Maktabah-iOS.debug.xcconfig'\nSWIFT_POD_MODULES = ('FirebaseCoreInternal', 'Promises')\n\n\ndef validate_provider(root, config, qualification, admitted):\n"),
    (b"    equivalence = shared.get('host_source_equivalence')\n    equivalence = read_source_review(root, equivalence, shared['hanlin_revision']) if equivalence is not None else None\n    current_proof = current_ownership.distribution_proof(config, owner, admitted, distribution) if current else None\n    source_mode = shared.get('hanlin_source_mode', 'packages-v1')\n    require(source_mode in ('packages-v1', 'application-v1'), 'Unknown shared Hanlin source mode')\n    application = (application_reader(root)['validate_provider'](root, config, qualification, admitted)\n                   if source_mode == 'application-v1' else None)\n    require(source_mode != 'packages-v1' or 'host_application_source_contract' not in shared,\n            'Application contract cannot use legacy shared source admission')\n    return {'schema': 1, 'producer_identity': identity, 'ownership': owner,\n            **({'hanlin_source_mode': 'application-v1', 'host_application_source_contract': application}\n               if application is not None else {}),\n            **({'host_source_equivalence': equivalence} if equivalence is not None else {}),\n            'host_products': PRODUCTS, 'host_pod_versions': shared['host_pod_versions'],\n            **({'implementation_modules': list(implementations), current_ownership.FIELD: current_proof}\n",
     b"    equivalence = shared.get('host_source_equivalence')\n    equivalence = read_source_review(root, equivalence, shared['hanlin_revision']) if equivalence is not None else None\n    current_proof = current_ownership.distribution_proof(config, owner, admitted, distribution) if current else None\n    return {'schema': 1, 'producer_identity': identity, 'ownership': owner,\n            **({'host_source_equivalence': equivalence} if equivalence is not None else {}),\n            'host_products': PRODUCTS, 'host_pod_versions': shared['host_pod_versions'],\n            **({'implementation_modules': list(implementations), current_ownership.FIELD: current_proof}\n"),
    (b"def verify_host_sources(root, admitted, report):\n    shared = admitted['shared_runtime']\n    owner = shared['ownership']\n    source_mode = shared.get('hanlin_source_mode', 'packages-v1')\n    require(source_mode in ('packages-v1', 'application-v1'), 'Unknown admitted shared source mode')\n    if source_mode == 'application-v1':\n        host_files, hanlin_identity = application_reader(root)['verify_application_sources'](root, admitted, report)\n    else:\n        require('host_application_source_contract' not in shared\n                and report['hanlin_sdk_source'].get('mode') != 'application-v1'\n                and 'revision' not in report['hanlin_sdk_source'],\n                'Application proof cannot enter the legacy source composition')\n        host_files, hanlin_identity = verify_source_composition(root, shared, report['hanlin_sdk_source'])\n    locks = {}\n    for name in [\n        'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved',\n",
     b"def verify_host_sources(root, admitted, report):\n    shared = admitted['shared_runtime']\n    owner = shared['ownership']\n    host_files, hanlin_identity = verify_source_composition(root, shared, report['hanlin_sdk_source'])\n    locks = {}\n    for name in [\n        'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved',\n"),
)
PREVIOUS_GENERATOR_SHA256 = 'f10ae64639534c97c1cd05a8e1e3b2f38e74aede920d13df174cc5c23424f53e'
ACTUAL_SHA256 = '8e69dba0d0dcfb769161a1f4c2aeb8aa9e970ab9b25cb529cc32b2e643db5c48'
RUNTIME_PATH = 'Scripts/CI/original_editor_shared_runtime.py'
GENERATOR_PATH = 'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py'
ARGS = RUNTIME = LEGACY = GENERATOR_TESTS = CURRENT = COMPOSITION = CURRENT_TESTS = None


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args],
        stderr=subprocess.PIPE, timeout=20, env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'})


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ProductScopeControls(unittest.TestCase):
    def setUp(self):
        self.root = ARGS.output / 'fixtures' / self.id().rsplit('.', 1)[-1]
        self.root.mkdir(parents=True)
        names = [COMPOSITION['INPUTS'],
                 'Scripts/CI/original_editor_hanlin_equivalence.py',
                 'Scripts/CI/miniapps-source-equivalence-9565-9bcdecfc.json']
        for name in names:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ARGS.source_root / name, target)
        git(self.root, 'init', '--quiet')
        git(self.root, 'add', '--', *names)
        git(self.root, '-c', 'user.name=Synthetic product-scope controls',
            '-c', 'user.email=source-control@example.invalid', 'commit', '--quiet',
            '-m', 'Exact committed source-review inputs; synthetic distribution and symbols')
        self.pin = {'path': COMPOSITION['INPUTS'], 'sha256': COMPOSITION['INPUT_SHA256']}
        self.config, self.qualification, self.admitted = self.provider_fixture(current=True)

    def provider_fixture(self, *, current):
        if current:
            # Reuse the canonical actual-file/Mach-O protocol fixture. Only the
            # existing source-composition boundary and full owner inventory are
            # added here; no native command or provider is executed.
            self.current_fixture = f = CURRENT_TESTS.Fixture(self.root)
            source_files = {'Packages/HanlinAgentSDK/Synthetic.swift': 'e' * 64,
                            'AI_HLY/RetainedPrivateSource.dat': 'f' * 64}
            complete_config = GENERATOR_TESTS.MetadataFixture('debug-simulator').proposal()
            complete_config.update(copy.deepcopy(f.config))
            f.config = complete_config
            f.config['shared_runtime'].update(host_source_equivalence=copy.deepcopy(self.pin),
                                              hanlin_revision=COMPOSITION['SDK_REVISION'])
            f.owner.update(hanlin_source_revision=COMPOSITION['SDK_REVISION'],
                           hanlin_package_files=source_files)
            f.admitted.update(schema=3, artifact_kind='private-release-asset',
                              hanlin_source={'revision': COMPOSITION['SDK_REVISION'],
                                             'files': copy.deepcopy(source_files)})
            qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                             'shared_runtime_ownership': f.owner}
            return f.config, qualification, f.admitted
        products = list(RUNTIME.PRODUCTS)
        distribution = self.root / ('build/current-distribution' if current else 'build/legacy-distribution')
        provenance = distribution / 'SourceProvenance'
        provenance.mkdir(parents=True, exist_ok=True)
        (provenance / 'Original-Package.resolved').write_text('{"pins":[]}\n')
        binary_identity = {}
        for name in (RUNTIME.RUNTIME, RUNTIME.EDITOR):
            binary = distribution / 'Frameworks' / (name + '.framework') / name
            binary.parent.mkdir(parents=True, exist_ok=True)
            binary.write_bytes(('SYNTHETIC FILE ONLY ' + name).encode())
            binary_identity[name] = {'sha256': sha(binary.read_bytes())}
        declarations = {}
        for name in products:
            path = distribution / 'Modules' / (name + '.swiftmodule') / 'arm64-apple-ios-simulator.swiftmodule'
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(('SYNTHETIC DECLARATION ONLY ' + name).encode())
            declarations[name] = {path.name: sha(path.read_bytes())}
        source_files = {'Packages/HanlinAgentSDK/Synthetic.swift': 'e' * 64,
                        'AI_HLY/RetainedPrivateSource.dat': 'f' * 64}
        shared = {'kind': 'original-shared-implementations/1', 'host_products': products,
                  'host_pod_versions': {name: row[1] for name, row in RUNTIME.PODS.items()},
                  'hanlin_revision': COMPOSITION['SDK_REVISION'],
                  'swift_ai_revision': 'b' * 40, 'clang_manifest_sha256': 'c' * 64,
                  'clang_roots': {'module_maps': ['synthetic.modulemap'], 'header_search_paths': ['synthetic']}}
        config = {'source_sha': 'a' * 40, 'run_id': 123, 'run_attempt': 1,
                  'shared_runtime': shared, 'producer_kind': 'local-mac'}
        if current:
            shared['host_source_equivalence'] = copy.deepcopy(self.pin)
            config.update(producer_kind='github-actions', artifact_kind='private-release-asset',
                          hosted_input_schema='otzaria.hosted-original-editor-input/1')
        identity = {'source_sha': config['source_sha'], 'run_id': '123', 'run_attempt': '1'}
        owner = {'status': 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS', 'producer': identity,
                 'shared_host_products': products, 'stageb_qualified': False,
                 'host_semantic_equality_required': True, 'hanlin_package_files': source_files,
                 'hanlin_source_revision': COMPOSITION['SDK_REVISION'],
                 'shared_swift_ai_sdk_revision': 'b' * 40, 'resolved_package_states': {},
                 'binary_identity': binary_identity, 'shared_module_declarations': declarations,
                 'host_module_definition_counts': {name: 1 for name in products}}
        qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                         'shared_runtime_ownership': owner}
        admitted = {'schema': 3, 'distribution_root': distribution.relative_to(self.root).as_posix(),
                    'original_package_lock_sha256': sha((provenance / 'Original-Package.resolved').read_bytes()),
                    'dynamic_frameworks': [name + '.framework' for name in binary_identity],
                    'hanlin_source': {'revision': COMPOSITION['SDK_REVISION'],
                                      'files': copy.deepcopy(source_files)},
                    'producer_kind': config['producer_kind']}
        if current:
            admitted['artifact_kind'] = 'private-release-asset'
        return config, qualification, admitted

    def admit(self, config=None, qualification=None, admitted=None):
        config, qualification, admitted = (self.config if config is None else config,
            self.qualification if qualification is None else qualification,
            self.admitted if admitted is None else admitted)
        if config.get(CURRENT.FIELD) is not None:
            # Preserve the actual hosted consumer's outer transport predicates,
            # not only the inner shared-module provider function.
            GENERATOR_TESTS.HOSTED['validate_configuration'](config)
        # The old Clang closure checker has separate retained tests; this
        # explicit double isolates selection/declarations from native inputs.
        with patch.object(RUNTIME, 'read_clang_imports', return_value=config['shared_runtime']['clang_roots']):
            proof = RUNTIME.validate_provider(self.root, config, qualification, admitted)
        return {**admitted, 'shared_runtime': proof}

    def app_fixture(self, admitted):
        if CURRENT.FIELD in admitted['shared_runtime']:
            f = self.current_fixture
            f.admitted = admitted
            directory = f.app / 'Frameworks/Unrelated.framework'
            directory.mkdir()
            (directory / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Unrelated'}))
            (directory / 'Unrelated').write_bytes(b'SYNTHETIC UNRELATED IMAGE ONLY')
            f.symbols['Unrelated.framework'] = set()
            f.symbols[RUNTIME.EDITOR + '.framework'] = {
                '_$s' + str(len(name)) + name + 'SyntheticDefinition'
                for name in CURRENT.IMPLEMENTATION_MODULES}
            f.symbols[RUNTIME.EDITOR + '.framework'].add('_cmark_synthetic_definition')
            self.symbols = f.symbols
            self.command_count = 0
            def command(argv, **kwargs):
                self.command_count += 1
                return f.command(argv, **kwargs)
            return f.app, f.evidence, command
        app = self.root / 'build/products/Maktabah.app'
        app.mkdir(parents=True)
        images = {app.name: app}
        for name in (RUNTIME.RUNTIME, RUNTIME.EDITOR, 'Unrelated'):
            images[name + '.framework'] = app / 'Frameworks' / (name + '.framework')
        for name, directory in images.items():
            directory.mkdir(parents=True, exist_ok=True)
            executable = 'Maktabah' if name == app.name else name[:-len('.framework')]
            (directory / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': executable}))
            (directory / executable).write_bytes(('SYNTHETIC IMAGE ONLY ' + name).encode())
        runtime = RUNTIME.RUNTIME + '.framework'
        editor = RUNTIME.EDITOR + '.framework'
        self.symbols = {name: set() for name in images}
        self.symbols[editor] = {'_$s' + str(len(name)) + name + 'SyntheticDefinition'
                               for name in admitted['shared_runtime']['host_products']}
        self.symbols[editor].add('_cmark_synthetic_definition')
        self.symbols[runtime] = {'_synthetic_' + name for name in RUNTIME.PODS}
        for pod in RUNTIME.PODS:
            (app.parent / ('lib' + pod + '.a')).write_bytes(('SYNTHETIC ARCHIVE ONLY ' + pod).encode())
        evidence = self.root / 'legacy-evidence'
        evidence.mkdir()
        self.command_count = 0
        def command(argv, **kwargs):
            self.command_count += 1
            self.assertEqual(kwargs['root'], self.root)
            binary = Path(argv[-1])
            if argv[:3] == ['xcrun', 'nm', '-gjU']:
                self.assertEqual(len(argv), 4)
                return '\n'.join(sorted(self.symbols[binary.parent.name])) + '\n'
            if argv[:5] == ['xcrun', 'nm', '-j', '-U', '--no-dyldinfo']:
                self.assertEqual(binary.parent.name, runtime)
                return '\n'.join(sorted(self.symbols[runtime])) + '\n'
            if argv[:5] == ['xcrun', 'nm', '-m', '-g', '-U']:
                self.assertIn(binary.name[3:-2], RUNTIME.PODS)
                return '00000001 (__TEXT,__text) external _synthetic_' + binary.name[3:-2] + '\n'
            raise AssertionError('Unexpected synthetic command; never execute a native tool: ' + repr(argv))
        return app, evidence, command

    def test_exact_current_contract_retains_full_owner_and_thirteen_declarations(self):
        before = copy.deepcopy(self.qualification)
        admitted = self.admit()
        self.assertEqual(admitted['shared_runtime']['host_products'], RUNTIME.PRODUCTS)
        self.assertEqual(admitted['shared_runtime']['implementation_modules'], CURRENT.IMPLEMENTATION_MODULES)
        self.assertEqual(len(admitted['shared_runtime']['host_products']), 12)
        self.assertEqual(len(admitted['shared_runtime']['implementation_modules']), 13)
        self.assertEqual(admitted['shared_runtime']['ownership'], before['shared_runtime_ownership'])
        self.assertEqual(self.qualification, before)
        self.assertIn('AI_HLY/RetainedPrivateSource.dat', admitted['shared_runtime']['ownership']['hanlin_package_files'])

    def test_legacy_provider_preserves_twelve_product_shape(self):
        config, qualification, admitted = self.provider_fixture(current=False)
        value = self.admit(config, qualification, admitted)['shared_runtime']
        with patch.object(LEGACY, 'read_clang_imports', return_value=config['shared_runtime']['clang_roots']):
            original = LEGACY.validate_provider(self.root, config, qualification, admitted)
        self.assertEqual(value, original)
        self.assertNotIn(CURRENT.FIELD, value)
        self.assertNotIn('implementation_modules', value)

    def test_current_contract_cannot_downgrade_to_twelve(self):
        self.config['shared_runtime']['host_products'] = list(RUNTIME.PRODUCTS)
        with self.assertRaisesRegex(RuntimeError, 'Unreviewed exact shared implementation contract'):
            self.admit()

    def test_thirteen_products_cannot_borrow_local_or_wrong_transport_identity(self):
        for field, value in [('producer_kind', 'local-mac'), ('artifact_kind', 'actions-artifact'),
                             ('hosted_input_schema', None)]:
            with self.subTest(field=field):
                config = copy.deepcopy(self.config)
                config[field] = value
                with self.assertRaises(RuntimeError):
                    self.admit(config=config)

    def test_current_products_require_exact_pin_and_revision(self):
        for change in ('missing-pin', 'wrong-pin', 'wrong-revision', 'extra-product', 'reordered'):
            with self.subTest(change=change):
                config = copy.deepcopy(self.config)
                shared = config['shared_runtime']
                if change == 'missing-pin': shared.pop('host_source_equivalence')
                if change == 'wrong-pin': shared['host_source_equivalence']['sha256'] = '0' * 64
                if change == 'wrong-revision': shared['hanlin_revision'] = '0' * 40
                if change == 'extra-product': shared['host_products'].append('Unreviewed')
                if change == 'reordered': shared['host_products'].reverse()
                if change == 'missing-pin':
                    # The canonical provider checks module ownership; its next
                    # unchanged source gate must still refuse the full Host
                    # package inventory without the explicit composition review.
                    admitted = self.admit(config=config)
                    source = {'sha': COMPOSITION['SDK_REVISION'], 'git_blobs': {
                        'Packages/HanlinMiniAppsBridge/Synthetic.swift': 'd' * 40,
                        'Packages/HanlinAgentSDK/Synthetic.swift': 'e' * 40}}
                    with self.assertRaisesRegex(RuntimeError, 'memberships differ'):
                        RUNTIME.verify_host_sources(self.root, admitted, {'hanlin_sdk_source': source})
                else:
                    with self.assertRaises(RuntimeError):
                        self.admit(config=config)

    def test_current_source_review_working_bytes_must_remain_committed_and_exact(self):
        path = self.root / COMPOSITION['INPUTS']
        raw = path.read_bytes()
        path.write_bytes(raw + b' ')
        with self.assertRaisesRegex(RuntimeError, 'review bytes differ'):
            self.admit()
        git(self.root, 'add', '--', COMPOSITION['INPUTS'])
        git(self.root, '-c', 'user.name=Controls', '-c', 'user.email=control@example.invalid',
            'commit', '-qm', 'Deliberately different source-review bytes')
        path.write_bytes(raw)
        with self.assertRaisesRegex(RuntimeError, 'not the committed file'):
            self.admit()

    def test_current_provider_must_retain_actual_thirteen_product_receipt(self):
        self.qualification['shared_runtime_ownership']['shared_host_products'] = list(RUNTIME.PRODUCTS)
        with self.assertRaisesRegex(RuntimeError, 'Original producer has not proven'):
            self.admit()

    def test_missing_ai_declaration_is_refused(self):
        directory = self.root / self.admitted['distribution_root'] / 'Modules/AI_Hanlin.swiftmodule'
        shutil.rmtree(directory)
        with self.assertRaisesRegex(RuntimeError, 'declaration/implementation pair differs: AI_Hanlin'):
            self.admit()

    def test_changed_ai_declaration_or_zero_definitions_is_refused(self):
        for field in ('declaration', 'definitions'):
            with self.subTest(field=field):
                qualification = copy.deepcopy(self.qualification)
                owner = qualification['shared_runtime_ownership']
                if field == 'declaration':
                    name = next(iter(owner['shared_module_declarations']['AI_Hanlin']))
                    owner['shared_module_declarations']['AI_Hanlin'][name] = '0' * 64
                else:
                    owner['host_module_definition_counts']['AI_Hanlin'] = 0
                with self.assertRaisesRegex(RuntimeError, 'declaration/implementation pair differs: AI_Hanlin'):
                    self.admit(qualification=qualification)

    def test_full_owner_source_mismatch_is_still_refused(self):
        self.admitted['hanlin_source']['files'].pop('AI_HLY/RetainedPrivateSource.dat')
        with self.assertRaisesRegex(RuntimeError, 'Native shared Hanlin source identity differs'):
            self.admit()

    def test_current_app_covers_ai_namespace_and_keeps_single_provider_equality(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        result = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)
        self.assertEqual(result['editor_shared_symbol_count'], 14)
        self.assertEqual(result[CURRENT.FIELD]['binding']['direct_host_link_products'], RUNTIME.PRODUCTS)
        self.assertEqual(result[CURRENT.FIELD]['binding']['implementation_modules'], CURRENT.IMPLEMENTATION_MODULES)
        self.assertFalse(result['stageb_qualified'])

    def test_missing_ai_symbols_in_app_is_refused(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        self.symbols[RUNTIME.EDITOR + '.framework'].remove('_$s9AI_HanlinSyntheticDefinition')
        with self.assertRaisesRegex(RuntimeError, 'lost a required shared Host module'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)

    def test_real_old_selector_misses_duplicate_ai_new_selector_refuses_it(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        self.symbols['Unrelated.framework'].add('_$s9AI_HanlinSyntheticDefinition')
        old = LEGACY.verify_app_ownership(self.root, admitted, app, evidence, command)
        self.assertEqual(old['status'], 'PASS_SINGLE_SHARED_APP_IMPLEMENTATIONS')
        self.assertNotIn('host_product_scope', old)
        with self.assertRaisesRegex(RuntimeError, 'wrong or duplicate module provider: AI_Hanlin'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)

    def test_unchanged_legacy_module_duplicate_is_still_refused(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        name = RUNTIME.PRODUCTS[0]
        self.symbols['Unrelated.framework'].add('_$s' + str(len(name)) + name + 'SyntheticDefinition')
        with self.assertRaisesRegex(RuntimeError, 'wrong or duplicate module provider|duplicate or wrong shared provider'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)

    def test_after_ui_cannot_reuse_actual_old_twelve_scope_receipt(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        LEGACY.verify_app_ownership(self.root, admitted, app, evidence, command)
        commands_before = self.command_count
        with self.assertRaisesRegex(RuntimeError, 'cannot be reused for another admission or profile'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)
        self.assertEqual(self.command_count, commands_before)
        self.assertFalse((evidence / 'after-ui-shared-app-ownership.json').exists())

    def test_after_ui_reuses_only_equal_thirteen_scope_and_exact_images(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        before = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)
        commands_before = self.command_count
        after = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)
        self.assertEqual(after[CURRENT.FIELD], before[CURRENT.FIELD])
        self.assertFalse(after['native_symbol_commands_replayed'])
        self.assertEqual(self.command_count, commands_before)
        executable = plistlib.loads((app / 'Info.plist').read_bytes())['CFBundleExecutable']
        (app / executable).write_bytes(b'Changed actual file in synthetic boundary fixture')
        with self.assertRaisesRegex(RuntimeError, 'Previously verified app/provider image closure changed'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)

    def test_after_ui_refuses_changed_scope_even_with_equal_image_bytes(self):
        admitted = self.admit()
        app, evidence, command = self.app_fixture(admitted)
        previous = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command)
        previous[CURRENT.FIELD]['binding']['implementation_modules'] = list(RUNTIME.PRODUCTS)
        (evidence / 'shared-app-ownership.json').write_text(json.dumps(previous))
        with self.assertRaisesRegex(RuntimeError, 'cannot be reused for another admission or profile'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)

    def test_resolved_admission_cannot_drop_scope_or_original_owner_product(self):
        original = self.admit()
        for field in ('scope', 'owner', 'implementation_modules', 'review'):
            with self.subTest(field=field):
                admitted = copy.deepcopy(original)
                shared = admitted['shared_runtime']
                if field == 'scope': shared.pop(CURRENT.FIELD)
                if field == 'owner': shared['ownership']['shared_host_products'] = list(RUNTIME.PRODUCTS)
                if field == 'implementation_modules': shared['implementation_modules'] = list(RUNTIME.PRODUCTS)
                if field == 'review': shared['host_source_equivalence']['review']['host_file_count'] = 1
                with self.assertRaises(RuntimeError):
                    if field == 'review':
                        RUNTIME.verify_host_sources(self.root, admitted, {'hanlin_sdk_source': {}})
                    else:
                        CURRENT.app_contract(admitted)

    def test_legacy_after_ui_preserves_original_receipt_shape_and_reuse(self):
        config, qualification, base = self.provider_fixture(current=False)
        admitted = self.admit(config, qualification, base)
        app, evidence, command = self.app_fixture(admitted)
        old = LEGACY.verify_app_ownership(self.root, admitted, app, evidence, command)
        after = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)
        self.assertNotIn(CURRENT.FIELD, after)
        self.assertEqual(after['producer'], old['producer'])

    def test_generator_preserves_all_three_original_thirteen_product_facts(self):
        for variant in GENERATOR_TESTS.GEN.FILENAMES:
            with self.subTest(variant=variant):
                fixture = GENERATOR_TESTS.MetadataFixture(variant)
                before = copy.deepcopy(fixture.values)
                config = fixture.proposal()
                self.assertEqual(config['shared_runtime']['host_products'], CURRENT.IMPLEMENTATION_MODULES)
                self.assertEqual(config[CURRENT.FIELD], CURRENT.SELECTOR)
                self.assertEqual(config['shared_runtime']['host_source_equivalence'], self.pin)
                self.assertEqual(fixture.values, before)
                if variant != 'debug-simulator':
                    observed = dict(config['shared_runtime'])
                    observed.pop('host_source_equivalence')
                    self.assertEqual(observed, before['production_input']['shared_runtime'])

    def test_generator_refuses_twelve_or_unreviewed_products_without_rewriting_owner(self):
        for products in (RUNTIME.PRODUCTS, [*CURRENT.IMPLEMENTATION_MODULES, 'Unreviewed']):
            with self.subTest(products=products):
                fixture = GENERATOR_TESTS.MetadataFixture('debug-simulator')
                fixture.owner['shared_host_products'] = list(products)
                before = copy.deepcopy(fixture.values)
                with self.assertRaisesRegex(RuntimeError, 'Complete original SDK source owner or shared products differ'):
                    fixture.proposal()
                self.assertEqual(fixture.values, before)

    def test_exact_failed_actual_observation_exposes_thirteen_products_without_qualification(self):
        raw = ARGS.actual_observation.read_bytes()
        self.assertEqual(sha(raw), ACTUAL_SHA256)
        value = json.loads(raw)
        self.assertEqual(value['host_products'], CURRENT.IMPLEMENTATION_MODULES)
        self.assertEqual(value['host_module_definition_counts']['AI_Hanlin'], 7269)
        self.assertEqual(value['selected_definition_count'], 21558)
        self.assertEqual(value['actual_symbol_image_count'], 30)
        self.assertFalse(value['full_sdk_accepted'])
        self.assertFalse(value['failed_original_receipt_modified'])

    def test_full_original_runtime_and_generator_inverses(self):
        # Reuse the original canonical inverse receipt only for its exact bytes.
        # It already proves the runtime returns to the same original34403 source.
        current = (ARGS.source_root / RUNTIME_PATH).read_bytes()
        self.assertEqual(sha(current), APPLICATION_RUNTIME_SHA256)
        for before, after in APPLICATION_RUNTIME_INVERSE:
            self.assertEqual(current.count(before), 1)
            current = current.replace(before, after, 1)
        self.assertEqual(current, git(ARGS.source_root, 'show', CANONICAL + ':' + RUNTIME_PATH))
        self.assertEqual(sha(current), CANONICAL_RUNTIME_SHA256)
        inverse_path = 'docs/hq-integration/current-hosted-logging-adoption-20261130/controls/EXACT-INVERSES.json'
        inverse = (ARGS.source_root / inverse_path).read_bytes()
        self.assertEqual(inverse, git(ARGS.source_root, 'show', CANONICAL + ':' + inverse_path))
        row = next(row for row in json.loads(inverse)['rows'] if row['path'] == RUNTIME_PATH)
        self.assertEqual(row['candidate_sha256'], sha(current))
        self.assertEqual(row['restored_sha256'], BASE_RUNTIME_SHA256)
        generator = (ARGS.source_root / GENERATOR_PATH).read_bytes()
        replacements = [
            (b"    current_ownership = shared['current_ownership']\n", b''),
            (b"owner.get('shared_host_products') == current_ownership.IMPLEMENTATION_MODULES",
             b"owner.get('shared_host_products') == shared['CURRENT_PRODUCTS']"),
            (b"        current_ownership.FIELD: current_ownership.selector_for_source(handoff['source_sha'], handoff['source_tree']),\n", b''),
            (b"    require(current_ownership.selected(config, owner),\n"
             b"            'Admission proposal requires the exact reviewed current SDK source profile')\n", b''),
        ]
        for before, after in replacements:
            self.assertEqual(generator.count(before), 1)
            generator = generator.replace(before, after, 1)
        self.assertEqual(sha(generator), PREVIOUS_GENERATOR_SHA256)
        generator = generator.replace(
            b"owner.get('shared_host_products') == shared['CURRENT_PRODUCTS']",
            b"owner.get('shared_host_products') == shared['PRODUCTS']", 1)
        self.assertEqual(sha(generator), BASE_GENERATOR_SHA256)


def main():
    global ARGS, RUNTIME, LEGACY, GENERATOR_TESTS, CURRENT, COMPOSITION, CURRENT_TESTS
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, required=True)
    parser.add_argument('--actual-observation', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    ARGS = parser.parse_args()
    ARGS.source_root = ARGS.source_root.resolve(strict=True)
    ARGS.output = ARGS.output.absolute()
    if ARGS.output.exists() or ARGS.output.resolve() != ARGS.output:
        raise RuntimeError('Use a fresh canonical control output directory')
    if sha(ARGS.actual_observation.read_bytes()) != ACTUAL_SHA256:
        raise RuntimeError('Actual failed-source observation changed')
    baseline = git(ARGS.source_root, 'show', BASE + ':' + RUNTIME_PATH)
    if sha(baseline) != BASE_RUNTIME_SHA256:
        raise RuntimeError('Original runtime source changed')
    ARGS.output.mkdir(parents=True)
    original = ARGS.output / 'original_runtime.py'
    original.write_bytes(baseline)
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(ARGS.source_root / 'Scripts/CI'))
    RUNTIME = load('current_shared_product_scope', ARGS.source_root / RUNTIME_PATH)
    LEGACY = load('original_twelve_product_scope', original)
    GENERATOR_TESTS = load('generator_original_assertions',
        ARGS.source_root / 'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py')
    CURRENT = RUNTIME.current_ownership
    COMPOSITION = runpy.run_path(str(ARGS.source_root / 'Scripts/CI/original_editor_hanlin_source_composition.py'))
    CURRENT_TESTS = load('canonical_current_ownership_fixture',
        ARGS.source_root / 'Scripts/CI/test_original_editor_current_hosted_ownership.py')
    suite = unittest.TestSuite([
        unittest.defaultTestLoader.loadTestsFromTestCase(ProductScopeControls),
        unittest.defaultTestLoader.loadTestsFromTestCase(GENERATOR_TESTS.PreparationControls),
    ])
    log = io.StringIO()
    started = time.time()
    result = unittest.TextTestRunner(stream=log, verbosity=2).run(suite)
    (ARGS.output / 'CONTROL_LOG.txt').write_text(log.getvalue())
    source_paths = [RUNTIME_PATH, GENERATOR_PATH, 'Scripts/CI/test_shared_host_product_scope.py',
                    'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py',
                    'Scripts/CI/original_editor_current_hosted_ownership.py',
                    'Scripts/CI/current-hosted-sdk-ownership-review.json',
                    'Scripts/CI/test_original_editor_current_hosted_ownership.py',
                    'Scripts/CI/fixtures/current-hosted-ownership/Original-Package.resolved']
    receipt = {'schema': 'otzaria.shared-host-product-scope-controls/1',
        'status': 'PASS' if result.wasSuccessful() else 'FAIL',
        'scope': 'SYNTHETIC_DISTRIBUTION_AND_SYMBOL_COMMANDS_WITH_REAL_COMMITTED_SOURCE_REVIEW_NO_NATIVE_CREDIT',
        'tests': result.testsRun, 'failures': len(result.failures), 'errors': len(result.errors),
        'skipped': len(result.skipped), 'duration_seconds': round(time.time() - started, 3),
        'source_base': BASE, 'source_sha256': {p: sha((ARGS.source_root / p).read_bytes()) for p in source_paths},
        'actual_failed_observation_sha256': ACTUAL_SHA256,
        'original_runtime_sha256': BASE_RUNTIME_SHA256,
        'original_generator_sha256': BASE_GENERATOR_SHA256,
        'legacy_host_products': list(RUNTIME.PRODUCTS),
        'current_direct_host_products': list(CURRENT.DIRECT_LINK_PRODUCTS),
        'current_implementation_modules': list(CURRENT.IMPLEMENTATION_MODULES),
        'native_commands': 0, 'network_operations': 0, 'sdk_builds': 0, 'app_builds': 0,
        'sdk_or_native_qualification': False, 'source_receipts_relabelled': False,
        'control_log_sha256': sha(log.getvalue().encode())}
    (ARGS.output / 'RESULT.json').write_text(json.dumps(receipt, indent=2, sort_keys=True) + '\n')
    print(log.getvalue())
    print(json.dumps(receipt, sort_keys=True))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
