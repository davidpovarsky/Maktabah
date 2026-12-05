"""Explicit Debug-controller transport faults; synthetic metadata, no SDK or native acceptance."""
import copy
import json
from pathlib import Path
import unittest
from unittest import mock

import original_editor_local_admission as local

import test_original_editor_archived_application_admission as archived
import test_original_editor_local_admission as fixture


class DebugControllerAdmissionControls(unittest.TestCase):
    def setUp(self):
        archived.ArchivedComponentControls.setUp(self)
        for owner in (self.config, self.qualification):
            owner.pop('control_sha', None)
            owner.pop('execution_control', None)

    seal_observation = archived.ArchivedComponentControls.seal_observation
    write = fixture.LocalSDKMetadataControls.write
    validate = archived.ArchivedComponentControls.validate
    def release(self, platform='iphonesimulator'):
        self.bind_debug()
        return archived.ArchivedComponentControls.release(self, platform)

    validate_release = archived.ArchivedComponentControls.validate_release

    def test_legacy_local_debug_remains_accepted_without_external_control(self):
        fixture.LocalSDKMetadataControls.setUp(self)
        proof = self.validate()
        self.assertEqual(proof['producer_kind'], 'local-mac')
        self.assertFalse(proof['native_stageb_qualified'])

    def test_external_controller_sha_without_observation_is_rejected(self):
        self.qualification['control_sha'] = 'b' * 40
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_external_observation_without_explicit_binding_is_rejected(self):
        self.qualification['execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_debug_config_cannot_silently_ignore_an_external_control_sha(self):
        self.config['control_sha'] = 'b' * 40
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_debug_config_cannot_silently_ignore_transport_observation(self):
        self.config['debug_execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_release_cannot_silently_ignore_foreign_debug_control(self):
        self.release()
        self.config['debug_execution_control'] = {'schema': 'UNREVIEWED_EXTERNAL_CONTROLLER'}
        with self.assertRaises(RuntimeError):
            self.validate_release()

    def bind_debug(self):
        path = Path(__file__).resolve().parents[2] / 'Tests/HQ/original-editor-external-debug-control-9e26543.json'
        observation = json.loads(path.read_bytes())
        original = observation['original_source_runner']
        self.before['source_inputs'][original['path']] = {'sha256': original['sha256']}
        self.config['local_receipts']['source_before'] = self.write('source_before', self.before)
        self.config['local_receipts']['source_after'] = self.write('source_after', self.before)
        self.seal_observation()
        self.config.update(control_sha=observation['controller']['sha'],
                           execution_control=copy.deepcopy(observation))
        self.qualification.update(control_sha=observation['controller']['sha'],
                                  execution_control=copy.deepcopy(observation))
        return observation

    def change_both_observations(self, change):
        change(self.config['execution_control'])
        self.qualification['execution_control'] = copy.deepcopy(self.config['execution_control'])

    def release_bound(self, platform='iphonesimulator'):
        self.release(platform)
        value = copy.deepcopy(self.config['debug_execution_control'])
        observation = value['observation']
        self.config['control_sha'] = observation['controller']['sha']
        row = self.config['local_receipts']['execution']
        execution = json.loads((self.root / row['path']).read_bytes())
        execution['control_sha'] = self.config['control_sha']
        row = self.write('release_execution', execution)
        self.config['local_receipts']['execution'] = row
        self.config['local_execution_sha256'] = row['sha256']
        self.qualification['execution_identity'].update(
            local_execution=execution, local_execution_sha256=row['sha256'])
        self.qualification['control_sha'] = self.config['control_sha']
        self.config['debug_execution_control'] = value
        self.qualification['debug_execution_control'] = copy.deepcopy(value)
        return value

    def test_reviewed_debug_controller_keeps_application_and_native_identities(self):
        observation = self.bind_debug()
        proof = self.validate()
        control = proof['external_debug_controller_provenance']
        self.assertEqual(control['control_sha'], observation['controller']['sha'])
        self.assertEqual(control['control_tree'], observation['controller']['tree'])
        self.assertEqual(control['files'], 39)
        self.assertFalse(control['native_stageb_qualified'])
        self.assertEqual(self.config['source_sha'], local.ARCHIVED_APPLICATION_SOURCE)
        self.assertEqual(self.qualification['heart']['native_qualification'],
                         self.component['native_qualification'])

    def test_unknown_sha_tree_repository_or_source_is_rejected_even_when_rehashed(self):
        changes = [
            lambda v: v['controller'].update(sha='c' * 40),
            lambda v: v['controller'].update(tree='c' * 40),
            lambda v: v['controller'].update(repository='foreign/repository'),
            lambda v: v.update(source_sha='c' * 40),
            lambda v: v.update(schema='otzaria.original-editor.application-debug-control/UNKNOWN'),
        ]
        for change in changes:
            with self.subTest(change=changes.index(change)):
                self.setUp(); self.bind_debug(); self.change_both_observations(change)
                self.config['control_sha'] = self.config['execution_control']['controller']['sha']
                self.qualification['control_sha'] = self.config['control_sha']
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_complete_file_map_cannot_be_trimmed_extended_or_rehashed(self):
        for fault in ('missing', 'extra', 'bytes', 'digest', 'bool_size', 'path_escape'):
            with self.subTest(fault=fault):
                self.setUp(); self.bind_debug()
                def change(value):
                    files = value['controller']['files']
                    key = next(iter(files))
                    if fault == 'missing': del files[key]
                    elif fault == 'extra': files['Tools/OriginalEditor/ApplicationRelease/extra.py'] = {'bytes': 1, 'sha256': 'a' * 64}
                    elif fault == 'bytes': files[key]['bytes'] += 1
                    elif fault == 'digest': files[key]['sha256'] = 'a' * 64
                    elif fault == 'bool_size': files[key]['bytes'] = True
                    elif fault == 'path_escape': files['Tools/OriginalEditor/ApplicationRelease/../escape.py'] = files.pop(key)
                self.change_both_observations(change)
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_observation_flags_cannot_award_credit_or_use_integer_booleans(self):
        changes = [('original_local_descriptor_runner_is_source_guard', False),
                   ('original_local_descriptor_runner_is_source_guard', 1),
                   ('actual_runtime_assertions_removed', True),
                   ('actual_runtime_assertions_removed', 0),
                   ('native_abi_verifiers_changed', True),
                   ('retained_cache_grants_acceptance', True)]
        for key, value in changes:
            with self.subTest(field=key, value=value):
                self.setUp(); self.bind_debug()
                self.change_both_observations(lambda v: v.update({key: value}))
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_original_source_guard_is_not_relabelled_as_the_executed_controller(self):
        for fault in ('actual_runner', 'original_runner', 'source_guard'):
            with self.subTest(fault=fault):
                self.setUp(); self.bind_debug()
                if fault == 'actual_runner':
                    self.change_both_observations(lambda v: v.update(actual_runner=v['original_source_runner']))
                elif fault == 'original_runner':
                    self.change_both_observations(lambda v: v.update(original_source_runner=v['actual_runner']))
                else:
                    key = self.config['execution_control']['original_source_runner']['path']
                    self.before['source_inputs'][key]['sha256'] = 'a' * 64
                    self.config['local_receipts']['source_before'] = self.write('source_before', self.before)
                    self.config['local_receipts']['source_after'] = self.write('source_after', self.before)
                    self.seal_observation()
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_debug_qualification_and_config_must_preserve_the_same_observation(self):
        for owner in ('config', 'qualification'):
            with self.subTest(owner=owner):
                self.setUp(); self.bind_debug()
                value = self.config if owner == 'config' else self.qualification
                value['execution_control']['controller']['root'] = '/ANOTHER_SYNTHETIC_ROOT'
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_debug_cannot_drop_one_side_of_a_reviewed_controller_binding(self):
        for owner, field in [('config', 'control_sha'), ('config', 'execution_control'),
                             ('qualification', 'control_sha'), ('qualification', 'execution_control')]:
            with self.subTest(owner=owner, field=field):
                self.setUp(); self.bind_debug()
                del (self.config if owner == 'config' else self.qualification)[field]
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_release_simulator_and_device_preserve_debug_owner_and_own_execution(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                self.setUp(); value = self.release_bound(platform)
                proof = self.validate_release()['debug_controller_provenance']
                self.assertEqual(proof['debug_execution_id'], value['run_id'])
                self.assertNotEqual(self.config['run_id'], value['run_id'])
                self.assertFalse(proof['native_stageb_qualified'])
                if platform == 'iphoneos':
                    self.assertEqual(self.qualification['device_runtime'], 'NOT_RUN')

    def test_release_cannot_substitute_debug_uuid_descriptor_attempt_or_source(self):
        for key, changed in [('source_sha', 'a' * 40),
                             ('run_id', 'local-a109946f-a3c1-4fdd-aed4-e6a3d1bffb8a'),
                             ('run_attempt', 1), ('local_execution_sha256', 'b' * 64)]:
            with self.subTest(field=key):
                self.setUp(); self.release_bound()
                self.config['debug_execution_control'][key] = changed
                self.qualification['debug_execution_control'] = copy.deepcopy(self.config['debug_execution_control'])
                with self.assertRaises(RuntimeError):
                    self.validate_release()

    def test_current_application_cannot_drop_both_debug_observations(self):
        self.bind_debug()
        for owner in (self.config, self.qualification):
            del owner['control_sha']
            del owner['execution_control']
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_release_new_controller_cannot_drop_both_debug_observations(self):
        self.release_bound()
        del self.config['debug_execution_control']
        del self.qualification['debug_execution_control']
        with self.assertRaises(RuntimeError):
            self.validate_release()

    def test_release_debug_observation_must_match_the_actual_qualification(self):
        self.release_bound()
        self.qualification['debug_execution_control']['observation']['controller']['root'] = '/ANOTHER_SYNTHETIC_ROOT'
        with self.assertRaises(RuntimeError):
            self.validate_release()

    def test_release_cannot_use_its_current_uuid_as_the_debug_owner(self):
        self.release_bound()
        self.config['debug_execution_control']['run_id'] = self.config['run_id']
        self.config['debug_execution_control']['local_execution_sha256'] = self.config['local_execution_sha256']
        self.qualification['debug_execution_control'] = copy.deepcopy(self.config['debug_execution_control'])
        with self.assertRaises(RuntimeError):
            self.validate_release()

    def test_release_does_not_gain_language_or_physical_device_credit_from_controller(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                self.setUp(); self.release_bound(platform)
                if platform == 'iphonesimulator':
                    self.qualification['verified_runtime_observations'].pop()
                else:
                    self.qualification['device_runtime'] = 'PASS'
                with self.assertRaises(RuntimeError):
                    self.validate_release()

    def test_changed_or_aliased_controller_file_is_rejected_before_original_observer_executes(self):
        packer = archived.PACKER
        for alias in (False, True):
            with self.subTest(alias=alias):
                self.setUp(); self.bind_debug()
                control = self.root / 'controller'
                control.mkdir()
                self.change_both_observations(lambda v: v['controller'].update(root=str(control)))
                files = self.config['execution_control']['controller']['files']
                name, row = next(iter(files.items()))
                target = control / name
                target.parent.mkdir(parents=True)
                if alias:
                    outside = self.root / 'foreign-source'
                    outside.write_bytes(b'x' * row['bytes'])
                    target.symlink_to(outside)
                else:
                    target.write_bytes(b'x' * row['bytes'])
                with mock.patch.object(packer['subprocess'], 'run') as execute:
                    with self.assertRaises(RuntimeError):
                        packer['collect_external_debug_control'](self.root, self.before, self.qualification, self.qualification)
                    execute.assert_not_called()

    def test_packer_actual_execution_cannot_substitute_the_qualified_controller(self):
        packer = archived.PACKER
        for field in ('control_sha', 'execution_control', 'execution_identity'):
            with self.subTest(field=field):
                self.setUp(); self.bind_debug()
                actual = copy.deepcopy(self.qualification)
                actual[field] = 'FOREIGN_OR_MISSING_EXECUTION_FIELD'
                with mock.patch.object(packer['subprocess'], 'run') as execute:
                    with self.assertRaisesRegex(RuntimeError, 'Actual Debug execution'):
                        packer['collect_external_debug_control'](
                            self.root, self.before, self.qualification, actual)
                    execute.assert_not_called()



if __name__ == '__main__':
    unittest.main()
