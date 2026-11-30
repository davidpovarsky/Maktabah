#!/usr/bin/env python3
"""Focused source and real-Git routing controls; no runner or native execution."""
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import yaml

BASE = 'fe110713d0822994eb594a6e75b08a0e5349a059'
R1 = '4748aa8e9b54fe721d9b98772d5457a7e0a9546c'
ROUTE = 'final-completion'
LABELS = ['self-hosted', 'macOS', 'ARM64', 'otzaria-release-completion-20261130']
WORKFLOWS = {
    '.github/workflows/ios-testflight.yml': ['build-sign-and-upload'],
    '.github/workflows/sefaria-embedded-validation.yml': [
        'runtime27', 'runtime27-release-native', 'runtime27-release-production'],
}
SOURCES = [*WORKFLOWS, 'Scripts/CI/retain-runtime27-release-evidence.py',
           'Scripts/CI/retain-testflight-private-evidence.py',
           'Scripts/CI/test-retain-runtime27-release-evidence.py',
           'Scripts/CI/test-retain-testflight-private-evidence.py']


class UniqueLoader(yaml.SafeLoader):
    pass


def unique_mapping(loader, node, deep=False):
    result = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        if key in result:
            raise ValueError('Duplicate YAML key: ' + str(key))
        result[key] = loader.construct_object(value_node, deep=deep)
    return result


UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, unique_mapping)


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def git(root, *arguments):
    return subprocess.check_output(['git', '-C', str(root), *arguments],
                                   env={**os.environ, 'GIT_NO_LAZY_FETCH': '1'}, timeout=90)


def document(raw):
    return yaml.load(raw, Loader=UniqueLoader)


def event(value):
    return value['on'] if 'on' in value else value[True]


def workflow_semantics(root):
    results = []
    expression = re.compile(r"\A\$\{\{ fromJSON\(inputs\.runner_route == 'final-completion' && '([^']+)' \|\| '([^']+)'\) \}\}\Z")
    for name, jobs in WORKFLOWS.items():
        before_raw = git(root, 'show', BASE + ':' + name)
        after_raw = (root / name).read_bytes()
        before, after = document(before_raw), document(after_raw)
        option = event(after)['workflow_dispatch']['inputs'].pop('runner_route')
        require(option == {
            'description': 'Runner routing only; original source, SDK, native, signing and release gates remain required',
            'required': False, 'type': 'choice', 'default': 'standard',
            'options': ['standard', ROUTE]}, 'Unexpected explicit routing choice')
        for job in jobs:
            match = expression.fullmatch(after['jobs'][job]['runs-on'])
            require(match is not None, 'Runner expression admits another route')
            dedicated, standard = map(json.loads, match.groups())
            require(dedicated == LABELS, 'Dedicated selector changed')
            require(standard == before['jobs'][job]['runs-on'], 'Original default selector changed')
            after['jobs'][job]['runs-on'] = standard
        if name.endswith('sefaria-embedded-validation.yml'):
            suffix = "${{ inputs.runner_route == 'final-completion' && '-final-completion' || '' }}"
            require(after['concurrency']['group'] == before['concurrency']['group'] + suffix,
                    'Default concurrency changed')
            after['concurrency']['group'] = before['concurrency']['group']
        require(before == after, 'A non-routing workflow obligation changed')
        results.append({'path': name, 'before_sha256': digest(before_raw),
                        'after_sha256': digest(after_raw), 'jobs': jobs,
                        'default_route_identical': True, 'all_other_yaml_values_identical': True})
    return results


def labels(value):
    require(isinstance(value, list) and value and all(isinstance(x, str) for x in value),
            'Invalid label list')
    return {item.casefold() for item in value}


def selector_inventory(root, observation):
    require(observation.get('scope') == 'ONE_PUBLIC_RUNNER_SELECTOR_VARIABLE_ONLY'
            and observation.get('exit_code') == 1 and observation.get('status') == '404'
            and observation.get('message') == 'Not Found' and observation.get('name') is None
            and observation.get('value') is None, 'Unresolved dynamic production runner variable')
    inventory, unresolved = [], []
    paths = git(root, 'ls-tree', '-r', '--name-only', BASE, '.github/workflows').decode().splitlines()
    for path in paths:
        value = document(git(root, 'show', BASE + ':' + path))
        for job, definition in value.get('jobs', {}).items():
            selected = definition.get('runs-on')
            if selected is None:
                continue
            if isinstance(selected, list):
                alternatives = [selected]
            elif isinstance(selected, str) and '${{' not in selected:
                alternatives = [[selected]]
            elif selected == "${{ (matrix.language == 'swift' && 'macos-latest') || 'ubuntu-latest' }}":
                alternatives = [['macos-latest'], ['ubuntu-latest']]
            elif selected == "${{ inputs.validation_runner || 'xcode-27' }}":
                option = event(value)['workflow_dispatch']['inputs']['validation_runner']
                require(option['type'] == 'choice' and option['options'] == ['xcode-27', 'macos-26'],
                        'Unbounded validation runner selector')
                alternatives = [[name] for name in option['options']]
            elif selected == "${{ vars.ZAYIT_PRODUCTION_RUNNER || 'ubuntu-latest' }}":
                alternatives = [['ubuntu-latest']]
            else:
                unresolved.append({'path': path, 'job': job, 'runs-on': selected})
                continue
            inventory.append({'path': path, 'job': job, 'runs-on': selected, 'alternatives': alternatives})
    require(not unresolved, 'Unresolved source selector: ' + repr(unresolved))
    dedicated = labels(LABELS)
    matches = [row for row in inventory if any(labels(x) <= dedicated for x in row['alternatives'])]
    require(not matches, 'Dedicated labels are eligible for an existing unrelated queue')
    r1 = {'self-hosted', 'macos', 'arm64', 'otzaria-system-integration-20261130'}
    require(not r1 <= dedicated, 'Dedicated worker can consume the independent R1 route')
    old = labels(['self-hosted', 'macOS', 'ARM64', 'otzaria-final-20261124', 'xcode-27'])
    collisions = [row for row in inventory if any(labels(x) <= old for x in row['alternatives'])]
    require(any(row['path'].endswith('otzaria-search-gates.yml') for row in collisions),
            'The observed original collision was not reproduced')
    generic_collisions = [row for row in inventory if any(labels(x) <= dedicated | {'xcode-27'}
                                                        for x in row['alternatives'])]
    require(any(row['path'].endswith('otzaria-current-miniapps-native.yml') for row in generic_collisions),
            'The generic-label negative did not reproduce the native queue collision')
    return {'source': BASE, 'registered_runner_observed': False, 'selector_count': len(inventory),
            'selectors': inventory, 'dedicated_labels': LABELS, 'unrelated_matches': matches,
            'r1_source': R1, 'r1_requested_labels': sorted(r1), 'r1_matches': False,
            'original_shared_label_collision_count': len(collisions),
            'generic_xcode_label_collision_count': len(generic_collisions),
            'dynamic_variable_observation': observation,
            'fresh_registration_and_queue_readback_still_required': True}


def run(root, output, observation):
    require(not output.exists(), 'Preserve earlier control evidence')
    require(git(root, 'rev-parse', 'HEAD').decode().strip() == BASE, 'Control baseline moved')
    output.mkdir(parents=True)
    results = {'schema': 'otzaria.final-runner-routing.source-controls/1', 'status': 'FAILED',
               'baseline': BASE, 'r1_pattern': R1, 'native_executions': 0,
               'runner_registrations': 0, 'workflow_dispatches': 0,
               'source_files': {name: {'bytes': len((root / name).read_bytes()),
                                     'sha256': digest((root / name).read_bytes())} for name in SOURCES},
               'tests': []}
    try:
        results['workflow_semantics'] = workflow_semantics(root)
        results['selector_inventory'] = selector_inventory(root, observation)
        commands = [
            ['Scripts/CI/test-retain-runtime27-release-evidence.py',
             'R27Boundaries.test_all_three_exact_release_jobs_have_distinct_correct_identity',
             'R27Boundaries.test_isolated_owner_route_preserves_exact_job_source_attempt_and_worker'],
            ['Scripts/CI/test-retain-testflight-private-evidence.py',
             'TestFlightBoundaries.test_both_profiles_bind_exact_current_owner_runner_and_workflow',
             'TestFlightBoundaries.test_isolated_route_binds_labels_to_explicit_input_and_same_current_runner'],
        ]
        for index, arguments in enumerate(commands, 1):
            command = [sys.executable, *arguments, '-v']
            completed = subprocess.run(command, cwd=root, stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, timeout=60,
                                       env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
            log = output / ('retention-' + str(index) + '.log')
            log.write_bytes(completed.stdout)
            results['tests'].append({'command': command, 'exit_code': completed.returncode,
                                     'log': log.name, 'sha256': digest(completed.stdout),
                                     'service_metadata': 'EXPLICIT_SYNTHETIC_DOUBLE',
                                     'filesystem_and_git': 'ACTUAL_TEMPORARY_FIXTURE'})
            require(completed.returncode == 0 and b'Ran 2 tests' in completed.stdout
                    and completed.stdout.rstrip().endswith(b'OK'), 'Focused routing controls failed')
        results['status'] = 'SOURCE_ROUTING_CONTROLS_PASS'
        results['executed_unittest_cases'] = 4
        results['dedicated_route_refusal_variants'] = 15
    except BaseException as error:
        results['error'] = type(error).__name__ + ': ' + str(error)
        raise
    finally:
        (output / 'RESULT.json').write_text(json.dumps(results, sort_keys=True, indent=2) + '\n')
    return results


if __name__ == '__main__':
    root, output, observation = map(Path, sys.argv[1:4])
    result = run(root.resolve(strict=True), output.absolute(), json.loads(observation.read_bytes()))
    print(json.dumps({key: result[key] for key in ('status', 'executed_unittest_cases',
                     'dedicated_route_refusal_variants', 'native_executions', 'runner_registrations',
                     'workflow_dispatches')}, sort_keys=True))
