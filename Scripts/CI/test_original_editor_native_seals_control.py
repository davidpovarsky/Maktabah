"""Closed N3 source provenance controls, with no producer acceptance.

The live immutable E5 observation is real. Carrier envelopes are explicitly
unqualified test inputs; no COMPLETE receipt or native result is synthesized.
"""
import copy
import gzip
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import original_editor_local_admission as local
import test_original_editor_archived_application_admission as archived
import test_original_editor_postbuild_control as legacy
import test_original_editor_postbuild_signing_control as previous

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads(gzip.decompress(
    (ROOT / 'Tests/HQ/original-editor-postbuild-provenance-fb546.json.gz').read_bytes()))
PACKER = archived.PACKER


class NativeSealsControlTests(unittest.TestCase):
    def setUp(self):
        self.post = copy.deepcopy(DATA['postbuild'])
        self.compiled = self.post['compiled_control']
        original = self.compiled['original_source_runner']
        self.before = {'head_sha': local.ARCHIVED_APPLICATION_SOURCE,
                       'execution_identity': self.post['compiled_owner'],
                       'source_inputs': {original['path']: {'sha256': original['sha256']}}}

    def validate(self, value=None):
        return local.validate_postbuild_execution(
            self.post if value is None else value, self.before, self.compiled)

    def debug_carrier(self):
        # This carrier is intentionally not qualified and never goes to a producer.
        config = {'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'configuration': 'Debug', 'platform': 'iphonesimulator',
            'control_sha': local.EXTERNAL_DEBUG_CONTROL['sha'],
            'execution_control': self.compiled, 'postbuild_execution': self.post}
        qualification = {**copy.deepcopy(config), 'status': 'UNQUALIFIED_TEST_CARRIER',
            'phase': 'PROVENANCE_CONTROL_ONLY', 'current_framework_builds': 0,
            'original_framework_build_origin': self.post['original_inputs']['original_evidence'],
            'original_framework_build_control': self.compiled,
            'original_framework_reexport': copy.deepcopy(local.POSTBUILD_REEXPORT),
            'finished_at': self.post['started_at']}
        return config, qualification

    def release_carrier(self, platform):
        identity = self.before['execution_identity']
        carrier = {key: identity[key] for key in (
            'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256')}
        carrier.update(observation=self.compiled, postbuild_execution=self.post)
        config = {'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'configuration': 'Release', 'platform': platform,
            'run_id': 'local-982ee038-3060-4af2-8c36-661e397317b7',
            'local_execution_sha256': 'b' * 64,
            'control_sha': local.POSTBUILD_NATIVE_SEALS_CONTROL['sha'],
            'debug_execution_control': carrier}
        return config, copy.deepcopy(config)

    def test_actual_e5_chain_preserves_all_three_debug_predecessor_owners(self):
        proof = self.validate()
        self.assertEqual(proof['files'], 90)
        self.assertEqual(proof['execution_id'], local.POSTBUILD_NATIVE_SEALS_EXECUTION)
        self.assertEqual(proof['compiled_execution_id'], local.POSTBUILD_COMPILED_EXECUTION)
        self.assertEqual(proof['compiled_control_sha'], local.EXTERNAL_DEBUG_CONTROL['sha'])
        self.assertEqual(proof['new_framework_builds'], 0)
        self.assertFalse(proof['native_stageb_qualified'])
        prior = proof['predecessor_provenance']
        self.assertEqual(prior['execution_id'], local.POSTBUILD_SIGNING_EXECUTION)
        self.assertEqual(prior['controller_sha'], local.POSTBUILD_SIGNING_CONTROL['sha'])
        self.assertEqual(prior['status'], 'FAIL')
        earlier = prior['earlier_predecessor_provenance']
        self.assertEqual(earlier['execution_id'], local.POSTBUILD_PREDECESSOR_EXECUTION)
        self.assertEqual(earlier['controller_sha'], local.POSTBUILD_CONTROL['sha'])
        self.assertEqual(earlier['status'], 'FAIL')
        self.assertFalse(prior['native_stageb_qualified'])
        self.assertFalse(earlier['native_stageb_qualified'])

    def test_exact_source_tuple_membership_and_nineteen_field_shape_are_required(self):
        for fault in ('controller', 'tree', 'legacy_map', 'missing_source', 'changed_source',
                      'empty_source', 'missing_predecessor', 'extra'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); control = value['controller']
                if fault == 'controller': control['sha'] = 'a' * 40
                elif fault == 'tree': control['tree'] = local.POSTBUILD_SIGNING_CONTROL['tree']
                elif fault == 'legacy_map': control['files'] = previous.DATA['postbuild']['controller']['files']
                elif fault == 'missing_source': control['files'].pop(local.POSTBUILD_RUNNER)
                elif fault == 'changed_source': control['files'][local.POSTBUILD_RUNNER]['sha256'] = 'b' * 64
                elif fault == 'empty_source':
                    control['files'][local.POSTBUILD_RUNNER].update(
                        bytes=0, sha256='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
                elif fault == 'missing_predecessor': value.pop('predecessor')
                else: value['automatic_fallback'] = True
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_each_complete_previous_failure_and_its_metadata_remain_immutable(self):
        for fault in ('replace_with_e3', 'omit_earlier', 'e4_status', 'e3_status',
                      'e4_uuid', 'e3_uuid', 'raw_mtime', 'raw_inode', 'partial_export', 'raw_pin'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); prior = value['predecessor']
                if fault == 'replace_with_e3': value['predecessor'] = prior['previous_predecessor']
                elif fault == 'omit_earlier': prior.pop('previous_predecessor')
                elif fault == 'e4_status': prior['status'] = 'PASS'
                elif fault == 'e3_status': prior['previous_predecessor']['status'] = 'PASS'
                elif fault == 'e4_uuid': prior['execution_id'] = value['execution_id']
                elif fault == 'e3_uuid': prior['previous_predecessor']['execution_id'] = prior['execution_id']
                elif fault == 'raw_mtime': next(iter(prior['original_files'].values()))['mtime_ns'] += 1
                elif fault == 'raw_inode': next(iter(prior['previous_predecessor']['original_files'].values()))['inode'] += 1
                elif fault == 'partial_export': next(iter(prior['partial_export_files'].values()))['sha256'] = 'a' * 64
                else:
                    value['controller']['files'][
                        'Tools/OriginalEditor/ApplicationRelease/postbuild02-closed-inputs.json']['sha256'] = 'c' * 64
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_real_e5_owner_cannot_be_borrowed_or_downgraded_to_either_older_route(self):
        for owner in (local.POSTBUILD_COMPILED_EXECUTION, local.POSTBUILD_PREDECESSOR_EXECUTION,
                      local.POSTBUILD_SIGNING_EXECUTION, 'local-aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa'):
            with self.subTest(owner=owner):
                value = copy.deepcopy(self.post); value['execution_id'] = owner
                with self.assertRaises(RuntimeError): self.validate(value)
        for data in (legacy.DATA, previous.DATA):
            with self.subTest(controller=data['postbuild']['controller']['sha']):
                value = copy.deepcopy(data['postbuild'])
                self.assertFalse(self.validate(value)['native_stageb_qualified'])
                value['execution_id'] = local.POSTBUILD_NATIVE_SEALS_EXECUTION
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_e5_cannot_predate_the_closed_e4_execution(self):
        value = copy.deepcopy(self.post); value['started_at'] = '2026-12-06T01:00:00+00:00'
        with self.assertRaisesRegex(RuntimeError, 'predates the closed predecessor'):
            self.validate(value)

    def test_unqualified_debug_carrier_cannot_drop_or_disagree_on_e5_chain(self):
        config, qualification = self.debug_carrier()
        proof = local.validate_debug_control_binding(config, qualification, self.before)
        self.assertFalse(proof['native_stageb_qualified'])
        self.assertNotEqual(qualification['status'], local.QUALIFIED)
        qualification['postbuild_execution']['predecessor'].pop('previous_predecessor')
        with self.assertRaises(RuntimeError):
            local.validate_debug_control_binding(config, qualification, self.before)
        config, qualification = self.debug_carrier()
        config.pop('postbuild_execution'); qualification.pop('postbuild_execution')
        with self.assertRaises(RuntimeError):
            local.validate_debug_control_binding(config, qualification, self.before)

    def test_release_carriers_keep_five_distinct_execution_owners(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                config, qualification = self.release_carrier(platform)
                proof = local.validate_release_debug_control_binding(config, qualification, self.before)
                self.assertFalse(proof['native_stageb_qualified'])
                self.assertEqual(proof['postbuild_provenance']['execution_id'],
                                 local.POSTBUILD_NATIVE_SEALS_EXECUTION)
                for owner in (local.POSTBUILD_COMPILED_EXECUTION, local.POSTBUILD_PREDECESSOR_EXECUTION,
                              local.POSTBUILD_SIGNING_EXECUTION, local.POSTBUILD_NATIVE_SEALS_EXECUTION):
                    config['run_id'] = owner
                    with self.assertRaises(RuntimeError):
                        local.validate_release_debug_control_binding(config, qualification, self.before)

    def test_actual_e4_failure_cannot_be_relabelled_with_the_new_controller(self):
        # The immutable actual FAIL is reused without inventing an E5 outcome.
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve(); evidence = root / 'build/evidence'
            distribution = root / 'build/distribution'
            evidence.mkdir(parents=True); distribution.mkdir()
            execution = copy.deepcopy(previous.DATA['actual_execution_status'])
            self.assertEqual(execution['status'], 'FAIL')
            execution.update(distribution=str(distribution), postbuild_execution=self.post)
            (evidence / 'execution.json').write_text(json.dumps(execution))
            (distribution / 'QUALIFICATION.json').write_text(json.dumps(execution))
            function = PACKER['prepare']; forbidden = mock.Mock(side_effect=AssertionError('FAIL reached collector'))
            with mock.patch.dict(function.__globals__, ROOT=root,
                    collect_external_debug_control=forbidden,
                    collect_archived_application_receipts=forbidden), \
                 mock.patch.object(PACKER['zipfile'], 'ZipFile') as archive:
                with self.assertRaisesRegex(RuntimeError, 'finished exact original SDK'):
                    function(root, evidence, root / 'build/abi.json', 'build/packet')
                forbidden.assert_not_called(); archive.assert_not_called()
            self.assertFalse((root / 'build/packet').exists())


if __name__ == '__main__':
    unittest.main()
