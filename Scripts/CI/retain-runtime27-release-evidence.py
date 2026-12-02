#!/usr/bin/env python3
"""Privately retain one original R27 Release job's observed raw evidence.

This is failure-preserving transport, separate from the success-only build/native
handoff. No retained file or transport result grants native or release acceptance.
"""
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import re
import runpy
import shutil
import stat
import subprocess
import sys
import time

REPOSITORY = 'davidpovarsky/Maktabah'
ROOT = Path(__file__).resolve().parents[2]
SCRIPT = 'Scripts/CI/retain-runtime27-release-evidence.py'
TRANSPORT = 'Scripts/CI/retain-current-miniapps-evidence.py'
TRANSPORT_SHA256 = '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f'
WORKFLOW = '.github/workflows/sefaria-embedded-validation.yml'
JOBS = {'runtime27': ('build', 'Release build and prototype'),
        'runtime27-release-native': ('native', 'Release native matrix (partial acceptance)'),
        'runtime27-release-production': ('production', 'Release production upgrade and final acceptance')}
HQ_EVIDENCE = ('original-editor', 'original-editor-release-simulator', 'original-editor-release-device')
SYSTEM_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-system-integration-20261130'}
FINAL_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-release-completion-20261130'}
STUDY_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-study-release-20261130'}
STUDY_RUNNER = 'otzaria-study-release-20261130-m1'
DEBUG_MODE = 'debug-build'
DEBUG_JOB = 'runtime27-debug-build'
DEBUG_JOB_NAME = 'Original Debug App build only (no native acceptance)'
DEBUG_ADMISSION = 'Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json'
DEBUG_CONSUMER = 'Scripts/CI/runtime27-debug-consumer.py'
DEBUG_METADATA = 'build/original-editor-hosted-metadata'
DEBUG_PRODUCTS = 'build/DerivedData/Build/Products'
DRAFT_VISIBILITY_ROUNDS = 3
DRAFT_VISIBILITY_PAUSE_SECONDS = 2


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def load_transport(root):
    path = root / TRANSPORT
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and hashlib.sha256(path.read_bytes()).hexdigest() == TRANSPORT_SHA256,
            'Reviewed private Publisher/Parts source differs')
    spec = importlib.util.spec_from_file_location('reviewed_r27_private_transport', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def debug_identity(root, environment, run, jobs, event):
    """Explicit hosted Debug identity, separate from the original Release contract."""
    head = subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], timeout=90).decode().strip()
    inputs = event.get('inputs', {})
    require(isinstance(inputs, dict) and inputs.get('runtime27_mode') == DEBUG_MODE,
            'Missing explicit hosted Debug build request')
    def disabled(value, *, optional=False):
        return value is False or value == 'false' or (optional and value in (None, ''))
    require(inputs.get('runner_route', 'standard') == 'standard'
            and inputs.get('validation_runner') == 'xcode-27'
            and disabled(inputs.get('run_simulator_tests'))
            and all(disabled(inputs.get(key), optional=True) for key in
                    ('run_production_release', 'ui_sdk_check_only', 'books_updates_check_only', 'hq_stage2_focused'))
            and all(inputs.get(key) in (None, '') for key in
                    ('source_ref', 'study_source_asset', 'ui_diagnostic_cases')),
            'Hosted Debug build cannot combine another runner, source or acceptance mode')
    require(environment.get('GITHUB_ACTIONS') == 'true'
            and environment.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and environment.get('GITHUB_REPOSITORY') == REPOSITORY
            and environment.get('RUNNER_OS') == 'macOS' and environment.get('RUNNER_ARCH') == 'ARM64'
            and environment.get('RUNNER_ENVIRONMENT') == 'github-hosted'
            and environment.get('GITHUB_JOB') == DEBUG_JOB
            and environment.get('RUNTIME27_HANDOFF_TRANSPORT') == 'private-release-assets'
            and environment.get('ORIGINAL_EDITOR_HOSTED_ADMISSION') == DEBUG_ADMISSION
            and environment.get('ORIGINAL_EDITOR_HOSTED_ROUTES') in (None, '')
            and 'OTZARIA_DEBUG_MIRROR_TRANSPORT' not in environment
            and not environment.get('ORIGINAL_EDITOR_PREPARED_MANIFEST')
            and not environment.get('ORIGINAL_EDITOR_PREPARED_SHA256')
            and environment.get('CONFIGURATION') in (None, '', 'Debug')
            and environment.get('PLATFORM_NAME') in (None, '', 'iphonesimulator')
            and environment.get('VALIDATING_BASELINE') in (None, '', 'false')
            and not any(environment.get(key) for key in
                        ('FAITHFUL_RUNTIME27_RELEASE_MANIFEST', 'FAITHFUL_RELEASE_XCTESTRUN',
                         'FAITHFUL_DIAGNOSTIC_CASES', 'FAITHFUL_RUNTIME27_MANIFEST')),
            'Hosted Debug requires its explicit original single-admission/direct-GitHub environment')
    require(re.fullmatch('[a-f0-9]{40}', head)
            and head == inputs.get('hq_stage2_expected_sha') == environment.get('EXPECTED_CHECKOUT_SHA')
            == environment.get('GITHUB_SHA') == environment.get('GITHUB_WORKFLOW_SHA'),
            'Hosted Debug workflow and application must use the same exact execution commit')
    numbers = {}
    for name in ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT'):
        require(re.fullmatch('[1-9][0-9]*', environment.get(name, '')), 'Missing actual Debug run/attempt')
        numbers[name] = int(environment[name])
    ref = environment.get('GITHUB_REF', '')
    workflow_ref = REPOSITORY + '/' + WORKFLOW + '@' + ref
    require(ref.startswith('refs/heads/') and len(ref) > len('refs/heads/')
            and environment.get('GITHUB_WORKFLOW_REF') == workflow_ref,
            'Hosted Debug workflow/ref differs')
    require(type(run.get('id')) is int and run['id'] == numbers['GITHUB_RUN_ID']
            and type(run.get('run_attempt')) is int and run['run_attempt'] == numbers['GITHUB_RUN_ATTEMPT']
            and run.get('head_sha') == head and run.get('event') == 'workflow_dispatch'
            and run.get('head_branch') == ref.removeprefix('refs/heads/') and run.get('path') == WORKFLOW
            and run.get('repository', {}).get('full_name') == REPOSITORY
            and run.get('head_repository', {}).get('full_name') == REPOSITORY
            and run.get('status') == 'in_progress' and run.get('conclusion') is None,
            'Authenticated hosted Debug run differs from the actual workflow/source/attempt')
    matches = [row for row in jobs if row.get('name') == DEBUG_JOB_NAME]
    require(len(matches) == 1, 'Hosted Debug job is missing or ambiguous')
    job = matches[0]
    require(type(job.get('id')) is int and job['id'] > 0
            and type(job.get('run_id')) is int and job['run_id'] == numbers['GITHUB_RUN_ID']
            and type(job.get('run_attempt')) is int and job['run_attempt'] == numbers['GITHUB_RUN_ATTEMPT']
            and job.get('head_sha') == head
            and type(job.get('runner_id')) is int and job['runner_id'] > 0
            and job.get('labels') == ['xcode-27']
            and type(job.get('runner_group_id')) is int and job['runner_group_id'] == 0
            and job.get('runner_group_name') == 'GitHub Actions'
            and isinstance(environment.get('RUNNER_NAME'), str) and environment['RUNNER_NAME'].strip()
            and job.get('runner_name') == environment['RUNNER_NAME']
            and job.get('status') == 'in_progress' and job.get('conclusion') is None,
            'Hosted Debug is not inside its actual standard Apple job')
    execution = {}
    for name in (SCRIPT, TRANSPORT, WORKFLOW, DEBUG_CONSUMER, DEBUG_ADMISSION,
                 'Scripts/CI/final-integration-source.inputs.json',
                 'Scripts/CI/select-runtime27-toolchain.py',
                 'Scripts/CI/restore-original-editor-hosted-distribution.py'):
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'Hosted Debug execution input is aliased')
        raw = path.read_bytes()
        require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=90),
                'Hosted Debug input differs from committed execution bytes: ' + name)
        execution[name] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    require(execution[TRANSPORT]['sha256'] == TRANSPORT_SHA256, 'Reviewed private transport pin differs')
    return {'repository': REPOSITORY, 'source_sha': head, 'run_id': numbers['GITHUB_RUN_ID'],
            'run_attempt': numbers['GITHUB_RUN_ATTEMPT'], 'job': DEBUG_JOB, 'job_id': job['id'],
            'job_name': DEBUG_JOB_NAME, 'stage': DEBUG_MODE, 'event': 'workflow_dispatch',
            'head_branch': run['head_branch'], 'workflow_path': WORKFLOW, 'workflow_ref': workflow_ref,
            'runner_id': job['runner_id'], 'runner_route': 'standard', 'runner_name': job['runner_name'],
            'runner_group_name': job['runner_group_name'], 'runtime27_mode': DEBUG_MODE,
            'execution_origin': 'AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD',
            'configuration': 'Debug', 'platform': 'iphonesimulator',
            'handoff_transport': 'private-release-assets', 'execution_inputs': execution}


def identity(root, environment, run, jobs, event):
    if event.get('inputs', {}).get('runtime27_mode') == DEBUG_MODE:
        return debug_identity(root, environment, run, jobs, event)
    head = subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], timeout=90).decode().strip()
    ref = environment.get('GITHUB_REF', '')
    selected = environment.get('GITHUB_JOB')
    inputs = event.get('inputs', {})
    runner_route = inputs.get('runner_route') or 'standard'
    require(runner_route in {'standard', 'system-integration', 'final-completion', 'study-release'}, 'Unknown R27 runner route')
    require(environment.get('GITHUB_ACTIONS') == 'true'
            and environment.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and environment.get('GITHUB_REPOSITORY') == REPOSITORY
            and environment.get('RUNNER_OS') == 'macOS' and environment.get('RUNNER_ARCH') == 'ARM64'
            and environment.get('RUNTIME27_HANDOFF_TRANSPORT') == 'private-release-assets'
            and selected in JOBS and inputs.get('runtime27_mode') == 'release'
            and re.fullmatch('[a-f0-9]{40}', head)
            and head == inputs.get('hq_stage2_expected_sha') == environment.get('EXPECTED_CHECKOUT_SHA')
            == environment.get('GITHUB_SHA'),
            'Private R27 evidence requires this exact manual Release checkout/job')
    numbers = {}
    for name in ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT'):
        require(re.fullmatch('[1-9][0-9]*', environment.get(name, '')), 'Missing actual run/attempt identity')
        numbers[name] = int(environment[name])
    workflow_ref = REPOSITORY + '/' + WORKFLOW + '@' + ref
    require(ref.startswith('refs/heads/') and len(ref) > len('refs/heads/')
            and environment.get('GITHUB_WORKFLOW_REF') == workflow_ref,
            'R27 retention workflow/ref differs')
    require(run.get('id') == numbers['GITHUB_RUN_ID'] and run.get('run_attempt') == numbers['GITHUB_RUN_ATTEMPT']
            and run.get('head_sha') == head and run.get('event') == 'workflow_dispatch'
            and run.get('head_branch') == ref.removeprefix('refs/heads/') and run.get('path') == WORKFLOW
            and run.get('repository', {}).get('full_name') == REPOSITORY
            and run.get('head_repository', {}).get('full_name') == REPOSITORY,
            'Authenticated R27 run differs from its exact execution source')
    stage, job_name = JOBS[selected]
    matches = [job for job in jobs if job.get('name') == job_name]
    require(len(matches) == 1, 'Current R27 job identity is missing or ambiguous')
    job = matches[0]
    if runner_route == 'study-release':
        requested = job.get('labels', [])
        runner_matches_route = (isinstance(requested, list) and len(requested) == len(STUDY_LABELS)
                                and all(isinstance(label, str) for label in requested)
                                and {label.casefold() for label in requested} == STUDY_LABELS
                                and job.get('runner_name') == environment.get('RUNNER_NAME') == STUDY_RUNNER
                                and type(job.get('runner_group_id')) is int and job['runner_group_id'] > 0
                                and isinstance(job.get('runner_group_name'), str)
                                and bool(job['runner_group_name'].strip())
                                and job['runner_group_name'] != 'GitHub Actions')
    elif runner_route in {'system-integration', 'final-completion'}:
        # Repository self-hosted workers use their own runner group, not GitHub Actions.
        # Bind the explicit route to this exact authenticated job and current worker.
        labels = {label.casefold() for label in job.get('labels', []) if isinstance(label, str)}
        runner_matches_route = (labels == (SYSTEM_LABELS if runner_route == 'system-integration' else FINAL_LABELS) and bool(environment.get('RUNNER_NAME'))
                                and job.get('runner_name') == environment['RUNNER_NAME'])
    else:
        runner_matches_route = (job.get('runner_group_name') == 'GitHub Actions'
                                and 'xcode-27' in job.get('labels', []))
    require(type(job.get('id')) is int and job['id'] > 0 and job.get('run_id') == numbers['GITHUB_RUN_ID']
            and job.get('run_attempt') == numbers['GITHUB_RUN_ATTEMPT'] and job.get('head_sha') == head
            and type(job.get('runner_id')) is int and job['runner_id'] > 0
            and runner_matches_route
            and job.get('status') == 'in_progress' and job.get('conclusion') is None,
            'R27 raw retention is not running inside its actual Apple job')
    execution = {}
    for name in (SCRIPT, TRANSPORT, WORKFLOW):
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'R27 retention execution input is aliased')
        raw = path.read_bytes()
        require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=90),
                'R27 retention input differs from its committed execution source')
        execution[name] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    require(execution[TRANSPORT]['sha256'] == TRANSPORT_SHA256, 'Reviewed private transport pin differs')
    return {'repository': REPOSITORY, 'source_sha': head, 'run_id': numbers['GITHUB_RUN_ID'],
            'run_attempt': numbers['GITHUB_RUN_ATTEMPT'], 'job': selected, 'job_id': job['id'],
            'job_name': job_name, 'stage': stage, 'event': 'workflow_dispatch', 'head_branch': run['head_branch'],
            'workflow_path': WORKFLOW, 'workflow_ref': workflow_ref, 'runner_id': job['runner_id'],
            'runner_route': runner_route, 'runner_name': job.get('runner_name'),
            'runner_group_name': job.get('runner_group_name'),
            'runtime27_mode': 'release', 'handoff_transport': 'private-release-assets', 'execution_inputs': execution}


def inventory_members(root, transport, specifications):
    """Original raw member checks, also used by the finite Debug input capture."""
    result = {}

    def add(path, allowed, recurse):
        relative = path.relative_to(root)
        require(not transport.credential_name(relative), 'Credential/source-control path cannot enter R27 evidence')
        info = path.lstat()
        row = {'path': relative.as_posix(), 'mode': stat.S_IMODE(info.st_mode),
               'mtime_ns': info.st_mtime_ns, 'inode': info.st_ino}
        require(not row['mode'] & ~0o777, 'Privileged file mode cannot enter R27 evidence')
        if stat.S_ISLNK(info.st_mode):
            target = os.readlink(path)
            require(not Path(target).is_absolute() and path.resolve(strict=True).is_relative_to(allowed),
                    'R27 evidence link leaves its explicit retained root')
            row.update(kind='symlink', target=target)
        elif stat.S_ISREG(info.st_mode):
            require(path.resolve() == path, 'R27 evidence file has an aliased parent')
            row.update(kind='file', bytes=info.st_size, sha256=transport.digest(path))
        elif stat.S_ISDIR(info.st_mode):
            require(path.resolve() == path, 'R27 evidence directory has an aliased parent')
            row.update(kind='directory')
        else:
            raise RuntimeError('Special file cannot enter R27 evidence')
        require(row['path'] not in result, 'Repeated R27 evidence member')
        result[row['path']] = row
        if row['kind'] == 'directory' and recurse:
            for child in sorted(path.iterdir()):
                add(child, allowed, True)

    for path, allowed, recurse in specifications:
        add(path, allowed, recurse)
    require(any(row['kind'] == 'file' for row in result.values()), 'No original R27 output exists to retain')
    return result


def inventory(root, transport, *, debug_build=False, debug_members=None):
    """Select original raw roots and, only in Debug, already validated exact input members."""
    specifications = []

    def add(path, allowed, recurse):
        specifications.append((path, allowed, recurse))

    roots = [root / 'build/artifacts', *(root / 'build/hq-stage2' / name for name in HQ_EVIDENCE)]
    if debug_build:
        roots += [root / DEBUG_METADATA,
                  *(root / DEBUG_PRODUCTS / 'Debug-iphonesimulator' / name
                    for name in ('Maktabah.app', 'Maktabah-iOSUITests-Runner.app'))]
    for path in roots:
        if path.exists() or path.is_symlink():
            require(path.is_dir() and not path.is_symlink() and path.resolve() == path,
                    'Original R27 evidence root is aliased or not a directory')
            # Only a freshly re-selected complete original Debug product closure
            # may carry an alias between its included product roots.
            product = root / DEBUG_PRODUCTS
            allowed = product if debug_build and debug_members and path.is_relative_to(product) else path
            add(path, allowed, True)
    if debug_build:
        products = root / DEBUG_PRODUCTS
        runs = list(products.glob('Maktabah-iOS_iphonesimulator*-arm64.xctestrun'))
        require(len(runs) <= 1, 'Retained original Debug xctestrun is ambiguous')
        for path in runs:
            require(path.is_file() and not path.is_symlink(), 'Original xctestrun must be a regular file')
            add(path, products, False)
    hq = root / 'build/hq-stage2'
    if hq.exists() or hq.is_symlink():
        require(hq.is_dir() and not hq.is_symlink() and hq.resolve() == hq, 'Original HQ root is aliased')
        for path in sorted(hq.iterdir()):
            if path.suffix in transport.HQ_SUFFIXES:
                require(path.is_file() and not path.is_symlink(), 'HQ diagnostic must be a regular direct file')
                add(path, hq, False)
    result = inventory_members(root, transport, specifications)
    if debug_members is not None:
        require(debug_build, 'Debug input capture cannot widen Release retention')
        for name, row in debug_members.items():
            require(row.get('path') == name and (name not in result or result[name] == row),
                    'Captured Debug input differs from the original retained member')
            result[name] = row
    return result


def debug_retention_capacity(root, directory, entries, transport):
    # The unchanged Parts implementation keeps at most one 512-MiB part and
    # removes only that owned part after authenticated upload/readback. Account
    # for this separately from the compiler forecast; per-chunk checks remain.
    metadata_reserve = 4 * len(json.dumps(entries).encode()) + 16 * 1024**2
    required = transport.PART_BYTES + 1024**3 + metadata_reserve
    free = shutil.disk_usage(root).free
    observed = {'status': 'CAPACITY_PASS' if free >= required else 'REFUSED_INSUFFICIENT_RETENTION_CAPACITY',
                'at_utc': datetime.now(timezone.utc).isoformat(), 'free_bytes': free,
                'required_bytes': required, 'maximum_owned_part_bytes': transport.PART_BYTES,
                'metadata_reserve_bytes': metadata_reserve, 'margin_bytes': 1024**3,
                'regular_file_bytes': sum(row.get('bytes', 0) for row in entries.values()),
                'outer_retention_step_seconds': 1800, 'compiler_forecast_used_as_archive_space': False,
                'per_chunk_capacity_check_unchanged': True}
    transport.write_new(directory / 'CAPACITY.json', observed)
    require(free >= required, 'Measured private Debug retention workspace does not fit')
    return observed


def debug_product_binding(root, entries, context):
    """Keep raw failure custody distinct from a matching original build fingerprint."""
    name = 'build/artifacts/runtime27-debug-consumer/build/RESULT.json'
    row = entries.get(name)
    result = {'status': 'NO_ORIGINAL_BUILD_RESULT', 'successful_product_usability_inferred': False,
              'downstream_original_source_sdk_signature_and_product_revalidation_required': True}
    if row is None:
        return result
    if row.get('kind') != 'file':
        result['status'] = 'ORIGINAL_BUILD_RESULT_IS_NOT_A_REGULAR_FILE'
        return result
    result['original_result'] = {key: row[key] for key in ('path', 'bytes', 'sha256')}
    try:
        raw = (root / name).read_bytes()
        require(len(raw) == row['bytes'] and hashlib.sha256(raw).hexdigest() == row['sha256'],
                'Original Debug result changed during retention')
        report = json.loads(raw)
        result['original_status'] = report.get('status')
        result['status'] = 'RAW_ORIGINAL_FAILURE_OR_INCOMPLETE_RESULT'
        if report.get('status') != 'ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS':
            return result
        require(report.get('operation') == 'build' and report.get('native_cases_executed') == 0
                and report.get('context_before', {}).get('github_actions') == context
                and report.get('context_after', {}).get('github_actions') == context,
                'Original Debug build result is not bound to this hosted job/source')
        original = runpy.run_path(str(root / DEBUG_CONSUMER))
        actual = original['product_fingerprint'](root)
        require(actual == report.get('products_after'), 'Actual original Debug products differ from their build fingerprint')
        result.update(status='MATCHED_ORIGINAL_BUILD_PRODUCT_FINGERPRINT', product_fingerprint=actual)
    except (OSError, ValueError, KeyError, RuntimeError) as error:
        result.update(status='ORIGINAL_BUILD_PRODUCT_FINGERPRINT_UNVERIFIED',
                      error={'type': type(error).__name__, 'message': str(error)})
    return result


def debug_input_binding(root, context):
    """A missing/refused capture preserves raw failure custody, never extra-path authority."""
    result = {'status': 'NO_ORIGINAL_DEBUG_INPUT_CAPTURE', 'import_admission': False,
              'native_acceptance': False, 'successful_product_usability_inferred': False}
    name = 'build/artifacts/runtime27-debug-consumer/build/RESULT.json'
    try:
        path = root / name
        if not path.exists():
            return result, None
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'Original Debug result is missing or aliased')
        report = json.loads(path.read_bytes())
        if report.get('status') != 'ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS':
            result['status'] = 'ORIGINAL_BUILD_FAILED_OR_INCOMPLETE_NO_INPUT_ADMISSION'
            return result, None
        if 'original_debug_input_capture' not in report:
            return result, None
        original = runpy.run_path(str(root / DEBUG_CONSUMER))
        value = original['validate_original_debug_input_capture'](root, context, report)
        result.update(status='EXACT_ORIGINAL_DEBUG_INPUT_CAPTURE_RESELECTED',
                      capture=report['original_debug_input_capture'],
                      original_result_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                      member_count=len(value['snapshot']['members']))
        return result, value['snapshot']['members']
    except (OSError, ValueError, KeyError, TypeError, RuntimeError, subprocess.CalledProcessError) as error:
        result.update(status='ORIGINAL_DEBUG_INPUT_CAPTURE_REFUSED',
                      error={'type': type(error).__name__, 'message': str(error)})
        return result, None


def create_draft(api, context, tag, transport, *, observations=None):
    observations = observations if observations is not None else []

    def begin(operation, **details):
        row = {'operation': operation, 'at_utc': datetime.now(timezone.utc).isoformat(), **details}
        observations.append(row)
        return row

    def complete_list(row):
        values = api.paged('repos/' + REPOSITORY + '/releases')
        require(isinstance(values, list) and all(isinstance(value, dict) and type(value.get('id')) is int
                and value['id'] > 0 for value in values), 'R27 release list is malformed')
        ids = [value['id'] for value in values]
        matches = [value for value in values if value.get('tag_name') == tag]
        row.update(release_count=len(values), release_ids=ids, matching_count=len(matches),
                   matching_ids=[value['id'] for value in matches], matching_rows=matches)
        require(len(set(ids)) == len(ids), 'R27 complete release list repeats an identity')
        if 'created_id' in row:
            for value in values:
                if value['id'] == row['created_id']:
                    transport.release_guard(value, context, tag, row['created_id'])
        return matches

    try:
        row = begin('existing-draft-list')
        require(not complete_list(row),
                'This R27 source/run/attempt/job draft already exists; replacement is forbidden')
        row = begin('published-source-get')
        value = api.request('repos/' + REPOSITORY + '/commits/' + context['source_sha'])
        row['observed_sha'] = value.get('sha')
        require(value.get('sha') == context['source_sha'], 'Exact R27 source is not published in its owned repository')
        row = begin('single-draft-post', post_attempted=True)
        value = api.request('repos/' + REPOSITORY + '/releases', 'POST',
                            {'tag_name': tag, 'target_commitish': context['source_sha'], 'name': tag,
                             'draft': True, 'prerelease': False, 'generate_release_notes': False,
                             'body': ('Private observed original Debug build evidence. Retention grants no native or release acceptance.'
                                       if context['runtime27_mode'] == DEBUG_MODE else
                                       'Private observed original R27 Release evidence. Retention grants no native or release acceptance.')})
        row['response'] = value
        transport.release_guard(value, context, tag)
        release_id = value['id']
        # Only an empty complete list may receive another observation. Each
        # request keeps the original transport's 120-second timeout; this is a
        # three-round bound, not a shorter wall-clock promise across pagination.
        for attempt in range(1, DRAFT_VISIBILITY_ROUNDS + 1):
            row = begin('created-draft-get', round=attempt, created_id=release_id)
            current = api.request('repos/' + REPOSITORY + '/releases/' + str(release_id))
            row['response'] = current
            transport.release_guard(current, context, tag, release_id)
            row = begin('created-draft-complete-list', round=attempt, created_id=release_id)
            matches = complete_list(row)
            require(len(matches) <= 1, 'Concurrent R27 draft creation is ambiguous')
            if matches:
                require(matches[0]['id'] == release_id, 'Complete R27 list selects a foreign created draft')
                transport.release_guard(matches[0], context, tag, release_id)
                return release_id
            if attempt < DRAFT_VISIBILITY_ROUNDS:
                time.sleep(DRAFT_VISIBILITY_PAUSE_SECONDS)
        raise RuntimeError('Created R27 draft remained invisible after the bounded complete-list observations')
    except Exception as error:
        row['error'] = {'type': type(error).__name__, 'message': str(error)}
        raise


def observe(api, environment):
    run_id = environment.get('GITHUB_RUN_ID', '')
    attempt = environment.get('GITHUB_RUN_ATTEMPT', '')
    require(re.fullmatch('[1-9][0-9]*', run_id) and re.fullmatch('[1-9][0-9]*', attempt),
            'Missing actual R27 run/attempt')
    endpoint = 'repos/' + REPOSITORY + '/actions/runs/' + run_id
    run = api.request(endpoint)
    require(run.get('id') == int(run_id) and run.get('run_attempt') == int(attempt),
            'Authenticated current run/attempt changed')
    # Actions jobs use a wrapped object, unlike the release/assets list endpoints.
    rows, seen, page, total = [], set(), 1, None
    while True:
        value = api.request(endpoint + '/attempts/' + attempt + '/jobs?per_page=100&page=' + str(page))
        require(isinstance(value, dict) and type(value.get('total_count')) is int and value['total_count'] >= 0
                and isinstance(value.get('jobs'), list) and len(value['jobs']) <= 100,
                'Actions jobs response must contain its actual total_count and jobs list')
        require(total is None or value['total_count'] == total, 'Actions job count changed during pagination')
        total = value['total_count']
        for job in value['jobs']:
            require(isinstance(job, dict) and type(job.get('id')) is int and job['id'] > 0
                    and job['id'] not in seen and job.get('run_id') == int(run_id)
                    and job.get('run_attempt') == int(attempt),
                    'Actions jobs page repeats or changes the exact run/attempt identity')
            seen.add(job['id'])
            rows.append(job)
        require(len(rows) <= total, 'Actions jobs exceed the declared current-attempt count')
        if len(rows) == total:
            return run, rows
        require(value['jobs'], 'Actions jobs pagination ended before its declared closure')
        page += 1


def retain(root, environment, api, event, transport):
    observed_run, observed_jobs = observe(api, environment)
    context = identity(root, environment, observed_run, observed_jobs, event)
    debug_build = context['runtime27_mode'] == DEBUG_MODE
    prefix = (('otzaria-runtime27-debug-build-' if debug_build else 'otzaria-runtime27-release-' + context['stage'] + '-')
              + context['source_sha'][:12]
              + '-run' + str(context['run_id']) + '-a' + str(context['run_attempt']))
    directory = root / ('build/private-runtime27-debug-retention' if debug_build else 'build/private-runtime27-release-retention') / prefix
    require(not directory.exists() and directory.resolve(strict=False) == directory,
            'R27 retention workspace must be fresh and owned')
    input_binding, debug_members = debug_input_binding(root, context) if debug_build else (None, None)
    entries = inventory(root, transport, debug_build=True, debug_members=debug_members) if debug_build else inventory(root, transport)
    directory.mkdir(parents=True)
    transport.write_new(directory / 'SOURCE_INPUTS.json',
                        {'context': context, 'observed_run': observed_run, 'observed_jobs': observed_jobs, 'files': entries})
    capacity = debug_retention_capacity(root, directory, entries, transport) if debug_build else None
    product_binding = debug_product_binding(root, entries, context) if debug_build else None
    draft_observations = []
    try:
        release_id = create_draft(api, context, prefix, transport, observations=draft_observations)
    except Exception as error:
        failure = {'status': 'DRAFT_CREATION_REFUSED', 'source_sha': context['source_sha'], 'tag_name': prefix,
                   'observation_round_limit': DRAFT_VISIBILITY_ROUNDS,
                   'observations': draft_observations,
                   'error': {'type': type(error).__name__, 'message': str(error)}}
        # This also reaches the original job log if private retention cannot
        # start. No credential value is part of the observed GitHub metadata.
        print(json.dumps({**{key: value for key, value in failure.items() if key != 'observations'},
                          'observations': [{key: value for key, value in row.items() if key in
                                            ('operation', 'round', 'created_id', 'matching_count',
                                             'matching_ids', 'post_attempted', 'error')}
                                           for row in draft_observations]}), file=sys.stderr, flush=True)
        transport.write_new(directory / 'DRAFT_CREATION.json', failure)
        raise
    transport.write_new(directory / 'DRAFT_CREATION.json',
                        {'status': 'SINGLE_CREATED_DRAFT_VISIBLE', 'source_sha': context['source_sha'],
                         'tag_name': prefix, 'created_id': release_id,
                         'observation_round_limit': DRAFT_VISIBILITY_ROUNDS, 'observations': draft_observations})
    publisher = transport.Publisher(api, context, prefix, release_id)
    transport.write_new(directory / 'DRAFT.json', publisher.current())
    parts = transport.Parts(directory, prefix, publisher)
    transport.archive(root, entries, parts)
    final_input_binding, final_members = debug_input_binding(root, context) if debug_build else (None, None)
    require(final_input_binding == input_binding, 'Original Debug input capture changed during retention')
    final_entries = inventory(root, transport, debug_build=True, debug_members=final_members) if debug_build else inventory(root, transport)
    require(final_entries == entries, 'Original R27 output closure changed during retention')
    final_run, final_jobs = observe(api, environment)
    require(identity(root, environment, final_run, final_jobs, event) == context,
            'Original R27 execution identity changed during retention')
    publisher.current()
    closure = {'schema': ('otzaria.private-runtime27-debug-build-evidence/1' if debug_build
                          else 'otzaria.private-runtime27-release-evidence/1'),
               'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
               'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset', **context,
               'authenticated_run_before': observed_run, 'authenticated_run_after': final_run,
               'authenticated_jobs_before': observed_jobs, 'authenticated_jobs_after': final_jobs,
                'release_id': release_id, 'tag_name': prefix, 'target_commitish': context['source_sha'],
                'draft_creation_observations': draft_observations,
               'draft': True, 'published_at': None, 'archive_format': 'tar.gz.split',
               'parts': parts.parts, 'compressed_bytes': parts.position, 'compressed_sha256': parts.hash.hexdigest(),
               'files': entries, 'regular_files': sum(row['kind'] == 'file' for row in entries.values()),
               'uncompressed_bytes': sum(row.get('bytes', 0) for row in entries.values()),
               'selection': ['Complete build/artifacts closure', 'Direct build/hq-stage2 .json/.log/.txt diagnostics',
                             *('Complete build/hq-stage2/' + name + ' evidence' for name in HQ_EVIDENCE)],
               'excluded': ['build/runtime27-handoff', 'build/private-runtime27-release-retention',
                            'build/runtime27-public-gate', 'DerivedData, SDK distributions and general build caches'],
               'original_outcomes_modified': False, 'native_acceptance_inferred': False,
               'full_release_acceptance_inferred': False, 'testflight_acceptance_inferred': False}
    if debug_build:
        closure.update(retention_capacity=capacity, successful_product_usability_inferred=False,
                       original_product_binding=product_binding,
                        original_input_capture=input_binding,
                       product_fingerprint_source='build/artifacts/runtime27-debug-consumer/build/RESULT.json',
                       selection=closure['selection'] + ['Original hosted SDK metadata',
                            'Exact original App/UI runner and arm64 xctestrun; partial products remain raw failure evidence',
                            'Only re-selected exact original Debug preparation and complete referenced-product inputs'],
                       excluded=['Other DerivedData and general build caches', 'SDK distribution/assets',
                                 'build/private-runtime27-debug-retention', 'Credentials and source-control state'])
    index = directory / (prefix + '-INDEX.json')
    transport.write_new(index, closure)
    proof = publisher.publish(index, index.name)  # Last asset, only after all exact parts and identity rechecks.
    publisher.current()
    receipt = {'schema': ('otzaria.private-runtime27-debug-build-retention/1' if debug_build
                          else 'otzaria.private-runtime27-release-retention/1'),
               'status': 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED', **context,
               'release_id': release_id, 'draft': True, 'index': proof, 'parts': parts.parts,
               'original_output_files_deleted': 0, 'original_outcomes_modified': False,
               'native_acceptance_inferred': False, 'full_release_acceptance_inferred': False,
               'testflight_acceptance_inferred': False}
    transport.write_new(directory / 'RETENTION.json', receipt)
    return receipt, directory


def main():
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64' and bool(os.environ.get('GH_TOKEN')),
            'Actual authorized hosted Apple R27 retention is required')
    root = ROOT.resolve()
    require(root == ROOT, 'Current R27 checkout is aliased')
    transport = load_transport(root)
    event_path = Path(os.environ.get('GITHUB_EVENT_PATH', '')).resolve(strict=True)
    require(event_path.is_file(), 'Missing current GitHub dispatch input')
    event = json.loads(event_path.read_bytes())
    receipt, directory = retain(root, os.environ, transport.GitHub(), event, transport)
    print(json.dumps({'status': receipt['status'], 'stage': receipt['stage'], 'job_id': receipt['job_id'],
                      'release_id': receipt['release_id'], 'index_asset_id': receipt['index']['asset']['id'],
                      'parts': len(receipt['parts']), 'receipt': str((directory / 'RETENTION.json').relative_to(root))}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
