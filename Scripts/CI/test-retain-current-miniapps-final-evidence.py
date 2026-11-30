#!/usr/bin/env python3
"""Actual local Git/filesystem routing controls; GitHub is an explicit API double."""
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

import yaml

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASE = '9d7756dd18a57bece5edceba422c04eaf74cd887'


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


MOD = module('final_miniapps_retainer_controls', HERE / 'retain-current-miniapps-final-evidence.py')
PRIOR = module('unchanged_miniapps_transport_controls', HERE / 'test-retain-current-miniapps-evidence.py')


class API(PRIOR.FakeAPI):
    """No network: exact wrapped run-attempt jobs plus original draft API double."""
    def __init__(self, context, job):
        super().__init__(context)
        self.job = copy.deepcopy(job)
        self.jobs_reads = 0
        self.page_override = None
        self.after_first_observation = None

    def request(self, endpoint, method='GET', payload=None):
        if '/attempts/' in endpoint and '/jobs?' in endpoint:
            self.jobs_reads += 1
            if self.jobs_reads > 1 and self.after_first_observation:
                self.after_first_observation(self)
            if self.page_override is not None:
                return copy.deepcopy(self.page_override)
            return {'total_count': 1, 'jobs': [copy.deepcopy(self.job)]}
        return super().request(endpoint, method, payload)


class StrictLoader(yaml.SafeLoader):
    pass


def unique_mapping(loader, node, deep=False):
    result = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        if key in result:
            raise ValueError('Duplicate workflow key')
        result[key] = loader.construct_object(value_node, deep=deep)
    return result


StrictLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, unique_mapping)


class FinalMiniAppsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='otzaria-final-miniapps-control-')
        self.root = Path(self.temporary.name).resolve()
        for name in (MOD.SCRIPT, MOD.TRANSPORT, MOD.WORKFLOW):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes())
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        subprocess.run(['git', '-C', str(self.root), 'add', '.'], check=True)
        subprocess.run(['git', '-C', str(self.root), '-c', 'user.name=Control',
                        '-c', 'user.email=control@example.invalid', 'commit', '-qm',
                        'Synthetic real-Git route fixture; no native execution'], check=True)
        self.head = subprocess.check_output(['git', '-C', str(self.root), 'rev-parse', 'HEAD'], text=True).strip()
        self.env = {'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': MOD.REPOSITORY,
                    'GITHUB_EVENT_NAME': 'workflow_dispatch', 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
                    'GITHUB_REF': 'refs/heads/control', 'GITHUB_SHA': self.head,
                    'EXPECTED_CHECKOUT_SHA': self.head, 'GITHUB_RUN_ID': '11', 'GITHUB_RUN_ATTEMPT': '1',
                    'GITHUB_JOB': MOD.JOB, 'RUNNER_NAME': 'owned-final-control',
                    'MINIAPPS_RUNNER_ROUTE': 'final-completion',
                    'GITHUB_WORKFLOW_REF': MOD.REPOSITORY + '/' + MOD.WORKFLOW + '@refs/heads/control'}
        self.event = {'inputs': {'runner_route': 'final-completion', 'expected_sha': self.head}}
        self.job = {'id': 71, 'name': MOD.JOB, 'run_id': 11, 'run_attempt': 1, 'head_sha': self.head,
                    'runner_id': 81, 'runner_name': self.env['RUNNER_NAME'], 'runner_group_name': 'Default',
                    'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-release-completion-20261130'],
                    'status': 'in_progress', 'conclusion': None}
        self.api = API({'source_sha': self.head, 'run_id': 11, 'run_attempt': 1,
                        'workflow_path': MOD.WORKFLOW, 'head_branch': 'control'}, self.job)
        self.transport = MOD.load_transport(self.root)
        self.run = self.api.request('repos/' + MOD.REPOSITORY + '/actions/runs/11')

    def tearDown(self):
        self.temporary.cleanup()

    def identity(self, **replacements):
        values = {'root': self.root, 'environment': self.env, 'run': self.run,
                  'jobs': [self.job], 'event': self.event, 'transport': self.transport}
        values.update(replacements)
        return MOD.identity(**values)

    def outputs(self):
        paths = {'build/artifacts/original-result.json': b'{"status":"FAIL","failed":1}\n',
                 'build/artifacts/products/original.bin': b'PRIVATE SYNTHETIC PRODUCT\0',
                 'build/hq-stage2/build.log': b'Original synthetic build failure\n',
                 'build/hanlin-live-private/provider.json': b'EXCLUDED PRIVATE CONTROL\n',
                 'build/hanlin-live-evidence/admission.json': b'EXCLUDED LOCAL LIVE CONTROL\n',
                 'build/DerivedData/excluded.bin': b'EXCLUDED CACHE CONTROL\n'}
        for name, raw in paths.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
        return paths

    def test_final_identity_adds_actual_job_without_removing_original_run_checks(self):
        prior = self.transport.identity(self.root, self.env, self.run)
        actual = self.identity()
        self.assertEqual({k: actual[k] for k in prior if k != 'execution_inputs'},
                         {k: v for k, v in prior.items() if k != 'execution_inputs'})
        self.assertEqual({k: actual['execution_inputs'][k] for k in prior['execution_inputs']}, prior['execution_inputs'])
        self.assertEqual(actual['job_id'], 71)
        self.assertEqual(actual['runner_route'], 'final-completion')
        self.assertEqual(actual['runner_name'], self.env['RUNNER_NAME'])
        self.assertIn(MOD.SCRIPT, actual['execution_inputs'])

    def test_other_route_event_source_or_original_owner_is_refused(self):
        events = [{}, {'inputs': None}, {'inputs': {'runner_route': 'standard', 'expected_sha': self.head}},
                  {'inputs': {'runner_route': 'final-completion', 'expected_sha': 'b' * 40}}]
        for event in events:
            with self.subTest(event=event), self.assertRaises(RuntimeError):
                self.identity(event=event)
        for key, value in [('MINIAPPS_RUNNER_ROUTE', 'standard'), ('GITHUB_EVENT_NAME', 'push'),
                           ('GITHUB_JOB', 'runtime27'), ('EXPECTED_CHECKOUT_SHA', 'b' * 40),
                           ('GITHUB_RUN_ATTEMPT', '2'), ('GITHUB_REPOSITORY', 'foreign/project')]:
            with self.subTest(environment=key), self.assertRaises(RuntimeError):
                self.identity(environment={**self.env, key: value})
        for key, value in [('head_sha', 'b' * 40), ('path', '.github/workflows/other.yml')]:
            with self.subTest(run=key), self.assertRaises(RuntimeError):
                self.identity(run={**self.run, key: value})

    def test_job_identity_cannot_select_generic_foreign_duplicate_or_completed_workers(self):
        for labels in [self.job['labels'] + ['xcode-27'], self.job['labels'][:-1],
                       self.job['labels'] + [self.job['labels'][-1]],
                       ['self-hosted', 'macOS', 'ARM64', 'otzaria-system-integration-20261130'],
                       ['self-hosted', 'macOS', 'ARM64', None]]:
            with self.subTest(labels=labels), self.assertRaises(RuntimeError):
                self.identity(jobs=[{**self.job, 'labels': labels}])
        for key, value in [('name', 'another-job'), ('id', True), ('run_id', 12), ('run_attempt', 2),
                           ('head_sha', 'b' * 40), ('runner_id', 0), ('runner_name', 'another-worker'),
                           ('status', 'completed'), ('conclusion', 'success')]:
            with self.subTest(job=key), self.assertRaises(RuntimeError):
                self.identity(jobs=[{**self.job, key: value}])
        with self.assertRaises(RuntimeError):
            self.identity(environment={**self.env, 'RUNNER_NAME': ''})
        for jobs in ([], [self.job, self.job]):
            with self.assertRaises(RuntimeError):
                self.identity(jobs=jobs)

    def test_all_three_execution_files_must_match_real_committed_source(self):
        for name in (MOD.SCRIPT, MOD.TRANSPORT, MOD.WORKFLOW):
            path = self.root / name
            original = path.read_bytes()
            path.write_bytes(original + b'\n# unreviewed mutation\n')
            with self.subTest(file=name), self.assertRaises(RuntimeError):
                self.identity()
            if name == MOD.TRANSPORT:
                with self.assertRaises(RuntimeError):
                    MOD.load_transport(self.root)
            path.write_bytes(original)
        path = self.root / MOD.SCRIPT
        original = path.read_bytes()
        path.unlink()
        target = self.root / 'alias-control.py'
        target.write_bytes(original)
        path.symlink_to(target)
        with self.assertRaisesRegex(RuntimeError, 'aliased'):
            self.identity()

    def test_actions_jobs_wrapped_complete_single_job_response_is_mandatory(self):
        run, jobs = MOD.observe(self.api, self.env)
        self.assertEqual(run, self.run)
        self.assertEqual(jobs, [self.job])
        for page in [[self.job], {'total_count': 0, 'jobs': []}, {'total_count': True, 'jobs': [self.job]},
                     {'total_count': 2, 'jobs': [self.job]}, {'total_count': 1, 'jobs': []},
                     {'total_count': 2, 'jobs': [self.job, self.job]}]:
            self.api.page_override = page
            with self.subTest(page=page), self.assertRaisesRegex(RuntimeError, 'complete one-job'):
                MOD.observe(self.api, self.env)

    def test_final_adapter_retains_original_exact_failed_outputs_without_live_private_or_cache(self):
        originals = self.outputs()
        before = self.transport.inventory(self.root)
        receipt, directory = MOD.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertEqual(receipt['status'], 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED')
        self.assertFalse(receipt['native_acceptance_inferred'])
        self.assertEqual(self.api.jobs_reads, 2)
        self.assertEqual(self.transport.inventory(self.root), before)
        payload = b''.join(self.api.payloads[row['asset']['id']] for row in receipt['parts'])
        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:gz') as archive:
            self.assertEqual(set(archive.getnames()), set(before))
            self.assertEqual(archive.extractfile('build/artifacts/original-result.json').read(),
                             originals['build/artifacts/original-result.json'])
        self.assertFalse(any('hanlin-live' in name or 'DerivedData' in name for name in before))
        index = json.loads(self.api.payloads[receipt['index']['asset']['id']])
        self.assertEqual(index['files'], before)
        self.assertEqual(index['authenticated_jobs_before'], [self.job])
        self.assertEqual(index['authenticated_jobs_after'], [self.job])
        self.assertEqual(json.loads((directory / 'RETENTION.json').read_bytes()), receipt)
        for name, raw in originals.items():
            self.assertEqual((self.root / name).read_bytes(), raw)

    def test_changed_job_after_archive_cannot_publish_final_index(self):
        self.outputs()
        self.api.after_first_observation = lambda api: api.job.update(runner_name='changed-worker')
        with self.assertRaisesRegex(RuntimeError, 'exact active Apple job'):
            MOD.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))
        self.assertEqual((self.root / 'build/artifacts/original-result.json').read_bytes(), b'{"status":"FAIL","failed":1}\n')

    def test_changed_adapter_after_archive_cannot_publish_final_index(self):
        self.outputs()
        path = self.root / MOD.SCRIPT
        def mutate(_):
            path.write_bytes(path.read_bytes() + b'\n# mutation during transport\n')
        self.api.after_first_observation = mutate
        with self.assertRaisesRegex(RuntimeError, 'differs from committed source'):
            MOD.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertTrue(self.api.upload_names)
        self.assertFalse(any(name.endswith('-INDEX.json') for name in self.api.upload_names))

    def test_existing_retention_is_never_replaced(self):
        self.outputs()
        _, directory = MOD.retain(self.root, self.env, self.api, self.event, self.transport)
        saved = {p.name: p.read_bytes() for p in directory.iterdir() if p.is_file()}
        uploaded = list(self.api.upload_names)
        with self.assertRaisesRegex(RuntimeError, 'fresh and owned'):
            MOD.retain(self.root, self.env, self.api, self.event, self.transport)
        self.assertEqual(uploaded, self.api.upload_names)
        self.assertEqual(saved, {p.name: p.read_bytes() for p in directory.iterdir() if p.is_file()})

    def test_workflow_opt_in_preserves_default_and_dispatches_only_literal_retainer_commands(self):
        current = yaml.load((ROOT / MOD.WORKFLOW).read_text(), Loader=StrictLoader)
        baseline = yaml.load(subprocess.check_output(['git', '-C', str(ROOT), 'show', BASE + ':' + MOD.WORKFLOW]),
                             Loader=StrictLoader)
        original = copy.deepcopy(current)
        event_key = 'on' if 'on' in current else True
        option = current[event_key]['workflow_dispatch']['inputs'].pop('runner_route')
        self.assertEqual(option['default'], 'standard')
        self.assertEqual(option['options'], ['standard', 'final-completion'])
        self.assertFalse(option['required'])
        job = current['jobs'][MOD.JOB]
        expression = job['runs-on']
        expected = ('${{ fromJSON(inputs.runner_route == \'final-completion\' && '
                    '\'["self-hosted","macOS","ARM64","otzaria-release-completion-20261130"]\' || \'"xcode-27"\') }}')
        self.assertEqual(expression, expected)
        job['runs-on'] = 'xcode-27'
        self.assertEqual(job['env'].pop('MINIAPPS_RUNNER_ROUTE'), "${{ inputs.runner_route || 'standard' }}")
        self.assertEqual(job['env']['OTZARIA_MINIAPPS_PRODUCER_INPUTS'],
                         "${{ inputs.runner_route == 'final-completion' && 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-final-completion.inputs.json' || 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json' }}")
        job['env']['OTZARIA_MINIAPPS_PRODUCER_INPUTS'] = 'Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json'
        suffix = "${{ inputs.runner_route == 'final-completion' && '-final-completion' || '' }}"
        self.assertTrue(current['concurrency']['group'].endswith(suffix))
        current['concurrency']['group'] = current['concurrency']['group'][:-len(suffix)]
        fresh = next(step for step in job['steps'] if step.get('id') == 'fresh_workspace')
        guard = ("if os.environ['MINIAPPS_RUNNER_ROUTE'] not in {'standard', 'final-completion'}:\n"
                 "    raise RuntimeError('Unknown MiniApps runner route')\n")
        self.assertEqual(fresh['run'].count(guard), 1)
        fresh['run'] = fresh['run'].replace(guard, '', 1)
        command = job['steps'][-1]['run']
        job['steps'][-1]['run'] = 'python3 Scripts/CI/retain-current-miniapps-evidence.py'
        self.assertEqual(current, baseline)
        self.assertEqual(set(original['jobs']), {MOD.JOB})
        subprocess.run(['bash', '-n'], input=command, text=True, check=True)
        binary = self.root / 'control-bin'
        binary.mkdir()
        executable = binary / 'python3'
        executable.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$CAPTURE"\n')
        executable.chmod(0o755)
        for selected, expected_script, code in [('standard', MOD.TRANSPORT, 0),
                                               ('final-completion', MOD.SCRIPT, 0),
                                               ('unknown; echo injected', None, 64)]:
            capture = self.root / ('dispatch-' + str(code) + '.txt')
            capture.unlink(missing_ok=True)
            result = subprocess.run(['bash', '-e', '-c', command], text=True, capture_output=True,
                                    env={**os.environ, 'MINIAPPS_RUNNER_ROUTE': selected,
                                         'PATH': str(binary) + os.pathsep + os.environ['PATH'], 'CAPTURE': str(capture)})
            self.assertEqual(result.returncode, code)
            self.assertEqual(capture.read_text().strip() if capture.exists() else None, expected_script)


if __name__ == '__main__':
    unittest.main(verbosity=2)
