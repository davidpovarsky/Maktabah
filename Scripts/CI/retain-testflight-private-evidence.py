#!/usr/bin/env python3
"""Privately retain the exact signed IPA and observed owner-Mac diagnostics.

Preserves original bytes and outcomes. Private retention is never an App Store,
TestFlight processing, signing, native or release acceptance result.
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
SCRIPT = 'Scripts/CI/retain-testflight-private-evidence.py'
TRANSPORT = 'Scripts/CI/retain-current-miniapps-evidence.py'
TRANSPORT_SHA256 = '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f'
WORKFLOW = '.github/workflows/ios-testflight.yml'
JOB = 'build-sign-and-upload'
PROFILES = {'production', 'miniTest10'}
OWNER_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-final-20261124', 'xcode-27'}
SYSTEM_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-system-integration-20261130'}
FINAL_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-release-completion-20261130'}
STUDY_LABELS = {'self-hosted', 'macos', 'arm64', 'otzaria-study-release-20261130'}
STUDY_RUNNER = 'otzaria-study-release-20261130-m1'
PRIVATE_SUFFIXES = {'.mobileprovision', '.provisionprofile', '.keychain', '.keychain-db', '.cer', '.crt', '.csr', '.der', '.p7b', '.p7c'}
PRIVATE_COMPONENTS = {'credentials', 'signing', 'certificates', 'profiles', 'provisioning profiles',
                      'private_keys', 'keychains', 'keychain', 'chavrusatext-asc-keys'}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def load_transport(root):
    path = root / TRANSPORT
    require(path.is_file() and not path.is_symlink() and path.resolve() == path
            and hashlib.sha256(path.read_bytes()).hexdigest() == TRANSPORT_SHA256,
            'Reviewed private Publisher/Parts source differs')
    spec = importlib.util.spec_from_file_location('reviewed_testflight_private_transport', path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


def identity(root, environment, run, jobs, event):
    head = subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], timeout=90).decode().strip()
    inputs = event.get('inputs', {})
    runner_route = inputs.get('runner_route') or 'standard'
    require(runner_route in {'standard', 'system-integration', 'final-completion', 'study-release'}, 'Unknown TestFlight runner route')
    profile = environment.get('DATA_PROFILE')
    ref = environment.get('GITHUB_REF', '')
    expected_input = inputs.get('expected_sha') or environment.get('GITHUB_SHA')
    require(environment.get('GITHUB_ACTIONS') == 'true' and environment.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and environment.get('GITHUB_REPOSITORY') == REPOSITORY and environment.get('GITHUB_JOB') == JOB
            and environment.get('RUNNER_OS') == 'macOS' and environment.get('RUNNER_ARCH') == 'ARM64'
            and environment.get('TESTFLIGHT_EVIDENCE_TRANSPORT') == 'private-release-assets'
            and profile in PROFILES and profile == inputs.get('data_profile')
            and re.fullmatch('[a-f0-9]{40}', head)
            and head == expected_input == environment.get('EXPECTED_CHECKOUT_SHA') == environment.get('GITHUB_SHA'),
            'Private TestFlight evidence requires this exact manual owner-Mac checkout/profile')
    numbers = {}
    for name in ('GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_RUN_NUMBER'):
        require(re.fullmatch('[1-9][0-9]*', environment.get(name, '')), 'Missing actual run/attempt/number identity')
        numbers[name] = int(environment[name])
    require(ref.startswith('refs/heads/') and len(ref) > len('refs/heads/')
            and environment.get('GITHUB_WORKFLOW_REF') == REPOSITORY + '/' + WORKFLOW + '@' + ref,
            'TestFlight evidence workflow/ref differs')
    require(run.get('id') == numbers['GITHUB_RUN_ID'] and run.get('run_attempt') == numbers['GITHUB_RUN_ATTEMPT']
            and run.get('run_number') == numbers['GITHUB_RUN_NUMBER'] and run.get('head_sha') == head
            and run.get('event') == 'workflow_dispatch' and run.get('path') == WORKFLOW
            and run.get('head_branch') == ref.removeprefix('refs/heads/')
            and run.get('repository', {}).get('full_name') == REPOSITORY
            and run.get('head_repository', {}).get('full_name') == REPOSITORY,
            'Authenticated TestFlight run differs from its current execution source')
    job_name = 'Build, Sign, and Deliver ChavrusaText (' + profile + ')'
    matches = [job for job in jobs if job.get('name') == job_name]
    require(len(matches) == 1, 'Owner-Mac signing job is missing or ambiguous')
    job = matches[0]
    labels = {label.casefold() for label in job.get('labels', []) if isinstance(label, str)}
    # Keep the standard owner predicate intact; the isolated route is exact and opt-in.
    runner_matches_route = (labels == SYSTEM_LABELS if runner_route == 'system-integration'
                            else labels == FINAL_LABELS if runner_route == 'final-completion'
                            else OWNER_LABELS.issubset(labels))
    if runner_route == 'study-release':
        requested = job.get('labels', [])
        runner_matches_route = (isinstance(requested, list) and len(requested) == len(STUDY_LABELS)
                                and all(isinstance(label, str) for label in requested)
                                and labels == STUDY_LABELS
                                and job.get('runner_name') == environment.get('RUNNER_NAME') == STUDY_RUNNER
                                and type(job.get('runner_group_id')) is int and job['runner_group_id'] > 0
                                and isinstance(job.get('runner_group_name'), str)
                                and bool(job['runner_group_name'].strip())
                                and job['runner_group_name'] != 'GitHub Actions')
    require(type(job.get('id')) is int and job['id'] > 0 and job.get('run_id') == numbers['GITHUB_RUN_ID']
            and job.get('run_attempt') == numbers['GITHUB_RUN_ATTEMPT'] and job.get('head_sha') == head
            and type(job.get('runner_id')) is int and job['runner_id'] > 0
            and environment.get('RUNNER_NAME') and job.get('runner_name') == environment['RUNNER_NAME']
            and runner_matches_route
            and job.get('status') == 'in_progress' and job.get('conclusion') is None,
            'Private TestFlight evidence must come from its actual owner-Mac job')
    build = root / 'build/signed-ios'
    require(environment.get('BUILD_DIR') == str(build) and build.resolve(strict=False) == build,
            'TestFlight BUILD_DIR must be the exact canonical signed-ios directory')
    computed_number = str(numbers['GITHUB_RUN_NUMBER'] * 100 + numbers['GITHUB_RUN_ATTEMPT'])
    observed_number = environment.get('BUILD_NUMBER') or None
    require(observed_number is None or observed_number == computed_number,
            'Observed build number differs from the original workflow run/attempt formula')
    execution = {}
    for name in (SCRIPT, TRANSPORT, WORKFLOW):
        path = root / name
        require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                'TestFlight retention execution input is aliased')
        raw = path.read_bytes()
        require(raw == subprocess.check_output(['git', '-C', str(root), 'show', 'HEAD:' + name], timeout=90),
                'TestFlight retention input differs from its committed source')
        execution[name] = {'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}
    require(execution[TRANSPORT]['sha256'] == TRANSPORT_SHA256, 'Reviewed private transport pin differs')
    return {'repository': REPOSITORY, 'source_sha': head, 'run_id': numbers['GITHUB_RUN_ID'],
            'run_attempt': numbers['GITHUB_RUN_ATTEMPT'], 'run_number': numbers['GITHUB_RUN_NUMBER'],
            'job': JOB, 'job_id': job['id'], 'job_name': job_name, 'runner_id': job['runner_id'],
            'runner_name': job['runner_name'], 'runner_kind': 'SELF_HOSTED_OWNER_MAC',
            'runner_route': runner_route,
            'event': 'workflow_dispatch', 'head_branch': run['head_branch'], 'workflow_path': WORKFLOW,
            'workflow_ref': environment['GITHUB_WORKFLOW_REF'], 'data_profile': profile,
            'build_number': observed_number, 'computed_workflow_build_number': computed_number,
            'build_directory': 'build/signed-ios', 'execution_inputs': execution}


def excluded_material(path, transport):
    name = path.name.casefold()
    return (transport.credential_name(path) or path.suffix.casefold() in PRIVATE_SUFFIXES
            or any(part.casefold() in PRIVATE_COMPONENTS for part in path.parts)
            or name == 'profile.plist' or name.endswith('-profile.plist'))


def inventory(root, environment, context, transport):
    build = root / 'build/signed-ios'
    require(environment.get('BUILD_DIR') == str(build) and build.resolve(strict=False) == build,
            'Signed evidence directory changed or became aliased')
    if build.exists() or build.is_symlink():
        require(build.is_dir() and not build.is_symlink(), 'Signed evidence root is not a regular directory')
    rows, exclusions = {}, []

    def add(path, allowed, recurse):
        relative = path.relative_to(root)
        if excluded_material(relative, transport):
            exclusions.append({'path': relative.as_posix(), 'reason': 'EXCLUDED_SIGNING_OR_CREDENTIAL_MATERIAL'})
            return  # Never open or hash standalone credential/profile bytes.
        info = path.lstat()
        row = {'path': relative.as_posix(), 'mode': stat.S_IMODE(info.st_mode),
               'mtime_ns': info.st_mtime_ns, 'inode': info.st_ino}
        require(not row['mode'] & ~0o777, 'Privileged file mode cannot enter TestFlight evidence')
        if stat.S_ISLNK(info.st_mode):
            target = os.readlink(path)
            require(not Path(target).is_absolute() and path.resolve(strict=True).is_relative_to(allowed),
                    'TestFlight evidence link leaves its exact retained root')
            row.update(kind='symlink', target=target)
        elif stat.S_ISREG(info.st_mode):
            require(path.resolve() == path, 'TestFlight evidence file has an aliased parent')
            row.update(kind='file', bytes=info.st_size, sha256=transport.digest(path))
        elif stat.S_ISDIR(info.st_mode):
            require(path.resolve() == path, 'TestFlight evidence directory has an aliased parent')
            row.update(kind='directory')
        else:
            raise RuntimeError('Special file cannot enter TestFlight evidence')
        require(row['path'] not in rows, 'Repeated signed evidence member')
        rows[row['path']] = row
        if row['kind'] == 'directory' and recurse:
            for child in sorted(path.iterdir()):
                add(child, allowed, True)

    for path in (build / 'logs', build / 'Maktabah-iOS.xcarchive/dSYMs', root / 'build/original-editor-testflight'):
        if path.exists() or path.is_symlink():
            require(path.is_dir() and not path.is_symlink() and path.resolve() == path,
                    'Original TestFlight evidence root is aliased')
            add(path, path, True)
    archive_info = build / 'Maktabah-iOS.xcarchive/Info.plist'
    if archive_info.exists() or archive_info.is_symlink():
        require(archive_info.is_file() and not archive_info.is_symlink() and archive_info.resolve() == archive_info,
                'Archive Info.plist is not its canonical regular file')
        add(archive_info, archive_info.parent, False)
    ipa_binding = {'status': 'NO_BOUND_IPA_DIAGNOSTICS_ONLY', 'ipa_copied': False}
    selected = environment.get('IPA_PATH') or None
    if selected is not None:
        require(context['build_number'] is not None, 'An IPA requires the actually observed original BUILD_NUMBER')
        expected = build / 'export' / ('ChavrusaText-' + context['data_profile'] + '-' + context['build_number'] + '.ipa')
        require(selected == str(expected) and expected.is_file() and not expected.is_symlink()
                and expected.resolve() == expected, 'IPA_PATH is not the exact canonical current profile/build IPA')
        sidecar = expected.with_name(expected.name + '.sha256')
        require(sidecar.is_file() and not sidecar.is_symlink() and sidecar.resolve() == sidecar,
                'The exact original exported IPA SHA-256 sidecar is absent or aliased')
        actual = transport.digest(expected)
        require(sidecar.read_bytes() == (actual + '  ' + str(expected) + '\n').encode(),
                'Original exported IPA digest/path sidecar does not match the actual bytes')
        add(expected, expected.parent, False)
        add(sidecar, sidecar.parent, False)
        ipa_binding = {'status': 'EXACT_PROFILE_BUILD_IPA_AND_ORIGINAL_DIGEST_RETAINED',
                       'path': expected.relative_to(root).as_posix(), 'bytes': expected.stat().st_size, 'sha256': actual,
                       'sidecar': sidecar.relative_to(root).as_posix(), 'ipa_copied': False,
                       'opaque_ipa_bytes_unchanged': True, 'signing_or_delivery_acceptance_inferred': False}
    require(any(row['kind'] == 'file' for row in rows.values()), 'No original signed-build output or diagnostics exist')
    return rows, exclusions, ipa_binding


def create_draft(api, context, tag, transport):
    require(not any(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')),
            'This TestFlight source/run/attempt/profile draft already exists; replacement is forbidden')
    require(api.request('repos/' + REPOSITORY + '/commits/' + context['source_sha']).get('sha') == context['source_sha'],
            'Exact TestFlight source is not published in its owned repository')
    value = api.request('repos/' + REPOSITORY + '/releases', 'POST',
                        {'tag_name': tag, 'target_commitish': context['source_sha'], 'name': tag,
                         'draft': True, 'prerelease': False, 'generate_release_notes': False,
                         'body': 'Private observed signed iOS evidence. Retention grants no signing, native or TestFlight acceptance.'})
    transport.release_guard(value, context, tag)
    require(sum(row.get('tag_name') == tag for row in api.paged('repos/' + REPOSITORY + '/releases')) == 1,
            'Concurrent private signed-evidence draft creation is ambiguous')
    return value['id']


def observe(api, environment):
    run_id = environment.get('GITHUB_RUN_ID', '')
    attempt = environment.get('GITHUB_RUN_ATTEMPT', '')
    require(re.fullmatch('[1-9][0-9]*', run_id) and re.fullmatch('[1-9][0-9]*', attempt),
            'Missing actual TestFlight run/attempt')
    endpoint = 'repos/' + REPOSITORY + '/actions/runs/' + run_id
    run = api.request(endpoint)
    require(run.get('id') == int(run_id) and run.get('run_attempt') == int(attempt),
            'Authenticated current run/attempt changed')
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
    prefix = ('otzaria-testflight-evidence-' + context['data_profile'] + '-' + context['source_sha'][:12]
              + '-run' + str(context['run_id']) + '-a' + str(context['run_attempt']))
    directory = root / 'build/private-testflight-evidence-retention' / prefix
    require(not directory.exists() and directory.resolve(strict=False) == directory,
            'Private signed-evidence staging must be fresh and owned')
    rows, exclusions, ipa_binding = inventory(root, environment, context, transport)
    directory.mkdir(parents=True)
    transport.write_new(directory / 'SOURCE_INPUTS.json', {'context': context, 'observed_run': observed_run,
                        'observed_jobs': observed_jobs, 'files': rows, 'exclusions': exclusions, 'ipa_binding': ipa_binding})
    release_id = create_draft(api, context, prefix, transport)
    publisher = transport.Publisher(api, context, prefix, release_id)
    transport.write_new(directory / 'DRAFT.json', publisher.current())
    parts = transport.Parts(directory, prefix, publisher)
    transport.archive(root, rows, parts)
    require(inventory(root, environment, context, transport) == (rows, exclusions, ipa_binding),
            'Original signed-build evidence changed during retention')
    final_run, final_jobs = observe(api, environment)
    require(identity(root, environment, final_run, final_jobs, event) == context,
            'Original signing job/source identity changed during retention')
    publisher.current()
    closure = {'schema': 'otzaria.private-testflight-evidence/1',
               'status': 'EXACT_OBSERVED_FILES_PRIVATELY_RETAINED', 'at_utc': datetime.now(timezone.utc).isoformat(),
               'producer_kind': 'github-actions-self-hosted', 'artifact_kind': 'private-release-asset', **context,
               'authenticated_run_before': observed_run, 'authenticated_run_after': final_run,
               'authenticated_jobs_before': observed_jobs, 'authenticated_jobs_after': final_jobs,
               'release_id': release_id, 'tag_name': prefix, 'target_commitish': context['source_sha'],
               'draft': True, 'published_at': None, 'archive_format': 'tar.gz.split',
               'parts': parts.parts, 'compressed_bytes': parts.position, 'compressed_sha256': parts.hash.hexdigest(),
               'files': rows, 'exclusions': exclusions, 'ipa_binding': ipa_binding,
               'selection': ['Exactly bound IPA and its original matching SHA-256 sidecar',
                             'Archive dSYMs and root Info.plist', 'Signed-build logs and original-editor-testflight diagnostics'],
               'excluded_scope': ['Standalone profiles, certificates, keys, keychains and temporary credentials',
                                  'Archive Products, unpacked IPA copies, DerivedData, SDK distributions and general caches'],
               'regular_files': sum(row['kind'] == 'file' for row in rows.values()),
               'uncompressed_bytes': sum(row.get('bytes', 0) for row in rows.values()),
               'original_outcomes_modified': False, 'native_acceptance_inferred': False,
               'signing_acceptance_inferred': False, 'testflight_acceptance_inferred': False}
    index = directory / (prefix + '-INDEX.json')
    transport.write_new(index, closure)
    proof = publisher.publish(index, index.name)
    publisher.current()
    receipt = {'schema': 'otzaria.private-testflight-evidence-retention/1',
               'status': 'PRIVATE_RETENTION_COMPLETE_NO_ACCEPTANCE_INFERRED', **context,
               'release_id': release_id, 'draft': True, 'index': proof, 'parts': parts.parts, 'ipa_binding': ipa_binding,
               'original_output_files_deleted': 0, 'original_outcomes_modified': False,
               'native_acceptance_inferred': False, 'signing_acceptance_inferred': False,
               'testflight_acceptance_inferred': False}
    transport.write_new(directory / 'RETENTION.json', receipt)
    return receipt, directory


def main():
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64' and bool(os.environ.get('GH_TOKEN')),
            'Actual authorized owner-Mac retention is required')
    root = ROOT.resolve()
    require(root == ROOT, 'Current signing checkout is aliased')
    transport = load_transport(root)
    event_path = Path(os.environ.get('GITHUB_EVENT_PATH', '')).resolve(strict=True)
    require(event_path.is_file(), 'Missing current GitHub dispatch input')
    receipt, directory = retain(root, os.environ, transport.GitHub(), json.loads(event_path.read_bytes()), transport)
    print(json.dumps({'status': receipt['status'], 'data_profile': receipt['data_profile'], 'job_id': receipt['job_id'],
                      'release_id': receipt['release_id'], 'index_asset_id': receipt['index']['asset']['id'],
                      'parts': len(receipt['parts']), 'ipa_status': receipt['ipa_binding']['status'],
                      'receipt': str((directory / 'RETENTION.json').relative_to(root))}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
