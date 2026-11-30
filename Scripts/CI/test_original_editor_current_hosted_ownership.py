#!/usr/bin/env python3
"""Portable, synthetic ownership controls; no SDK, native, UI or release credit."""
import copy
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import shutil
import struct
import tempfile
import unittest
from unittest.mock import patch

import original_editor_current_hosted_ownership as current
import original_editor_hosted_admission as hosted
import original_editor_shared_runtime as shared

HERE = Path(__file__).resolve().parent
LEGACY = runpy.run_path(str(HERE / 'test-original-editor-hosted-admission.py'))
LOCK = HERE / 'fixtures/current-hosted-ownership/Original-Package.resolved'


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(value if isinstance(value, bytes) else value.encode())


def image(name, extra=()):
    commands = []
    for code, value in [(0xD, '@rpath/' + name + '.framework/' + name), *extra]:
        encoded = value.encode() + b'\0'
        length = (24 + len(encoded) + 7) // 8 * 8
        commands.append(struct.pack('<6I', code, length, 24, 0, 0, 0)
                        + encoded + b'\0' * (length - 24 - len(encoded)))
    body = b''.join(commands)
    return struct.pack('<8I', 0xFEEDFACF, 0x100000C, 0, 6, len(commands), len(body), 0, 0) + body


def definition(module, suffix='ControlFixture'):
    return '_$s' + str(len(module)) + module + suffix


class Fixture:
    def __init__(self, root):
        self.root = root.resolve()
        self.distribution = self.root / 'distribution'
        self.app = self.root / 'products/Synthetic.app'
        self.evidence = self.root / 'evidence'
        self.evidence.mkdir(parents=True)
        self.identity = {'source_sha': current.REVIEW['sdk_source_sha'], 'run_id': '101', 'run_attempt': '1'}
        self.config = {**self.identity, 'run_id': 101, 'run_attempt': 1,
            'source_tree': current.REVIEW['sdk_source_tree'], 'producer_kind': 'github-actions',
            'repository': 'davidpovarsky/anytype-swift', 'hosted_input_schema': hosted.INPUT_SCHEMA,
            current.FIELD: copy.deepcopy(current.SELECTOR),
            'shared_runtime': {'kind': 'original-shared-implementations/1',
                'host_products': list(current.IMPLEMENTATION_MODULES),
                'host_pod_versions': {name: row[1] for name, row in shared.PODS.items()},
                'hanlin_revision': '4' * 40, 'swift_ai_revision': '5' * 40,
                'clang_manifest_sha256': '6' * 64, 'clang_roots': {'synthetic_unrelated_clang_boundary': True}}}
        self.before = {'head_sha': current.REVIEW['sdk_source_sha'],
                       'source_inputs': copy.deepcopy(current.REVIEW['required_source_inputs'])}
        install = '@rpath/' + current.LOGGING_OWNER + '.framework/' + current.LOGGING_OWNER
        for name, identifier in {**current.IDENTIFIERS, shared.RUNTIME: 'synthetic.shared.runtime'}.items():
            directory = self.distribution / 'Frameworks' / (name + '.framework')
            edges = [(0xC, install)] if name in ('Logger', 'AnytypeOriginalEditor') else []
            save(directory / name, image(name, edges))
            save(directory / 'Info.plist', plistlib.dumps({'CFBundleIdentifier': identifier,
                'CFBundleExecutable': name, 'CFBundlePackageType': 'FMWK'}))
        lock = LOCK.read_bytes()
        assert hashlib.sha256(lock).hexdigest() == current.REVIEW['original_package_lock']['sha256']
        save(self.distribution / 'SourceProvenance/Original-Package.resolved', lock)
        declarations = {}
        for module in [*current.IMPLEMENTATION_MODULES, 'Logging']:
            path = self.distribution / 'Modules' / (module + '.swiftmodule') / 'arm64-apple-ios-simulator.swiftmodule'
            save(path, 'SYNTHETIC DECLARATION ONLY: ' + module)
            declarations[module] = {path.name: current.digest(path)}
        topology = current.observe_images(self.distribution)
        profile = {'schema': current.REVIEW['logging_profile_schema'],
            'status': 'OBSERVED_PINNED_CURRENT_HOSTED_LOGGING_PRODUCT',
            'dependency_module_owners': copy.deepcopy(current.REVIEW['dependency_module_owners']),
            'package': copy.deepcopy(current.REVIEW['swift_log_package']),
            'original_package_lock_sha256': current.REVIEW['original_package_lock']['sha256'],
            'logger_manifest_sha256': current.REVIEW['logger_manifest_sha256'],
            'existing_seal_sha256': current.REVIEW['required_source_inputs'][
                'Tools/OriginalEditor/HostedSDK/logging-resource-seal-observation.json']['sha256'],
            'binary_identity': topology, 'required_load_edges': current.validate_topology(topology),
            'acceptance_granted': False}
        self.owner = {'status': 'PASS_OBSERVED_SINGLE_SHARED_IMPLEMENTATIONS', 'producer': self.identity,
            'stageb_qualified': False, 'host_semantic_equality_required': True,
            'shared_host_products': list(current.IMPLEMENTATION_MODULES),
            'shared_dependency_module_owners': copy.deepcopy(current.REVIEW['dependency_module_owners']),
            'host_module_definition_counts': {module: 1 for module in declarations},
            'definition_count': len(declarations) + len(shared.PODS), 'shared_module_declarations': declarations,
            'original_package_lock_sha256': profile['original_package_lock_sha256'],
            'hanlin_package_files': {'synthetic': '7' * 64}, 'hanlin_source_revision': '4' * 40,
            'shared_swift_ai_sdk_revision': '5' * 40,
            'resolved_package_states': {pin['identity']: pin['state'] for pin in json.loads(lock)['pins']},
            'binary_identity': {name: {'path': row['path'], 'sha256': row['sha256']} for name, row in topology.items()},
            current.PROFILE_FIELD: profile}
        runtime = self.distribution / 'Frameworks' / (shared.RUNTIME + '.framework') / shared.RUNTIME
        self.owner['binary_identity'][shared.RUNTIME] = {'path': runtime.relative_to(self.distribution).as_posix(),
                                                        'sha256': current.digest(runtime)}
        self.admitted = {**self.identity, 'producer_kind': 'github-actions', 'admission_sha256': '8' * 64,
            'distribution_root': 'distribution', 'dynamic_frameworks': [name + '.framework' for name in self.owner['binary_identity']],
            'original_package_lock_sha256': profile['original_package_lock_sha256'],
            'hanlin_source': {'revision': '4' * 40, 'files': {'synthetic': '7' * 64}},
            current.FIELD: current.validate_source(self.config, self.before, self.owner)}
        self.admitted['shared_runtime'] = {'ownership': self.owner, 'host_products': list(shared.PRODUCTS),
            'implementation_modules': list(current.IMPLEMENTATION_MODULES),
            current.FIELD: current.distribution_proof(self.config, self.owner, self.admitted, self.distribution)}
        shutil.copytree(self.distribution / 'Frameworks', self.app / 'Frameworks')
        save(self.app / 'Info.plist', plistlib.dumps({'CFBundleExecutable': 'Synthetic'}))
        save(self.app / 'Synthetic', b'SYNTHETIC APP, NOT EXECUTABLE')
        self.symbols = {'Synthetic.app': set(), shared.EDITOR + '.framework':
            {definition(module) for module in current.IMPLEMENTATION_MODULES}, 'Logger.framework': set(),
            current.LOGGING_OWNER + '.framework': {definition('Logging')}, shared.RUNTIME + '.framework': set()}
        for pod in shared.PODS:
            save(self.app.parent / ('lib' + pod + '.a'), 'SYNTHETIC POD ARCHIVE ' + pod)
            self.symbols[shared.RUNTIME + '.framework'].add('_FIRControl' + pod)
        self.calls = []

    def command(self, argv, **kwargs):
        self.calls.append((list(argv), kwargs['label']))
        assert argv[:2] == ['xcrun', 'nm'], 'A control must not launch a native tool'
        binary = Path(argv[-1])
        if binary.suffix == '.a':
            return '00000000 (__DATA,__data) external _FIRControl' + binary.stem[3:] + '\n'
        name = binary.parent.name if binary.parent.suffix == '.framework' else self.app.name
        return '\n'.join(sorted(self.symbols[name])) + '\n'

    def app_verify(self, *, after_ui=False):
        return shared.verify_app_ownership(self.root, self.admitted, self.app, self.evidence,
                                           self.command, after_ui=after_ui)


class CurrentOwnershipControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.fixture = Fixture(Path(temporary.name))

    def test_current_distribution_requires_actual_files_but_returns_twelve_direct_links(self):
        f = self.fixture
        qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                         'shared_runtime_ownership': f.owner}
        with patch.object(shared, 'read_clang_imports', return_value=f.config['shared_runtime']['clang_roots']) as clang:
            result = shared.validate_provider(f.root, f.config, qualification, f.admitted)
        self.assertEqual(result['host_products'], shared.PRODUCTS)
        self.assertEqual(len(result['host_products']), 12)
        self.assertEqual(len(result['implementation_modules']), 13)
        self.assertEqual(result['implementation_modules'][0], 'AI_Hanlin')
        self.assertFalse(result['native_stageb_qualified'])
        clang.assert_called_once()

    def test_current_selector_never_falls_back_to_historical(self):
        for key, value in [(current.FIELD, None), ('source_sha', '1' * 40), ('source_tree', '2' * 40),
                           ('run_attempt', 2), ('run_attempt', True), ('producer_kind', 'local-mac')]:
            with self.subTest(key=key, value=value):
                config = copy.deepcopy(self.fixture.config)
                config[key] = value
                with self.assertRaises(RuntimeError):
                    current.selected(config, self.fixture.owner)
        wrong = copy.deepcopy(self.fixture.config)
        wrong[current.FIELD]['source_review_sha256'] = '0' * 64
        with self.assertRaises(RuntimeError):
            current.selected(wrong)
        with self.assertRaises(RuntimeError):
            current.selected({'source_sha': '1' * 40}, self.fixture.owner)

    def test_review_is_source_only_and_historical_default_remains_available(self):
        self.assertEqual(current.REVIEW['historical_default_unchanged'], {'Logging': 'Logger'})
        for key in ('sdk_acceptance_granted', 'host_acceptance_granted', 'native_acceptance_granted'):
            self.assertIs(current.REVIEW[key], False)
        self.assertFalse(current.selected({'source_sha': '1' * 40}, {}))
        self.assertIsNone(current.validate_source({'source_sha': '1' * 40}, {}, {}))

    def test_every_reviewed_source_record_requires_exact_bytes_blob_and_hash(self):
        f = self.fixture
        for name in current.REVIEW['required_source_inputs']:
            for field in ('bytes', 'git_blob', 'sha256'):
                with self.subTest(name=name, field=field):
                    before = copy.deepcopy(f.before)
                    before['source_inputs'][name][field] = 0 if field == 'bytes' else '0' * len(before['source_inputs'][name][field])
                    with self.assertRaisesRegex(RuntimeError, 'source input differs'):
                        current.validate_source(f.config, before, f.owner)
        before = copy.deepcopy(f.before)
        before['source_inputs'].pop('Tools/OriginalEditor/SharedRuntime/verify_framework_ownership.py')
        with self.assertRaises(RuntimeError):
            current.validate_source(f.config, before, f.owner)

    def test_current_profile_rejects_foreign_source_dependency_or_acceptance(self):
        mutations = [lambda p: p.update(schema='unknown'), lambda p: p.update(acceptance_granted=True),
            lambda p: p.update(existing_seal_sha256='0' * 64), lambda p: p.update(logger_manifest_sha256='0' * 64),
            lambda p: p.update(original_package_lock_sha256='0' * 64),
            lambda p: p['package']['state'].update(revision='0' * 40),
            lambda p: p.update(dependency_module_owners={'Logging': 'Logger'})]
        for mutation in mutations:
            owner = copy.deepcopy(self.fixture.owner)
            mutation(owner[current.PROFILE_FIELD])
            with self.subTest(mutation=mutation), self.assertRaises(RuntimeError):
                current.validate_profile(owner, self.fixture.identity)

    def test_current_profile_requires_all_fourteen_declaration_and_implementation_pairs(self):
        for module in ('AI_Hanlin', 'Logging'):
            for kind in ('host_module_definition_counts', 'shared_module_declarations'):
                with self.subTest(module=module, kind=kind):
                    owner = copy.deepcopy(self.fixture.owner)
                    owner[kind].pop(module)
                    with self.assertRaises(RuntimeError):
                        current.validate_profile(owner, self.fixture.identity)
            owner = copy.deepcopy(self.fixture.owner)
            owner['host_module_definition_counts'][module] = True
            with self.assertRaises(RuntimeError):
                current.validate_profile(owner, self.fixture.identity)
        owner = copy.deepcopy(self.fixture.owner)
        owner['shared_host_products'] = list(shared.PRODUCTS)
        with self.assertRaises(RuntimeError):
            current.validate_profile(owner, self.fixture.identity)

    def test_topology_requires_strong_unique_exact_load_edges_and_install_names(self):
        for consumer in ('Logger', 'AnytypeOriginalEditor'):
            for change in ('weak', 'missing', 'duplicate', 'foreign'):
                owner = copy.deepcopy(self.fixture.owner)
                commands = owner[current.PROFILE_FIELD]['binary_identity'][consumer]['dylib_commands']
                if change == 'weak':
                    commands[-1]['command'] = 0x80000018
                elif change == 'missing':
                    commands.pop()
                elif change == 'duplicate':
                    commands.append(copy.deepcopy(commands[-1]))
                else:
                    commands[-1]['name'] = '@rpath/Foreign.framework/Foreign'
                with self.subTest(consumer=consumer, change=change), self.assertRaises(RuntimeError):
                    current.validate_profile(owner, self.fixture.identity)
        owner = copy.deepcopy(self.fixture.owner)
        owner[current.PROFILE_FIELD]['binary_identity'][current.LOGGING_OWNER]['dylib_commands'][0]['name'] = '@rpath/Logger.framework/Logger'
        with self.assertRaises(RuntimeError):
            current.validate_profile(owner, self.fixture.identity)

    def test_topology_cannot_detach_from_original_scanned_binary(self):
        owner = copy.deepcopy(self.fixture.owner)
        owner['binary_identity'][current.LOGGING_OWNER]['sha256'] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'detached'):
            current.validate_profile(owner, self.fixture.identity)

    def test_actual_distribution_bytes_and_info_are_rechecked(self):
        f = self.fixture
        path = f.distribution / 'Frameworks/Logger.framework/Logger'
        original = path.read_bytes()
        path.write_bytes(original + b'changed')
        with self.assertRaisesRegex(RuntimeError, 'Actual current distribution differs'):
            current.distribution_proof(f.config, f.owner, f.admitted, f.distribution)
        path.write_bytes(original)
        info = f.distribution / 'Frameworks/Logger.framework/Info.plist'
        value = plistlib.loads(info.read_bytes())
        value['CFBundleIdentifier'] = 'foreign.Logger'
        info.write_bytes(plistlib.dumps(value))
        with self.assertRaisesRegex(RuntimeError, 'Info differs'):
            current.distribution_proof(f.config, f.owner, f.admitted, f.distribution)

    def test_actual_lock_and_source_binding_cannot_be_substituted(self):
        f = self.fixture
        changed = copy.deepcopy(f.admitted)
        changed[current.FIELD]['producer_identity']['run_id'] = '102'
        with self.assertRaisesRegex(RuntimeError, 'source binding'):
            current.distribution_proof(f.config, f.owner, changed, f.distribution)
        path = f.distribution / 'SourceProvenance/Original-Package.resolved'
        path.write_bytes(path.read_bytes() + b' ')
        with self.assertRaisesRegex(RuntimeError, 'package lock differs'):
            current.distribution_proof(f.config, f.owner, f.admitted, f.distribution)

    def test_source_module_declarations_cannot_be_omitted_or_changed(self):
        f = self.fixture
        qualification = {'strict_dependency_resolution': 'PASS_EXACT_COMMITTED_LOCK_UNCHANGED',
                         'shared_runtime_ownership': f.owner}
        path = next((f.distribution / 'Modules/AI_Hanlin.swiftmodule').iterdir())
        path.write_bytes(b'wrong declaration')
        with self.assertRaisesRegex(RuntimeError, 'declaration/implementation pair differs: AI_Hanlin'):
            shared.validate_provider(f.root, f.config, qualification, f.admitted)

    def test_synthetic_app_control_and_after_ui_reuse_execute_no_native_tools(self):
        f = self.fixture
        before = f.app_verify()
        count = len(f.calls)
        after = f.app_verify(after_ui=True)
        self.assertEqual(len(f.calls), count)
        self.assertEqual(after[current.FIELD], before[current.FIELD])
        self.assertEqual(len(before[current.FIELD]['module_definition_counts']), 14)
        self.assertFalse(before[current.FIELD]['app_acceptance_granted'])
        self.assertFalse(before['stageb_qualified'])

    def test_thirteen_implementation_modules_must_not_replace_twelve_direct_links(self):
        f = self.fixture
        f.admitted['shared_runtime']['host_products'] = list(current.IMPLEMENTATION_MODULES)
        with self.assertRaisesRegex(RuntimeError, 'link or implementation contract'):
            f.app_verify()
        self.assertEqual(f.calls, [])

    def test_missing_ai_hanlin_and_logging_are_rejected(self):
        for module, image_name in [('AI_Hanlin', shared.EDITOR + '.framework'),
                                    ('Logging', current.LOGGING_OWNER + '.framework')]:
            values = self.fixture.symbols[image_name]
            symbol = definition(module)
            values.remove(symbol)
            with self.subTest(module=module), self.assertRaises(RuntimeError):
                self.fixture.app_verify()
            values.add(symbol)

    def test_duplicate_ai_hanlin_and_logging_are_rejected(self):
        for module in ('AI_Hanlin', 'Logging'):
            self.fixture.symbols['Synthetic.app'] = {definition(module)}
            with self.subTest(module=module), self.assertRaisesRegex(RuntimeError, 'wrong or duplicate'):
                self.fixture.app_verify()
        self.fixture.symbols['Synthetic.app'].clear()

    def test_union_detects_new_foreign_module_definition_absent_from_expected_owner(self):
        for module in ('AI_Hanlin', 'Logging'):
            self.fixture.symbols['Synthetic.app'] = {definition(module, 'OnlyInWrongImage')}
            with self.subTest(module=module), self.assertRaisesRegex(RuntimeError, 'wrong or duplicate'):
                self.fixture.app_verify()

    def test_actual_app_weak_link_or_wrong_info_is_rejected_before_symbol_credit(self):
        f = self.fixture
        binary = f.app / 'Frameworks/Logger.framework/Logger'
        original = binary.read_bytes()
        install = '@rpath/' + current.LOGGING_OWNER + '.framework/' + current.LOGGING_OWNER
        binary.write_bytes(image('Logger', [(0x80000018, install)]))
        with self.assertRaisesRegex(RuntimeError, 'strongly load'):
            f.app_verify()
        binary.write_bytes(original)
        info_path = f.app / 'Frameworks/Logger.framework/Info.plist'
        info = plistlib.loads(info_path.read_bytes())
        info['CFBundleIdentifier'] = 'foreign.Logger'
        info_path.write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(RuntimeError, 'Info differs'):
            f.app_verify()

    def test_alias_and_escaping_binary_paths_are_rejected(self):
        f = self.fixture
        target = f.app / 'Frameworks/Logger.framework/Logger'
        outside = f.root / 'outside'
        outside.write_bytes(target.read_bytes())
        target.unlink()
        target.symlink_to(outside)
        with self.assertRaisesRegex(RuntimeError, 'aliased|escaping'):
            f.app_verify()

    def test_after_ui_proof_cannot_move_to_another_admission_or_profile(self):
        f = self.fixture
        f.app_verify()
        f.admitted['admission_sha256'] = '9' * 64
        with self.assertRaisesRegex(RuntimeError, 'another admission or profile'):
            f.app_verify(after_ui=True)

    def test_after_ui_proof_requires_current_metadata_and_entire_binary_closure(self):
        f = self.fixture
        f.app_verify()
        info_path = f.app / 'Frameworks/Logger.framework/Info.plist'
        original = info_path.read_bytes()
        info = plistlib.loads(original)
        info['syntheticChangedDuringUI'] = True
        info_path.write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(RuntimeError, 'changed during UI'):
            f.app_verify(after_ui=True)
        info_path.write_bytes(original)
        (f.app / 'Synthetic').write_bytes(b'changed app image')
        with self.assertRaisesRegex(RuntimeError, 'image closure changed'):
            f.app_verify(after_ui=True)

    def test_after_ui_missing_current_proof_and_foreign_source_are_rejected(self):
        f = self.fixture
        before = f.app_verify()
        path = f.evidence / 'shared-app-ownership.json'
        for change in ('missing', 'source', 'image', 'count'):
            value = copy.deepcopy(before)
            if change == 'missing':
                value.pop(current.FIELD)
            elif change == 'source':
                value[current.FIELD]['binding']['producer_identity']['source_sha'] = '0' * 40
            elif change == 'image':
                value[current.FIELD]['image_topology']['Logger']['sha256'] = '0' * 64
            else:
                value[current.FIELD]['module_definition_counts'].pop('Logging')
            path.write_text(json.dumps(value))
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                f.app_verify(after_ui=True)

    def test_historical_app_and_after_ui_keep_the_original_route(self):
        f = self.fixture
        f.admitted['source_sha'] = '1' * 40
        f.admitted.pop(current.FIELD)
        f.admitted['shared_runtime'].pop(current.FIELD)
        f.admitted['shared_runtime'].pop('implementation_modules')
        f.owner.pop(current.PROFILE_FIELD)
        before = f.app_verify()
        after = f.app_verify(after_ui=True)
        self.assertNotIn(current.FIELD, before)
        self.assertNotIn(current.FIELD, after)

    def test_bounded_macho_parser_rejects_malformed_or_wrong_architecture(self):
        valid = bytearray(image('Logger'))
        mutations = [valid[:20], valid + b'extra']
        for offset, value in [(4, 7), (12, 2), (16, 0), (20, 2 * 1024**2 + 1), (36, 7), (40, 8)]:
            malformed = bytearray(valid)
            struct.pack_into('<I', malformed, offset, value)
            mutations.append(malformed)
        for malformed in mutations:
            with self.subTest(size=len(malformed)), self.assertRaises(RuntimeError):
                current.parse_dylib_commands(malformed)


class CurrentHostedRouteControls(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name).resolve()
        self.fixture = LEGACY['Fixture'](root / 'hosted')
        self.owner_fixture = Fixture(root / 'ownership')
        f, owner = self.fixture, self.owner_fixture
        # Preserve the original full source/native fixture, replacing only its
        # deliberately synthetic current source identity and adding the profile.
        old = f.source
        def replace(value):
            if isinstance(value, dict):
                return {key: replace(item) for key, item in value.items()}
            if isinstance(value, list):
                return [replace(item) for item in value]
            return current.REVIEW['sdk_source_sha'] if value == old else value
        for name in ('config', 'before', 'original', 'qualification', 'packet', 'observed'):
            setattr(f, name, replace(getattr(f, name)))
        f.config.update(source_tree=current.REVIEW['sdk_source_tree'],
                        **{current.FIELD: copy.deepcopy(current.SELECTOR)})
        f.packet['source_tree'] = current.REVIEW['sdk_source_tree']
        f.before['source_inputs'].update(copy.deepcopy(current.REVIEW['required_source_inputs']))
        f.qualification['shared_runtime_ownership'] = copy.deepcopy(owner.owner)
        f.observed['job']['steps'].append({'name': current.REVIEW['required_debug_control_step'],
                                          'status': 'completed', 'conclusion': 'success'})

    def source(self):
        f = self.fixture
        return hosted.validate_source_qualification(f.config, f.qualification, f.before, f.before,
                                                    f.original, LEGACY['SDK'])

    def test_original_source_native_and_resource_checks_accept_only_with_current_profile(self):
        self.source()
        self.fixture.qualification['shared_runtime_ownership'].pop(current.PROFILE_FIELD)
        with self.assertRaisesRegex(RuntimeError, 'source profile differs'):
            self.source()

    def test_current_profile_does_not_bypass_original_native_or_resource_gates(self):
        original = copy.deepcopy(self.fixture.qualification)
        for change in ('native', 'framework', 'resources'):
            self.fixture.qualification = copy.deepcopy(original)
            if change == 'native':
                self.fixture.qualification['heart']['native_receipts_modified'] = True
            elif change == 'framework':
                self.fixture.qualification['external_consumer_build'] = 'FAIL'
            else:
                self.fixture.qualification['verified_runtime_observations'].pop()
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                self.source()

    def test_current_workflow_control_step_must_be_actual_unique_success(self):
        f = self.fixture
        hosted.validate_producer_metadata(f.config, f.packet, f.observed)
        for change in ('missing', 'skipped', 'failure', 'duplicate'):
            observed = copy.deepcopy(f.observed)
            steps = observed['job']['steps']
            if change == 'missing':
                steps.pop()
            elif change == 'duplicate':
                steps.append(copy.deepcopy(steps[-1]))
            else:
                steps[-1]['conclusion'] = change
            with self.subTest(change=change), self.assertRaisesRegex(RuntimeError, 'step did not succeed'):
                hosted.validate_producer_metadata(f.config, f.packet, observed)

    def test_current_profile_cannot_admit_an_unfinished_or_failed_whole_run(self):
        for status, conclusion in [('in_progress', None), ('completed', 'failure'), ('completed', 'cancelled')]:
            observed = copy.deepcopy(self.fixture.observed)
            observed['run'].update(status=status, conclusion=conclusion)
            with self.subTest(status=status, conclusion=conclusion), self.assertRaisesRegex(RuntimeError, 'successful owned push'):
                hosted.validate_producer_metadata(self.fixture.config, self.fixture.packet, observed)


if __name__ == '__main__':
    unittest.main()
