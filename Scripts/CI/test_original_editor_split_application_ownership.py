#!/usr/bin/env python3
"""Current split Debug ownership controls over real original receipts.

These are source/admission controls, not SDK, app, UI or Release acceptance.
"""
import copy
import gzip
import json
from pathlib import Path
import unittest

import original_editor_application_ownership as local
import original_editor_current_hosted_ownership as original
import original_editor_hanlin_application_source as application

ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT / 'Scripts/CI/original-editor-split-debug-917570b6.inputs.json').read_bytes())
REVIEW = json.loads((ROOT / 'Scripts/CI/local-application-sdk-ownership-review-917570b6.json').read_bytes())
CONTRACT = {'pin': REVIEW['source_contract'], 'review': json.loads(
    (ROOT / REVIEW['source_contract']['path']).read_bytes())}
Q = json.loads(gzip.decompress((Path(__file__).resolve().parent /
    'fixtures/original-editor-split-debug-917570b6.json.gz').read_bytes()))['qualification']


def metadata():
    config, qualification = copy.deepcopy(CONFIG), copy.deepcopy(Q)
    admitted = {key: config[key] for key in ('source_sha', 'run_id', 'run_attempt',
        'producer_kind', 'local_execution_sha256', 'archive_sha256')}
    admitted.update(admission_path=REVIEW['admission']['path'],
        admission_sha256=REVIEW['admission']['sha256'],
        original_package_lock_sha256=REVIEW['original_package_lock']['sha256'])
    identity = original.producer_identity(config)
    profile = qualification['shared_runtime_ownership'][original.PROFILE_FIELD]
    admitted['shared_runtime'] = {
        'hanlin_source_mode': 'application-v1', 'ownership': qualification['shared_runtime_ownership'],
        'host_products': list(local.DIRECT_LINK_PRODUCTS),
        'implementation_modules': list(local.IMPLEMENTATION_MODULES),
        'host_application_source_contract': copy.deepcopy(CONTRACT),
        local.FIELD: {'schema': 'otzaria.local-application-distribution-ownership/1',
                      'binding': local.binding(identity, profile)}}
    return config, qualification, admitted


class SplitApplicationOwnershipControls(unittest.TestCase):
    def test_exact_actual_completed_cohort_and_application_pin(self):
        c, q, a = metadata()
        identity, profile = local.validate_cohort(c, q, a, CONTRACT)
        self.assertEqual(identity, q['shared_runtime_ownership']['producer'])
        self.assertEqual(application.application_variant(c)['path'], REVIEW['source_contract']['path'])
        self.assertFalse(profile['acceptance_granted'])
        self.assertFalse(local.app_contract(ROOT, a)['app_acceptance_granted'])

    def test_current_source_cannot_be_selected_as_release_or_device(self):
        for key, value in [('configuration', 'Release'), ('platform', 'iphoneos'),
                           ('variant', 'release-simulator'), ('schema', True)]:
            c = copy.deepcopy(CONFIG)
            c[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                application.application_variant(c)

    def test_unreviewed_compiler_source_tree_owner_and_archive_rejected(self):
        for key, value in [('source_sha', '0' * 40), ('source_tree', '0' * 40),
                           ('control_sha', '0' * 40), ('run_id', 'other-actual-run'),
                           ('archive_sha256', '0' * 64)]:
            c = copy.deepcopy(CONFIG)
            c[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.selected(c)

    def test_split_and_finalization_are_not_synthetic_postbuild(self):
        for key in ('split_host_execution', 'packaging_continuation', 'execution_control'):
            c = copy.deepcopy(CONFIG)
            c[key] = {}
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.selected(c)
        c = copy.deepcopy(CONFIG)
        c['postbuild_execution'] = {'status': 'PASS'}
        with self.assertRaises(RuntimeError):
            local.selected(c)

    def test_other_or_incomplete_qualification_rejected(self):
        for key, value in [('phase', 'FAILED'), ('external_consumer_build', 'NOT_RUN'),
                           ('control_sha', '0' * 40)]:
            c, q, a = metadata()
            q[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, CONTRACT)

    def test_source_contract_and_producer_lock_cannot_be_retargeted(self):
        for key in ('producerOwnershipSHA256', 'originalPackageLockSHA256'):
            c, q, a = metadata()
            altered = copy.deepcopy(CONTRACT)
            altered['review'][key] = '0' * 64
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, altered)
        c, q, a = metadata()
        altered = copy.deepcopy(CONTRACT)
        altered['pin']['sha256'] = '0' * 64
        with self.assertRaises(RuntimeError):
            local.validate_cohort(c, q, a, altered)

    def test_original_logging_owner_declaration_and_lock_remain_required(self):
        for field in ('host_module_definition_counts', 'shared_module_declarations'):
            c, q, _ = metadata()
            owner = q['shared_runtime_ownership']
            del owner[field]['Logging']
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                local.validate_profile(owner, original.producer_identity(c))
        c, q, _ = metadata()
        owner = q['shared_runtime_ownership']
        owner[original.PROFILE_FIELD]['original_package_lock_sha256'] = '0' * 64
        with self.assertRaises(RuntimeError):
            local.validate_profile(owner, original.producer_identity(c))

    def test_different_transported_admission_or_execution_is_rejected(self):
        for key in ('admission_sha256', 'local_execution_sha256', 'archive_sha256', 'run_id'):
            c, q, a = metadata()
            a[key] = 'changed'
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, CONTRACT)

    def test_app_contract_has_no_historical_or_missing_ownership_fallback(self):
        for key in (local.FIELD, 'implementation_modules', 'host_application_source_contract'):
            _, _, a = metadata()
            del a['shared_runtime'][key]
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.app_contract(ROOT, a)


if __name__ == '__main__':
    unittest.main(verbosity=2)
