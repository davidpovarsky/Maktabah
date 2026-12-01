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
import stat
import subprocess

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


def identity(root, environment, run, jobs, event):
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


def inventory(root, transport):
    """Select explicit raw-evidence roots; never the success handoff or build caches."""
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

    roots = [root / 'build/artifacts', *(root / 'build/hq-stage2' / name for name in HQ_EVIDENCE)]
    for path in roots:
        if path.exists() or path.is_symlink():
            require(path.is_dir() and not path.is_symlink() and path.resolve() == path,
                    'Original R27 evidence root is aliased or not a directory')
            add(path, path, True)
    hq = root / 'build/hq-stage2'
    if hq.exists() or hq.is_symlink():
        require(hq.is_dir() and not hq.is_symlink() and hq.resolve() == hq, 'Original HQ root is aliased')
        for path in sorted(hq.iterdir()):
            if path.suffix in transport.HQ_SUFFIXES:
                require(path.is_file() and not path.is_symlink(), 'HQ diagnostic must be a regular direct file')
                add(path, hq, False)
    require(any(row['kind'] == 'file' for row in result.values()), 'No original R27 output exists to retain')
    return result


def create_draft(api, context, tag, transport):
    require(not any(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')),
            'This R27 source/run/attempt/job draft already exists; replacement is forbidden')
    require(api.request('repos/' + REPOSITORY + '/commits/' + context['source_sha']).get('sha') == context['source_sha'],
            'Exact R27 source is not published in its owned repository')
    value = api.request('repos/' + REPOSITORY + '/releases', 'POST',
                        {'tag_name': tag, 'target_commitish': context['source_sha'], 'name': tag,
                         'draft': True, 'prerelease': False, 'generate_release_notes': False,
                         'body': 'Private observed original R27 Release evidence. Retention grants no native or release acceptance.'})
    transport.release_guard(value, context, tag)
    require(sum(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')) == 1,
            'Concurrent R27 draft creation is ambiguous')
    return value['id']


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
    prefix = ('otzaria-runtime27-release-' + context['stage'] + '-' + context['source_sha'][:12]
              + '-run' + str(context['run_id']) + '-a' + str(context['run_attempt']))
    directory = root / 'build/private-runtime27-release-retention' / prefix
    require(not directory.exists() and directory.resolve(strict=False) == directory,
            'R27 retention workspace must be fresh and owned')
    entries = inventory(root, transport)
    directory.mkdir(parents=True)
    transport.write_new(directory / 'SOURCE_INPUTS.json',
                        {'context': context, 'observed_run': observed_run, 'observed_jobs': observed_jobs, 'files': entries})
    release_id = create_draft(api, context, prefix, transport)
    publisher = transport.Publisher(api, context, prefix, release_id)
    transport.write_new(directory / 'DRAFT.json', publisher.current())
    parts = transport.Parts(directory, prefix, publisher)
    transport.archive(root, entries, parts)
    require(inventory(root, transport) == entries, 'Original R27 output closure changed during retention')
    final_run, final_jobs = observe(api, environment)
    require(identity(root, environment, final_run, final_jobs, event) == context,
            'Original R27 execution identity changed during retention')
    publisher.current()
    closure = {'schema': 'otzaria.private-runtime27-release-evidence/1',
               'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
               'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset', **context,
               'authenticated_run_before': observed_run, 'authenticated_run_after': final_run,
               'authenticated_jobs_before': observed_jobs, 'authenticated_jobs_after': final_jobs,
               'release_id': release_id, 'tag_name': prefix, 'target_commitish': context['source_sha'],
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
    index = directory / (prefix + '-INDEX.json')
    transport.write_new(index, closure)
    proof = publisher.publish(index, index.name)  # Last asset, only after all exact parts and identity rechecks.
    publisher.current()
    receipt = {'schema': 'otzaria.private-runtime27-release-retention/1',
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
