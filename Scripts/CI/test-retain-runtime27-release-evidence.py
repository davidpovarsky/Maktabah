#!/usr/bin/env python3
"""Real filesystem/Git and explicit transport-double R27 controls; no native credit."""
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

    def paged(self, endpoint):
        if endpoint.endswith('/jobs'):
            self.job_reads += 1
            job = copy.deepcopy(self.job)
            if self.change_job_after_archive and self.job_reads > 1:
                job['id'] += 1
            return [job]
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


if __name__ == '__main__':
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(R27Boundaries))
    raise SystemExit(0 if result.wasSuccessful() else 1)
