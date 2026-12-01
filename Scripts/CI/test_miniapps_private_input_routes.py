"""Real-Git route controls with explicit host/GitHub doubles; no native or network credit."""
import ast
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASE = '97ed7adc89be7ae809ed05b9f2661291ee69d616'
WORKFLOW = '.github/workflows/otzaria-current-miniapps-native.yml'
REPOSITORY = 'davidpovarsky/Maktabah'


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


MOD = module('miniapps_private_input_route_controls', HERE / 'miniapps_private_input_routes.py')


class PrivateInputRoutes(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='miniapps-owner-route-control-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name).resolve()
        names = set(MOD.SOURCE_INPUTS) | {MOD.FINAL_RETAINER, WORKFLOW,
                                         'Scripts/CI/retain-current-miniapps-evidence.py'}
        for name in names:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes())
        self.git('init', '-q')
        self.commit()
        self.env = {'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': REPOSITORY,
                    'GITHUB_EVENT_NAME': 'workflow_dispatch', 'RUNNER_OS': 'macOS', 'RUNNER_ARCH': 'ARM64',
                    'GITHUB_REF': 'refs/heads/control', 'GITHUB_SHA': self.head,
                    'EXPECTED_CHECKOUT_SHA': self.head, 'GITHUB_RUN_ID': '101', 'GITHUB_RUN_ATTEMPT': '1',
                    'GITHUB_JOB': 'original-three-cases', 'RUNNER_NAME': 'explicit-final-control',
                    'MINIAPPS_RUNNER_ROUTE': 'final-completion',
                    'GITHUB_WORKFLOW_REF': REPOSITORY + '/' + WORKFLOW + '@refs/heads/control',
                    'OTZARIA_MINIAPPS_PRODUCER_INPUTS': MOD.FINAL_INPUT,
                    'ORIGINAL_EDITOR_HOSTED_ADMISSION': 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json'}
        self.run = {'id': 101, 'run_attempt': 1, 'head_sha': self.head, 'head_branch': 'control',
                    'event': 'workflow_dispatch', 'path': WORKFLOW,
                    'repository': {'full_name': REPOSITORY}, 'head_repository': {'full_name': REPOSITORY}}
        self.job = {'id': 201, 'name': 'original-three-cases', 'run_id': 101, 'run_attempt': 1,
                    'head_sha': self.head, 'runner_id': 301, 'runner_name': self.env['RUNNER_NAME'],
                    'runner_group_name': 'Default', 'status': 'in_progress', 'conclusion': None,
                    'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-release-completion-20261130']}
        self.event = {'inputs': {'runner_route': 'final-completion', 'expected_sha': self.head}}
        self.event_path = self.root / 'event.json'
        self.event_path.write_text(json.dumps(self.event))
        self.env['GITHUB_EVENT_PATH'] = str(self.event_path)
        self.local = {'system': 'Darwin', 'machine': 'arm64', 'uid': 501, 'euid': 501, 'user': 'm1',
                      'account_home': '/Users/m1', 'path_home': '/Users/m1', 'real_home': '/Users/m1',
                      'home_owner_uid': 501, 'home_is_directory': True, 'home_is_symlink': False,
                      'home_writable': True, 'home_searchable': True}
        self.prepared = MOD.prepare_final(self.root, self.env)

    def git(self, *arguments):
        return subprocess.check_output(['git', '-C', str(self.root), *arguments], stderr=subprocess.PIPE)

    def commit(self):
        self.git('add', 'Scripts', '.github')
        self.git('-c', 'user.name=Control', '-c', 'user.email=control@example.invalid',
                 'commit', '-qm', 'Synthetic real-Git input-route control; no native execution')
        self.head = self.git('rev-parse', 'HEAD').decode().strip()

    def bind(self, **replacements):
        values = {'root': self.root, 'environment': self.env, 'prepared': self.prepared,
                  'run': self.run, 'jobs': [self.job], 'event': self.event, 'local': self.local}
        values.update(replacements)
        return MOD.bind_observation(**values)

    def test_standard_default_keeps_original_path_and_avoids_final_job_observation(self):
        raw = (self.root / MOD.STANDARD_INPUT).read_bytes()
        self.assertEqual(hashlib.sha256(raw).hexdigest(), MOD.STANDARD_SHA256)
        self.assertEqual(json.loads(raw)['local_producer_manifest']['path'],
                         '/Users/runner/otzaria-miniapps-local-origin-9565/producer-manifest.json')
        for route in (None, 'standard'):
            env = {'OTZARIA_MINIAPPS_PRODUCER_INPUTS': MOD.STANDARD_INPUT}
            if route is not None:
                env['MINIAPPS_RUNNER_ROUTE'] = route
            with patch.object(MOD, 'prepare_final', side_effect=AssertionError('No final-route observation')):
                self.assertEqual(MOD.selected_input(env), MOD.STANDARD_INPUT)
                self.assertIsNone(MOD.admit(self.root, env))

    def test_explicit_final_route_preserves_all_producer_pins_and_adds_execution_sources(self):
        original = json.loads((self.root / MOD.STANDARD_INPUT).read_bytes())
        selected = json.loads((self.root / MOD.FINAL_INPUT).read_bytes())
        self.assertEqual(selected['local_producer_manifest']['path'],
                         '/Users/m1/otzaria-miniapps-local-origin-9565/producer-manifest.json')
        selected['local_producer_manifest']['path'] = original['local_producer_manifest']['path']
        self.assertEqual(selected, original)
        proof = self.bind()
        self.assertEqual(proof['destination'], str(MOD.FINAL_DESTINATION))
        self.assertFalse(proof['native_acceptance_inferred'])
        self.assertEqual(proof['native_cases_executed'], 0)
        context = proof['execution_context']
        self.assertEqual((context['source_sha'], context['run_id'], context['job_id'], context['runner_id']),
                         (self.head, 101, 201, 301))
        for name in MOD.SOURCE_INPUTS:
            raw = (self.root / name).read_bytes()
            self.assertEqual(context['execution_inputs'][name],
                             {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()})

    def test_wrong_route_selector_or_unselected_final_input_is_refused(self):
        pairs = [('standard', MOD.FINAL_INPUT), ('final-completion', MOD.STANDARD_INPUT),
                 ('unknown', MOD.STANDARD_INPUT), ('', MOD.FINAL_INPUT),
                 ('final-completion', None), ('final-completion', '../uncommitted.json')]
        for route, selected in pairs:
            with self.subTest(route=route, selected=selected), self.assertRaises(RuntimeError):
                MOD.selected_input({'MINIAPPS_RUNNER_ROUTE': route,
                                    'OTZARIA_MINIAPPS_PRODUCER_INPUTS': selected})
        with self.assertRaises(RuntimeError):
            MOD.selected_input({'OTZARIA_MINIAPPS_PRODUCER_INPUTS': MOD.FINAL_INPUT})

    def test_committed_final_config_cannot_change_any_other_input_byte(self):
        path = self.root / MOD.FINAL_INPUT
        raw = path.read_bytes()
        path.write_bytes(raw.replace(b'"local-mac"', b'"github-actions"'))
        self.commit()
        with self.assertRaisesRegex(RuntimeError, 'only the original manifest parent'):
            MOD.prepare_final(self.root, self.env)

    def test_unknown_source_bytes_and_aliased_adapter_are_refused(self):
        for name in MOD.SOURCE_INPUTS:
            path = self.root / name
            raw = path.read_bytes()
            path.write_bytes(raw + b'\n')
            with self.subTest(source=name), self.assertRaisesRegex(RuntimeError, 'exact committed'):
                MOD.prepare_final(self.root, self.env)
            path.write_bytes(raw)
        path = self.root / MOD.SCRIPT
        raw = path.read_bytes()
        path.unlink()
        target = self.root / 'uncommitted-adapter.py'
        target.write_bytes(raw)
        path.symlink_to(target)
        with self.assertRaisesRegex(RuntimeError, 'aliased'):
            MOD.prepare_final(self.root, self.env)

    def test_real_account_is_required_even_when_environment_home_is_spoofed(self):
        mutations = [('system', 'Linux'), ('machine', 'x86_64'), ('uid', 502), ('uid', True),
                     ('euid', 0), ('user', 'runner'), ('account_home', '/Users/runner'),
                     ('path_home', '/Users/runner'), ('real_home', '/private/alias'),
                     ('home_owner_uid', 0), ('home_is_directory', False), ('home_is_symlink', True),
                     ('home_writable', False), ('home_searchable', False)]
        with patch.dict(os.environ, {'HOME': '/Users/m1'}):
            for key, value in mutations:
                with self.subTest(identity=key), self.assertRaisesRegex(RuntimeError, 'real m1'):
                    self.bind(local={**self.local, key: value})

    def test_original_run_source_workflow_event_and_checkout_guards_remain_mandatory(self):
        for key, value in [('head_sha', 'b' * 40), ('id', 999), ('run_attempt', 2),
                           ('head_branch', 'other'), ('path', '.github/workflows/other.yml'),
                           ('repository', {'full_name': 'foreign/repo'})]:
            with self.subTest(run=key), self.assertRaises(RuntimeError):
                self.bind(run={**self.run, key: value})
        for key, value in [('GITHUB_SHA', 'c' * 40), ('EXPECTED_CHECKOUT_SHA', 'c' * 40),
                           ('GITHUB_EVENT_NAME', 'push'), ('GITHUB_JOB', 'other-job'),
                           ('MINIAPPS_RUNNER_ROUTE', 'standard')]:
            with self.subTest(environment=key), self.assertRaises(RuntimeError):
                self.bind(environment={**self.env, key: value})
        for event in ({}, {'inputs': {'runner_route': 'standard', 'expected_sha': self.head}},
                      {'inputs': {'runner_route': 'final-completion', 'expected_sha': 'b' * 40}}):
            with self.subTest(event=event), self.assertRaises(RuntimeError):
                self.bind(event=event)

    def test_other_or_generic_runner_cannot_use_the_owner_route(self):
        mutations = [('runner_name', 'other-owner'), ('runner_id', 0), ('head_sha', 'b' * 40),
                     ('run_id', 999), ('run_attempt', 2), ('status', 'completed'),
                     ('labels', ['xcode-27']), ('labels', self.job['labels'] + ['xcode-27'])]
        for key, value in mutations:
            with self.subTest(job=key), self.assertRaises(RuntimeError):
                self.bind(jobs=[{**self.job, key: value}])
        with self.assertRaises(RuntimeError):
            self.bind(jobs=[self.job, self.job])

    def test_final_admission_observes_only_actual_run_and_complete_single_job_shape(self):
        calls = []
        actual_run = subprocess.run
        def metadata_double(arguments, **kwargs):
            if arguments[0] != 'gh':
                return actual_run(arguments, **kwargs)
            calls.append(arguments)
            self.assertEqual(arguments[:4], ['gh', 'api', '--method', 'GET'])
            endpoint = arguments[4]
            if endpoint == 'repos/' + REPOSITORY + '/actions/runs/101':
                value = self.run
            elif endpoint == 'repos/' + REPOSITORY + '/actions/runs/101/attempts/1/jobs?per_page=100&page=1':
                value = {'total_count': 1, 'jobs': [self.job]}
            else:
                self.fail('Unexpected metadata or asset request: ' + endpoint)
            return subprocess.CompletedProcess(arguments, 0, json.dumps(value).encode(), b'')
        with patch.object(MOD, 'local_identity', return_value=self.local), \
                patch.object(subprocess, 'run', side_effect=metadata_double):
            self.assertEqual(MOD.admit(self.root, self.env), self.bind())
        self.assertEqual(len(calls), 2)

    def test_prepare_refuses_wrong_selector_before_output_or_source_hydration(self):
        caller = runpy.run_path(str(self.root / 'Scripts/CI/run-current-miniapps-native.py'))
        calls = []
        def only_head(arguments, **kwargs):
            calls.append(arguments)
            self.assertEqual(arguments, ['git', 'rev-parse', 'HEAD'])
            return self.head
        globals_ = caller['prepare_inputs'].__globals__
        bad = {**self.env, 'OTZARIA_MINIAPPS_PRODUCER_INPUTS': MOD.STANDARD_INPUT}
        with patch.dict(globals_, {'ROOT': self.root, 'OUT': self.root / 'build/artifacts/miniapps-current-runner',
                                   'command': only_head}), \
                patch.dict(os.environ, bad, clear=True), patch('sys.platform', 'darwin'):
            with self.assertRaisesRegex(RuntimeError, 'selector must match'):
                caller['prepare_inputs']()
        self.assertEqual(calls, [['git', 'rev-parse', 'HEAD']])
        self.assertFalse((self.root / 'build').exists())

    def test_restore_refuses_wrong_selector_before_any_private_asset_api(self):
        restorer = runpy.run_path(str(self.root / 'Scripts/CI/restore-miniapps-private-producer.py'))
        globals_ = restorer['main'].__globals__
        fail = lambda *args, **kwargs: self.fail('Private asset API/download must not be reached')
        bad = {**self.env, 'OTZARIA_MINIAPPS_PRODUCER_INPUTS': MOD.STANDARD_INPUT}
        with patch.dict(globals_, {'ROOT': self.root, 'api': fail, 'download': fail}), \
                patch.dict(os.environ, bad, clear=True):
            with self.assertRaisesRegex(RuntimeError, 'selector must match'):
                restorer['main']()
        self.assertFalse((self.root / 'build').exists())

    def test_restore_refuses_non_apple_host_before_private_asset_api(self):
        restorer = runpy.run_path(str(self.root / 'Scripts/CI/restore-miniapps-private-producer.py'))
        globals_ = restorer['main'].__globals__
        fail = lambda *args, **kwargs: self.fail('Private asset API/download must not be reached')
        with patch.dict(globals_, {'ROOT': self.root, 'api': fail, 'download': fail}), \
                patch.dict(os.environ, self.env, clear=True), patch('platform.system', return_value='Linux'):
            with self.assertRaisesRegex(RuntimeError, 'real m1'):
                restorer['main']()
        self.assertFalse((self.root / 'build').exists())

    def test_native_and_private_transport_predicates_are_unchanged(self):
        def functions(raw):
            return {node.name: ast.dump(node, include_attributes=False)
                    for node in ast.parse(raw).body if isinstance(node, ast.FunctionDef)}
        for path, selected in {
            'Scripts/CI/restore-miniapps-private-producer.py':
                ('asset_fields', 'current_asset', 'require_private_release', 'validate_packet', 'download'),
            'Scripts/CI/run-current-miniapps-native.py':
                ('hydrate_original_source', 'require_existing_build', 'run_original_functions',
                 'preserve_original_build_audits'),
        }.items():
            before = functions(subprocess.check_output(['git', '-C', str(ROOT), 'show', BASE + ':' + path]))
            after = functions((ROOT / path).read_bytes())
            for name in selected:
                with self.subTest(path=path, function=name):
                    self.assertEqual(before[name], after[name])


if __name__ == '__main__':
    unittest.main(verbosity=2)
