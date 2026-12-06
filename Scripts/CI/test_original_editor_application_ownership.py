#!/usr/bin/env python3
"""Guard controls using exact published metadata and explicit fake symbol boundaries.
No compiler, executable app, SDK producer, UI or release acceptance is claimed.
"""
import copy
import gzip
import json
from pathlib import Path
import unittest
from unittest.mock import patch

import original_editor_application_ownership as local
import original_editor_current_hosted_ownership as hosted
import original_editor_shared_runtime as shared

ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT / local.REVIEW['admission']['path']).read_bytes())
Q = json.loads(gzip.decompress((Path(__file__).resolve().parent /
    'fixtures/local-application-ownership-f34/QUALIFICATION.json.gz').read_bytes()))
CONTRACT = {'pin': local.REVIEW['source_contract'], 'review': json.loads(
    (ROOT / local.REVIEW['source_contract']['path']).read_bytes())}


def metadata():
    config, qualification = copy.deepcopy(CONFIG), copy.deepcopy(Q)
    admitted = {key: config[key] for key in ('source_sha', 'run_id', 'run_attempt',
        'producer_kind', 'local_execution_sha256', 'archive_sha256')}
    admitted.update(admission_path=local.REVIEW['admission']['path'],
        admission_sha256=local.REVIEW['admission']['sha256'],
        original_package_lock_sha256=local.REVIEW['original_package_lock']['sha256'])
    identity = hosted.producer_identity(config)
    profile = qualification['shared_runtime_ownership'][hosted.PROFILE_FIELD]
    admitted['shared_runtime'] = {
        'hanlin_source_mode': 'application-v1', 'ownership': qualification['shared_runtime_ownership'],
        'host_products': list(local.DIRECT_LINK_PRODUCTS),
        'implementation_modules': list(local.IMPLEMENTATION_MODULES),
        'host_application_source_contract': copy.deepcopy(CONTRACT),
        local.FIELD: {'schema': 'otzaria.local-application-distribution-ownership/1',
                      'binding': local.binding(identity, profile)}}
    return config, qualification, admitted


class LocalApplicationOwnershipControls(unittest.TestCase):
    def test_exact_published_metadata_and_original_source_pin(self):
        c, q, a = metadata()
        identity, profile = local.validate_cohort(c, q, a, CONTRACT)
        self.assertEqual(identity, q['shared_runtime_ownership']['producer'])
        self.assertEqual(len(local.DIRECT_LINK_PRODUCTS), 12)
        self.assertEqual(len(local.IMPLEMENTATION_MODULES), 13)
        self.assertFalse(profile['acceptance_granted'])

    def test_old_hosted_selector_still_rejects_actual_local_owner(self):
        c, q, _ = metadata()
        with self.assertRaisesRegex(RuntimeError, 'explicit reviewed selector'):
            hosted.selected(c, q['shared_runtime_ownership'])

    def test_missing_explicit_mode_does_not_fall_back(self):
        c, q, _ = metadata()
        del c['shared_runtime']['hanlin_source_mode']
        with self.assertRaises(RuntimeError):
            local.selected(c)
        with self.assertRaises(RuntimeError):
            hosted.selected(c, q['shared_runtime_ownership'])

    def test_missing_or_unknown_explicit_pin_is_rejected(self):
        for pin in (None, {}, {'path': 'foreign.json', 'sha256': '0' * 64}):
            c, _, _ = metadata()
            c['shared_runtime']['host_application_source_contract'] = pin
            with self.subTest(pin=pin), self.assertRaises(RuntimeError):
                local.selected(c)

    def test_source_tree_owner_attempt_transport_and_variant_are_closed(self):
        changes = [('source_sha', '0' * 40), ('source_tree', '0' * 40),
                   ('run_id', 'local-unreviewed'), ('run_attempt', 2), ('run_attempt', True),
                   ('producer_kind', 'github-actions'), ('configuration', 'Release'),
                   ('platform', 'iphoneos'), ('schema', 'otzaria.original-editor.production-input/1'),
                   ('local_execution_sha256', '0' * 64), ('archive_sha256', '0' * 64)]
        for key, value in changes:
            c, _, _ = metadata()
            c[key] = value
            with self.subTest(key=key, value=value), self.assertRaises(RuntimeError):
                local.selected(c)

    def test_hosted_aliases_are_rejected(self):
        for key, value in [(hosted.FIELD, hosted.SELECTOR),
                           ('hosted_input_schema', 'otzaria.hosted-original-editor-input/1'),
                           ('artifact_kind', 'private-release-asset')]:
            c, _, _ = metadata()
            c[key] = copy.deepcopy(value)
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.selected(c)

    def test_compiled_control_and_continuation_cannot_be_retargeted(self):
        for key in ('execution_control', 'postbuild_execution'):
            c, _, _ = metadata()
            c[key] = {}
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.selected(c)

    def test_unfinished_or_other_qualification_is_rejected(self):
        for key, value in [('phase', 'FAILED'), ('status', 'FAIL'),
                           ('external_consumer_build', 'NOT_RUN'), ('original_framework_build', 'NOT_RUN'),
                           ('control_sha', '0' * 40)]:
            c, q, a = metadata()
            q[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, CONTRACT)

    def test_missing_implementation_or_logging_or_alias_is_rejected(self):
        for field, module in [('host_module_definition_counts', 'AI_Hanlin'),
                              ('host_module_definition_counts', 'Logging'),
                              ('shared_module_declarations', 'Logging')]:
            c, q, _ = metadata()
            owner = q['shared_runtime_ownership']
            del owner[field][module]
            with self.subTest(field=field, module=module), self.assertRaises(RuntimeError):
                local.validate_profile(owner, hosted.producer_identity(c))

    def test_logging_revision_adoption_and_lock_cannot_drift(self):
        for key, value in [('application_revision_pin_adoption', {}),
                           ('original_package_lock_sha256', '0' * 64),
                           ('existing_seal_sha256', '0' * 64), ('acceptance_granted', True)]:
            c, q, _ = metadata()
            owner = q['shared_runtime_ownership']
            owner[hosted.PROFILE_FIELD][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_profile(owner, hosted.producer_identity(c))

    def test_source_contract_owner_or_lock_mismatch_is_rejected(self):
        for key in ('producerOwnershipSHA256', 'originalPackageLockSHA256'):
            c, q, a = metadata()
            pin = copy.deepcopy(CONTRACT)
            pin['review'][key] = '0' * 64
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, pin)

    def test_provider_admission_source_binding_cannot_be_replaced(self):
        for key, value in [('admission_path', 'foreign.json'), ('admission_sha256', '0' * 64),
                           ('producer_kind', 'github-actions'), ('run_id', 'other'),
                           ('local_execution_sha256', '0' * 64), ('archive_sha256', '0' * 64)]:
            c, q, a = metadata()
            a[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.validate_cohort(c, q, a, CONTRACT)

    def test_app_contract_is_explicit_local_and_has_no_app_credit(self):
        _, _, a = metadata()
        binding = local.app_contract(ROOT, a)
        self.assertFalse(binding['app_acceptance_granted'])
        self.assertEqual(binding['source_review_sha256'], local.REVIEW_SHA256)
        self.assertEqual(binding['dependency_module_owners'], local.REVIEW['dependency_module_owners'])

    def test_missing_app_proof_or_implementation_is_rejected(self):
        for key in (local.FIELD, 'implementation_modules', 'host_application_source_contract'):
            _, _, a = metadata()
            del a['shared_runtime'][key]
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.app_contract(ROOT, a)

    def test_app_source_owner_or_mode_drift_is_rejected(self):
        for key in ('source_sha', 'run_id', 'admission_sha256', 'local_execution_sha256', 'archive_sha256'):
            _, _, a = metadata()
            a[key] = 'changed'
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                local.app_contract(ROOT, a)
        _, _, a = metadata()
        a['shared_runtime']['hanlin_source_mode'] = 'packages-v1'
        with self.assertRaises(RuntimeError):
            local.app_contract(ROOT, a)

    def test_app_dispatch_cannot_fall_back_when_local_field_remains(self):
        _, _, a = metadata()
        a['shared_runtime']['hanlin_source_mode'] = 'packages-v1'
        with self.assertRaisesRegex(RuntimeError, 'cannot fall back'):
            shared.verify_app_ownership(ROOT, a, Path('/not-an-app'), Path('/unused'), None)

    def test_unique_provider_algorithm_is_original_and_complete(self):
        _, q, a = metadata()
        binding = local.app_contract(ROOT, a)
        symbols = {'AnytypeOriginalEditor.framework': {
            '_$s' + str(len(m)) + m + 'ExplicitSyntheticBoundary' for m in local.IMPLEMENTATION_MODULES},
            hosted.LOGGING_OWNER + '.framework': {'_$s7LoggingExplicitSyntheticBoundary'}}
        topology = q['shared_runtime_ownership'][hosted.PROFILE_FIELD]['binary_identity']
        with patch.object(hosted, 'observe_images', return_value=topology):
            proof = local.verify_app_modules(a, Path('/explicit-fake-boundary'), symbols, binding)
            self.assertEqual(proof['schema'], local.APP_SCHEMA)
            self.assertEqual(set(proof['module_definition_counts']), set(local.IMPLEMENTATION_MODULES) | {'Logging'})
            self.assertFalse(proof['app_acceptance_granted'])
            symbols['Wrong.framework'] = {'_$s7LoggingExplicitSyntheticBoundary'}
            with self.assertRaisesRegex(RuntimeError, 'duplicate module provider'):
                local.verify_app_modules(a, Path('/explicit-fake-boundary'), symbols, binding)

    def test_reuse_preserves_original_image_and_binding_guards(self):
        _, q, a = metadata()
        binding = local.app_contract(ROOT, a)
        topology = q['shared_runtime_ownership'][hosted.PROFILE_FIELD]['binary_identity']
        proof = {'schema': local.APP_SCHEMA, 'binding': binding, 'app_acceptance_granted': False,
            'module_definition_counts': {m: 1 for m in [*local.IMPLEMENTATION_MODULES, 'Logging']},
            'selected_definitions_sha256': 'a' * 64, 'image_topology': topology}
        previous = {local.FIELD: proof, 'image_sha256': {n + '.framework': row['sha256'] for n, row in topology.items()}}
        with patch.object(hosted, 'observe_images', return_value=topology):
            local.validate_reuse(binding, previous, Path('/explicit-fake-boundary'))
            altered = copy.deepcopy(previous)
            altered[local.FIELD]['binding']['admission_sha256'] = '0' * 64
            with self.assertRaises(RuntimeError):
                local.validate_reuse(binding, altered, Path('/explicit-fake-boundary'))
            altered = copy.deepcopy(previous)
            altered['image_sha256']['Logger.framework'] = '0' * 64
            with self.assertRaises(RuntimeError):
                local.validate_reuse(binding, altered, Path('/explicit-fake-boundary'))
        with patch.object(hosted, 'observe_images', return_value={}):
            with self.assertRaises(RuntimeError):
                local.validate_reuse(binding, previous, Path('/explicit-fake-boundary'))

    def test_reuse_cannot_accept_hosted_alias_or_missing_local_proof(self):
        for previous in ({}, {hosted.FIELD: {}}, {local.FIELD: {'schema': 'otzaria.current-hosted-app-module-ownership/1'}}):
            with self.subTest(keys=list(previous)), self.assertRaises(RuntimeError):
                local.validate_reuse({}, previous, Path('/must-not-be-read'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
