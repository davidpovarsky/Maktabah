"""Post-build provenance controls. Real FAIL metadata is retained as data only.
Synthetic qualified envelopes exercise admission predicates; no SDK, native,
simulator, artifact-production, or editor-UI acceptance is produced by tests.
"""
import copy
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import original_editor_local_admission as local
import original_editor_production_admission as production
import test_original_editor_archived_application_admission as archived

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads((ROOT / 'Tests/HQ/original-editor-postbuild-provenance-45c2.json').read_bytes())
PACKER = archived.PACKER


class PostbuildControlTests(unittest.TestCase):
    def setUp(self):
        self.post = copy.deepcopy(DATA['postbuild'])
        self.compiled = copy.deepcopy(self.post['compiled_control'])
        original = self.compiled['original_source_runner']
        self.before = {'head_sha': local.ARCHIVED_APPLICATION_SOURCE,
                       'execution_identity': copy.deepcopy(self.post['compiled_owner']),
                       'source_inputs': {original['path']: {'sha256': original['sha256']}}}
        self.config = {'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
                       'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
                       'configuration': 'Debug', 'platform': 'iphonesimulator',
                       'control_sha': local.EXTERNAL_DEBUG_CONTROL['sha'],
                       'execution_control': copy.deepcopy(self.compiled),
                       'postbuild_execution': copy.deepcopy(self.post)}
        self.qualification = {**copy.deepcopy(self.config),
            **copy.deepcopy(DATA['actual_execution_status']),
            'original_framework_build_control': copy.deepcopy(self.compiled)}

    def validate(self, value=None):
        return local.validate_postbuild_execution(
            self.post if value is None else value, self.before, self.compiled)

    def bind(self):
        return local.validate_debug_control_binding(self.config, self.qualification, self.before)

    def change_both(self, change):
        change(self.config['postbuild_execution'])
        self.qualification['postbuild_execution'] = copy.deepcopy(self.config['postbuild_execution'])

    def release(self, platform='iphonesimulator'):
        identity = self.before['execution_identity']
        value = {key: identity[key] for key in (
            'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256')}
        value.update(observation=copy.deepcopy(self.compiled),
                     postbuild_execution=copy.deepcopy(self.post))
        self.config = {'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'configuration': 'Release', 'platform': platform,
            'run_id': 'local-982ee038-3060-4af2-8c36-661e397317b7',
            'local_execution_sha256': 'b' * 64,
            'control_sha': local.POSTBUILD_CONTROL['sha'],
            'debug_execution_control': value}
        self.qualification = copy.deepcopy(self.config)

    def validate_release(self):
        return local.validate_release_debug_control_binding(self.config, self.qualification, self.before)

    def test_actual_failed_execution_provenance_has_no_runtime_or_framework_credit(self):
        self.assertEqual(DATA['actual_execution_status']['status'], 'FAIL')
        self.assertEqual(DATA['actual_execution_status']['external_consumer_build'], 'NOT_RUN')
        proof = self.validate()
        self.assertEqual(proof['execution_id'], 'local-412f612d-feca-49f3-9c06-018317a6efb9')
        self.assertEqual(proof['compiled_execution_id'], local.POSTBUILD_COMPILED_EXECUTION)
        self.assertEqual(proof['compiled_control_sha'], local.EXTERNAL_DEBUG_CONTROL['sha'])
        self.assertEqual(proof['files'], 56)
        self.assertEqual(proof['new_framework_builds'], 0)
        self.assertFalse(proof['native_stageb_qualified'])

    def test_unknown_missing_extra_or_credit_fields_are_rejected(self):
        changes = [
            lambda x: x.update(schema='UNREVIEWED'),
            lambda x: x.pop('host'),
            lambda x: x.update(unreviewed_fallback=True),
            lambda x: x.update(new_framework_builds=1),
            lambda x: x.update(new_framework_builds=False),
            lambda x: x.update(original_failed_execution_preserved=1),
            lambda x: x.update(acceptance='COMPLETE_NATIVE_ACCEPTANCE'),
            lambda x: x.update(source_sha='a' * 40)]
        for change in changes:
            with self.subTest(change=changes.index(change)):
                value = copy.deepcopy(self.post); change(value)
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_controller_commit_tree_membership_or_bytes_cannot_be_substituted(self):
        for fault in ('sha', 'tree', 'missing', 'extra', 'digest', 'bytes', 'alias_name'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); control = value['controller']
                name = next(iter(control['files']))
                if fault in ('sha', 'tree'): control[fault] = 'a' * 40
                elif fault == 'missing': control['files'].pop(name)
                elif fault == 'extra': control['files'][name + '.extra'] = control['files'][name]
                elif fault == 'digest': control['files'][name]['sha256'] = 'b' * 64
                elif fault == 'bytes': control['files'][name]['bytes'] = True
                else: control['files']['Tools/OriginalEditor/ApplicationRelease/../alias.py'] = control['files'].pop(name)
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_compiler_owner_descriptor_source_tree_and_c9_are_immutable(self):
        for fault in ('owner', 'descriptor', 'tree', 'control', 'both_controls'):
            with self.subTest(fault=fault):
                self.setUp(); value = copy.deepcopy(self.post)
                if fault == 'owner': value['compiled_owner']['run_id'] = value['execution_id']
                elif fault == 'descriptor':
                    self.before['execution_identity']['local_execution']['owner'] = 'CHANGED'
                    value['compiled_owner'] = copy.deepcopy(self.before['execution_identity'])
                elif fault == 'tree': value['source_tree'] = 'c' * 40
                elif fault == 'control': value['compiled_control']['controller']['sha'] = value['controller']['sha']
                else:
                    value['compiled_control']['controller']['root'] = '/SYNTHETIC_OTHER_C9'
                    self.compiled = copy.deepcopy(value['compiled_control'])
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_original_anchor_raw_and_body_hashes_are_both_required(self):
        for fault in ('digest', 'input', 'graph_mtime', 'omit_failure'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post)
                if fault == 'digest': value['anchor_sha256'] = 'a' * 64
                elif fault == 'input':
                    row = next(iter(value['original_inputs']['original_files'].values()))
                    row['sha256'] = 'b' * 64
                elif fault == 'graph_mtime':
                    next(iter(value['original_inputs']['compiler_graph_inputs'].values()))['mtime_ns'] += 1
                else: value['original_inputs']['original_status'] = 'PASS'
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_postbuild_uuid_is_canonical_and_separate(self):
        for execution in (local.POSTBUILD_COMPILED_EXECUTION, 'GITHUB-123',
                          'local-412F612D-FECA-49F3-9C06-018317A6EFB9', 7):
            with self.subTest(execution=execution):
                value = copy.deepcopy(self.post); value['execution_id'] = execution
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_paths_and_host_cannot_retarget_the_continuation(self):
        changes = [
            lambda x: x.update(root='/ANOTHER_SOURCE'),
            lambda x: x.update(work_root=x['evidence_root']),
            lambda x: x.update(evidence_root=x['original_inputs']['original_evidence']),
            lambda x: x.update(evidence_root=x['work_root']),
            lambda x: x.update(evidence_root=x['root'] + '/build/nested/evidence'),
            lambda x: x['host'].update(hostname='ANOTHER_MAC'),
            lambda x: x['controller'].update(root=x['root'])]
        for change in changes:
            with self.subTest(change=changes.index(change)):
                value = copy.deepcopy(self.post); change(value)
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_actual_argv_cannot_omit_duplicate_or_retarget_a_flag(self):
        for fault in ('interpreter', 'flag', 'runner', 'source', 'duplicate', 'missing'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); argv = value['argv']
                if fault == 'interpreter': argv[0] = '/bin/bash'
                elif fault == 'flag': argv[1] = '-u'
                elif fault == 'runner': argv[2] = self.compiled['actual_runner']['path']
                elif fault == 'source': argv[4] = '/ANOTHER_SOURCE'
                elif fault == 'duplicate': argv[5] = argv[3]
                else: argv.pop()
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_postbuild_time_must_follow_the_anchor_with_timezone(self):
        for started in ('2020-01-01T00:00:00+00:00', '2026-12-06T00:40:00', 'not-a-time', None):
            with self.subTest(started=started):
                value = copy.deepcopy(self.post); value['started_at'] = started
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_debug_binding_preserves_reexport_and_zero_current_compiler_count(self):
        proof = self.bind()
        self.assertEqual(proof['postbuild_provenance']['new_framework_builds'], 0)
        self.assertEqual(proof['control_sha'], local.EXTERNAL_DEBUG_CONTROL['sha'])
        self.assertEqual(self.qualification['status'], 'FAIL')  # binding is provenance only
        for key, changed in [('current_framework_builds', 1), ('current_framework_builds', False),
                             ('original_framework_build_origin', '/OTHER'),
                             ('original_framework_build_control', {}),
                             ('original_framework_reexport', {}),
                             ('finished_at', '2020-01-01T00:00:00+00:00')]:
            with self.subTest(key=key, changed=changed):
                self.setUp(); self.qualification[key] = changed
                with self.assertRaises(RuntimeError): self.bind()

    def test_postbuild_cannot_disappear_or_disagree_between_debug_envelopes(self):
        for fault in ('config', 'qualification', 'both', 'different'):
            with self.subTest(fault=fault):
                self.setUp()
                if fault in ('config', 'both'): self.config.pop('postbuild_execution')
                if fault in ('qualification', 'both'): self.qualification.pop('postbuild_execution')
                if fault == 'different': self.qualification['postbuild_execution']['execution_id'] = 'local-aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa'
                with self.assertRaises(RuntimeError): self.bind()

    def test_both_release_variants_keep_three_distinct_execution_owners(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                self.setUp(); self.release(platform); proof = self.validate_release()
                self.assertEqual(proof['debug_execution_id'], local.POSTBUILD_COMPILED_EXECUTION)
                self.assertEqual(proof['postbuild_provenance']['execution_id'], self.post['execution_id'])
                self.assertNotEqual(self.config['run_id'], proof['debug_execution_id'])
                self.assertFalse(proof['native_stageb_qualified'])

    def test_release_nested_postbuild_is_mandatory_for_failed_debug_owner(self):
        for fault in ('missing_both', 'one_sided', 'foreign', 'direct_config', 'direct_qualification', 'uuid'):
            with self.subTest(fault=fault):
                self.setUp(); self.release()
                if fault == 'missing_both':
                    for owner in (self.config, self.qualification):
                        owner['debug_execution_control'].pop('postbuild_execution')
                elif fault == 'one_sided': self.config['debug_execution_control'].pop('postbuild_execution')
                elif fault == 'foreign':
                    value = self.config['debug_execution_control']['postbuild_execution']
                    value['controller']['sha'] = 'a' * 40
                    self.qualification['debug_execution_control'] = copy.deepcopy(self.config['debug_execution_control'])
                elif fault == 'direct_config': self.config['postbuild_execution'] = copy.deepcopy(self.post)
                elif fault == 'direct_qualification': self.qualification['postbuild_execution'] = copy.deepcopy(self.post)
                else: self.config['run_id'] = self.post['execution_id']
                with self.assertRaises(RuntimeError): self.validate_release()

    def test_actual_fail_cannot_reach_collectors_or_archive(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve(); evidence = root / 'build/evidence'
            distribution = root / 'build/distribution'
            evidence.mkdir(parents=True); distribution.mkdir()
            execution = copy.deepcopy(DATA['actual_execution_status'])
            execution['distribution'] = str(distribution)
            (evidence / 'execution.json').write_text(json.dumps(execution))
            (distribution / 'QUALIFICATION.json').write_text(json.dumps(execution))
            function = PACKER['prepare']; forbidden = mock.Mock(side_effect=AssertionError('FAIL reached a collector'))
            with mock.patch.dict(function.__globals__, ROOT=root,
                    collect_external_debug_control=forbidden, collect_archived_application_receipts=forbidden), \
                 mock.patch.object(PACKER['zipfile'], 'ZipFile') as archive:
                with self.assertRaisesRegex(RuntimeError, 'finished exact original SDK'):
                    function(root, evidence, root / 'build/abi.json', 'build/packet')
                forbidden.assert_not_called(); archive.assert_not_called()
            self.assertFalse((root / 'build/packet').exists())

    def test_physical_postbuild_file_faults_are_rejected_before_original_observer(self):
        function = PACKER['collect_postbuild_execution']
        for alias in (False, True):
            with self.subTest(alias=alias), tempfile.TemporaryDirectory() as temporary:
                # Isolate the physical-source boundary: metadata predicates above
                # are exercised separately; every filesystem path is this temp.
                base = Path(temporary).resolve(); producer = base / 'producer'
                control = base / 'controller'; evidence = producer / 'build/evidence'
                evidence.mkdir(parents=True); control.mkdir()
                value = copy.deepcopy(self.post)
                value.update(root=str(producer), evidence_root=str(evidence))
                value['controller']['root'] = str(control)
                (evidence / 'postbuild-execution.json').write_text(json.dumps(value))
                name, row = next(iter(value['controller']['files'].items()))
                target = control / name; target.parent.mkdir(parents=True)
                if alias:
                    other = base / 'other'; other.write_bytes(b'x' * row['bytes']); target.symlink_to(other)
                else: target.write_bytes(b'x' * row['bytes'])
                qualification = {'postbuild_execution': value, 'execution_control': self.compiled,
                                 'status': local.QUALIFIED, 'phase': 'COMPLETE'}
                with mock.patch.dict(function.__globals__['LOCAL'], validate_postbuild_execution=lambda *args: None), \
                     mock.patch.object(function.__globals__['subprocess'], 'run') as observe:
                    with self.assertRaises(RuntimeError):
                        function(producer, self.before, qualification, qualification)
                    observe.assert_not_called()

    def test_packer_actual_execution_cannot_substitute_the_postbuild_observation(self):
        function = PACKER['collect_postbuild_execution']
        actual = copy.deepcopy(self.qualification)
        qualification = copy.deepcopy(self.qualification)
        qualification.update(status=local.QUALIFIED, phase='COMPLETE')
        actual.update(status=local.QUALIFIED, phase='COMPLETE')
        actual['postbuild_execution']['execution_id'] = 'local-aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa'
        with tempfile.TemporaryDirectory() as temporary, \
             mock.patch.object(function.__globals__['subprocess'], 'run') as observe:
            with self.assertRaisesRegex(RuntimeError, 'Actual post-build execution'):
                function(Path(temporary).resolve(), self.before, qualification, actual)
            observe.assert_not_called()


if __name__ == '__main__':
    unittest.main()
