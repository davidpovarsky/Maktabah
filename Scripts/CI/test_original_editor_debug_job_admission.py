#!/usr/bin/env python3
"""Counterfactual protocol controls; synthetic records confer no SDK/UI credit."""
import copy
import importlib.util
import json
from pathlib import Path
import runpy
import tempfile
import unittest

import original_editor_current_hosted_ownership as current
import original_editor_debug_job_admission as scoped
import original_editor_hosted_admission as hosted

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('debug_scope_existing_controls',
    HERE / 'test_original_editor_current_hosted_ownership.py')
original = importlib.util.module_from_spec(spec)
spec.loader.exec_module(original)


class DebugScopeControls(unittest.TestCase):
    def setUp(self):
        # Keep the original source/native/compiler fixture and original symbol
        # topology; change only explicitly synthetic producer metadata.
        case = original.CurrentHostedRouteControls(methodName='runTest')
        case.setUp()
        self.addCleanup(case.doCleanups)
        f = case.fixture
        def replace(value):
            if isinstance(value, dict):
                return {key: replace(item) for key, item in value.items()}
            if isinstance(value, list):
                return [replace(item) for item in value]
            if value == current.REVIEW['sdk_source_sha']:
                return scoped.SOURCE_SHA
            if type(value) is int and value == 101:
                return scoped.RUN_ID
            if value == '101':
                return str(scoped.RUN_ID)
            return value
        for name in ('config', 'before', 'original', 'qualification', 'packet', 'observed'):
            setattr(f, name, replace(getattr(f, name)))
        f.config.update(source_tree=scoped.SOURCE_TREE, repository_id=scoped.REPOSITORY_ID,
                        run_id=scoped.RUN_ID, job_id=scoped.JOB_ID)
        f.config[current.FIELD] = current.selector_for_source(scoped.SOURCE_SHA, scoped.SOURCE_TREE)
        f.config[scoped.FIELD] = copy.deepcopy(scoped.SELECTOR)
        f.before['source_inputs'].update(copy.deepcopy(current.REVIEW_38D['required_source_inputs']))
        rows = f.config['hosted_transport']['assets']
        for role, pin in scoped.SOURCE_ASSETS.items():
            rows[role]['source'] = copy.deepcopy(pin)
            rows[role]['mirror'] = {**pin, 'id': pin['id'] + 1000000, 'name': 'SYNTHETIC-' + pin['name']}
        for role, key in [('framework_archive', 'archive_sha256'),
                          ('framework_distribution', 'distribution_manifest_sha256'),
                          ('qualification', 'qualification_sha256'), ('original_source', 'original_source_sha256'),
                          ('hanlin_source', 'hanlin_source_sha256')]:
            f.config[key] = scoped.SOURCE_ASSETS[role]['digest'][7:]
        f.config['archive_bytes'] = scoped.SOURCE_ASSETS['framework_archive']['size']
        f.observed['repository']['id'] = scoped.REPOSITORY_ID
        f.observed['run']['repository']['id'] = scoped.REPOSITORY_ID
        f.observed['run']['head_repository']['id'] = scoped.REPOSITORY_ID
        f.observed['run'].update(id=scoped.RUN_ID, conclusion='failure')
        f.observed['job'].update(id=scoped.JOB_ID, run_id=scoped.RUN_ID, runner_id=1000028134,
            runner_name='GitHub Actions 1000028134', started_at='2026-12-01T06:12:09Z',
            completed_at='2026-12-01T07:01:43Z')
        f.observed['release'].update(id=scoped.RELEASE_ID,
            tag_name='otzaria-hosted-abi-inputs-20261129-70cc7fe2',
            target_commitish='52a62b04817d279ed560396fa5f57a1662372ace',
            assets=[{**pin, 'created_at': '2026-12-01T06:30:00Z'} for pin in scoped.SOURCE_ASSETS.values()])
        f.observed['packet_asset'] = copy.deepcopy(scoped.SOURCE_ASSETS['packet'])
        f.packet.update(source_tree=scoped.SOURCE_TREE, run_id=scoped.RUN_ID, release_id=scoped.RELEASE_ID,
            job={**f.observed['job'], 'status': 'in_progress', 'conclusion': None},
            inputs={role: copy.deepcopy(pin) for role, pin in scoped.SOURCE_ASSETS.items()
                    if role in hosted.INPUT_ROLES},
            raw_output_retention=copy.deepcopy(scoped.SOURCE_ASSETS['raw_output_retention']))
        self.fixture = f

    def producer(self, *, config=None, packet=None, observed=None):
        f = self.fixture
        return hosted.validate_producer_metadata(config or f.config, packet or f.packet, observed or f.observed)

    def source(self):
        f = self.fixture
        return hosted.validate_source_qualification(f.config, f.qualification, f.before, f.before,
                                                    f.original, original.LEGACY['SDK'])

    def test_explicit_successful_debug_job_preserves_failed_workflow_and_packet(self):
        before = copy.deepcopy((self.fixture.packet, self.fixture.observed))
        proof = self.producer()
        self.assertEqual(proof['workflow_conclusion'], 'failure')
        self.assertEqual(proof['job_conclusion'], 'success')
        self.assertEqual(proof['packet_job_snapshot_status'], 'in_progress')
        self.assertEqual((self.fixture.packet, self.fixture.observed), before)
        self.assertFalse(proof['native_stageb_qualified'])
        self.assertFalse(proof[scoped.FIELD]['app_native_acceptance_granted'])

    def test_unmarked_failed_run_is_still_rejected(self):
        config = copy.deepcopy(self.fixture.config)
        del config[scoped.FIELD]
        with self.assertRaisesRegex(RuntimeError, 'successful owned push'):
            self.producer(config=config)

    def test_unmarked_success_retains_original_behavior(self):
        config, observed = copy.deepcopy((self.fixture.config, self.fixture.observed))
        del config[scoped.FIELD]
        observed['run']['conclusion'] = 'success'
        proof = self.producer(config=config, observed=observed)
        self.assertNotIn(scoped.FIELD, proof)
        self.assertNotIn('workflow_conclusion', proof)

    def test_marked_whole_run_must_not_be_relabelled_as_success(self):
        for state in ('success', 'cancelled', None):
            observed = copy.deepcopy(self.fixture.observed)
            observed['run']['conclusion'] = state
            with self.subTest(state=state), self.assertRaises(RuntimeError):
                self.producer(observed=observed)

    def test_pending_failed_cancelled_or_wrong_debug_job_is_rejected(self):
        for field, value in [('status', 'in_progress'), ('conclusion', 'failure'),
                             ('conclusion', 'cancelled'), ('id', scoped.JOB_ID + 1),
                             ('run_attempt', True), ('head_sha', 'f' * 40),
                             ('runner_id', 1000028135), ('labels', ['self-hosted', 'xcode-27']),
                             ('completed_at', '2026-12-01T07:01:44Z')]:
            observed = copy.deepcopy(self.fixture.observed)
            observed['job'][field] = value
            with self.subTest(field=field, value=value), self.assertRaises(RuntimeError):
                self.producer(observed=observed)

    def test_run_identity_event_repository_and_attempt_cannot_change(self):
        for field, value in [('run_attempt', True), ('id', scoped.RUN_ID + 1), ('event', 'workflow_dispatch'),
                             ('head_branch', 'other'), ('path', '.github/workflows/other.yml'),
                             ('repository', {'id': scoped.REPOSITORY_ID, 'full_name': 'other/repo'})]:
            observed = copy.deepcopy(self.fixture.observed)
            observed['run'][field] = value
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                self.producer(observed=observed)

    def test_immutable_packet_snapshot_is_not_rewritten_after_job_completion(self):
        packet = copy.deepcopy(self.fixture.packet)
        packet['job'].update(status='completed', conclusion='success')
        with self.assertRaisesRegex(RuntimeError, 'packet snapshot'):
            self.producer(packet=packet)

    def test_selector_is_exact_and_type_sensitive(self):
        for key in scoped.SELECTOR:
            config = copy.deepcopy(self.fixture.config)
            del config[scoped.FIELD][key]
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                self.producer(config=config)
        for selector in (None, {}, {**scoped.SELECTOR, 'archive_accepted': 0},
                         {**scoped.SELECTOR, 'future_source_allowed': True}):
            config = copy.deepcopy(self.fixture.config)
            config[scoped.FIELD] = selector
            with self.subTest(selector=selector), self.assertRaises(RuntimeError):
                self.producer(config=config)

    def test_exact_source_tree_profile_and_job_scope_are_required(self):
        for field, value in [('source_sha', 'f' * 40), ('source_tree', 'e' * 40),
                             ('run_id', scoped.RUN_ID + 1), ('job_id', scoped.JOB_ID + 1),
                             ('run_attempt', True), ('repository_id', scoped.REPOSITORY_ID + 1),
                             (current.FIELD, current.SELECTOR)]:
            config = copy.deepcopy(self.fixture.config)
            config[field] = value
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                self.producer(config=config)

    def test_every_original_asset_id_size_and_digest_remains_exact(self):
        for role in scoped.SOURCE_ASSETS:
            for field, value in [('id', 1), ('size', 1), ('digest', 'sha256:' + 'f' * 64)]:
                config = copy.deepcopy(self.fixture.config)
                config['hosted_transport']['assets'][role]['source'][field] = value
                # Even a self-consistent modified mirror mapping is insufficient.
                config['hosted_transport']['assets'][role]['mirror'][field] = value
                with self.subTest(role=role, field=field), self.assertRaises(RuntimeError):
                    self.producer(config=config)

    def test_original_asset_creation_time_and_private_state_still_required(self):
        for field, value in [('draft', False), ('published_at', '2026-12-01T07:30:00Z'),
                             ('target_commitish', 'f' * 40)]:
            observed = copy.deepcopy(self.fixture.observed)
            observed['release'][field] = value
            with self.subTest(field=field), self.assertRaises(RuntimeError):
                self.producer(observed=observed)
        observed = copy.deepcopy(self.fixture.observed)
        observed['release']['assets'][0]['created_at'] = '2026-12-01T08:00:00Z'
        with self.assertRaisesRegex(RuntimeError, 'outside its successful job'):
            self.producer(observed=observed)

    def test_all_original_required_steps_must_have_actually_succeeded(self):
        for index in range(len(self.fixture.observed['job']['steps'])):
            for change in ('missing', 'failure', 'skipped', 'duplicate'):
                observed = copy.deepcopy(self.fixture.observed)
                steps = observed['job']['steps']
                if change == 'missing':
                    steps.pop(index)
                elif change == 'duplicate':
                    steps.append(copy.deepcopy(steps[index]))
                else:
                    steps[index]['conclusion'] = change
                with self.subTest(index=index, change=change), self.assertRaises(RuntimeError):
                    self.producer(observed=observed)

    def test_release_device_archive_or_another_configuration_cannot_use_marker(self):
        for field, value in [('variant', 'release-simulator'), ('variant', 'release-device'),
                             ('configuration', 'Release'), ('platform', 'iphoneos'),
                             ('schema', hosted.PRODUCTION_SCHEMA), ('architectures', ['x86_64']),
                             ('signing_team_id', 'NA6HPWARQ2'), ('archive_accepted', False)]:
            config = copy.deepcopy(self.fixture.config)
            config[field] = value
            with self.subTest(field=field, value=value), self.assertRaises(RuntimeError):
                self.producer(config=config)

    def test_full_three_loader_explicitly_rejects_scoped_debug(self):
        routes = runpy.run_path(str(HERE / 'original_editor_hosted_routes.py'))
        variants = {'debug-simulator': ('Debug', 'iphonesimulator'),
                    'release-simulator': ('Release', 'iphonesimulator'), 'release-device': ('Release', 'iphoneos')}
        manifest = {'schema': routes['SCHEMA'], 'status': routes['STATUS'],
            'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset',
            'sdk_source_sha': scoped.SOURCE_SHA, 'sdk_source_tree': scoped.SOURCE_TREE,
            'native_source_tree': 'd' * 40, 'run_id': scoped.RUN_ID, 'run_attempt': 1,
            'signing_team_id': 'NA6HPWARQ2',
            'routes': {name: {'configuration': values[0], 'platform': values[1],
                              'admission_path': name + '.json', 'admission_sha256': 'f' * 64}
                       for name, values in variants.items()}}
        api = {'require': hosted.require, 'VARIANTS': variants,
            'committed_json': lambda root, name: (manifest, 'e' * 64) if name == 'routes.json'
                                                  else (self.fixture.config, 'f' * 64),
            'owned': lambda root, name, prefix: HERE / Path(name).name}
        with self.assertRaisesRegex(RuntimeError, 'full-three Release/device/archive'):
            routes['load'](HERE, 'routes.json', api)

    def test_source_qualification_keeps_original_native_compiler_and_en_he_gates(self):
        self.source()
        original_qualification = copy.deepcopy(self.fixture.qualification)
        for change in ('native', 'compiler', 'framework', 'en', 'he', 'owner', 'logging'):
            self.fixture.qualification = copy.deepcopy(original_qualification)
            q = self.fixture.qualification
            if change == 'native':
                q['heart']['native_receipts_modified'] = True
            elif change == 'compiler':
                q['heart']['reviewed_private_compiler_source_adoption']['native_builds_replayed'] = 1
            elif change == 'framework':
                q['external_consumer_build'] = 'FAIL'
            elif change in ('en', 'he'):
                q['verified_runtime_observations'] = [row for row in q['verified_runtime_observations']
                                                       if row['language'] != change]
            elif change == 'owner':
                q['shared_runtime_ownership']['shared_host_products'].remove('AI_Hanlin')
            else:
                q['shared_runtime_ownership'].pop(current.PROFILE_FIELD)
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                self.source()

    def test_all_49_exact_source_records_require_bytes_blob_digest_and_presence(self):
        self.source()
        self.assertEqual(len(current.REVIEW_38D['required_source_inputs']), 49)
        for name, expected in current.REVIEW_38D['required_source_inputs'].items():
            for change in ('absent', 'bytes', 'git_blob', 'sha256'):
                self.fixture.before['source_inputs'][name] = copy.deepcopy(expected)
                if change == 'absent':
                    del self.fixture.before['source_inputs'][name]
                else:
                    self.fixture.before['source_inputs'][name][change] = (
                        expected[change] + 1 if change == 'bytes' else 'f' * len(expected[change]))
                with self.subTest(name=name, change=change), self.assertRaises(RuntimeError):
                    self.source()
                self.fixture.before['source_inputs'][name] = copy.deepcopy(expected)

    def test_all_three_reviewed_source_selectors_are_independent(self):
        self.assertEqual(len(current.SOURCE_REVIEWS), 3)
        for pin, review in current.SOURCE_REVIEWS:
            selector = current.selector_for_source(review['sdk_source_sha'], review['sdk_source_tree'])
            self.assertEqual(selector['source_review_sha256'], pin)
            for other_pin, other in current.SOURCE_REVIEWS:
                if pin == other_pin:
                    continue
                config = copy.deepcopy(self.fixture.config)
                config.update(source_sha=other['sdk_source_sha'], source_tree=other['sdk_source_tree'])
                config[current.FIELD] = selector
                with self.subTest(pin=pin, other=other_pin), self.assertRaises(RuntimeError):
                    current.selected(config)
        self.assertEqual(current.SELECTOR['source_review_sha256'], current.REVIEW_SHA256)
        self.assertEqual(len(current.IMPLEMENTATION_MODULES), 13)
        self.assertEqual(len(current.DIRECT_LINK_PRODUCTS), 12)
        self.assertEqual(current.LOGGING_OWNER, 'Logging_35C93DA702091ECE_PackageProduct')


if __name__ == '__main__':
    unittest.main()
