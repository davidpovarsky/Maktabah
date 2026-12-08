"""Fresh05 provenance transport controls, not SDK/runtime acceptance.

The fixture contains genuine observed compiler/continuation/anchor bytes.
Synthetic envelopes and injected faults below test admission policy only.
"""
import copy
import gzip
import json
from pathlib import Path
import runpy
import unittest
from unittest import mock

import original_editor_local_admission as local

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads(gzip.decompress(
    (ROOT / 'Tests/HQ/original-editor-fresh-postbuild-provenance-7075.json.gz').read_bytes()))


class FreshPostbuildAdmissionControls(unittest.TestCase):
    def setUp(self):
        self.before = copy.deepcopy(DATA['source_before'])
        self.post = copy.deepcopy(DATA['postbuild_execution'])
        self.compiled = copy.deepcopy(self.post['compiled_control'])

    def validate(self):
        return local.validate_postbuild_execution(self.post, self.before, self.compiled)

    def debug_envelopes(self):
        config = {
            'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'configuration': 'Debug', 'platform': 'iphonesimulator',
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'control_sha': self.compiled['controller']['sha'],
            'execution_control': copy.deepcopy(self.compiled),
            'postbuild_execution': copy.deepcopy(self.post),
        }
        qualification = copy.deepcopy(config)
        qualification.update(
            current_framework_builds=0,
            original_framework_build_origin=self.post['original_inputs']['original_evidence'],
            original_framework_build_control=copy.deepcopy(self.compiled),
            original_framework_reexport=copy.deepcopy(DATA['original_framework_reexport']),
            finished_at=self.post['started_at'])
        return config, qualification

    def release_envelopes(self):
        # Synthetic distinct Release identity exercises transport only.
        owner = self.before['execution_identity']
        value = {key: owner[key] for key in
                 ('source_sha', 'run_id', 'run_attempt', 'local_execution_sha256')}
        value.update(observation=copy.deepcopy(self.compiled),
                     postbuild_execution=copy.deepcopy(self.post))
        config = {
            'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'control_sha': '0' * 40,
            'run_id': 'local-15f6f529-549b-479a-a37e-7e6f193b71f4',
            'local_execution_sha256': '1' * 64,
            'debug_execution_control': value,
        }
        return config, copy.deepcopy(config)

    def test_actual_fresh_observation_preserves_both_owners_without_acceptance(self):
        proof = self.validate()
        compiler = local.validate_external_debug_control(
            self.compiled, local.FRESH_DEBUG_CONTROL['sha'], self.before)
        self.assertEqual(proof['execution_id'], 'local-820688e1-e2f2-42e7-ab1c-9a1d2975d3c1')
        self.assertEqual(proof['compiled_execution_id'], local.FRESH_POSTBUILD_COMPILED_EXECUTION)
        self.assertNotEqual(proof['execution_id'], proof['compiled_execution_id'])
        self.assertEqual(proof['files'], 117)
        self.assertEqual(compiler['files'], 114)
        self.assertEqual(proof['new_framework_builds'], 0)
        self.assertFalse(proof['native_stageb_qualified'])
        self.assertFalse(compiler['native_stageb_qualified'])
        self.assertEqual(len(self.post['original_inputs']['compiler_graph_inputs']), 12)

    def test_schema_key_set_and_credit_claims_are_closed(self):
        changes = [
            lambda p: p.update(schema='UNKNOWN'),
            lambda p: p.update(acceptance='QUALIFIED'),
            lambda p: p.update(new_framework_builds=1),
            lambda p: p.update(new_framework_builds=False),
            lambda p: p.update(original_failed_execution_preserved=1),
            lambda p: p.update(predecessor={'borrowed': 'historical'}),
            lambda p: p.pop('compiled_owner'),
        ]
        for i, change in enumerate(changes):
            with self.subTest(fault=i):
                self.setUp(); change(self.post)
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_controller_commit_tree_and_exact_file_map_cannot_be_relabelled(self):
        for fault in ('sha', 'tree', 'missing', 'extra', 'bytes', 'digest', 'bool_size'):
            with self.subTest(fault=fault):
                self.setUp()
                c = self.post['controller']; files = c['files']; name = next(iter(files))
                if fault in ('sha', 'tree'): c[fault] = 'f' * 40
                elif fault == 'missing': del files[name]
                elif fault == 'extra': files['Tools/OriginalEditor/ApplicationRelease/extra.py'] = {'bytes': 1, 'sha256': 'f' * 64}
                elif fault == 'bytes': files[name]['bytes'] += 1
                elif fault == 'digest': files[name]['sha256'] = 'f' * 64
                else: files[name]['bytes'] = True
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_compiled_control_requires_its_actual_owner_and_full_reviewed_closure(self):
        changes = [
            lambda c, b: c['controller'].update(sha=local.EXTERNAL_DEBUG_CONTROL['sha']),
            lambda c, b: c['controller'].update(tree='f' * 40),
            lambda c, b: c['controller']['files'].pop(next(iter(c['controller']['files']))),
            lambda c, b: b['execution_identity'].update(run_id=local.POSTBUILD_COMPILED_EXECUTION),
            lambda c, b: c.update(retained_cache_grants_acceptance=True),
        ]
        for i, change in enumerate(changes):
            with self.subTest(fault=i):
                self.setUp(); change(self.compiled, self.before)
                with self.assertRaises(RuntimeError):
                    local.validate_external_debug_control(self.compiled, local.FRESH_DEBUG_CONTROL['sha'], self.before)

    def test_zero_files_are_only_the_four_exact_reviewed_logs(self):
        for fault in ('unknown_empty', 'bad_empty_digest', 'boolean_size'):
            with self.subTest(fault=fault):
                self.setUp()
                files = self.compiled['controller']['files']
                name = next(p for p, r in files.items() if r['bytes'] == 0)
                if fault == 'unknown_empty':
                    files['Tools/OriginalEditor/ApplicationRelease/another-empty.log'] = files.pop(name)
                elif fault == 'bad_empty_digest':
                    files[name]['sha256'] = 'f' * 64
                else:
                    files[name]['bytes'] = False
                with self.assertRaises(RuntimeError):
                    local.validate_external_debug_control(self.compiled, local.FRESH_DEBUG_CONTROL['sha'], self.before)

    def test_all_twelve_physical_graph_and_module_rows_are_immutable(self):
        for fault in ('missing', 'inode', 'mtime_ns', 'device', 'bytes', 'sha256'):
            with self.subTest(fault=fault):
                self.setUp(); files = self.post['original_inputs']['compiler_graph_inputs']
                name = next(iter(files))
                if fault == 'missing': del files[name]
                elif fault == 'sha256': files[name][fault] = 'f' * 64
                else: files[name][fault] += 1
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_original_anchor_and_failure_cannot_transfer_qualification(self):
        for field, value in [
                ('original_status', 'PASS'), ('framework_build_returncode', 1),
                ('qualification_transferred', True), ('compiler_inputs_recreated', True),
                ('source_sha', 'f' * 40)]:
            with self.subTest(field=field):
                self.setUp(); self.post['original_inputs'][field] = value
                with self.assertRaises(RuntimeError):
                    self.validate()
        self.setUp(); self.post['anchor_sha256'] = 'f' * 64
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_compiler_descriptor_and_observation_are_not_replaceable(self):
        for fault in ('owner', 'descriptor', 'observation', 'tree'):
            with self.subTest(fault=fault):
                self.setUp()
                if fault == 'owner':
                    self.before['execution_identity']['run_id'] = local.POSTBUILD_COMPILED_EXECUTION
                    self.post['compiled_owner'] = copy.deepcopy(self.before['execution_identity'])
                elif fault == 'descriptor':
                    self.before['execution_identity']['local_execution']['host']['hostname'] = 'another-host'
                    self.post['compiled_owner'] = copy.deepcopy(self.before['execution_identity'])
                elif fault == 'observation':
                    self.compiled['controller']['root'] = '/another-compiled-control'
                    self.post['compiled_control'] = copy.deepcopy(self.compiled)
                else: self.post['source_tree'] = 'f' * 40
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_continuation_cannot_borrow_compiler_or_historical_uuid(self):
        for owner in (local.FRESH_POSTBUILD_COMPILED_EXECUTION, local.POSTBUILD_COMPILED_EXECUTION,
                      local.POSTBUILD_PREDECESSOR_EXECUTION, local.POSTBUILD_SIGNING_EXECUTION,
                      local.POSTBUILD_NATIVE_SEALS_EXECUTION, 'hosted-123'):
            with self.subTest(owner=owner):
                self.setUp(); self.post['execution_id'] = owner
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_host_paths_time_and_actual_argv_remain_bound(self):
        changes = [
            lambda p: p.update(evidence_root=p['work_root']),
            lambda p: p.update(root='/another-producer'),
            lambda p: p['host'].update(hostname='another-host'),
            lambda p: p.update(started_at='2000-01-01T00:00:00+00:00'),
            lambda p: p['argv'].pop(),
            lambda p: p['argv'].__setitem__(2, '/another-runner.py'),
            lambda p: p['argv'].__setitem__(3, '--unknown-flag'),
            lambda p: p['argv'].__setitem__(5, p['argv'][3]),
        ]
        for i, change in enumerate(changes):
            with self.subTest(fault=i):
                self.setUp(); change(self.post)
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_debug_binding_requires_real_new_reexport_with_no_build_credit(self):
        config, qualification = self.debug_envelopes()
        proof = local.validate_debug_control_binding(config, qualification, self.before)
        self.assertFalse(proof['postbuild_provenance']['native_stageb_qualified'])
        for fault in ('files', 'bytes', 'new_framework_builds', 'original_manifest_sha256', 'status'):
            with self.subTest(fault=fault):
                config, qualification = self.debug_envelopes()
                row = qualification['original_framework_reexport']
                row[fault] = row[fault] + 1 if type(row[fault]) is int else 'CHANGED'
                with self.assertRaises(RuntimeError):
                    local.validate_debug_control_binding(config, qualification, self.before)
        config, qualification = self.debug_envelopes()
        qualification['current_framework_builds'] = False
        with self.assertRaises(RuntimeError):
            local.validate_debug_control_binding(config, qualification, self.before)

    def test_debug_cannot_omit_or_disagree_about_failed_owner_continuation(self):
        for fault in ('config_missing', 'qualification_missing', 'both_missing', 'disagreement'):
            with self.subTest(fault=fault):
                config, qualification = self.debug_envelopes()
                if fault in ('config_missing', 'both_missing'): del config['postbuild_execution']
                if fault in ('qualification_missing', 'both_missing'): del qualification['postbuild_execution']
                if fault == 'disagreement': qualification['postbuild_execution']['started_at'] = 'CHANGED'
                with self.assertRaises(RuntimeError):
                    local.validate_debug_control_binding(config, qualification, self.before)

    def test_release_transport_keeps_three_separate_owners_for_both_variants(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                config, qualification = self.release_envelopes()
                config['platform'] = qualification['platform'] = platform
                proof = local.validate_release_debug_control_binding(config, qualification, self.before)
                self.assertEqual(proof['debug_execution_id'], local.FRESH_POSTBUILD_COMPILED_EXECUTION)
                self.assertFalse(proof['native_stageb_qualified'])
                self.assertNotIn(config['run_id'], (proof['debug_execution_id'],
                    proof['postbuild_provenance']['execution_id']))

    def test_release_cannot_drop_fresh_postbuild_or_borrow_either_owner(self):
        for fault in ('missing', 'compiler_uuid', 'continuation_uuid', 'descriptor'):
            with self.subTest(fault=fault):
                config, qualification = self.release_envelopes()
                if fault == 'missing':
                    del config['debug_execution_control']['postbuild_execution']
                    qualification['debug_execution_control'] = copy.deepcopy(config['debug_execution_control'])
                elif fault == 'compiler_uuid': config['run_id'] = local.FRESH_POSTBUILD_COMPILED_EXECUTION
                elif fault == 'continuation_uuid': config['run_id'] = self.post['execution_id']
                else: config['local_execution_sha256'] = self.before['execution_identity']['local_execution_sha256']
                with self.assertRaises(RuntimeError):
                    local.validate_release_debug_control_binding(config, qualification, self.before)

    def test_failed_or_unfinished_continuation_never_reaches_live_packager_observer(self):
        packer = runpy.run_path(str(ROOT / 'Scripts/CI/prepare-local-original-editor-input.py'))
        for status, phase in (('FAIL', 'COMPLETE'), (local.QUALIFIED, 'IN_PROGRESS')):
            with self.subTest(status=status, phase=phase):
                _, qualification = self.debug_envelopes()
                qualification.update(status=status, phase=phase)
                execution = {'postbuild_execution': copy.deepcopy(self.post), 'status': status, 'phase': phase}
                with mock.patch.object(packer['subprocess'], 'run') as observer:
                    with self.assertRaises(RuntimeError):
                        packer['collect_postbuild_execution'](
                            Path(self.post['root']), self.before, qualification, execution)
                    observer.assert_not_called()



DATA_SECOND = json.loads(gzip.decompress(
    (ROOT / 'Tests/HQ/original-editor-fresh-postbuild-provenance-134f.json.gz').read_bytes()))


class FreshPostbuildSuccessorControls(unittest.TestCase):
    def setUp(self):
        self.before = copy.deepcopy(DATA_SECOND['source_before'])
        self.post = copy.deepcopy(DATA_SECOND['postbuild_execution'])
        self.compiled = copy.deepcopy(self.post['compiled_control'])

    validate = FreshPostbuildAdmissionControls.validate
    debug_envelopes = FreshPostbuildAdmissionControls.debug_envelopes
    release_envelopes = FreshPostbuildAdmissionControls.release_envelopes

    def test_actual_successor_keeps_failed_predecessor_without_qualification(self):
        proof = self.validate()
        self.assertEqual(proof['execution_id'], local.FRESH_POSTBUILD_SECOND_EXECUTION)
        self.assertEqual(proof['controller_sha'], local.FRESH_POSTBUILD_SECOND_CONTROL['sha'])
        self.assertEqual(proof['files'], 119)
        self.assertFalse(proof['native_stageb_qualified'])
        prior = proof['predecessor_provenance']
        self.assertEqual(prior['execution_id'], local.FRESH_POSTBUILD_FIRST_EXECUTION)
        self.assertEqual(prior['status'], 'FAIL')
        self.assertFalse(prior['native_stageb_qualified'])
        config, qualification = self.debug_envelopes()
        result = local.validate_debug_control_binding(config, qualification, self.before)
        self.assertEqual(result['postbuild_provenance'], proof)

    def test_successor_requires_exactly_its_two_additional_predecessor_fields(self):
        for fault in ('predecessor', 'predecessor_anchor_sha256', 'both', 'extra'):
            with self.subTest(fault=fault):
                self.setUp()
                if fault in ('predecessor', 'both'): del self.post['predecessor']
                if fault in ('predecessor_anchor_sha256', 'both'): del self.post['predecessor_anchor_sha256']
                if fault == 'extra': self.post['invented_predecessor'] = {}
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_predecessor_body_raw_digest_and_closed_files_cannot_change(self):
        for fault in ('raw', 'body', 'file', 'export', 'descriptor', 'qualification'):
            with self.subTest(fault=fault):
                self.setUp(); prior = self.post['predecessor']
                if fault == 'raw': self.post['predecessor_anchor_sha256'] = 'f' * 64
                elif fault == 'body': prior['execution_id'] = local.FRESH_POSTBUILD_SECOND_EXECUTION
                elif fault == 'file': prior['original_files'].pop(next(iter(prior['original_files'])))
                elif fault == 'export': prior['partial_export_files'].pop(next(iter(prior['partial_export_files'])))
                elif fault == 'descriptor': prior['descriptor_sha256'] = 'f' * 64
                else: prior['qualification_transferred'] = True
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_successor_controller_and_anchor_file_membership_remain_exact(self):
        for fault in ('tree', 'missing_anchor', 'anchor_digest', 'extra_file', 'empty_profile'):
            with self.subTest(fault=fault):
                self.setUp(); files = self.post['controller']['files']
                if fault == 'tree': self.post['controller']['tree'] = 'f' * 40
                elif fault == 'missing_anchor': del files[local.FRESH_POSTBUILD_PREDECESSOR]
                elif fault == 'anchor_digest': files[local.FRESH_POSTBUILD_PREDECESSOR]['sha256'] = 'f' * 64
                elif fault == 'extra_file': files['Tools/OriginalEditor/ApplicationRelease/unknown'] = {'bytes': 1, 'sha256': 'f' * 64}
                else:
                    name = 'Tools/OriginalEditor/ApplicationRelease/application-native-simulator-source-fresh05.json'
                    files[name] = {'bytes': 0, 'sha256': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'}
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_actual_successor_uuid_cannot_downgrade_to_the_failed_first_controller(self):
        self.post['controller'] = copy.deepcopy(DATA['postbuild_execution']['controller'])
        self.post.pop('predecessor')
        self.post.pop('predecessor_anchor_sha256')
        with self.assertRaises(RuntimeError):
            self.validate()

    def test_successor_cannot_borrow_the_prior_uuid_or_predate_its_closed_anchor(self):
        for fault in ('uuid', 'time', 'evidence'):
            with self.subTest(fault=fault):
                self.setUp()
                if fault == 'uuid': self.post['execution_id'] = local.FRESH_POSTBUILD_FIRST_EXECUTION
                elif fault == 'time': self.post['started_at'] = self.post['original_inputs']['observed_at']
                else: self.post['evidence_root'] = self.post['predecessor']['evidence_root']
                with self.assertRaises(RuntimeError):
                    self.validate()

    def test_release_transport_preserves_all_four_distinct_owners(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                config, qualification = self.release_envelopes()
                config['platform'] = qualification['platform'] = platform
                proof = local.validate_release_debug_control_binding(config, qualification, self.before)
                self.assertEqual(proof['postbuild_provenance']['predecessor_provenance']['execution_id'],
                                 local.FRESH_POSTBUILD_FIRST_EXECUTION)
                self.assertFalse(proof['native_stageb_qualified'])
                config['run_id'] = local.FRESH_POSTBUILD_FIRST_EXECUTION
                with self.assertRaises(RuntimeError):
                    local.validate_release_debug_control_binding(config, qualification, self.before)

    def test_closed_failure_does_not_reach_packaging_as_an_accepted_successor(self):
        packer = runpy.run_path(str(ROOT / 'Scripts/CI/prepare-local-original-editor-input.py'))
        _, qualification = self.debug_envelopes()
        qualification.update(status='FAIL', phase='CONTINUATION_ORIGINAL_COMPILED_OUTPUTS')
        execution = {'postbuild_execution': copy.deepcopy(self.post),
                     'status': qualification['status'], 'phase': qualification['phase']}
        with mock.patch.object(packer['subprocess'], 'run') as observer:
            with self.assertRaises(RuntimeError):
                packer['collect_postbuild_execution'](
                    Path(self.post['root']), self.before, qualification, execution)
            observer.assert_not_called()


if __name__ == '__main__':
    unittest.main()
