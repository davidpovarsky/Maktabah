#!/usr/bin/env python3
"""Real filesystem/Git and explicit transport-double R27 controls; no native credit."""
import copy
import contextlib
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
from unittest import mock
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


MOD = module('r27_raw_retention', HERE / 'retain-runtime27-release-evidence.py')
PRIOR = module('original_transport_controls', HERE / 'test-retain-current-miniapps-evidence.py')


class FakeAPI(PRIOR.FakeAPI):
    """Explicit synthetic authenticated metadata, never a real run observation."""
    def __init__(self, context, job):
        super().__init__(context)
        self.job = job
        self.job_reads = 0
        self.change_job_after_archive = False
        self.job_rows = None
        self.jobs_requests = []
        self.jobs_response_mutation = None

    def request(self, endpoint, method='GET', payload=None):
        if '/attempts/' in endpoint and '/jobs?' in endpoint:
            self.jobs_requests.append(endpoint)
            page = int(parse_qs(urlsplit(endpoint).query)['page'][0])
            if page == 1:
                self.job_reads += 1
            rows = copy.deepcopy(self.job_rows if self.job_rows is not None else [self.job])
            if self.change_job_after_archive and self.job_reads > 1:
                rows[0]['id'] += 1
            value = {'total_count': len(rows), 'jobs': rows[(page - 1) * 100:page * 100]}
            return self.jobs_response_mutation(value, page) if self.jobs_response_mutation else value
        return super().request(endpoint, method, payload)

    def paged(self, endpoint):
        if '/jobs' in endpoint:
            raise AssertionError('Actions jobs cannot use the release/assets list parser')
        return super().paged(endpoint)


class R27Boundaries(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-r27-retention-control-')
        self.root = Path(self.temporary.name).resolve()
        for name in (MOD.SCRIPT, MOD.TRANSPORT):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((HERE / Path(name).name).read_bytes())
        workflow = self.root / MOD.WORKFLOW
        workflow.parent.mkdir(parents=True)
        workflow.write_text('name: Synthetic R27 identity fixture only\n')
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        for args in (('config', 'user.name', 'Otzaria control'), ('config', 'user.email', 'control@example.invalid'),
                     ('add', 'Scripts', '.github'), ('commit', '-qm', 'Exact synthetic execution fixture')):
            subprocess.run(['git', '-C', str(self.root), *args], check=True)
        self.head = subprocess.check_output(['git', '-C', str(self.root), 'rev-parse', 'HEAD']).decode().strip()
        self.transport = MOD.load_transport(self.root)
        self.environment = {'GITHUB_ACTIONS': 'true', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
                            'GITHUB_REPOSITORY': MOD.REPOSITORY, 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
                            'RUNTIME27_HANDOFF_TRANSPORT': 'private-release-assets', 'GITHUB_JOB': 'runtime27-release-native',
                            'EXPECTED_CHECKOUT_SHA': self.head, 'GITHUB_SHA': self.head,
                            'GITHUB_RUN_ID': '77', 'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_REF': 'refs/heads/control',
                            'GITHUB_WORKFLOW_REF': MOD.REPOSITORY + '/' + MOD.WORKFLOW + '@refs/heads/control'}
        self.event = {'inputs': {'runtime27_mode': 'release', 'hq_stage2_expected_sha': self.head}}
        self.job = {'id': 201, 'name': MOD.JOBS['runtime27-release-native'][1], 'run_id': 77, 'run_attempt': 1,
                    'head_sha': self.head, 'runner_id': 3, 'runner_group_name': 'GitHub Actions',
                    'labels': ['xcode-27'], 'status': 'in_progress', 'conclusion': None}
        self.context = {'source_sha': self.head, 'run_id': 77, 'run_attempt': 1,
                        'workflow_path': MOD.WORKFLOW, 'event': 'workflow_dispatch', 'head_branch': 'control'}
        self.api = FakeAPI(self.context, self.job)
        self.run = self.api.request('repos/' + MOD.REPOSITORY + '/actions/runs/77')
        self.artifacts = self.root / 'build/artifacts/runtime27'
        self.artifacts.mkdir(parents=True)
        self.failed = b'{"status":"FAILED","producer_status":"INFRA_ERROR","native_acceptance":false}\n'
        (self.artifacts / 'result.json').write_bytes(self.failed)
        (self.artifacts / 'capture.mov').write_bytes(os.urandom(2048))
        hq = self.root / 'build/hq-stage2'
        hq.mkdir()
        (hq / 'compiler.log').write_text('Synthetic actual-file fixture; no compiler claim.\n')
        for name in MOD.HQ_EVIDENCE:
            path = hq / name / 'nested'
            path.mkdir(parents=True)
            (path / 'signature.json').write_text('{"status":"FAILED"}\n')
        for name in ('build/runtime27-handoff', 'build/private-runtime27-release-retention',
                     'build/runtime27-public-gate', 'build/DerivedData', 'build/hq-stage2/cache'):
            path = self.root / name
            path.mkdir(parents=True, exist_ok=True)
            (path / 'excluded.bin').write_bytes(b'outside the requested evidence roots')

    def tearDown(self):
        self.temporary.cleanup()

    def identity(self, **replacements):
        values = dict(root=self.root, environment=self.environment, run=self.run, jobs=[self.job], event=self.event)
        values.update(replacements)
        return MOD.identity(**values)

    def test_all_three_exact_release_jobs_have_distinct_correct_identity(self):
        for index, (key, (stage, name)) in enumerate(MOD.JOBS.items(), 1):
            context = self.identity(environment={**self.environment, 'GITHUB_JOB': key},
                                    jobs=[{**self.job, 'id': index, 'name': name}])
            self.assertEqual((context['job'], context['job_name'], context['stage'], context['job_id']),
                             (key, name, stage, index))
            self.assertEqual(context['workflow_path'], MOD.WORKFLOW)
            self.assertEqual(context['execution_inputs'][MOD.TRANSPORT]['sha256'], MOD.TRANSPORT_SHA256)

    def test_system_integration_owner_route_preserves_exact_job_source_attempt_and_worker(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'system-integration'}}
        environment = {**self.environment, 'RUNNER_NAME': 'synthetic-dedicated-owner-mac'}
        job = {**self.job, 'runner_group_name': 'Default',
               'runner_name': environment['RUNNER_NAME'], 'labels': sorted(MOD.SYSTEM_LABELS)}
        context = self.identity(event=event, environment=environment, jobs=[job])
        self.assertEqual(context['runner_route'], 'system-integration')
        self.assertEqual(context['runner_name'], environment['RUNNER_NAME'])
        self.assertEqual(context['runner_group_name'], 'Default')
        cases = [dict(event=self.event), dict(jobs=[self.job]),
                 dict(jobs=[{**job, 'labels': sorted(MOD.SYSTEM_LABELS | {'xcode-27'})}]),
                 dict(jobs=[{**job, 'runner_name': 'foreign-owner-worker'}]),
                 dict(jobs=[{**job, 'run_attempt': 2}]),
                 dict(jobs=[{**job, 'head_sha': 'a' * 40}]),
                 dict(environment=self.environment),
                 dict(event={'inputs': {**self.event['inputs'], 'runner_route': 'arbitrary'}})]
        for index, case in enumerate(cases):
            arguments = dict(event=event, environment=environment, jobs=[job])
            arguments.update(case)
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**arguments)

    def test_final_completion_owner_route_preserves_exact_job_source_attempt_and_worker(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'final-completion'}}
        environment = {**self.environment, 'RUNNER_NAME': 'synthetic-dedicated-owner-mac'}
        job = {**self.job, 'runner_group_name': 'Default',
               'runner_name': environment['RUNNER_NAME'], 'labels': sorted(MOD.FINAL_LABELS)}
        context = self.identity(event=event, environment=environment, jobs=[job])
        self.assertEqual(context['runner_route'], 'final-completion')
        self.assertEqual(context['runner_name'], environment['RUNNER_NAME'])
        self.assertEqual(context['runner_group_name'], 'Default')
        cases = [dict(event=self.event), dict(jobs=[self.job]),
                 dict(jobs=[{**job, 'labels': sorted(MOD.FINAL_LABELS | {'xcode-27'})}]),
                 dict(jobs=[{**job, 'runner_name': 'foreign-owner-worker'}]),
                 dict(jobs=[{**job, 'run_attempt': 2}]),
                 dict(jobs=[{**job, 'head_sha': 'a' * 40}]),
                 dict(environment=self.environment),
                 dict(event={'inputs': {**self.event['inputs'], 'runner_route': 'arbitrary'}})]
        for index, case in enumerate(cases):
            arguments = dict(event=event, environment=environment, jobs=[job])
            arguments.update(case)
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**arguments)

    def test_study_route_requires_release_exact_labels_worker_and_observed_group(self):
        event = {'inputs': {**self.event['inputs'], 'runner_route': 'study-release'}}
        environment = {**self.environment, 'RUNNER_NAME': MOD.STUDY_RUNNER}
        job = {**self.job, 'runner_group_id': 47, 'runner_group_name': 'Synthetic observed group',
               'runner_name': MOD.STUDY_RUNNER, 'labels': sorted(MOD.STUDY_LABELS)}
        for key, (stage, name) in MOD.JOBS.items():
            context = self.identity(event=event, environment={**environment, 'GITHUB_JOB': key},
                                    jobs=[{**job, 'name': name}])
            self.assertEqual((context['runner_route'], context['runner_name'], context['stage']),
                             ('study-release', MOD.STUDY_RUNNER, stage))
        cases = [dict(event=self.event),
                 dict(event={'inputs': {**event['inputs'], 'runtime27_mode': 'ui'}}),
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

    def test_miniapps_identity_push_probe_and_foreign_checkout_are_refused(self):
        cases = [dict(environment={**self.environment, 'GITHUB_JOB': 'original-three-cases'}),
                 dict(environment={**self.environment, 'GITHUB_EVENT_NAME': 'push'}),
                 dict(environment={**self.environment, 'GITHUB_WORKFLOW_REF': 'foreign/workflow'}),
                 dict(environment={**self.environment, 'GITHUB_SHA': 'a' * 40}),
                 dict(event={'inputs': {**self.event['inputs'], 'runtime27_mode': 'ui'}}),
                 dict(event={'inputs': {**self.event['inputs'], 'hq_stage2_expected_sha': 'b' * 40}}),
                 dict(run={**self.run, 'path': PRIOR.MOD.WORKFLOW}),
                 dict(run={**self.run, 'repository': {'full_name': 'foreign/repository'}})]
        for index, case in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(**case)
        self.assertEqual(self.api.upload_names, [])

    def test_authenticated_job_alias_attempt_and_runner_mismatches_are_refused(self):
        cases = [[self.job, copy.deepcopy(self.job)],
                 [{**self.job, 'name': MOD.JOBS['runtime27'][1]}],
                 [{**self.job, 'run_attempt': 2}], [{**self.job, 'head_sha': 'c' * 40}],
                 [{**self.job, 'labels': ['macos-26']}], [{**self.job, 'runner_id': 0}],
                 [{**self.job, 'status': 'completed', 'conclusion': 'success'}]]
        for index, jobs in enumerate(cases):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.identity(jobs=jobs)

    def test_execution_and_reviewed_transport_bytes_are_required_before_loading(self):
        path = self.root / MOD.SCRIPT
        path.write_bytes(path.read_bytes() + b'\n# changed\n')
        with self.assertRaisesRegex(RuntimeError, 'committed execution'):
            self.identity()
        transport = self.root / MOD.TRANSPORT
        transport.write_bytes(b'raise RuntimeError("unreviewed code executed")\n')
        with self.assertRaisesRegex(RuntimeError, 'Reviewed private Publisher'):
            MOD.load_transport(self.root)

    def test_exact_raw_roots_include_original_editor_evidence_and_exclude_handoffs(self):
        rows = MOD.inventory(self.root, self.transport)
        self.assertIn('build/artifacts/runtime27/capture.mov', rows)
        self.assertIn('build/hq-stage2/compiler.log', rows)
        for name in MOD.HQ_EVIDENCE:
            self.assertIn('build/hq-stage2/' + name + '/nested/signature.json', rows)
        self.assertFalse(any(path.endswith('excluded.bin') for path in rows))

    def test_alias_into_excluded_success_handoff_is_refused(self):
        (self.artifacts / 'handoff-link').symlink_to('../../runtime27-handoff/excluded.bin')
        with self.assertRaisesRegex(RuntimeError, 'leaves its explicit retained root'):
            MOD.inventory(self.root, self.transport)
        self.assertEqual(self.api.upload_names, [])

    def test_full_raw_transport_preserves_failure_and_uploads_closure_last(self):
        before = MOD.inventory(self.root, self.transport)
        receipt, directory = MOD.retain(self.root, self.environment, self.api, self.event, self.transport)
        self.assertEqual(receipt['stage'], 'native')
        self.assertEqual(receipt['status'], 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED')
        for key in ('native_acceptance_inferred', 'full_release_acceptance_inferred', 'testflight_acceptance_inferred',
                    'original_outcomes_modified'):
            self.assertIs(receipt[key], False)
        self.assertTrue(self.api.upload_names[-1].endswith('-INDEX.json'))
        self.assertTrue(self.api.release['tag_name'].startswith('otzaria-runtime27-release-native-'))
        self.assertNotIn('MiniApps', self.api.release['body'])
        index = json.loads(self.api.payloads[receipt['index']['asset']['id']])
        self.assertEqual(index['files'], before)
        payload = b''.join(self.api.payloads[proof['asset']['id']] for proof in receipt['parts'])
        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:gz') as archive:
            self.assertEqual(set(archive.getnames()), set(before))
            self.assertEqual(archive.extractfile('build/artifacts/runtime27/result.json').read(), self.failed)
        self.assertEqual(before, MOD.inventory(self.root, self.transport))
        self.assertEqual((self.artifacts / 'result.json').read_bytes(), self.failed)
        self.assertFalse(list(directory.glob('*.part*')))

    def test_mid_retention_job_change_prevents_a_false_final_closure(self):
        self.api.change_job_after_archive = True
        with self.assertRaisesRegex(RuntimeError, 'execution identity changed'):
            MOD.retain(self.root, self.environment, self.api, self.event, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))
        self.assertEqual((self.artifacts / 'result.json').read_bytes(), self.failed)

    def test_real_wrapped_jobs_shape_paginates_the_exact_run_attempt(self):
        self.api.job_rows = [{**self.job, 'id': 1000 + index, 'name': 'other ' + str(index)} for index in range(100)] + [self.job]
        run, jobs = MOD.observe(self.api, self.environment)
        self.assertEqual(run, self.run)
        self.assertEqual(jobs, self.api.job_rows)
        self.assertEqual(len(self.api.jobs_requests), 2)
        self.assertTrue(self.api.jobs_requests[0].endswith('/attempts/1/jobs?per_page=100&page=1'))
        self.assertTrue(self.api.jobs_requests[1].endswith('/attempts/1/jobs?per_page=100&page=2'))
        self.assertEqual(self.identity(jobs=jobs)['job_id'], 201)

    def test_wrapped_jobs_malformed_duplicate_or_foreign_attempt_closure_is_refused(self):
        mutations = [lambda value, page: value['jobs'],
                     lambda value, page: {'total_count': 1},
                     lambda value, page: {'total_count': 2, 'jobs': [self.job, copy.deepcopy(self.job)]},
                     lambda value, page: {'total_count': 1, 'jobs': [{**self.job, 'run_attempt': 2}]},
                     lambda value, page: {'total_count': 2, 'jobs': value['jobs']}]
        for index, mutation in enumerate(mutations):
            with self.subTest(case=index), self.assertRaises(RuntimeError):
                self.api.jobs_response_mutation = mutation
                MOD.observe(self.api, self.environment)


class DraftVisibilityAPI(FakeAPI):
    """Original transport harness with explicitly synthetic visibility responses."""
    def __init__(self, context, job):
        super().__init__(context, job)
        self.posts = self.exact_reads = self.post_lists = 0
        self.hidden_lists = 0
        self.list_mutation = self.exact_mutation = None
        self.read_error = self.post_error = None

    def request(self, endpoint, method='GET', payload=None):
        if method == 'POST':
            self.posts += 1
            value = super().request(endpoint, method, payload)
            if self.post_error:
                raise self.post_error
            return value
        if endpoint.endswith('/releases/17'):
            self.exact_reads += 1
            if self.read_error:
                raise self.read_error
            value = super().request(endpoint, method, payload)
            return self.exact_mutation(value) if self.exact_mutation else value
        return super().request(endpoint, method, payload)

    def paged(self, endpoint):
        rows = super().paged(endpoint)
        if endpoint.endswith('/releases') and self.posts:
            self.post_lists += 1
            if self.post_lists <= self.hidden_lists:
                return []
            return self.list_mutation(rows) if self.list_mutation else rows
        return rows


class DraftVisibilityBoundaries(unittest.TestCase):
    setUp = R27Boundaries.setUp
    tearDown = R27Boundaries.tearDown
    identity = R27Boundaries.identity

    def selected(self):
        context = self.identity()
        api = DraftVisibilityAPI(self.context, self.job)
        tag = 'otzaria-runtime27-release-native-' + self.head[:12] + '-run77-a1'
        return api, context, tag, []

    def create(self, api, context, tag, observations):
        return MOD.create_draft(api, context, tag, self.transport, observations=observations)

    def test_immediate_exact_visibility_uses_one_post_and_preserves_original_guard(self):
        api, context, tag, observations = self.selected()
        with mock.patch.object(MOD.time, 'sleep') as pause:
            self.assertEqual(self.create(api, context, tag, observations), 17)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 1, 1))
        self.assertEqual(observations[-1]['matching_ids'], [17])
        pause.assert_not_called()

    def test_two_zero_lists_then_exact_visibility_never_reposts(self):
        api, context, tag, observations = self.selected()
        api.hidden_lists = 2
        with mock.patch.object(MOD.time, 'sleep') as pause:
            self.assertEqual(self.create(api, context, tag, observations), 17)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 3, 3))
        rows = [row for row in observations if row['operation'] == 'created-draft-complete-list']
        self.assertEqual([row['matching_count'] for row in rows], [0, 0, 1])
        self.assertEqual(pause.call_args_list, [mock.call(2), mock.call(2)])

    def test_persistent_zero_refuses_at_finite_round_bound_and_retains_observations(self):
        api, context, tag, observations = self.selected()
        api.hidden_lists = 100
        with mock.patch.object(MOD.time, 'sleep') as pause, \
                self.assertRaisesRegex(RuntimeError, 'bounded complete-list'):
            self.create(api, context, tag, observations)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 3, 3))
        self.assertEqual(pause.call_count, 2)
        self.assertEqual(observations[-1]['matching_ids'], [])
        self.assertEqual(observations[-1]['error']['type'], 'RuntimeError')

    def test_preexisting_draft_is_not_reused_or_replaced(self):
        api, context, tag, observations = self.selected()
        api.release = {'id': 17, 'tag_name': tag}
        with self.assertRaisesRegex(RuntimeError, 'replacement is forbidden'):
            self.create(api, context, tag, observations)
        self.assertEqual((api.posts, api.exact_reads), (0, 0))

    def test_duplicate_ids_or_two_matching_drafts_refuse_immediately(self):
        for different_id in (False, True):
            with self.subTest(different_id=different_id):
                api, context, tag, observations = self.selected()
                api.list_mutation = lambda rows: rows + [{**rows[0], 'id': 18 if different_id else 17}]
                with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaises(RuntimeError):
                    self.create(api, context, tag, observations)
                self.assertEqual((api.posts, api.post_lists), (1, 1))
                self.assertEqual(observations[-1]['matching_count'], 2)
                pause.assert_not_called()

    def test_foreign_single_matching_id_is_not_accepted(self):
        api, context, tag, observations = self.selected()
        api.list_mutation = lambda rows: [{**rows[0], 'id': 18}]
        with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaisesRegex(RuntimeError, 'foreign created draft'):
            self.create(api, context, tag, observations)
        self.assertEqual(api.posts, 1)
        self.assertEqual(observations[-1]['matching_ids'], [18])
        pause.assert_not_called()

    def test_direct_id_published_source_tag_and_identity_changes_refuse_before_list(self):
        for change in ({'draft': False, 'published_at': '2026-12-02T10:00:00Z'},
                       {'target_commitish': 'b' * 40}, {'tag_name': 'foreign'}, {'id': 18}):
            with self.subTest(change=change):
                api, context, tag, observations = self.selected()
                api.exact_mutation = lambda value: {**value, **change}
                with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaisesRegex(RuntimeError, 'exact unpublished'):
                    self.create(api, context, tag, observations)
                self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 1, 0))
                self.assertEqual(observations[-1]['operation'], 'created-draft-get')
                pause.assert_not_called()

    def test_complete_list_source_or_publication_drift_refuses_immediately(self):
        for change in ({'draft': False, 'published_at': '2026-12-02T10:00:00Z'},
                       {'target_commitish': 'b' * 40}, {'tag_name': 'foreign'}):
            with self.subTest(change=change):
                api, context, tag, observations = self.selected()
                api.list_mutation = lambda rows: [{**rows[0], **change}]
                with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaisesRegex(RuntimeError, 'exact unpublished'):
                    self.create(api, context, tag, observations)
                self.assertEqual((api.posts, api.post_lists), (1, 1))
                pause.assert_not_called()

    def test_exact_get_api_error_is_not_retried_or_converted_to_zero_visibility(self):
        api, context, tag, observations = self.selected()
        api.read_error = TimeoutError('Explicit transport timeout fixture')
        with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaises(TimeoutError):
            self.create(api, context, tag, observations)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 1, 0))
        self.assertEqual(observations[-1]['error']['type'], 'TimeoutError')
        pause.assert_not_called()

    def test_complete_list_api_error_is_not_retried_or_converted_to_zero_visibility(self):
        api, context, tag, observations = self.selected()
        def fail(rows):
            raise TimeoutError('Explicit paginated-list transport timeout fixture')
        api.list_mutation = fail
        with mock.patch.object(MOD.time, 'sleep') as pause, self.assertRaises(TimeoutError):
            self.create(api, context, tag, observations)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 1, 1))
        self.assertEqual(observations[-1]['operation'], 'created-draft-complete-list')
        self.assertEqual(observations[-1]['error']['type'], 'TimeoutError')
        self.assertNotIn('matching_count', observations[-1])
        pause.assert_not_called()

    def test_unknown_post_effect_is_preserved_without_get_or_second_post(self):
        api, context, tag, observations = self.selected()
        api.post_error = TimeoutError('Explicit after-creation transport failure fixture')
        with self.assertRaises(TimeoutError):
            self.create(api, context, tag, observations)
        self.assertEqual((api.posts, api.exact_reads, api.post_lists), (1, 0, 0))
        self.assertIsNotNone(api.release)
        self.assertEqual(observations[-1]['operation'], 'single-draft-post')
        self.assertIs(observations[-1]['post_attempted'], True)

    def test_original_retainer_preserves_failed_creation_file_and_no_uploads(self):
        api, context, tag, observations = self.selected()
        api.hidden_lists = 100
        stderr = io.StringIO()
        with mock.patch.object(MOD.time, 'sleep'), mock.patch.object(MOD.sys, 'stderr', stderr), \
                self.assertRaisesRegex(RuntimeError, 'bounded complete-list'):
            MOD.retain(self.root, self.environment, api, self.event, self.transport)
        p = self.root / 'build/private-runtime27-release-retention' / tag / 'DRAFT_CREATION.json'
        receipt = json.loads(p.read_bytes())
        self.assertEqual(receipt['status'], 'DRAFT_CREATION_REFUSED')
        self.assertEqual(receipt['source_sha'], self.head)
        self.assertEqual(receipt['observations'][-1]['matching_count'], 0)
        self.assertEqual(api.posts, 1)
        self.assertEqual(api.upload_names, [])
        self.assertEqual((self.artifacts / 'result.json').read_bytes(), self.failed)
        visible = json.loads(stderr.getvalue())
        self.assertEqual(visible['error']['type'], 'RuntimeError')
        self.assertFalse(any('response' in row or 'matching_rows' in row for row in visible['observations']))


class OriginalDebugCaptureRetentionControls(unittest.TestCase):
    """Actual files/archive and original validators; API/source admission doubles.

    This joins the new capture to the existing private stream. It makes no
    hosted, native, SDK, Release handoff or successful product claim.
    """
    def setUp(self):
        self.capture_controls = module('original_debug_input_controls', HERE / 'test-runtime27-debug-consumer.py')
        self.driver = self.capture_controls.driver
        self.fixture = self.capture_controls.OriginalDebugInputFixture()
        self.addCleanup(self.fixture.temporary.cleanup)
        self.root = self.fixture.root
        self.transport = self.fixture.transport
        self.fixture.write(MOD.DEBUG_CONSUMER, (HERE / Path(MOD.DEBUG_CONSUMER).name).read_bytes())
        self.environment = {'GITHUB_RUN_ID': '77', 'GITHUB_RUN_ATTEMPT': '1'}
        self.job = {'id': 201, 'name': MOD.DEBUG_JOB_NAME, 'run_id': 77, 'run_attempt': 1,
                    'head_sha': self.fixture.head, 'runner_id': 3, 'runner_group_name': 'GitHub Actions',
                    'labels': ['xcode-27'], 'status': 'in_progress', 'conclusion': None}
        self.api = FakeAPI(self.fixture.hosted, self.job)

    @contextlib.contextmanager
    def boundaries(self):
        actual = MOD.runpy.run_path
        def load_original(path, *args, **kwargs):
            if Path(path) == self.root / MOD.DEBUG_CONSUMER:
                # Execute these actual original functions with only the
                # declared platform/source admission doubles from the fixture.
                return vars(self.driver)
            return actual(path, *args, **kwargs)
        with self.fixture.boundaries(), mock.patch.object(MOD.runpy, 'run_path', side_effect=load_original):
            yield

    def test_exact_debug_capture_adds_bodies_once_and_keeps_real_stream_and_no_credit(self):
        self.fixture.capture()
        with self.boundaries(), mock.patch.object(MOD, 'identity', return_value=self.fixture.hosted):
            receipt, directory = MOD.retain(self.root, self.environment, self.api, {}, self.transport)
        index = json.loads(self.api.payloads[receipt['index']['asset']['id']])
        self.assertEqual(index['schema'], 'otzaria.private-runtime27-debug-build-evidence/1')
        self.assertEqual(index['original_input_capture']['status'], 'EXACT_ORIGINAL_DEBUG_INPUT_CAPTURE_RESELECTED')
        self.assertEqual(self.transport.PART_BYTES, 512 * 1024**2)
        body = b''.join(self.api.payloads[row['asset']['id']] for row in receipt['parts'])
        with tarfile.open(fileobj=io.BytesIO(body), mode='r:gz') as archive:
            names = archive.getnames()
            self.assertEqual(len(names), len(set(names)))
            self.assertEqual(set(names), set(index['files']))
            for name in ('Pods/OriginalDependency/PrivacyInfo.xcprivacy',
                         'Pods/PromisesObjC/private/FBLPromisePrivate.h',
                         self.driver.PRODUCTS + '/Debug-iphonesimulator/Auxiliary.framework/Auxiliary'):
                self.assertEqual(archive.extractfile(name).read(), (self.root / name).read_bytes())
            for pod, row in self.fixture.libraries.items():
                self.assertIn(row['path'], names)
                self.assertEqual(archive.extractfile(row['path']).read(), (self.root / row['path']).read_bytes())
        self.assertFalse(any(name.startswith('build/fixture-original-sdk/') for name in index['files']))
        self.assertTrue(self.api.upload_names[-1].endswith('-INDEX.json'))
        self.assertFalse(list(directory.glob('*.part*')))
        for key in ('import_admission', 'native_acceptance', 'successful_product_usability_inferred'):
            self.assertIs(index['original_input_capture'][key], False)
        self.assertIs(index['successful_product_usability_inferred'], False)


    def test_streamed_original_host_archive_drift_retains_failure_without_final_index(self):
        f = self.fixture
        f.capture()
        actual_archive = self.transport.archive
        def archive_then_mutate(*args):
            actual_archive(*args)
            (self.root / f.libraries['FirebaseCore']['path']).write_bytes(b'Changed after actual archive stream\n')
        with self.boundaries(), mock.patch.object(MOD, 'identity', return_value=f.hosted), \
                mock.patch.object(self.transport, 'archive', side_effect=archive_then_mutate), \
                self.assertRaisesRegex(RuntimeError, 'capture changed during retention'):
            MOD.retain(self.root, self.environment, self.api, {}, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))

    def test_forged_arbitrary_path_is_refused_before_extra_member_authority(self):
        f = self.fixture
        f.capture()
        value = self.driver.read(self.root / self.driver.INPUT_CAPTURE_PATH)
        value['snapshot']['members']['unrelated/private.txt'] = {'path': 'unrelated/private.txt', 'kind': 'file', 'sha256': 'f' * 64}
        f.write(self.driver.INPUT_CAPTURE_PATH, value)
        f.report['original_debug_input_capture'] = self.driver.proof_file(self.root, self.root / self.driver.INPUT_CAPTURE_PATH)
        f.write('build/artifacts/runtime27-debug-consumer/build/RESULT.json', f.report)
        with self.boundaries():
            binding, members = MOD.debug_input_binding(self.root, f.hosted)
        self.assertEqual(binding['status'], 'ORIGINAL_DEBUG_INPUT_CAPTURE_REFUSED')
        self.assertIsNone(members)
        self.assertFalse((self.root / 'unrelated').exists())
        self.assertEqual(self.api.upload_names, [])

    def test_debug_members_cannot_widen_original_release_inventory(self):
        f = self.fixture
        f.capture()
        with self.boundaries():
            _, members = MOD.debug_input_binding(self.root, f.hosted)
        with self.assertRaisesRegex(RuntimeError, 'cannot widen Release'):
            MOD.inventory(self.root, self.transport, debug_members=members)
        release = MOD.inventory(self.root, self.transport)
        self.assertFalse(any(name.startswith(('Pods/', self.driver.PRODUCTS + '/')) for name in release))
        self.assertIn(self.driver.INPUT_CAPTURE_PATH, release)  # Raw diagnostic only.
        self.assertEqual(MOD.TRANSPORT_SHA256, '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f')

    def test_streamed_body_mutation_refuses_final_capture_binding_and_index(self):
        f = self.fixture
        f.capture()
        actual_archive = self.transport.archive
        def archive_then_mutate(*args):
            actual_archive(*args)
            (self.root / 'Pods/nanopb/include/pb.h').write_bytes(b'Changed after the actual original stream\n')
        with self.boundaries(), mock.patch.object(MOD, 'identity', return_value=f.hosted), \
                mock.patch.object(self.transport, 'archive', side_effect=archive_then_mutate), \
                self.assertRaisesRegex(RuntimeError, 'capture changed during retention'):
            MOD.retain(self.root, self.environment, self.api, {}, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))
        self.assertTrue((self.root / self.driver.INPUT_CAPTURE_PATH).is_file())

    def test_added_metadata_uses_unchanged_stream_capacity_before_any_transfer(self):
        f = self.fixture
        f.capture()
        with self.boundaries():
            _, members = MOD.debug_input_binding(self.root, f.hosted)
        entries = MOD.inventory(self.root, self.transport, debug_build=True, debug_members=members)
        base = {name: row for name, row in entries.items() if name not in members}
        old_required = self.transport.PART_BYTES + 1024**3 + 4 * len(json.dumps(base).encode()) + 16 * 1024**2
        required = self.transport.PART_BYTES + 1024**3 + 4 * len(json.dumps(entries).encode()) + 16 * 1024**2
        self.assertGreater(required, old_required)
        output = self.root / 'build/capacity-control'
        output.mkdir()
        with mock.patch.object(MOD.shutil, 'disk_usage', return_value=mock.Mock(free=required - 1)), \
                self.assertRaisesRegex(RuntimeError, 'does not fit'):
            MOD.debug_retention_capacity(self.root, output, entries, self.transport)
        receipt = json.loads((output / 'CAPACITY.json').read_bytes())
        self.assertEqual(receipt['required_bytes'], required)
        self.assertEqual(receipt['maximum_owned_part_bytes'], 512 * 1024**2)
        self.assertEqual(receipt['margin_bytes'], 1024**3)
        self.assertEqual(self.api.upload_names, [])

    def test_original_failed_missing_or_legacy_result_remains_failure_custody_only(self):
        f = self.fixture
        with self.boundaries():
            binding, members = MOD.debug_input_binding(self.root, f.hosted)
        self.assertEqual(binding['status'], 'NO_ORIGINAL_DEBUG_INPUT_CAPTURE')
        self.assertIsNone(members)
        name = 'build/artifacts/runtime27-debug-consumer/build/RESULT.json'
        for status, expected in (('FAIL', 'ORIGINAL_BUILD_FAILED_OR_INCOMPLETE_NO_INPUT_ADMISSION'),
                                 ('ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS', 'NO_ORIGINAL_DEBUG_INPUT_CAPTURE')):
            f.write(name, {'status': status})
            with self.boundaries():
                binding, members = MOD.debug_input_binding(self.root, f.hosted)
            self.assertEqual(binding['status'], expected)
            self.assertIsNone(members)
            self.assertFalse(binding['native_acceptance'])
            self.assertFalse(binding['import_admission'])
            self.assertEqual(json.loads((self.root / name).read_bytes()), {'status': status})


if __name__ == '__main__':
    unittest.main(verbosity=2)
