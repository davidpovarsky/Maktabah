#!/usr/bin/env python3
"""Focused transport controls over the actual completed split Debug receipts."""
import copy
import gzip
import json
from pathlib import Path
import runpy
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
LOCAL = runpy.run_path(str(HERE / 'original_editor_local_admission.py'))
API = runpy.run_path(str(HERE / 'hq-original-editor-distribution.py'))


class SplitDebugAdmissionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with gzip.open(HERE / 'fixtures/original-editor-split-debug-917570b6.json.gz', 'rt') as stream:
            cls.fixture = json.load(stream)
        cls.temporary = tempfile.TemporaryDirectory(prefix='otz-split-debug-control-')
        cls.root = Path(cls.temporary.name)
        for name, raw in cls.fixture['receipt_raw'].items():
            path = cls.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(raw)

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def values(self):
        return copy.deepcopy(self.fixture['config']), copy.deepcopy(self.fixture['qualification'])

    def reject(self, mutate):
        config, qualification = self.values()
        mutate(config, qualification)
        with self.assertRaises((RuntimeError, ValueError)):
            LOCAL['validate_provenance'](self.root, config, qualification, API)

    def test_actual_completed_split_receipts(self):
        c, q = self.values()
        result = LOCAL['validate_provenance'](self.root, c, q, API)
        self.assertFalse(result['native_stageb_qualified'])
        proof = result['external_debug_controller_provenance']
        self.assertEqual(proof['controller_sha'], '3d6309af1e184636303017c0089cae33b6967b94')
        self.assertNotEqual(proof['compiler']['execution_id'], proof['consumer']['execution_id'])
        self.assertFalse(proof['new_native_or_release_acceptance'])
        self.assertEqual(result['archived_native_component_provenance']['original_native_producer_identity'],
                         q['heart']['original_native_producer_identity'])

    def test_wrong_source(self):
        self.reject(lambda c, q: c.update(source_sha='f34d0ffecf613c1219ac5bab00ae2bde2ca03507'))

    def test_wrong_native_source(self):
        self.reject(lambda c, q: q['heart'].update(native_source='0' * 40))

    def test_release_is_not_debug(self):
        self.reject(lambda c, q: c.update(configuration='Release'))

    def test_device_is_not_simulator(self):
        self.reject(lambda c, q: c.update(platform='iphoneos'))

    def test_new_release_controller_cannot_replace_debug_controller(self):
        self.reject(lambda c, q: c.update(control_sha='f' * 40))

    def test_wrong_qualification(self):
        self.reject(lambda c, q: c.update(qualification_sha256='0' * 64))

    def test_original_compiler_status_cannot_be_relabelled(self):
        self.reject(lambda c, q: q.update(original_framework_build='NOT_RUN'))

    def test_missing_real_consumer_receipt(self):
        self.reject(lambda c, q: c['local_receipts'].pop('split_consumer_result'))

    def test_aliased_consumer_and_compiler_identity(self):
        self.reject(lambda c, q: c['split_host_execution']['consumer'].update(
            execution_id=c['split_host_execution']['compiler']['execution_id']))

    def test_synthetic_postbuild_fields_rejected(self):
        self.reject(lambda c, q: c.update(postbuild_execution={}))

    def test_replaced_native_abi_receipt(self):
        self.reject(lambda c, q: c['local_receipts']['abi'].update(sha256='0' * 64))

    def test_missing_ownership_receipt(self):
        self.reject(lambda c, q: c['local_receipts'].pop('split_ownership'))

    def test_compiled_shared_ownership_changed(self):
        self.reject(lambda c, q: q['shared_runtime_ownership'].update(definition_count=1))

    def test_editor_ui_credit_cannot_be_added(self):
        self.reject(lambda c, q: q.update(native_editor_ui_tests=1))

    def test_receipt_file_bytes_changed(self):
        c, q = self.values()
        path = self.root / c['local_receipts']['split_consumer_result']['path']
        raw = path.read_bytes()
        try:
            path.write_bytes(raw + b'\n')
            with self.assertRaises(RuntimeError):
                LOCAL['validate_provenance'](self.root, c, q, API)
        finally:
            path.write_bytes(raw)

    def test_original_source_observation_changed(self):
        self.reject(lambda c, q: c['local_receipts']['source_after'].update(sha256='0' * 64))


if __name__ == '__main__':
    unittest.main(verbosity=2)
