"""Synthetic transport controls; no framework, simulator, native or editor acceptance."""
import copy
import hashlib
import json
from pathlib import Path
import runpy
import unittest
from unittest import mock

import original_editor_local_admission as local
import original_editor_production_admission as production
import test_original_editor_local_admission as fixture

API = fixture.API
ROOT = Path(__file__).resolve().parents[2]
PACKER = runpy.run_path(str(Path(__file__).with_name('prepare-local-original-editor-input.py')))
COMPONENT = ROOT / 'Tests/HQ/archived-native-component-04e0.json'


class ArchivedComponentControls(unittest.TestCase):
    write = fixture.LocalSDKMetadataControls.write

    def setUp(self):
        fixture.LocalSDKMetadataControls.setUp(self)
        self.config.update(
            source_sha=local.ARCHIVED_APPLICATION_SOURCE,
            abi_provenance=local.ARCHIVED_APPLICATION_SCHEMA,
            public_host_contract_sha256=local.ARCHIVED_APPLICATION_CONTRACT,
            native_source_tree='94805c1b5ac644d3ef4e12f554b9326d54286aeb',
            configuration='Debug', platform='iphonesimulator')
        identity = copy.deepcopy(self.qualification['execution_identity'])
        execution = identity['local_execution']
        execution.update(source_sha=self.config['source_sha'],
                         head_branch=local.ARCHIVED_APPLICATION_BRANCH)
        execution_row = self.write('execution', execution)
        identity.update(source_sha=self.config['source_sha'],
                        local_execution_sha256=execution_row['sha256'])
        self.config['local_execution_sha256'] = execution_row['sha256']
        self.before = {
            'head_sha': self.config['source_sha'], 'execution_identity': identity,
            'status': 'SOURCE_BOUND_FRAMEWORK_RUNTIME_NOT_RUN',
            'public_host_contract_sha256': local.ARCHIVED_APPLICATION_CONTRACT,
            'source_inputs': {name: {'sha256': digest}
                              for name, digest in local.ARCHIVED_APPLICATION_VERIFIERS.items()},
            'generated_import_source': {
                'committed_generated_blobs': 733, 'working_generated_files': 733,
                'application_sdk50b_source_adoption': {
                    'schema': 'otzaria.original-editor-application-sdk50b-source/1',
                    'base_source': 'be91054a401c4d70d1d31a81730c8dfbd281ab0d',
                    'current_source': self.config['source_sha'],
                    'hanlin_source': '50b69740252c519d46a46ec0e766b17cf25c8064',
                    'torahkit_source': 'fc4b0aca347e6ad9f9172231b3f06d0fba184fea',
                    'native_abi_input_changes': 0, 'generated_source_changes': 0,
                    'application_acceptance': False, 'native_acceptance': False,
                },
            },
        }
        control_path = ROOT / 'Tests/HQ/original-editor-external-debug-control-9e26543.json'
        control = json.loads(control_path.read_bytes())
        original = control['original_source_runner']
        self.before['source_inputs'][original['path']] = {'sha256': original['sha256']}
        self.config.update(control_sha=control['controller']['sha'], execution_control=copy.deepcopy(control))
        self.qualification.update(control_sha=control['controller']['sha'], execution_control=copy.deepcopy(control))
        self.component = json.loads(COMPONENT.read_bytes())
        self.assertEqual(hashlib.sha256(COMPONENT.read_bytes()).hexdigest(),
                         local.ARCHIVED_COMPONENT_SHA256)
        path = self.root / 'build/abi_archived_component.json'
        path.write_bytes(COMPONENT.read_bytes())
        component_row = {'path': path.relative_to(self.root).as_posix(),
                         'bytes': path.stat().st_size, 'sha256': local.ARCHIVED_COMPONENT_SHA256}
        self.abi = {
            'schema': local.ARCHIVED_APPLICATION_SCHEMA,
            'consumer_source_sha': self.config['source_sha'],
            'consumer_execution_sha256': execution_row['sha256'],
            'archive_root': '/SYNTHETIC_NOT_A_PRODUCER/original-retention',
            'native_receipts_modified': False, 'native_builds_replayed': 0,
            'native_component': copy.deepcopy(self.component),
        }
        abi_row = self.write('abi', self.abi)
        self.qualification['execution_identity'] = identity
        self.qualification['heart'] = {
            'schema': local.ARCHIVED_APPLICATION_SCHEMA, 'receipt_sha256': abi_row['sha256'],
            'app_source_sha': self.config['source_sha'], 'producer_kind': 'local-mac',
            **copy.deepcopy(self.component), 'status': 'PASS',
            'original_component_status': self.component['status'],
        }
        self.config['local_receipts'] = {
            'execution': execution_row, 'source_before': self.write('source_before', self.before),
            'source_after': self.write('source_after', self.before), 'abi': abi_row,
            'abi_archived_component': component_row,
        }
        self.seal_observation()

    def seal_observation(self):
        rows = self.config['local_receipts']
        observation = {
            'schema': 'otzaria.archived-native-application-verification/1',
            'status': 'CURRENT_ORIGINAL_ARCHIVED_NATIVE_VERIFIER_PASS', 'returncode': 0,
            'producer_source_sha': self.config['source_sha'],
            'source_observation_sha256': rows['source_before']['sha256'],
            'abi_sha256': rows['abi']['sha256'], 'component_sha256': local.ARCHIVED_COMPONENT_SHA256,
            'verifier_sources': local.ARCHIVED_APPLICATION_VERIFIERS,
            'observed_heart': self.qualification['heart'], 'source_unchanged': True,
            'new_native_tests': 0, 'new_sdk_or_ui_credit': False,
        }
        rows['abi_archived_verification'] = self.write('abi_archived_verification', observation)

    def mutate(self, role, fn):
        value = json.loads((self.root / self.config['local_receipts'][role]['path']).read_bytes())
        fn(value)
        self.config['local_receipts'][role] = self.write(role, value)
        return value

    def source_change(self, fn):
        before = self.mutate('source_before', fn)
        self.config['local_receipts']['source_after'] = self.write('source_after', before)
        self.seal_observation()

    def validate(self):
        return local.validate_provenance(self.root, self.config, self.qualification, API)

    def test_exact_native_identity_stays_historical_and_debug_stays_local(self):
        proof = self.validate()
        native = proof['archived_native_component_provenance']
        self.assertEqual(proof['producer_kind'], 'local-mac')
        self.assertEqual(native['original_native_producer_identity']['producer_kind'], 'github-actions')
        self.assertEqual(native['original_native_producer_identity']['run_id'], '46259857756')
        self.assertNotEqual(native['original_native_producer_identity']['run_id'], self.config['run_id'])
        self.assertEqual(native['native_builds_replayed'], 0)
        self.assertFalse(native['new_sdk_or_ui_credit'])
        self.assertFalse(proof['native_stageb_qualified'])

    def test_missing_extra_and_unselected_transport_routes_are_rejected(self):
        for role in sorted(local.ARCHIVED_APPLICATION_ROLES):
            with self.subTest(role=role):
                row = self.config['local_receipts'].pop(role)
                with self.assertRaisesRegex(RuntimeError, 'closure'):
                    self.validate()
                self.config['local_receipts'][role] = row
        self.config['abi_provenance'] = local.FRESH_SCHEMA
        with self.assertRaisesRegex(RuntimeError, 'closure'):
            self.validate()
        self.config['abi_provenance'] = local.ARCHIVED_APPLICATION_SCHEMA
        self.config['local_receipts']['unexpected'] = self.config['local_receipts']['abi']
        with self.assertRaisesRegex(RuntimeError, 'closure'):
            self.validate()

    def test_raw_and_rehashed_historical_component_substitution_is_rejected(self):
        self.mutate('abi_archived_component', lambda value: value['lib_files'][0].update(sha256='0' * 64))
        with self.assertRaisesRegex(RuntimeError, 'component bytes'):
            self.validate()

    def test_abi_reference_cannot_borrow_execution_or_add_fresh_status(self):
        row = copy.deepcopy(self.config['local_receipts']['abi'])
        raw = (self.root / row['path']).read_bytes()
        for changes in ({'consumer_execution_sha256': '0' * 64}, {'status': 'PASS'},
                        {'native_builds_replayed': 1}, {'native_receipts_modified': True}):
            with self.subTest(changes=changes):
                (self.root / row['path']).write_bytes(raw)
                self.config['local_receipts']['abi'] = row
                self.mutate('abi', lambda value: value.update(changes))
                with self.assertRaisesRegex(RuntimeError, 'relabelled'):
                    self.validate()

    def test_framework_heart_cannot_substitute_native_source_binary_or_credit(self):
        original = copy.deepcopy(self.qualification['heart'])
        for field, value in [('native_source', self.config['source_sha']),
                             ('full_sdk_accepted', True), ('editor_ui_accepted', True),
                             ('lib_files', [])]:
            with self.subTest(field=field):
                self.qualification['heart'] = copy.deepcopy(original)
                self.qualification['heart'][field] = value
                with self.assertRaisesRegex(RuntimeError, 'exact original archived'):
                    self.validate()

    def test_rehashed_changed_native_or_generated_inputs_are_rejected(self):
        for name in ('native_abi_input_changes', 'generated_source_changes'):
            with self.subTest(name=name):
                self.source_change(lambda v: v['generated_import_source']
                                   ['application_sdk50b_source_adoption'].update({name: 1}))
                with self.assertRaisesRegex(RuntimeError, 'changed native/generated'):
                    self.validate()
                self.source_change(lambda v: v['generated_import_source']
                                   ['application_sdk50b_source_adoption'].update({name: 0}))

    def test_rehashed_changed_verifier_source_is_rejected(self):
        name = next(iter(local.ARCHIVED_APPLICATION_VERIFIERS))
        self.source_change(lambda v: v['source_inputs'][name].update(sha256='0' * 64))
        with self.assertRaisesRegex(RuntimeError, 'exact original source'):
            self.validate()

    def test_rehashed_observation_cannot_change_source_digest_or_award_new_credit(self):
        row = copy.deepcopy(self.config['local_receipts']['abi_archived_verification'])
        raw = (self.root / row['path']).read_bytes()
        for field, value in [('producer_source_sha', '0' * 40), ('source_observation_sha256', '0' * 64),
                             ('abi_sha256', '0' * 64), ('component_sha256', '0' * 64),
                             ('new_native_tests', 1), ('new_sdk_or_ui_credit', True),
                             ('source_unchanged', False), ('returncode', 1)]:
            with self.subTest(field=field):
                (self.root / row['path']).write_bytes(raw)
                self.config['local_receipts']['abi_archived_verification'] = row
                self.mutate('abi_archived_verification', lambda v: v.update({field: value}))
                with self.assertRaisesRegex(RuntimeError, 'exact original source'):
                    self.validate()

    def test_unfinished_debug_or_editor_credit_remains_rejected(self):
        self.qualification['phase'] = 'ORIGINAL_FRAMEWORK_BUILD'
        with self.assertRaisesRegex(RuntimeError, 'unfinished framework'):
            self.validate()
        self.qualification['phase'] = 'COMPLETE'
        self.qualification['native_editor_ui_tests'] = 1
        with self.assertRaisesRegex(RuntimeError, 'editor UI credit'):
            self.validate()

    def test_debug_route_cannot_be_used_for_release_or_github_artifacts(self):
        self.config['configuration'] = 'Release'
        with self.assertRaisesRegex(RuntimeError, 'Release variant'):
            self.validate()
        self.config['configuration'] = 'Debug'
        self.config['artifact_id'] = 123
        with self.assertRaisesRegex(RuntimeError, 'borrow GitHub'):
            self.validate()

    def test_collector_ignores_old_schema_without_reverification(self):
        old = self.root / 'build/historical-abi.json'
        old.write_text(json.dumps({'schema': local.FRESH_SCHEMA}))
        self.assertEqual(PACKER['collect_archived_application_receipts'](
            self.root, old, None, {}), ({}, None))


    def test_observation_flags_preserve_json_types(self):
        row = copy.deepcopy(self.config['local_receipts']['abi_archived_verification'])
        raw = (self.root / row['path']).read_bytes()
        for field, value in [('returncode', False), ('new_native_tests', False),
                             ('source_unchanged', 1), ('new_sdk_or_ui_credit', 0)]:
            with self.subTest(field=field):
                (self.root / row['path']).write_bytes(raw)
                self.config['local_receipts']['abi_archived_verification'] = row
                self.mutate('abi_archived_verification', lambda v: v.update({field: value}))
                with self.assertRaisesRegex(RuntimeError, 'exact original source'):
                    self.validate()

    def test_collector_rejects_changed_verifier_before_executing_original(self):
        first = next(iter(local.ARCHIVED_APPLICATION_VERIFIERS))
        path = self.root / first
        path.parent.mkdir(parents=True)
        path.write_text('# Changed original verifier; must never execute.\n')
        before_path = self.root / self.config['local_receipts']['source_before']['path']
        abi_path = self.root / self.config['local_receipts']['abi']['path']
        function = PACKER['collect_archived_application_receipts']
        with mock.patch.object(function.__globals__['subprocess'], 'check_output',
                               side_effect=[local.ARCHIVED_APPLICATION_SOURCE + '\n', b'']) as calls:
            with self.assertRaisesRegex(RuntimeError, 'verifier source differs'):
                function(self.root, abi_path, before_path,
                         {'source_sha': self.config['source_sha'], 'heart': self.qualification['heart']})
        self.assertEqual(calls.call_count, 2)

    def test_collector_rejects_foreign_head_before_executing_original(self):
        before_path = self.root / self.config['local_receipts']['source_before']['path']
        abi_path = self.root / self.config['local_receipts']['abi']['path']
        function = PACKER['collect_archived_application_receipts']
        with mock.patch.object(function.__globals__['subprocess'], 'check_output',
                               return_value='0' * 40 + '\n') as calls:
            with self.assertRaisesRegex(RuntimeError, 'exact reviewed current producer'):
                function(self.root, abi_path, before_path,
                         {'source_sha': self.config['source_sha'], 'heart': self.qualification['heart']})
        self.assertEqual(calls.call_count, 1)

    def test_packaging_unfinished_debug_cannot_reach_new_collector_or_archive(self):
        evidence = self.root / 'build/evidence'
        evidence.mkdir()
        distribution = self.root / 'build/distribution'
        distribution.mkdir()
        (evidence / 'execution.json').write_text(json.dumps({
            'status': 'FAIL', 'distribution': str(distribution)}))
        (distribution / 'QUALIFICATION.json').write_text(json.dumps({
            'status': 'FAIL', 'phase': 'ORIGINAL_FRAMEWORK_BUILD'}))
        function = PACKER['prepare']
        fake = mock.Mock(side_effect=AssertionError('Unfinished producer reached native collector'))
        with mock.patch.dict(function.__globals__, ROOT=self.root,
                             collect_archived_application_receipts=fake):
            with self.assertRaisesRegex(RuntimeError, 'finished exact original SDK'):
                function(self.root, evidence, self.root / 'build/abi.json', 'build/packet')
        fake.assert_not_called()
        self.assertFalse((self.root / 'build/packet').exists())


    def release(self, platform='iphonesimulator'):
        debug_execution = self.qualification['execution_identity']['local_execution']
        debug_identity = copy.deepcopy(self.qualification['execution_identity'])
        debug_row = copy.deepcopy(self.config['local_receipts']['execution'])
        self.config.update(schema=production.INPUT_SCHEMA, configuration='Release',
                           platform=platform, architectures=['arm64'], control_sha='d' * 40,
                           run_id='local-982ee038-3060-4af2-8c36-661e397317b7')
        execution = {
            'schema': 'otzaria.original-editor.release-execution/1',
            'repository': local.REPOSITORY, 'source_sha': self.config['source_sha'],
            'source_tree': debug_execution['source_tree'], 'control_sha': self.config['control_sha'],
            'execution_id': self.config['run_id'], 'configuration': 'Release-Anytype',
            'platform': platform, 'root': '/SYNTHETIC/source', 'control_root': '/SYNTHETIC/controller',
            'host': {'system': 'Darwin', 'architecture': 'arm64', 'hostname': 'SYNTHETIC_NOT_A_RUNNER'},
            'acceptance': 'PROVENANCE_ONLY_NOT_ACCEPTANCE',
        }
        row = self.write('release_execution', execution)
        self.config['local_execution_sha256'] = row['sha256']
        self.config['local_receipts'].update(
            execution=row, abi_execution=debug_row,
            abi_source_before=copy.deepcopy(self.config['local_receipts']['source_before']))
        identity = {
            'producer_kind': 'local-mac', 'source_sha': self.config['source_sha'],
            'run_id': self.config['run_id'], 'run_attempt': '1',
            'local_execution_sha256': row['sha256'], 'local_execution': execution,
        }
        self.qualification.update(
            execution_identity=identity, source_sha=self.config['source_sha'],
            configuration='Release-Anytype', platform=platform, same_toolchain_only=True,
            status=production.SIMULATOR_PASS if platform == 'iphonesimulator' else production.DEVICE_PASS,
            verified_runtime_observations=[
                {'language': language, 'status': 'ACTUAL_IMPORT_LINK_RESOURCE_RUNTIME_PASS'}
                for language in ('en', 'he')] if platform == 'iphonesimulator' else [])
        if platform == 'iphoneos':
            self.qualification['device_runtime'] = 'NOT_RUN'
            self.config['signing_team_id'] = 'ABCDEFGHIJ'
        debug_control = {key: debug_identity[key] for key in (
            'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256')}
        debug_control['observation'] = self.config.pop('execution_control')
        self.config['debug_execution_control'] = copy.deepcopy(debug_control)
        self.qualification.pop('execution_control')
        self.qualification.update(control_sha=self.config['control_sha'],
                                  debug_execution_control=copy.deepcopy(debug_control))
        return debug_identity

    def validate_release(self):
        return production.validate_provenance(self.root, self.config, self.qualification, API)

    def test_release_simulator_retains_debug_abi_owner_and_current_compiler(self):
        debug = self.release()
        proof = self.validate_release()
        self.assertEqual(proof['platform'], 'iphonesimulator')
        self.assertEqual(proof['local_execution_sha256'], self.config['local_execution_sha256'])
        self.assertEqual(proof['archived_native_component_provenance']
                         ['current_debug_owner_execution_sha256'], debug['local_execution_sha256'])

    def test_release_device_keeps_physical_runtime_not_run(self):
        self.release('iphoneos')
        proof = self.validate_release()
        self.assertFalse(proof['native_stageb_qualified'])
        self.qualification['device_runtime'] = 'PASS'
        with self.assertRaisesRegex(RuntimeError, 'physical-device'):
            self.validate_release()

    def test_release_cannot_lose_language_or_use_other_variant(self):
        self.release()
        self.qualification['verified_runtime_observations'].pop()
        with self.assertRaisesRegex(RuntimeError, 'did not both execute'):
            self.validate_release()
        self.qualification['platform'] = 'iphoneos'
        with self.assertRaisesRegex(RuntimeError, 'qualification is incomplete'):
            self.validate_release()

    def test_release_cannot_use_its_uuid_as_original_abi_owner(self):
        self.release()
        self.mutate('abi', lambda v: v.update(consumer_execution_sha256=self.config['local_execution_sha256']))
        with self.assertRaisesRegex(RuntimeError, 'another execution'):
            self.validate_release()

    def test_release_cannot_omit_archived_receipts_or_claim_debug_schema(self):
        self.release()
        self.config['local_receipts'].pop('abi_archived_component')
        with self.assertRaisesRegex(RuntimeError, 'provenance are incomplete'):
            self.validate_release()

    def test_release_same_uuid_as_debug_is_rejected(self):
        debug = self.release()
        self.config['run_id'] = debug['run_id']
        identity = self.qualification['execution_identity']
        identity['run_id'] = debug['run_id']
        identity['local_execution']['execution_id'] = debug['run_id']
        row = self.write('release_execution', identity['local_execution'])
        self.config['local_execution_sha256'] = identity['local_execution_sha256'] = row['sha256']
        self.config['local_receipts']['execution'] = row
        with self.assertRaisesRegex(RuntimeError, 'separate compiler execution'):
            self.validate_release()


if __name__ == '__main__':
    unittest.main()
