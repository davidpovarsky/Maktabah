#!/usr/bin/env python3
"""Bind the opt-in final MiniApps job to the unchanged private transport.

The standard workflow keeps its original retainer. This adapter adds the exact
dedicated job/runner identity without changing the reviewed Publisher, Parts,
inventory, archive, original run checks, or any native acceptance predicate.
"""
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import platform
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = 'Scripts/CI/retain-current-miniapps-final-evidence.py'
TRANSPORT = 'Scripts/CI/retain-current-miniapps-evidence.py'
TRANSPORT_SHA256 = '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f'
REPOSITORY = 'davidpovarsky/Maktabah'
WORKFLOW = '.github/workflows/otzaria-current-miniapps-native.yml'
JOB = 'original-three-cases'
FINAL_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-release-completion-20261130'}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def load_transport(root):
    path = root / TRANSPORT
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and hashlib.sha256(path.read_bytes()).hexdigest() == TRANSPORT_SHA256,
            'Reviewed MiniApps private Publisher/Parts source differs')
    spec = importlib.util.spec_from_file_location('reviewed_final_miniapps_transport', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def identity(root, environment, run, jobs, event, transport):
    # All original run, checkout, repository and committed workflow checks remain
    # mandatory. The additional route can only make that boundary more specific.
    context = transport.identity(root, environment, run)
    inputs = event.get('inputs') if type(event) is dict else None
    require(type(inputs) is dict and inputs.get('runner_route') == 'final-completion'
            and inputs.get('expected_sha') == context['source_sha']
            and environment.get('MINIAPPS_RUNNER_ROUTE') == 'final-completion'
            and environment.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and environment.get('GITHUB_JOB') == JOB
            and context['workflow_path'] == WORKFLOW,
            'Final MiniApps retention requires its explicit manual route and exact source')
    require(type(jobs) is list and len(jobs) == 1 and type(jobs[0]) is dict,
            'Final MiniApps workflow must have its one original job')
    job = jobs[0]
    labels = job.get('labels')
    require(type(labels) is list and len(labels) == len(FINAL_LABELS)
            and all(type(label) is str for label in labels)
            and {label.casefold() for label in labels} == FINAL_LABELS,
            'Final MiniApps job has different or generic runner labels')
    require(job.get('name') == JOB and type(job.get('id')) is int and job['id'] > 0
            and job.get('run_id') == context['run_id']
            and job.get('run_attempt') == context['run_attempt']
            and job.get('head_sha') == context['source_sha']
            and type(job.get('runner_id')) is int and job['runner_id'] > 0
            and type(environment.get('RUNNER_NAME')) is str and bool(environment['RUNNER_NAME'])
            and job.get('runner_name') == environment['RUNNER_NAME']
            and job.get('status') == 'in_progress' and job.get('conclusion') is None,
            'Final MiniApps retention is not inside its exact active Apple job')
    path = root / SCRIPT
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'Final MiniApps retention adapter is aliased')
    raw = path.read_bytes()
    require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + SCRIPT], timeout=90),
            'Final MiniApps retention adapter differs from committed source')
    require(context['execution_inputs'][TRANSPORT]['sha256'] == TRANSPORT_SHA256,
            'Reviewed MiniApps private transport pin differs')
    context['execution_inputs'][SCRIPT] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    context.update(runner_route='final-completion', job_id=job['id'], job_name=job['name'],
                   runner_id=job['runner_id'], runner_name=job['runner_name'],
                   runner_group_name=job.get('runner_group_name'))
    return context


def observe(api, environment):
    run_id, attempt = environment.get('GITHUB_RUN_ID', ''), environment.get('GITHUB_RUN_ATTEMPT', '')
    require(re.fullmatch('[1-9][0-9]*', run_id) and re.fullmatch('[1-9][0-9]*', attempt),
            'Missing actual final MiniApps run/attempt identity')
    endpoint = 'repos/' + REPOSITORY + '/actions/runs/' + run_id
    run = api.request(endpoint)
    require(type(run) is dict and run.get('id') == int(run_id) and run.get('run_attempt') == int(attempt),
            'Authenticated final MiniApps run/attempt changed')
    # This exact workflow has one job. Actions wraps jobs in an object; release
    # list pagination is deliberately not used for this endpoint.
    page = api.request(endpoint + '/attempts/' + attempt + '/jobs?per_page=100&page=1')
    require(type(page) is dict and type(page.get('total_count')) is int and page['total_count'] == 1
            and type(page.get('jobs')) is list and len(page['jobs']) == 1,
            'Actions must return the complete one-job final MiniApps attempt')
    return run, page['jobs']


def retain(root, environment, api, event, transport):
    observed_run, observed_jobs = observe(api, environment)
    context = identity(root, environment, observed_run, observed_jobs, event, transport)
    prefix = ('otzaria-miniapps-native-' + context['source_sha'][:12] + '-run'
              + str(context['run_id']) + '-a' + str(context['run_attempt']))
    directory = root / 'build/private-miniapps-native-retention' / prefix
    require(not directory.exists() and directory.resolve(strict=False) == directory,
            'Final MiniApps retention workspace must be fresh and owned')
    entries = transport.inventory(root)
    directory.mkdir(parents=True)
    transport.write_new(directory / 'SOURCE_INPUTS.json',
                        {'context': context, 'observed_run': observed_run, 'observed_jobs': observed_jobs, 'files': entries})
    release_id = transport.create_draft(api, context, prefix)
    publisher = transport.Publisher(api, context, prefix, release_id)
    transport.write_new(directory / 'DRAFT.json', publisher.current())
    parts = transport.Parts(directory, prefix, publisher)
    transport.archive(root, entries, parts)
    require(transport.inventory(root) == entries, 'Observed MiniApps output closure changed during retention')
    final_run, final_jobs = observe(api, environment)
    require(identity(root, environment, final_run, final_jobs, event, transport) == context,
            'Final MiniApps execution identity changed during retention')
    publisher.current()
    closure = {'schema': 'otzaria.private-miniapps-final-evidence/1',
               'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
               'producer_kind': 'github-actions', 'artifact_kind': 'private-release-asset', **context,
               'authenticated_run_before': observed_run, 'authenticated_run_after': final_run,
               'authenticated_jobs_before': observed_jobs, 'authenticated_jobs_after': final_jobs,
               'release_id': release_id, 'tag_name': prefix, 'target_commitish': context['source_sha'],
               'draft': True, 'published_at': None, 'archive_format': 'tar.gz.split',
               'parts': parts.parts, 'compressed_bytes': parts.position, 'compressed_sha256': parts.hash.hexdigest(),
               'files': entries, 'regular_files': sum(row['kind'] == 'file' for row in entries.values()),
               'uncompressed_bytes': sum(row.get('bytes', 0) for row in entries.values()),
               'selection': ['Complete build/artifacts closure', 'Direct build/hq-stage2 .json/.log/.txt diagnostics only'],
               'original_outcomes_modified': False, 'native_acceptance_inferred': False,
               'producer_native_acceptance_inferred': False, 'full_release_acceptance_inferred': False}
    index = directory / (prefix + '-INDEX.json')
    transport.write_new(index, closure)
    proof = publisher.publish(index, index.name)
    publisher.current()
    receipt = {'schema': 'otzaria.private-miniapps-final-retention/1',
               'status': 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED', **context,
               'release_id': release_id, 'draft': True, 'index': proof, 'parts': parts.parts,
               'original_output_files_deleted': 0, 'original_outcomes_modified': False,
               'native_acceptance_inferred': False, 'full_release_acceptance_inferred': False}
    transport.write_new(directory / 'RETENTION.json', receipt)
    return receipt, directory


def main():
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64' and bool(os.environ.get('GH_TOKEN')),
            'Actual authorized Apple final MiniApps retention is required')
    require(ROOT.resolve() == ROOT, 'Current checkout is aliased')
    event_path = Path(os.environ['GITHUB_EVENT_PATH'])
    require(event_path.is_file() and not event_path.is_symlink(), 'Missing original GitHub dispatch event')
    event = json.loads(event_path.read_bytes())
    transport = load_transport(ROOT)
    receipt, directory = retain(ROOT, os.environ, transport.GitHub(), event, transport)
    print(json.dumps({'status': receipt['status'], 'release_id': receipt['release_id'],
                      'index_asset_id': receipt['index']['asset']['id'], 'parts': len(receipt['parts']),
                      'runner_route': receipt['runner_route'],
                      'receipt': str((directory / 'RETENTION.json').relative_to(ROOT))}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
