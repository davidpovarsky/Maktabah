#!/usr/bin/env python3
"""Actual file/Git controls with synthetic unsigned IPA and service metadata only."""
import copy
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


MOD = module('private_testflight_retention', HERE / 'retain-testflight-private-evidence.py')
PRIOR = module('prior_private_transport_fixture', HERE / 'test-retain-current-miniapps-evidence.py')


class FakeAPI(PRIOR.FakeAPI):
    """An explicit service double using the documented wrapped Actions jobs shape."""
    def __init__(self, context, job):
        super().__init__(context)
        self.job = job
        self.jobs_rows = None
        self.jobs_requests = []
        self.observations = 0
        self.change_job_after_archive = False
        self.unwrapped_jobs = False

    def request(self, endpoint, method='GET', payload=None):
        if '/attempts/' in endpoint and '/jobs?' in endpoint:
            self.jobs_requests.append(endpoint)
            page = int(parse_qs(urlsplit(endpoint).query)['page'][0])
            if page == 1:
                self.observations += 1
            rows = copy.deepcopy(self.jobs_rows if self.jobs_rows is not None else [self.job])
            if self.change_job_after_archive and self.observations > 1:
                rows[0]['id'] += 1
            selected = rows[(page - 1) * 100:page * 100]
            return selected if self.unwrapped_jobs else {'total_count': len(rows), 'jobs': selected}
        value = super().request(endpoint, method, payload)
        if '/actions/runs/' in endpoint:
            value['run_number'] = self.context['run_number']
        return value

    def paged(self, endpoint):
        if '/jobs' in endpoint:
            raise AssertionError('Actions job discovery cannot use a release-list parser')
        return super().paged(endpoint)


class TestFlightBoundaries(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-testflight-retention-control-')
        self.root = Path(self.temporary.name).resolve()
        for name in (MOD.SCRIPT, MOD.TRANSPORT):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((HERE / Path(name).name).read_bytes())
        path = self.root / MOD.WORKFLOW
        path.parent.mkdir(parents=True)
        path.write_text('name: Synthetic TestFlight identity fixture, never a signing job\n')
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        for args in (('config', 'user.name', 'Otzaria control'), ('config', 'user.email', 'control@example.invalid'),
                     ('add', 'Scripts', '.github'), ('commit', '-qm', 'Exact synthetic execution inputs')):
            subprocess.run(['git', '-C', str(self.root), *args], check=True)
        self.head = subprocess.check_output(['git', '-C', str(self.root), 'rev-parse', 'HEAD']).decode().strip()
        self.transport = MOD.load_transport(self.root)
        self.build = self.root / 'build/signed-ios'
        self.logs = self.build / 'logs'
        self.logs.mkdir(parents=True)
        self.failure = b'{"status":"FAILED","apple_processing":"NOT_RUN"}\n'
        (self.logs / 'testflight-processing.json').write_bytes(self.failure)
        (self.logs / 'export.log').write_text('Synthetic retention fixture; no signing or Apple execution.\n')
        self.ipa = self.build / 'export/ChavrusaText-production-9001.ipa'
        self.ipa.parent.mkdir()
        self.ipa_bytes = b'UNSIGNED SYNTHETIC IPA RETENTION CONTROL ONLY\n' + os.urandom(2048)
        self.ipa.write_bytes(self.ipa_bytes)
        self.sidecar = self.ipa.with_name(self.ipa.name + '.sha256')
        self.sidecar.write_text(hashlib.sha256(self.ipa_bytes).hexdigest() + '  ' + str(self.ipa) + '\n')
        dsym = self.build / 'Maktabah-iOS.xcarchive/dSYMs/Maktabah.app.dSYM/Contents/Resources/DWARF'
        dsym.mkdir(parents=True)
        (dsym / 'Maktabah').write_bytes(b'SYNTHETIC DSYM')
        (self.build / 'Maktabah-iOS.xcarchive/Info.plist').write_bytes(b'SYNTHETIC ARCHIVE METADATA')
        original = self.root / 'build/original-editor-testflight'
        original.mkdir()
        (original / 'routes.json').write_text('{"status":"FAILED"}\n')
        for name in ('DerivedData', 'Maktabah-iOS.xcarchive/Products', 'verify-ipa'):
            path = self.build / name
            path.mkdir(parents=True, exist_ok=True)
            (path / 'excluded.bin').write_bytes(b'outside retention scope')
        self.environment = {'GITHUB_ACTIONS': 'true', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
            'GITHUB_REPOSITORY': MOD.REPOSITORY, 'GITHUB_JOB': MOD.JOB, 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
            'RUNNER_NAME': 'synthetic-owner-mac', 'TESTFLIGHT_EVIDENCE_TRANSPORT': 'private-release-assets',
            'GITHUB_SHA': self.head, 'EXPECTED_CHECKOUT_SHA': self.head, 'GITHUB_RUN_ID': '77',
            'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_RUN_NUMBER': '90', 'GITHUB_REF': 'refs/heads/control',
            'GITHUB_WORKFLOW_REF': MOD.REPOSITORY + '/' + MOD.WORKFLOW + '@refs/heads/control',
            'DATA_PROFILE': 'production', 'BUILD_NUMBER': '9001', 'BUILD_DIR': str(self.build), 'IPA_PATH': str(self.ipa)}
        self.event = {'inputs': {'expected_sha': self.head, 'data_profile': 'production'}}
        self.job = {'id': 201, 'name': 'Build, Sign, and Deliver ChavrusaText (production)',
            'run_id': 77, 'run_attempt': 1, 'head_sha': self.head, 'runner_id': 1, 'runner_name': 'synthetic-owner-mac',
            'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-final-20261124', 'xcode-27'],
            'status': 'in_progress', 'conclusion': None}
        self.api = FakeAPI({'source_sha': self.head, 'run_id': 77, 'run_attempt': 1, 'run_number': 90,
                            'workflow_path': MOD.WORKFLOW, 'event': 'workflow_dispatch', 'head_branch': 'control'}, self.job)
        self.run = self.api.request('repos/' + MOD.REPOSITORY + '/actions/runs/77')

    def tearDown(self):
        self.temporary.cleanup()

    def identity(self, **replacements):
        arguments = dict(root=self.root, environment=self.environment, run=self.run, jobs=[self.job], event=self.event)
        arguments.update(replacements)
        return MOD.identity(**arguments)

    def inventory(self, environment=None):
        selected = self.environment if environment is None else environment
        return MOD.inventory(self.root, selected, self.identity(environment=selected), self.transport)

    def test_both_profiles_bind_exact_current_owner_runner_and_workflow(self):
        for profile in ('production', 'miniTest10'):
            context = self.identity(environment={**self.environment, 'DATA_PROFILE': profile},
                                    event={'inputs': {**self.event['inputs'], 'data_profile': profile}},
                                    jobs=[{**self.job, 'name': 'Build, Sign, and Deliver ChavrusaText (' + profile + ')'}])
            self.assertEqual(context['data_profile'], profile)
            self.assertEqual(context['build_number'], '9001')
            self.assertEqual(context['runner_kind'], 'SELF_HOSTED_OWNER_MAC')

    def test_system_integration_route_binds_labels_to_explicit_input_and_same_current_runner(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'system-integration'}}
        job = {**self.job, 'labels': sorted(MOD.SYSTEM_LABELS)}
        context = self.identity(event=event, jobs=[job])
        self.assertEqual(context['runner_route'], 'system-integration')
        cases = [dict(event=self.event, jobs=[job]),
                 dict(event=event, jobs=[self.job]),
                 dict(event=event, jobs=[{**job, 'labels': sorted(MOD.SYSTEM_LABELS | {'xcode-27'})}]),
                 dict(event=event, jobs=[{**job, 'runner_name': 'foreign-owner-worker'}]),
                 dict(event=event, jobs=[{**job, 'run_attempt': 2}]),
                 dict(event=event, jobs=[{**job, 'head_sha': 'a' * 40}]),
                 dict(event={'inputs': {**self.event['inputs'], 'runner_route': 'arbitrary'}})]
        for index, case in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**case)

    def test_final_completion_route_binds_labels_to_explicit_input_and_same_current_runner(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'final-completion'}}
        job = {**self.job, 'labels': sorted(MOD.FINAL_LABELS)}
        context = self.identity(event=event, jobs=[job])
        self.assertEqual(context['runner_route'], 'final-completion')
        cases = [dict(event=self.event, jobs=[job]),
                 dict(event=event, jobs=[self.job]),
                 dict(event=event, jobs=[{**job, 'labels': sorted(MOD.FINAL_LABELS | {'xcode-27'})}]),
                 dict(event=event, jobs=[{**job, 'runner_name': 'foreign-owner-worker'}]),
                 dict(event=event, jobs=[{**job, 'run_attempt': 2}]),
                 dict(event=event, jobs=[{**job, 'head_sha': 'a' * 40}]),
                 dict(event={'inputs': {**self.event['inputs'], 'runner_route': 'arbitrary'}})]
        for index, case in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**case)

    def test_study_route_binds_both_profiles_to_exact_observed_worker(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'study-release'}}
        environment = {**self.environment, 'RUNNER_NAME': MOD.STUDY_RUNNER}
        job = {**self.job, 'runner_group_id': 47, 'runner_group_name': 'Synthetic observed group',
               'runner_name': MOD.STUDY_RUNNER, 'labels': sorted(MOD.STUDY_LABELS)}
        for profile in MOD.PROFILES:
            context = self.identity(event={'inputs': {**event['inputs'], 'data_profile': profile}},
                                    environment={**environment, 'DATA_PROFILE': profile},
                                    jobs=[{**job, 'name': 'Build, Sign, and Deliver ChavrusaText (' + profile + ')'}])
            self.assertEqual((context['runner_route'], context['runner_name'], context['data_profile']),
                             ('study-release', MOD.STUDY_RUNNER, profile))
        cases = [dict(event=self.event),
                 dict(event={'inputs': {**event['inputs'], 'runner_route': 'final-completion'}}),
                 dict(jobs=[{**job, 'labels': sorted(MOD.STUDY_LABELS | {'xcode-27'})}]),
                 dict(jobs=[{**job, 'labels': sorted(MOD.FINAL_LABELS)}]),
                 dict(jobs=[{**job, 'labels': sorted(MOD.STUDY_LABELS) + ['self-hosted']}]),
                 dict(jobs=[{**job, 'runner_name': 'foreign-worker'}]),
                 dict(environment={**environment, 'RUNNER_NAME': 'foreign-worker'}),
                 dict(jobs=[{**job, 'runner_group_id': 0}]),
                 dict(jobs=[{**job, 'runner_group_id': True}]),
                 dict(jobs=[{**job, 'runner_group_name': 'GitHub Actions'}]),
                 dict(jobs=[{**job, 'runner_group_name': ''}]),
                 dict(jobs=[{**job, 'run_attempt': 2}]),
                 dict(jobs=[{**job, 'head_sha': 'a' * 40}])]
        for index, case in enumerate(cases):
            arguments = dict(event=event, environment=environment, jobs=[job])
            arguments.update(case)
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**arguments)

    def test_foreign_mode_profile_source_and_hosted_runner_are_refused(self):
        cases = [dict(environment={**self.environment, 'TESTFLIGHT_EVIDENCE_TRANSPORT': ''}),
                 dict(environment={**self.environment, 'GITHUB_EVENT_NAME': 'push'}),
                 dict(environment={**self.environment, 'DATA_PROFILE': 'miniTest10'}),
                 dict(environment={**self.environment, 'EXPECTED_CHECKOUT_SHA': 'a' * 40}),
                 dict(environment={**self.environment, 'RUNNER_NAME': 'foreign-mac'}),
                 dict(jobs=[{**self.job, 'labels': ['macOS', 'ARM64', 'xcode-27']}]),
                 dict(jobs=[{**self.job, 'run_attempt': 2}]),
                 dict(run={**self.run, 'path': '.github/workflows/sefaria-embedded-validation.yml'})]
        for index, case in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**case)

    def test_build_directory_number_and_ipa_path_cannot_select_other_output(self):
        cases = [{'BUILD_DIR': str(self.root / 'build')}, {'BUILD_NUMBER': '9002'},
                 {'IPA_PATH': str(self.ipa.parent / 'ChavrusaText-miniTest10-9001.ipa')},
                 {'IPA_PATH': str(self.ipa.parent / 'ChavrusaText-production-8901.ipa')},
                 {'IPA_PATH': 'build/signed-ios/export/' + self.ipa.name}, {'BUILD_NUMBER': ''}]
        for index, changed in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.inventory({**self.environment, **changed})

    def test_exact_original_sidecar_digest_and_absolute_path_are_both_required(self):
        values = ['0' * 64 + '  ' + str(self.ipa) + '\n',
                  hashlib.sha256(self.ipa_bytes).hexdigest() + '  /other/profile.ipa\n']
        for value in values:
            self.sidecar.write_text(value)
            with self.assertRaisesRegex(RuntimeError, 'digest/path sidecar'):
                self.inventory()
        self.sidecar.unlink()
        with self.assertRaisesRegex(RuntimeError, 'sidecar is absent'):
            self.inventory()

    def test_diagnostic_only_failure_before_build_number_does_not_invent_an_ipa(self):
        environment = {**self.environment, 'BUILD_NUMBER': '', 'IPA_PATH': ''}
        receipt, directory = MOD.retain(self.root, environment, self.api, self.event, self.transport)
        self.assertIsNone(receipt['build_number'])
        self.assertEqual(receipt['ipa_binding']['status'], 'NO_BOUND_IPA_DIAGNOSTICS_ONLY')
        index = json.loads(self.api.payloads[receipt['index']['asset']['id']])
        self.assertFalse(any(name.endswith('.ipa') for name in index['files']))
        self.assertIn('build/signed-ios/logs/testflight-processing.json', index['files'])
        self.assertEqual((self.logs / 'testflight-processing.json').read_bytes(), self.failure)

    def test_standalone_credentials_profiles_and_unselected_caches_are_not_read(self):
        excluded = ['AuthKey_CONTROL.p8', 'distribution.p12', 'signing.keychain-db', 'embedded.mobileprovision',
                    'archive-profile.plist', 'certificate.crt', '.env', 'credentials/nested.txt']
        private_paths = set()
        for name in excluded:
            path = self.logs / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'CONTROL_ONLY_SENSITIVE_SENTINEL')
            private_paths.add(path)
        original_digest = self.transport.digest
        def guarded(path):
            self.assertNotIn(Path(path), private_paths, 'Excluded credential bytes were opened for hashing')
            return original_digest(path)
        with patch.object(self.transport, 'digest', guarded):
            rows, exclusions, binding = self.inventory()
        self.assertFalse(any(name.endswith('excluded.bin') for name in rows))
        self.assertTrue(all(str(path.relative_to(self.root)) not in rows for path in private_paths))
        self.assertEqual(len(exclusions), len(excluded))
        self.assertIn(str(self.ipa.relative_to(self.root)), rows)
        self.assertEqual(binding['sha256'], hashlib.sha256(self.ipa_bytes).hexdigest())

    def test_alias_to_unselected_signing_source_is_refused(self):
        outside = self.root / 'outside.log'
        outside.write_bytes(b'not in selected evidence roots')
        (self.logs / 'external-link').symlink_to(outside)
        with self.assertRaisesRegex(RuntimeError, 'leaves its exact retained root'):
            self.inventory()
        self.assertEqual(self.api.upload_names, [])

    def test_full_stream_preserves_one_ipa_and_failure_with_final_index_last(self):
        before = self.inventory()
        receipt, directory = MOD.retain(self.root, self.environment, self.api, self.event, self.transport)
        self.assertTrue(self.api.release['draft'])
        self.assertTrue(self.api.release['tag_name'].startswith('otzaria-testflight-evidence-production-'))
        self.assertTrue(self.api.upload_names[-1].endswith('-INDEX.json'))
        for field in ('original_outcomes_modified', 'native_acceptance_inferred', 'signing_acceptance_inferred',
                      'testflight_acceptance_inferred'):
            self.assertIs(receipt[field], False)
        self.assertIs(receipt['ipa_binding']['ipa_copied'], False)
        payload = b''.join(self.api.payloads[proof['asset']['id']] for proof in receipt['parts'])
        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:gz') as archive:
            ipa_members = [name for name in archive.getnames() if name.endswith('.ipa')]
            self.assertEqual(ipa_members, [str(self.ipa.relative_to(self.root))])
            self.assertEqual(archive.extractfile(ipa_members[0]).read(), self.ipa_bytes)
            self.assertEqual(archive.extractfile('build/signed-ios/logs/testflight-processing.json').read(), self.failure)
            self.assertFalse(any('DerivedData' in name or '/Products/' in name for name in archive.getnames()))
        self.assertEqual(before, self.inventory())
        self.assertEqual(self.ipa.read_bytes(), self.ipa_bytes)
        self.assertFalse(list(directory.glob('*.part*')))
        self.assertFalse(list(directory.rglob('*.ipa')))

    def test_current_attempt_wrapped_jobs_shape_and_pagination_are_required(self):
        self.api.jobs_rows = [{**self.job, 'id': 1000 + number, 'name': 'other ' + str(number)} for number in range(100)] + [self.job]
        run, jobs = MOD.observe(self.api, self.environment)
        self.assertEqual(self.identity(run=run, jobs=jobs)['job_id'], 201)
        self.assertEqual(len(self.api.jobs_requests), 2)
        self.api.unwrapped_jobs = True
        with self.assertRaisesRegex(RuntimeError, 'total_count and jobs list'):
            MOD.observe(self.api, self.environment)

    def test_changed_job_after_parts_prevents_final_acceptance_like_receipt(self):
        self.api.change_job_after_archive = True
        with self.assertRaisesRegex(RuntimeError, 'job/source identity changed'):
            MOD.retain(self.root, self.environment, self.api, self.event, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))
        self.assertEqual(self.ipa.read_bytes(), self.ipa_bytes)

    def test_committed_input_and_reviewed_import_pin_are_not_replaceable(self):
        path = self.root / MOD.SCRIPT
        path.write_bytes(path.read_bytes() + b'\n# uncommitted\n')
        with self.assertRaisesRegex(RuntimeError, 'committed source'):
            self.identity()
        (self.root / MOD.TRANSPORT).write_bytes(b'raise RuntimeError("unreviewed code executed")\n')
        with self.assertRaisesRegex(RuntimeError, 'Reviewed private Publisher'):
            MOD.load_transport(self.root)


if __name__ == '__main__':
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(TestFlightBoundaries))
    raise SystemExit(0 if result.wasSuccessful() else 1)
