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
import shutil
import subprocess
import sys
import time
import unittest
from unittest.mock import patch

BASE = '8247f4daf97d94a637693102ecf181d7f9da9e77'
HISTORICAL_CONTROL_BASE = 'c28c7fd6e3bd06ee8576649d3f035b0b8937f70c'
BASE_RUNTIME_SHA256 = '34403e169ff0dcff9b08cf28a85ad0013e99ce8d89e617f64aed4d20a8ea309c'
BASE_GENERATOR_SHA256 = '6610305c9591ef8fd6aa082026ef5a37196c590f54340bbec610085dd415986b'
ACTUAL_SHA256 = '8e69dba0d0dcfb769161a1f4c2aeb8aa9e970ab9b25cb529cc32b2e643db5c48'
RUNTIME_PATH = 'Scripts/CI/original_editor_shared_runtime.py'
GENERATOR_PATH = 'Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py'
HISTORICAL_SCOPE_SOURCE = 'b5aa7a9fc8ac22979f3b57491b99db0a36b437cf'
ACCEPTED_RUNTIME_SOURCE = '54365005d203732bbb3d92d309cdb4ad2ba61e6b'
ACCEPTED_RUNTIME_SHA256 = '1627bc0de7718ae9c25950ef3463b801c92ec8e24b8b5441fa8904055d5dd68e'
GENERATOR_COMPATIBILITY_EDITS = [{'after': 'small, small_identities, binding, hosted, shared, composition, current):',
  'before': 'small, small_identities, binding, hosted, shared, composition):'},
 {'after': "owner.get('shared_host_products') == current['IMPLEMENTATION_MODULES']",
  'before': "owner.get('shared_host_products') == shared['CURRENT_PRODUCTS']"},
 {'after': '    config.update({\n'
           "        current['FIELD']: copy.deepcopy(current['SELECTOR']),\n"
           "        'hosted_input_schema': hosted['INPUT_SCHEMA']",
  'before': "    config.update({\n        'hosted_input_schema': hosted['INPUT_SCHEMA']"},
 {'after': "    current['selected'](config, owner)\n    return config\n\n\ndef verify_product_binding",
  'before': '    return config\n\n\ndef verify_product_binding'},
 {'after': "        shared = module(root, 'Scripts/CI/original_editor_shared_runtime.py')\n"
           "        current = module(root, 'Scripts/CI/original_editor_current_hosted_ownership.py')\n",
  'before': "        shared = module(root, 'Scripts/CI/original_editor_shared_runtime.py')\n"},
 {'after': 'small, small_ids, binding, hosted, shared, composition, current)\n',
  'before': 'small, small_ids, binding, hosted, shared, composition)\n'}]
ARGS = RUNTIME = LEGACY = GENERATOR_TESTS = CURRENT = CURRENT_TESTS = COMPOSITION = None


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
        names = [COMPOSITION.INPUTS,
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
        self.pin = {'path': COMPOSITION.INPUTS, 'sha256': COMPOSITION.INPUT_SHA256}
        self.config, self.qualification, self.admitted = self.provider_fixture(current=True)

    def provider_fixture(self, *, current):
        if current:
            # Reuse the accepted synthetic Mach-O/Info/Logging/source fixture.
            # Its original 27-test suite is not rerun by this control runner.
            fixture = CURRENT_TESTS.Fixture(self.root)
            self.current_fixture = fixture
            files = {'Packages/HanlinAgentSDK/Synthetic.swift': 'e' * 64,
                     'AI_HLY/RetainedPrivateSource.dat': 'f' * 64}
            fixture.config['artifact_kind'] = 'private-release-asset'
            fixture.config['shared_runtime'].update(
                hanlin_revision=COMPOSITION.SDK_REVISION,
                host_source_equivalence=copy.deepcopy(self.pin))
            fixture.owner.update(hanlin_source_revision=COMPOSITION.SDK_REVISION,
                                 hanlin_package_files=copy.deepcopy(files))
            fixture.admitted['artifact_kind'] = 'private-release-asset'
            fixture.admitted['hanlin_source'] = {
                'revision': COMPOSITION.SDK_REVISION, 'files': copy.deepcopy(files)}
            fixture.admitted[CURRENT.FIELD] = CURRENT.validate_source(
                fixture.config, fixture.before, fixture.owner)
            return fixture.config, {
                'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                'shared_runtime_ownership': fixture.owner}, fixture.admitted
        products = list(CURRENT.IMPLEMENTATION_MODULES if current else RUNTIME.PRODUCTS)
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
                  'hanlin_revision': COMPOSITION.SDK_REVISION,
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
                 'hanlin_source_revision': COMPOSITION.SDK_REVISION,
                 'shared_swift_ai_sdk_revision': 'b' * 40, 'resolved_package_states': {},
                 'binary_identity': binary_identity, 'shared_module_declarations': declarations,
                 'host_module_definition_counts': {name: 1 for name in products}}
        qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                         'shared_runtime_ownership': owner}
        admitted = {'schema': 3, 'distribution_root': distribution.relative_to(self.root).as_posix(),
                    'original_package_lock_sha256': sha((provenance / 'Original-Package.resolved').read_bytes()),
                    'dynamic_frameworks': [name + '.framework' for name in binary_identity],
                    'hanlin_source': {'revision': COMPOSITION.SDK_REVISION,
                                      'files': copy.deepcopy(source_files)},
                    'producer_kind': config['producer_kind']}
        if current:
            admitted['artifact_kind'] = 'private-release-asset'
        return config, qualification, admitted

    def admit(self, config=None, qualification=None, admitted=None):
        config, qualification, admitted = (self.config if config is None else config,
            self.qualification if qualification is None else qualification,
            self.admitted if admitted is None else admitted)
        # The old Clang closure checker has separate retained tests; this
        # explicit double isolates selection/declarations from native inputs.
        with patch.object(RUNTIME, 'read_clang_imports', return_value=config['shared_runtime']['clang_roots']):
            proof = RUNTIME.validate_provider(self.root, config, qualification, admitted)
        return {**admitted, 'shared_runtime': proof}

    def app_fixture(self, admitted):
        if CURRENT.FIELD in admitted['shared_runtime']:
            fixture = self.current_fixture
            app, evidence = fixture.app, fixture.evidence
            unrelated = app / 'Frameworks/Unrelated.framework'
            unrelated.mkdir()
            (unrelated / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Unrelated'}))
            (unrelated / 'Unrelated').write_bytes(b'SYNTHETIC UNRELATED IMAGE ONLY')
            self.symbols = fixture.symbols
            self.symbols['Unrelated.framework'] = set()
            self.symbols[RUNTIME.EDITOR + '.framework'] = {
                '_$s' + str(len(name)) + name + 'SyntheticDefinition'
                for name in admitted['shared_runtime']['implementation_modules']}
            self.symbols[RUNTIME.EDITOR + '.framework'].add('_cmark_synthetic_definition')
            self.command_count = 0
            def command(argv, **kwargs):
                self.command_count += 1
                return fixture.command(argv, **kwargs)
            return app, evidence, command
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
        self.assertEqual(len(admitted['shared_runtime']['host_products']), 12)
        self.assertEqual(admitted['shared_runtime']['implementation_modules'], CURRENT.IMPLEMENTATION_MODULES)
        self.assertEqual(len(admitted['shared_runtime']['implementation_modules']), 13)
        mixed = copy.deepcopy(admitted)
        mixed['shared_runtime']['host_products'] = list(CURRENT.IMPLEMENTATION_MODULES)
        with self.assertRaisesRegex(RuntimeError, 'link or implementation contract'):
            CURRENT.app_contract(mixed)
        self.assertEqual(admitted['shared_runtime']['ownership'], before['shared_runtime_ownership'])
        self.assertEqual(self.qualification, before)
        self.assertIn('AI_HLY/RetainedPrivateSource.dat', admitted['shared_runtime']['ownership']['hanlin_package_files'])

    def test_legacy_provider_preserves_twelve_product_shape(self):
        config, qualification, admitted = self.provider_fixture(current=False)
        value = self.admit(config, qualification, admitted)['shared_runtime']
        with patch.object(LEGACY, 'read_clang_imports', return_value=config['shared_runtime']['clang_roots']):
            original = LEGACY.validate_provider(self.root, config, qualification, admitted)
        self.assertEqual(value, original)
        self.assertNotIn('host_product_scope', value)

    def test_current_contract_cannot_downgrade_to_twelve(self):
        self.config['shared_runtime']['host_products'] = list(RUNTIME.PRODUCTS)
        with self.assertRaisesRegex(RuntimeError, 'exact shared implementation contract'):
            self.admit()

    def test_thirteen_products_cannot_borrow_local_or_wrong_transport_identity(self):
        for field, value in [('producer_kind', 'local-mac'), ('hosted_input_schema', None)]:
            with self.subTest(field=field):
                config = copy.deepcopy(self.config)
                config[field] = value
                with self.assertRaisesRegex(RuntimeError, 'ownership selector'):
                    self.admit(config=config)
        # The unchanged hosted configuration gate owns transport admission.
        config = GENERATOR_TESTS.MetadataFixture('debug-simulator').proposal()
        GENERATOR_TESTS.HOSTED['validate_configuration'](config)
        config['artifact_kind'] = 'actions-artifact'
        with self.assertRaises(RuntimeError):
            GENERATOR_TESTS.HOSTED['validate_configuration'](config)

    def test_current_products_require_exact_pin_and_revision(self):
        for change in ('missing-selector', 'wrong-selector', 'wrong-pin',
                       'wrong-revision', 'extra-product', 'reordered'):
            with self.subTest(change=change):
                config = copy.deepcopy(self.config)
                shared = config['shared_runtime']
                if change == 'missing-selector': config.pop(CURRENT.FIELD)
                if change == 'wrong-selector': config[CURRENT.FIELD]['source_review_sha256'] = '0' * 64
                if change == 'wrong-pin': shared['host_source_equivalence']['sha256'] = '0' * 64
                if change == 'wrong-revision': shared['hanlin_revision'] = '0' * 40
                if change == 'extra-product': shared['host_products'].append('Unreviewed')
                if change == 'reordered': shared['host_products'].reverse()
                with self.assertRaises(RuntimeError):
                    self.admit(config=config)
        # A missing composition pin is refused by the original full Host source
        # gate when a four-package Host tries the historical three-package route.
        config = copy.deepcopy(self.config)
        config['shared_runtime'].pop('host_source_equivalence')
        admitted = self.admit(config=config)
        mixed_source = {'sha': COMPOSITION.SDK_REVISION,
            'git_blobs': {'Packages/HanlinMiniAppsBridge/Synthetic.swift': 'e' * 40}}
        with self.assertRaisesRegex(RuntimeError, 'memberships differ'):
            COMPOSITION.verify_source_composition(self.root, admitted['shared_runtime'], mixed_source)

    def test_current_source_review_working_bytes_must_remain_committed_and_exact(self):
        path = self.root / COMPOSITION.INPUTS
        raw = path.read_bytes()
        path.write_bytes(raw + b' ')
        with self.assertRaisesRegex(RuntimeError, 'review bytes differ'):
            self.admit()
        git(self.root, 'add', '--', COMPOSITION.INPUTS)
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
        with self.assertRaisesRegex(RuntimeError, 'wrong or duplicate module provider'):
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
        (evidence / 'shared-app-ownership.json').write_bytes(json.dumps(previous).encode())
        with self.assertRaisesRegex(RuntimeError, 'cannot be reused for another admission or profile'):
            RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)

    def test_resolved_admission_cannot_drop_scope_or_original_owner_product(self):
        original = self.admit()
        for field in ('scope', 'owner', 'review', 'implementation', 'direct-links'):
            with self.subTest(field=field):
                admitted = copy.deepcopy(original)
                shared = admitted['shared_runtime']
                if field == 'scope': shared.pop(CURRENT.FIELD)
                if field == 'owner': shared['ownership']['shared_host_products'] = list(RUNTIME.PRODUCTS)
                if field == 'review': shared[CURRENT.FIELD]['source_review_sha256'] = '0' * 64
                if field == 'implementation': shared['implementation_modules'] = list(RUNTIME.PRODUCTS)
                if field == 'direct-links': shared['host_products'] = list(CURRENT.IMPLEMENTATION_MODULES)
                with self.assertRaises(RuntimeError):
                    CURRENT.app_contract(admitted)

    def test_legacy_after_ui_preserves_original_receipt_shape_and_reuse(self):
        config, qualification, base = self.provider_fixture(current=False)
        admitted = self.admit(config, qualification, base)
        app, evidence, command = self.app_fixture(admitted)
        old = LEGACY.verify_app_ownership(self.root, admitted, app, evidence, command)
        after = RUNTIME.verify_app_ownership(self.root, admitted, app, evidence, command, after_ui=True)
        self.assertNotIn('host_product_scope', after)
        self.assertEqual(after['producer'], old['producer'])

    def test_generator_preserves_all_three_original_thirteen_product_facts(self):
        for variant in GENERATOR_TESTS.GEN.FILENAMES:
            with self.subTest(variant=variant):
                fixture = GENERATOR_TESTS.MetadataFixture(variant)
                before = copy.deepcopy(fixture.values)
                config = fixture.proposal()
                self.assertEqual(config['shared_runtime']['host_products'], CURRENT.IMPLEMENTATION_MODULES)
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
        self.assertEqual(sha((ARGS.source_root / RUNTIME_PATH).read_bytes()), ACCEPTED_RUNTIME_SHA256)
        self.assertEqual(sha(git(ARGS.source_root, 'show', ACCEPTED_RUNTIME_SOURCE + ':' + RUNTIME_PATH)),
                         ACCEPTED_RUNTIME_SHA256)
        current = git(ARGS.source_root, 'show', HISTORICAL_SCOPE_SOURCE + ':' + RUNTIME_PATH).decode()
        added_import = ('from original_editor_hanlin_source_composition import (\n'
            '    read_source_review, verify_source_composition,\n'
            '    INPUTS as CURRENT_SOURCE_INPUTS, INPUT_SHA256 as CURRENT_SOURCE_SHA256,\n'
            '    SDK_REVISION as CURRENT_HANLIN_REVISION,\n)')
        current = current.replace(added_import,
            'from original_editor_hanlin_source_composition import read_source_review, verify_source_composition', 1)
        current = current.replace("CURRENT_PRODUCTS = ['AI_Hanlin', *PRODUCTS]\n", '', 1)
        start = current.index('def selected_host_products(')
        end = current.index('def validate_provider(', start)
        current = current[:start] + current[end:]
        current = current.replace('    products, product_scope = selected_host_products(root, config)\n', '', 1)
        current = current.replace("shared.get('host_products') == products", "shared.get('host_products') == PRODUCTS", 1)
        current = current.replace("owner.get('shared_host_products') == products", "owner.get('shared_host_products') == PRODUCTS", 1)
        current = current.replace('    for module in products:\n', '    for module in PRODUCTS:\n', 1)
        current = current.replace("            **({'host_product_scope': product_scope} if product_scope is not None else {}),\n", '', 1)
        current = current.replace("'host_products': products,", "'host_products': PRODUCTS,", 1)
        current = current.replace('    products, product_scope = selected_host_products(root, admitted, admitted=True)\n', '', 1)
        current = current.replace("                and (product_scope is None or previous.get('host_product_scope') == product_scope)\n", '', 1)
        current = current.replace("namespaces = ['_$s' + str(len(m)) + m for m in products]",
                                  "namespaces = ['_$s' + str(len(m)) + m for m in PRODUCTS]", 1)
        current = current.replace("              **({'host_product_scope': product_scope} if product_scope is not None else {}),\n", '', 1)
        self.assertEqual(sha(current.encode()), BASE_RUNTIME_SHA256)
        generator = (ARGS.source_root / GENERATOR_PATH).read_text()
        for edit in reversed(GENERATOR_COMPATIBILITY_EDITS):
            self.assertEqual(generator.count(edit['after']), 1)
            generator = generator.replace(edit['after'], edit['before'], 1)
        historical_generator = git(ARGS.source_root, 'show', HISTORICAL_SCOPE_SOURCE + ':' + GENERATOR_PATH)
        self.assertEqual(generator.encode(), historical_generator)
        generator = generator.encode().replace(
            b"owner.get('shared_host_products') == shared['CURRENT_PRODUCTS']",
            b"owner.get('shared_host_products') == shared['PRODUCTS']", 1)
        self.assertEqual(sha(generator), BASE_GENERATOR_SHA256)


def main():
    global ARGS, RUNTIME, LEGACY, GENERATOR_TESTS, CURRENT, CURRENT_TESTS, COMPOSITION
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
    if sha(git(ARGS.source_root, 'show', BASE + ':' + GENERATOR_PATH)) != BASE_GENERATOR_SHA256:
        raise RuntimeError('Original generator source changed')
    ARGS.output.mkdir(parents=True)
    original = ARGS.output / 'original_runtime.py'
    original.write_bytes(baseline)
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(ARGS.source_root / 'Scripts/CI'))
    RUNTIME = load('current_shared_product_scope', ARGS.source_root / RUNTIME_PATH)
    CURRENT = load('reviewed_current_ownership', ARGS.source_root / 'Scripts/CI/original_editor_current_hosted_ownership.py')
    COMPOSITION = load('original_source_composition', ARGS.source_root / 'Scripts/CI/original_editor_hanlin_source_composition.py')
    CURRENT_TESTS = load('accepted_current_ownership_fixture', ARGS.source_root / 'Scripts/CI/test_original_editor_current_hosted_ownership.py')
    LEGACY = load('original_twelve_product_scope', original)
    GENERATOR_TESTS = load('generator_original_assertions',
        ARGS.source_root / 'Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py')
    suite = unittest.TestSuite([
        unittest.defaultTestLoader.loadTestsFromTestCase(ProductScopeControls),
        unittest.defaultTestLoader.loadTestsFromTestCase(GENERATOR_TESTS.PreparationControls),
    ])
    log = io.StringIO()
    started = time.time()
    result = unittest.TextTestRunner(stream=log, verbosity=2).run(suite)
    (ARGS.output / 'CONTROL_LOG.txt').write_bytes(log.getvalue().encode())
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
        'direct_host_link_products': list(RUNTIME.PRODUCTS),
        'sdk_implementation_modules': list(CURRENT.IMPLEMENTATION_MODULES),
        'historical_scope_source': HISTORICAL_SCOPE_SOURCE,
        'retained_historical_control_base': HISTORICAL_CONTROL_BASE,
        'accepted_runtime_source': ACCEPTED_RUNTIME_SOURCE,
        'accepted_runtime_sha256': ACCEPTED_RUNTIME_SHA256,
        'native_commands': 0, 'network_operations': 0, 'sdk_builds': 0, 'app_builds': 0,
        'sdk_or_native_qualification': False, 'source_receipts_relabelled': False,
        'control_log_sha256': sha(log.getvalue().encode())}
    (ARGS.output / 'RESULT.json').write_bytes((json.dumps(receipt, indent=2, sort_keys=True) + '\n').encode())
    print(log.getvalue())
    print(json.dumps(receipt, sort_keys=True))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    raise SystemExit(main())
