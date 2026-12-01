#!/usr/bin/env python3
"""Focused routing controls with explicit synthetic API rows, never native credit."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get('STUDY_ROUTE_SOURCE_ROOT', HERE.parents[1])).resolve()
BASE = 'cada176113d9f832b23ba3913e1fb61fe50d320a'
SYSTEM_BASE = '27d4ea5b3b2de8fbe0d43ea37934fb1c1cb776d0'
sys.path.insert(0, str(HERE))
spec = importlib.util.spec_from_file_location('study_route_consumer', HERE / 'verify-study-layout-release-gate.py')
MOD = importlib.util.module_from_spec(spec)
spec.loader.exec_module(MOD)


class StudyRunnerRouteChecks(unittest.TestCase):
    def setUp(self):
        self.head = '1' * 40  # Explicit control identity, never a candidate claim.
        self.run = {'id': 81, 'run_attempt': 2, 'head_sha': self.head, 'event': 'workflow_dispatch',
                    'path': MOD.gate.WORKFLOW, 'repository': {'full_name': MOD.gate.REPOSITORY},
                    'head_repository': {'full_name': MOD.gate.REPOSITORY}}
        common = {'run_id': 81, 'run_attempt': 2, 'head_sha': self.head,
                  'runner_name': MOD.STUDY_RUNNER, 'runner_group_id': 47,
                  'runner_group_name': 'Synthetic observed owner group',
                  'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-study-release-20261130'],
                  'status': 'completed', 'conclusion': 'success'}
        self.jobs = [{**common, 'id': 601, 'runner_id': 301, 'name': MOD.BUILD_JOB},
                     {**common, 'id': 602, 'runner_id': 302, 'name': MOD.gate.FEATURE_JOB}]
        self.event = {'inputs': {'runner_route': 'study-release', 'runtime27_mode': 'release',
                                'hq_stage2_expected_sha': self.head}}
        self.env = {'GITHUB_JOB': 'study-layout-native', 'RUNNER_NAME': MOD.STUDY_RUNNER,
                    'GITHUB_RUN_ID': '81', 'GITHUB_RUN_ATTEMPT': '2', 'GITHUB_SHA': self.head}

    def observed(self, **changed):
        values = dict(jobs=self.jobs, run=self.run, head=self.head)
        values.update(changed)
        return MOD.study_runner_route(**values)

    def active_jobs(self):
        rows = copy.deepcopy(self.jobs)
        rows[1].update(status='in_progress', conclusion=None)
        return rows

    def test_active_original_event_and_completed_api_jobs_bind_the_same_observation(self):
        observed = self.observed()
        active = self.observed(jobs=self.active_jobs(), active=True, event=self.event, environment=self.env)
        self.assertEqual(active, observed)
        self.assertEqual(observed['jobs']['build']['runner_id'], 301)
        self.assertEqual(observed['jobs']['study']['runner_id'], 302)
        self.assertEqual(observed['jobs']['build']['runner_group_id'], 47)
        MOD.verify_runner_observation({'runner_route_observation': active}, observed)

    def test_existing_standard_and_final_routes_remain_outside_the_added_predicate(self):
        for label in ('xcode-27', 'otzaria-release-completion-20261130'):
            rows = [{**job, 'labels': [label]} for job in self.jobs]
            self.assertIsNone(self.observed(jobs=rows))
        MOD.verify_runner_observation({}, None)

    def test_foreign_job_worker_group_and_mixed_route_authority_are_refused(self):
        mutations = [
            {'labels': ['xcode-27']},
            {'labels': self.jobs[1]['labels'] + ['xcode-27']},
            {'labels': self.jobs[1]['labels'] + ['self-hosted']},
            {'labels': ['self-hosted', 'macOS', 'ARM64', 'otzaria-release-completion-20261130']},
            {'runner_name': 'foreign-worker'}, {'runner_id': 0}, {'runner_id': True},
            {'runner_group_id': 0}, {'runner_group_id': True}, {'runner_group_id': 48},
            {'runner_group_name': 'GitHub Actions'}, {'runner_group_name': ''},
            {'runner_group_name': 'Other group'}, {'run_id': 82}, {'run_attempt': 1},
            {'head_sha': '2' * 40}, {'id': 601}, {'status': 'queued'}, {'conclusion': 'failure'}]
        for index, change in enumerate(mutations):
            rows = copy.deepcopy(self.jobs)
            rows[1].update(change)
            with self.subTest(case=index), self.assertRaises(ValueError):
                self.observed(jobs=rows)
        for rows in (self.jobs[:1], self.jobs[1:], self.jobs + [self.jobs[0]], self.jobs + [self.jobs[1]]):
            with self.subTest(rows=len(rows)), self.assertRaises(ValueError):
                self.observed(jobs=rows)
        for change in ({'head_sha': '2' * 40}, {'run_attempt': 1}, {'id': 0},
                       {'path': '.github/workflows/foreign.yml'}, {'event': 'push'},
                       {'repository': {'full_name': 'foreign/repo'}},
                       {'head_repository': {'full_name': 'foreign/repo'}}):
            with self.subTest(run=change), self.assertRaises(ValueError):
                self.observed(run={**self.run, **change})

    def test_original_event_release_mode_and_actual_environment_are_required(self):
        rows = self.active_jobs()
        for change in ({'runner_route': 'standard'}, {'runner_route': 'final-completion'},
                       {'runtime27_mode': 'ui'}, {'runtime27_mode': 'probe'},
                       {'hq_stage2_expected_sha': '2' * 40}):
            with self.subTest(inputs=change), self.assertRaises(ValueError):
                self.observed(jobs=rows, active=True, environment=self.env,
                              event={'inputs': {**self.event['inputs'], **change}})
        for key in self.env:
            with self.subTest(environment=key), self.assertRaises(ValueError):
                self.observed(jobs=rows, active=True, event=self.event,
                              environment={**self.env, key: 'foreign'})
        with self.assertRaises(ValueError):
            self.observed(jobs=self.jobs, active=True, event=self.event, environment=self.env)
        rows[0].update(status='in_progress', conclusion=None)
        with self.assertRaises(ValueError):
            self.observed(jobs=rows, active=True, event=self.event, environment=self.env)

    def test_original_event_file_fetches_exact_api_attempt_and_rejects_partial_inventory(self):
        with tempfile.TemporaryDirectory(prefix='study-route-event-control-') as folder:
            path = Path(folder) / 'event.json'
            path.write_text(json.dumps(self.event), encoding='utf-8')
            env = {**self.env, 'GITHUB_EVENT_PATH': str(path)}
            page = {'total_count': 2, 'jobs': self.active_jobs()}
            with patch.object(MOD, 'api', side_effect=[self.run, page]) as api:
                self.assertEqual(MOD.observe_active_study_runner(env, self.head), self.observed())
                self.assertEqual([call.args[0] for call in api.call_args_list], [
                    'repos/' + MOD.gate.REPOSITORY + '/actions/runs/81',
                    'repos/' + MOD.gate.REPOSITORY + '/actions/runs/81/attempts/2/jobs?per_page=100'])
            with patch.object(MOD, 'api', side_effect=[self.run, {**page, 'total_count': 3}]), self.assertRaises(ValueError):
                MOD.observe_active_study_runner(env, self.head)
            path.write_text(json.dumps({'inputs': {'runner_route': 'final-completion'}}), encoding='utf-8')
            with patch.object(MOD, 'api') as api:
                self.assertIsNone(MOD.observe_active_study_runner(env, self.head))
                api.assert_not_called()

    def test_receipt_cannot_supply_missing_stale_or_foreign_api_authority(self):
        observed = self.observed()
        foreign = copy.deepcopy(observed)
        foreign['jobs']['study']['runner_id'] = 999
        for result, authority in (({}, observed), ({'runner_route_observation': observed}, None),
                                  ({'runner_route_observation': foreign}, observed)):
            with self.subTest(result=result), self.assertRaises(ValueError):
                MOD.verify_runner_observation(result, authority)

    def test_yaml_changes_only_the_five_authorized_job_routes_and_added_choice(self):
        targets = {MOD.gate.WORKFLOW: ('runtime27', 'study-layout-native', 'runtime27-release-native',
                                      'runtime27-release-production'),
                   '.github/workflows/ios-testflight.yml': ('build-sign-and-upload',)}
        for name, jobs in targets.items():
            original = subprocess.check_output(['git', '-C', str(ROOT), 'show', BASE + ':' + name])
            study_baseline = yaml.load(original, Loader=yaml.BaseLoader)
            # Reconstruct the exact reviewed union from two immutable originals.
            # Keep the System signing/route changes, and add only original Study
            # source, observer and release guards. Never derive expected guards
            # from the candidate being tested or relabel a historical receipt.
            system_original = subprocess.check_output(
                ['git', '-C', str(ROOT), 'show', SYSTEM_BASE + ':' + name])
            baseline = yaml.load(system_original, Loader=yaml.BaseLoader)
            def insert_original_step(job, step_name):
                original_steps = study_baseline['jobs'][job]['steps']
                matches = [i for i, step in enumerate(original_steps)
                           if step.get('name') == step_name]
                self.assertEqual(len(matches), 1)
                index = matches[0]
                self.assertGreater(index, 0)
                previous = original_steps[index - 1]
                target_steps = baseline['jobs'][job]['steps']
                anchors = [i for i, step in enumerate(target_steps)
                           if step == previous]
                self.assertEqual(len(anchors), 1)
                self.assertFalse(any(step.get('name') == step_name for step in target_steps))
                target_steps.insert(anchors[0] + 1, copy.deepcopy(original_steps[index]))
            if name == MOD.gate.WORKFLOW:
                baseline['on']['workflow_dispatch']['inputs']['study_source_asset'] = copy.deepcopy(
                    study_baseline['on']['workflow_dispatch']['inputs']['study_source_asset'])
                self.assertNotIn('study-layout-native', baseline['jobs'])
                baseline['jobs']['study-layout-native'] = copy.deepcopy(
                    study_baseline['jobs']['study-layout-native'])
                insert_original_step('runtime27', 'Require explicit original Study source package for release')
                insert_original_step('runtime27', 'Build the additional original embedded observer in admitted products')
            else:
                insert_original_step('build-sign-and-upload',
                                     'Require same-run Study22 and original embedded observer before signing')
            current = yaml.load((ROOT / name).read_bytes(), Loader=yaml.BaseLoader)
            modes = current['on']['workflow_dispatch']['inputs']['runner_route']
            self.assertEqual(modes['options'], ['standard', 'system-integration', 'final-completion', 'study-release'])
            modes['options'].remove('study-release')
            for job in jobs:
                original_route = baseline['jobs'][job]['runs-on']
                condition = "inputs.runner_route == 'study-release' && "
                if name == MOD.gate.WORKFLOW:
                    condition += "inputs.runtime27_mode == 'release' && "
                condition += "'[\"self-hosted\",\"macOS\",\"ARM64\",\"otzaria-study-release-20261130\"]' || "
                expected = (original_route.replace('fromJSON(', 'fromJSON(' + condition, 1)
                            if 'fromJSON(' in original_route else '${{ fromJSON(' + condition + '\'"xcode-27"\') }}')
                self.assertEqual(current['jobs'][job]['runs-on'], expected)
                current['jobs'][job]['runs-on'] = original_route
            if name == MOD.gate.WORKFLOW:
                suffix = "${{ inputs.runner_route == 'study-release' && inputs.runtime27_mode == 'release' && '-study-release' || '' }}"
                self.assertEqual(current['concurrency']['group'], baseline['concurrency']['group'] + suffix)
                current['concurrency']['group'] = baseline['concurrency']['group']
            self.assertEqual(current, baseline, 'An unrelated original workflow predicate changed: ' + name)
        name = 'Scripts/CI/runtime27-release-manifest.json'
        self.assertEqual((ROOT / name).read_bytes().replace(b'\r\n', b'\n'),
                         subprocess.check_output(['git', '-C', str(ROOT), 'show', SYSTEM_BASE + ':' + name]))
        self.assertEqual((len(MOD.gate.PAD), len(MOD.gate.PHONE)), (19, 3))


if __name__ == '__main__':
    unittest.main(verbosity=2)
