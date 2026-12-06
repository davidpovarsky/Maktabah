"""Actual failed f457 metadata exercises a closed provenance successor only.

Synthetic carrier envelopes below test routing/ownership predicates. They do not
qualify an editor, an artifact, a Release variant, or a simulator observation.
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

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads(gzip.decompress(
    (ROOT / 'Tests/HQ/original-editor-postbuild-provenance-f457.json.gz').read_bytes()))
PACKER = archived.PACKER


class PostbuildSigningControlTests(unittest.TestCase):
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

    def release(self, platform):
        identity = self.before['execution_identity']
        carrier = {key: identity[key] for key in (
            'source_sha', 'run_id', 'run_attempt', 'local_execution_sha256')}
        carrier.update(observation=copy.deepcopy(self.compiled),
                       postbuild_execution=copy.deepcopy(self.post))
        self.config = {'source_sha': local.ARCHIVED_APPLICATION_SOURCE,
            'abi_provenance': local.ARCHIVED_APPLICATION_SCHEMA,
            'configuration': 'Release', 'platform': platform,
            'run_id': 'local-982ee038-3060-4af2-8c36-661e397317b7',
            'local_execution_sha256': 'b' * 64,
            'control_sha': local.POSTBUILD_SIGNING_CONTROL['sha'],
            'debug_execution_control': carrier}
        self.qualification = copy.deepcopy(self.config)

    def test_actual_two_failed_executions_preserve_one_original_compiler(self):
        self.assertEqual(DATA['actual_execution_status']['status'], 'FAIL')
        self.assertEqual(DATA['actual_execution_status']['error'],
                         'Actual command failed: framework-signature-34')
        self.assertEqual(DATA['actual_execution_status']['external_consumer_build'], 'NOT_RUN')
        proof = self.validate()
        self.assertEqual(proof['files'], 75)
        self.assertEqual(proof['execution_id'], local.POSTBUILD_SIGNING_EXECUTION)
        self.assertEqual(proof['compiled_execution_id'], local.POSTBUILD_COMPILED_EXECUTION)
        self.assertEqual(proof['compiled_control_sha'], local.EXTERNAL_DEBUG_CONTROL['sha'])
        self.assertEqual(proof['new_framework_builds'], 0)
        self.assertFalse(proof['native_stageb_qualified'])
        prior = proof['predecessor_provenance']
        self.assertEqual(prior['execution_id'], local.POSTBUILD_PREDECESSOR_EXECUTION)
        self.assertEqual(prior['controller_sha'], local.POSTBUILD_CONTROL['sha'])
        self.assertEqual(prior['status'], 'FAIL')
        self.assertTrue(prior['original_failure_preserved'])
        self.assertFalse(prior['native_stageb_qualified'])

    def test_successor_requires_exactly_the_additional_predecessor_field(self):
        for fault in ('missing', 'extra', 'unknown_controller', 'legacy_controller'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post)
                if fault == 'missing': value.pop('predecessor')
                elif fault == 'extra': value['unreviewed_predecessor_fallback'] = True
                elif fault == 'unknown_controller': value['controller']['sha'] = 'a' * 40
                else: value['controller'] = copy.deepcopy(legacy.DATA['postbuild']['controller'])
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_predecessor_raw_source_and_complete_metadata_cannot_change(self):
        for fault in ('raw_sha', 'omit_raw', 'raw_bytes', 'raw_mode', 'raw_inode',
                      'mtime_one_ns', 'mtime_float', 'partial_hash', 'controller',
                      'compiled_owner', 'compiled_control', 'status', 'runtime', 'execution'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); prior = value['predecessor']
                raw = next(iter(prior['original_files'].values()))
                if fault == 'raw_sha':
                    value['controller']['files'][
                        'Tools/OriginalEditor/ApplicationRelease/postbuild01-closed-inputs.json']['sha256'] = 'a' * 64
                elif fault == 'omit_raw': prior['original_files'].pop(next(iter(prior['original_files'])))
                elif fault == 'raw_bytes': raw['bytes'] += 1
                elif fault == 'raw_mode': raw['mode'] ^= 1
                elif fault == 'raw_inode': raw['inode'] += 1
                elif fault == 'mtime_one_ns': raw['mtime_ns'] += 1
                elif fault == 'mtime_float': raw['mtime_ns'] = float(raw['mtime_ns'])
                elif fault == 'partial_hash':
                    next(iter(prior['partial_export_files'].values()))['sha256'] = 'c' * 64
                elif fault == 'controller': prior['controller']['sha'] = value['controller']['sha']
                elif fault == 'compiled_owner': prior['compiled_owner']['run_id'] = prior['execution_id']
                elif fault == 'compiled_control': prior['compiled_control']['controller']['sha'] = 'b' * 40
                elif fault == 'status': prior['status'] = 'PASS'
                elif fault == 'runtime': prior['verified_runtime_observations'] = ['en', 'he']
                else: prior['execution_id'] = value['execution_id']
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_successor_cannot_substitute_a_smaller_or_changed_controller_map(self):
        for fault in ('legacy_map', 'tree', 'missing', 'bytes', 'empty_source', 'empty_log_hash'):
            with self.subTest(fault=fault):
                value = copy.deepcopy(self.post); control = value['controller']
                if fault == 'legacy_map':
                    control['files'] = copy.deepcopy(legacy.DATA['postbuild']['controller']['files'])
                elif fault == 'tree': control['tree'] = local.POSTBUILD_CONTROL['tree']
                elif fault == 'missing': control['files'].pop(next(iter(control['files'])))
                elif fault == 'empty_source':
                    row = control['files'][local.POSTBUILD_RUNNER]
                    row.update(bytes=0, sha256='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
                elif fault == 'empty_log_hash':
                    control['files'][next(iter(local.POSTBUILD_SIGNING_EMPTY_LOGS))]['sha256'] = 'a' * 64
                else: next(iter(control['files'].values()))['bytes'] += 1
                with self.assertRaises(RuntimeError): self.validate(value)

    def test_actual_successor_uuid_cannot_borrow_prior_or_downgrade_its_route(self):
        for execution in (local.POSTBUILD_COMPILED_EXECUTION, local.POSTBUILD_PREDECESSOR_EXECUTION,
                          'local-aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa'):
            with self.subTest(execution=execution):
                value = copy.deepcopy(self.post); value['execution_id'] = execution
                with self.assertRaises(RuntimeError): self.validate(value)
        old = copy.deepcopy(legacy.DATA['postbuild'])
        self.assertEqual(self.validate(old)['files'], 56)
        old['execution_id'] = local.POSTBUILD_SIGNING_EXECUTION
        with self.assertRaises(RuntimeError): self.validate(old)

    def test_successor_must_start_after_the_recorded_failed_predecessor(self):
        value = copy.deepcopy(self.post)
        value['started_at'] = '2026-12-06T00:38:00+00:00'
        with self.assertRaisesRegex(RuntimeError, 'predates the closed predecessor'):
            self.validate(value)

    def test_debug_carrier_keeps_both_failures_as_provenance_only(self):
        proof = local.validate_debug_control_binding(self.config, self.qualification, self.before)
        self.assertEqual(proof['postbuild_provenance']['predecessor_provenance']['status'], 'FAIL')
        self.assertEqual(self.qualification['status'], 'FAIL')
        self.assertFalse(proof['native_stageb_qualified'])
        self.qualification['postbuild_execution'].pop('predecessor')
        with self.assertRaises(RuntimeError):
            local.validate_debug_control_binding(self.config, self.qualification, self.before)

    def test_both_release_carriers_keep_four_distinct_execution_owners(self):
        for platform in ('iphonesimulator', 'iphoneos'):
            with self.subTest(platform=platform):
                self.setUp(); self.release(platform)
                proof = local.validate_release_debug_control_binding(
                    self.config, self.qualification, self.before)
                self.assertEqual(proof['debug_execution_id'], local.POSTBUILD_COMPILED_EXECUTION)
                self.assertEqual(proof['postbuild_provenance']['execution_id'], local.POSTBUILD_SIGNING_EXECUTION)
                self.assertEqual(proof['postbuild_provenance']['predecessor_provenance']['execution_id'],
                                 local.POSTBUILD_PREDECESSOR_EXECUTION)
                self.assertFalse(proof['native_stageb_qualified'])
                for owner in (local.POSTBUILD_COMPILED_EXECUTION, local.POSTBUILD_SIGNING_EXECUTION,
                              local.POSTBUILD_PREDECESSOR_EXECUTION):
                    self.config['run_id'] = owner
                    with self.assertRaises(RuntimeError):
                        local.validate_release_debug_control_binding(
                            self.config, self.qualification, self.before)

    def test_legacy_route_cannot_receive_an_unreviewed_predecessor(self):
        old = copy.deepcopy(legacy.DATA['postbuild'])
        old['predecessor'] = copy.deepcopy(self.post['predecessor'])
        with self.assertRaises(RuntimeError): self.validate(old)

    def test_actual_signature_failure_stops_before_collectors_or_archive(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve(); evidence = root / 'build/evidence'
            distribution = root / 'build/distribution'
            evidence.mkdir(parents=True); distribution.mkdir()
            execution = copy.deepcopy(DATA['actual_execution_status'])
            execution['distribution'] = str(distribution)
            (evidence / 'execution.json').write_text(json.dumps(execution))
            (distribution / 'QUALIFICATION.json').write_text(json.dumps(execution))
            function = PACKER['prepare']
            forbidden = mock.Mock(side_effect=AssertionError('FAIL reached a collector'))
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
