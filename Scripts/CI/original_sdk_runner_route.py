"""Validate a reviewed original-SDK runner against an authenticated GitHub job.

This module performs no I/O, registration, execution or SDK acceptance. The
caller supplies the independently committed descriptor and authenticated job;
the producer's copy alone cannot authorize a dedicated runner.
"""
import hashlib
import json
import re


DESCRIPTOR_PATH = 'Tools/OriginalEditor/HostedSDK/dedicated-runner-route.json'
DESCRIPTOR_SCHEMA = 'otzaria.original-sdk-dedicated-runner/1'
ROUTE_SCHEMA = 'otzaria.original-sdk-runner-route/1'
ROUTE = 'scaleway-mac-sdk-20261130'
REPOSITORY = 'davidpovarsky/anytype-swift'
WORKFLOW = '.github/workflows/otzaria-current-original-sdk.yml'
BRANCH = 'codex/otzaria-wave1-sdk-shared-deps-20261129'
ROLE_LABELS = {
    'original-editor-framework': 'otzaria-original-sdk-debug-20261130',
    'original-editor-release-iphoneos': 'otzaria-original-sdk-iphoneos-20261130',
    'original-editor-release-iphonesimulator': 'otzaria-original-sdk-iphonesimulator-20261130',
}
COMMON_LABELS = {'self-hosted', 'macOS', 'ARM64', 'otzaria-original-sdk-20261130'}
DESCRIPTOR_KEYS = {
    'schema', 'route', 'repository', 'repository_id', 'workflow_path',
    'head_branch', 'event', 'run_attempt', 'runner_environment', 'runner_os',
    'runner_arch', 'developer_dir', 'xcode', 'sdk_version', 'group_policy',
    'registrations',
}
ROUTE_KEYS = {
    'schema', 'route', 'runner_environment', 'descriptor', 'job_name',
    'runner_id', 'runner_name', 'runner_group_id', 'runner_group_name',
    'labels', 'runner_os', 'runner_arch',
}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def positive(value):
    return type(value) is int and value > 0


def labels(value):
    require(isinstance(value, list) and all(isinstance(label, str) for label in value)
            and len(value) == len(set(value)), 'Missing or duplicated dedicated runner labels')
    return set(value)


def validate_runner_descriptor(reference, *, repository_id, source_inputs=None):
    """Check the reviewed canonical descriptor and, when supplied, source binding."""
    require(isinstance(reference, dict)
            and set(reference) == {'path', 'bytes', 'sha256', 'value'}
            and reference['path'] == DESCRIPTOR_PATH
            and positive(reference['bytes']) and reference['bytes'] <= 64 * 1024
            and isinstance(reference['sha256'], str)
            and re.fullmatch(r'[a-f0-9]{64}', reference['sha256']),
            'Malformed reviewed dedicated runner descriptor reference')
    value = reference['value']
    require(isinstance(value, dict) and set(value) == DESCRIPTOR_KEYS,
            'Dedicated runner descriptor has missing or unknown fields')
    require(positive(repository_id) and type(value['repository_id']) is int
            and value['repository_id'] == repository_id
            and value['schema'] == DESCRIPTOR_SCHEMA and value['route'] == ROUTE
            and value['repository'] == REPOSITORY and value['workflow_path'] == WORKFLOW
            and value['head_branch'] == BRANCH and value['event'] == 'push'
            and type(value['run_attempt']) is int and value['run_attempt'] == 1
            and value['runner_environment'] == 'self-hosted'
            and value['runner_os'] == 'macOS' and value['runner_arch'] == 'ARM64'
            and value['developer_dir'] == '/Applications/Xcode_27.app/Contents/Developer'
            and value['xcode'] == 'Xcode 27.0\nBuild version 27A266a'
            and value['sdk_version'] == '27.0'
            and value['group_policy'] == 'observe_authenticated_job',
            'Dedicated runner descriptor changes the reviewed repository, route or toolchain')
    registrations = value['registrations']
    require(isinstance(registrations, dict) and set(registrations) == set(ROLE_LABELS),
            'Dedicated runner descriptor omits an original SDK job role')
    ids, names = set(), set()
    for role, registration in registrations.items():
        require(isinstance(registration, dict)
                and set(registration) == {'runner_id', 'runner_name', 'labels', 'ephemeral'}
                and positive(registration['runner_id'])
                and isinstance(registration['runner_name'], str)
                and re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]{0,127}', registration['runner_name'])
                and registration['ephemeral'] is True,
                'Unfinalized dedicated runner registration: ' + role)
        require(labels(registration['labels']) == COMMON_LABELS | {ROLE_LABELS[role]},
                'Dedicated runner registration changes its exact role labels: ' + role)
        ids.add(registration['runner_id'])
        names.add(registration['runner_name'])
    require(len(ids) == len(names) == len(ROLE_LABELS),
            'Dedicated SDK roles reuse a runner registration')
    encoded = (json.dumps(value, indent=2, sort_keys=True) + '\n').encode('utf-8')
    require(len(encoded) == reference['bytes']
            and hashlib.sha256(encoded).hexdigest() == reference['sha256'],
            'Dedicated runner descriptor differs from its canonical reviewed bytes')
    if source_inputs is not None:
        require(isinstance(source_inputs, dict), 'Missing compiled source descriptor binding')
        observed = source_inputs.get(DESCRIPTOR_PATH)
        require(isinstance(observed, dict) and type(observed.get('bytes')) is int
                and observed['bytes'] == reference['bytes']
                and observed.get('sha256') == reference['sha256'],
                'Compiled SDK source does not bind the reviewed runner descriptor')
    return value


def validate_runner_identity(route, job, *, job_name, repository_id,
                             reviewed_descriptor=None, source_inputs=None):
    """Return the exact validated route; absent route retains the old predicate.

    The caller retains all existing source/run/attempt/job completion, step,
    binary, native-donor and consumer checks. This function replaces only the
    runner subpredicate. Group observations must be explicit authenticated job
    fields; missing registration metadata never becomes an inferred null group.
    """
    require(isinstance(job, dict), 'Missing authenticated original SDK job')
    if route is None:
        require(reviewed_descriptor is None, 'Hosted route cannot borrow a dedicated descriptor')
        require(positive(job.get('runner_id'))
                and job.get('runner_group_name') == 'GitHub Actions'
                and 'xcode-27' in job.get('labels', []),
                'Original SDK job is not its completed hosted Apple execution')
        return None
    require(isinstance(route, dict) and set(route) == ROUTE_KEYS
            and route['schema'] == ROUTE_SCHEMA and route['route'] == ROUTE
            and route['runner_environment'] == 'self-hosted'
            and route['runner_os'] == 'macOS' and route['runner_arch'] == 'ARM64'
            and job_name in ROLE_LABELS and route['job_name'] == job_name
            and job.get('name') == job_name,
            'Unreviewed dedicated SDK runner route or role')
    require(reviewed_descriptor is not None and route['descriptor'] == reviewed_descriptor,
            'Producer runner policy differs from the independently committed descriptor')
    descriptor = validate_runner_descriptor(reviewed_descriptor,
        repository_id=repository_id, source_inputs=source_inputs)
    registration = descriptor['registrations'][job_name]
    require(positive(route['runner_id']) and positive(job.get('runner_id'))
            and route['runner_id'] == job['runner_id'] == registration['runner_id']
            and route['runner_name'] == job.get('runner_name') == registration['runner_name']
            and labels(route['labels']) == labels(job.get('labels')) == labels(registration['labels']),
            'Authenticated SDK job used a different dedicated runner registration')
    require('runner_group_id' in job and 'runner_group_name' in job,
            'Authenticated SDK job omits its actual runner group observations')
    group_id, group_name = job['runner_group_id'], job['runner_group_name']
    require((group_id is None or (type(group_id) is int and group_id >= 0))
            and (group_name is None or (isinstance(group_name, str) and group_name
                and len(group_name) <= 256 and not any(ord(char) < 32 for char in group_name)))
            and type(route['runner_group_id']) is type(group_id)
            and route['runner_group_id'] == group_id
            and route['runner_group_name'] == group_name,
            'Dedicated SDK route changed the authenticated runner group observation')
    return route
