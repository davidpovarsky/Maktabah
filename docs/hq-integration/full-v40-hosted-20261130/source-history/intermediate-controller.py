#!/usr/bin/env python3
"""One manual hosted job around the unchanged full-v40 acceptance commands.

Infrastructure budgets are not native test deadlines. A phase that cannot fit
is not started. An expired infrastructure envelope preserves original outcomes
and stops only process groups discovered beneath this wrapper's own child.
"""
import argparse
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
import signal
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = 'davidpovarsky/Maktabah'
WORKFLOW = '.github/workflows/otzaria-current-full-v40-native.yml'
JOB = 'original-full-v40'
SCRIPT = 'Scripts/CI/current_full_v40_hosted.py'
RETAINER = 'Scripts/CI/retain-current-full-v40-evidence.py'
TRANSPORT = 'Scripts/CI/retain-current-miniapps-evidence.py'
TRANSPORT_SHA256 = '5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f'
INTERRUPTION = 'Scripts/CI/runtime27_interruption.py'
INTERRUPTION_SHA256 = '4f41dfe0175d4da2983cf4c9df1e126e63eb00d3418dcf89149de81b350e488c'
ROUTES = 'Scripts/CI/original-editor-hosted-sdk-routes-20261129.json'
DEBUG = 'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json'
UI_DRIVER = 'Scripts/CI/reader-full-v40-ui-observation.py'
UI_INPUTS = 'Scripts/CI/reader-full-v40-ui-observation.inputs.json'
INSTALLER = 'Scripts/CI/library-v40-focused-native.py'
INSTALLER_SOURCE = 'Scripts/CI/library_v40_hosted_source.py'
OWNER_APPROVAL = 'Scripts/CI/verify-owner-release-approval.py'
OWNER_APPROVAL_SHA256 = 'ab0da734ad6328da65da410e4d09d4e2911e423c82d7808df452fe8dae90aaaa'
CORE_DIR = 'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db'
CORE_MANIFEST = ('docs/hq-integration/wave2-20261127/reader/natural-inspector-targets/'
                 'TORAH_INSPECTOR_CORE_CANONICAL_BLOBS.json')
CORE_MANIFEST_SHA256 = '970998c728f6096054c0005aa93ef5c23a299c341b48052d47588fdb707f47e4'
OUT = 'build/artifacts/current-full-v40-hosted'
SUPERVISOR_OUT = 'build/current-full-v40-supervisor'
HOSTED_SECONDS = 21600
RETENTION_SECONDS = 1800
FINAL_MARGIN_SECONDS = 300
PHASE_SECONDS = {'build': 7200, 'install': 16200, 'ui': 9000}
RETENTION_DISK_BYTES = 2 * 1024**3
UI_WORK_BYTES = 7 * 1024**3
INSTALL_WORK_BYTES = 24000000000
OS_MARGIN_BYTES = 2000000000
REQUIRED_PROFILE_INPUTS = (
    'Scripts/CI/current_full_v40_hosted.py',
    'Scripts/CI/retain-current-full-v40-evidence.py',
    '.github/workflows/otzaria-current-full-v40-native.yml',
    'Scripts/CI/retain-current-miniapps-evidence.py',
    'Scripts/CI/runtime27_interruption.py',
    'Scripts/CI/library-v40-focused-native.py',
    'Scripts/CI/library_v40_hosted_source.py',
    'Scripts/CI/verify-owner-release-approval.py',
    'Scripts/CI/original-editor-hosted-sdk-routes-20261129.json',
    'Scripts/CI/original-editor-hosted-debug-20261129.inputs.json',
    'Scripts/CI/original-editor-hosted-release-iphoneos-20261129.inputs.json',
    'Scripts/CI/original-editor-hosted-release-iphonesimulator-20261129.inputs.json',
    'Scripts/CI/original_editor_sdk_routes.py',
    'Scripts/CI/original_editor_hosted_routes.py',
    'Scripts/CI/original_editor_hosted_admission.py',
    'Scripts/CI/restore-original-editor-hosted-distribution.py',
    'docs/hq-integration/wave2-20261127/reader/natural-inspector-targets/TORAH_INSPECTOR_CORE_CANONICAL_BLOBS.json',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/Models.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/ProviderProtocols.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahInspectorCoordinator.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahInspectorRepository.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahReaderScrollStateMachine.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahRelatedDocumentsAccessError.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahSourceTransfer.swift',
    'Tests/HQ/full-v40-hosted/TorahInspectorCore-23db/TorahToolSelectorStateMachine.swift',
    'Scripts/CI/final_integration_source.py',
    'Scripts/CI/final-integration-source.inputs.json',
    'Scripts/CI/run-current-miniapps-native.py',
    'Scripts/CI/prepare-reader-full-v40-profile.py',
)


def require(value, message):
    if not value:
        raise RuntimeError(message)


def utc_now():
    return datetime.now(timezone.utc).isoformat()


def record(path):
    path = Path(path)
    require(path.is_file() and not path.is_symlink() and path.resolve() == path,
            'Evidence or source path must be a canonical regular file')
    info = path.stat()
    require(info.st_nlink == 1, 'Evidence or source path is hard linked')
    value = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024**2), b''):
            value.update(block)
    return {'bytes': info.st_size, 'sha256': value.hexdigest()}


def write_new(path, value):
    path = Path(path)
    require(path.resolve(strict=False) == path and not path.is_symlink(), 'Output is aliased')
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, sort_keys=True, indent=2)
        stream.write('\n')


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], timeout=90)


def committed(root, name):
    path = root / name
    observed = record(path)
    raw = path.read_bytes()
    require(raw == git(root, 'show', 'HEAD:' + name), 'Execution input differs from committed source: ' + name)
    require(observed == record(path), 'Execution input changed during inspection: ' + name)
    return observed


def load_module(root, name, identity, expected=None):
    source = committed(root, name)
    require(expected is None or source['sha256'] == expected, 'Original helper pin changed: ' + name)
    spec = importlib.util.spec_from_file_location(identity, root / name)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_transport(root):
    return load_module(root, TRANSPORT, 'full_v40_original_private_transport', TRANSPORT_SHA256)


def observe(api, environment):
    run_id, attempt = environment.get('GITHUB_RUN_ID', ''), environment.get('GITHUB_RUN_ATTEMPT', '')
    require(re.fullmatch('[1-9][0-9]*', run_id) and re.fullmatch('[1-9][0-9]*', attempt),
            'Missing actual run/attempt')
    endpoint = 'repos/' + REPOSITORY + '/actions/runs/' + run_id
    run = api.request(endpoint)
    page = api.request(endpoint + '/attempts/' + attempt + '/jobs?per_page=100&page=1')
    require(type(page) is dict and page.get('total_count') == 1
            and type(page.get('jobs')) is list and len(page['jobs']) == 1,
            'The complete authenticated one-job attempt is required')
    return run, page['jobs']


def identity(root, environment, event, run, jobs):
    require(root.is_dir() and root.resolve() == root, 'Checkout must be canonical')
    head = git(root, 'rev-parse', 'HEAD').decode().strip()
    ref = environment.get('GITHUB_REF', '')
    inputs = event.get('inputs') if type(event) is dict else None
    require(type(inputs) is dict and inputs.get('expected_sha') == head
            and re.fullmatch('[a-f0-9]{40}', head)
            and environment.get('GITHUB_ACTIONS') == 'true'
            and environment.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and environment.get('GITHUB_REPOSITORY') == REPOSITORY
            and environment.get('GITHUB_SHA') == environment.get('EXPECTED_CHECKOUT_SHA') == head
            and environment.get('GITHUB_JOB') == JOB
            and environment.get('RUNNER_OS') == 'macOS' and environment.get('RUNNER_ARCH') == 'ARM64'
            and environment.get('RUNNER_ENVIRONMENT') == 'github-hosted',
            'Only the exact manual standard hosted Apple job is admitted')
    require(ref.startswith('refs/heads/') and len(ref) > 11
            and environment.get('GITHUB_WORKFLOW_REF') == REPOSITORY + '/' + WORKFLOW + '@' + ref,
            'Workflow source/ref differs')
    require(environment.get('ORIGINAL_EDITOR_HOSTED_ROUTES') == ROUTES
            and environment.get('ORIGINAL_EDITOR_HOSTED_ADMISSION') == DEBUG,
            'Both exact genuine hosted SDK selectors are required')
    raw_reserved = inputs.get('reserved_other_bytes')
    require(type(raw_reserved) is str and re.fullmatch('0|[1-9][0-9]*', raw_reserved),
            'Explicit nonnegative concurrent-growth reservation is required')
    require(environment.get('V40_RESERVED_OTHER_BYTES') == raw_reserved,
            'Workflow reservation differs from its dispatch input')
    run_id, attempt = environment.get('GITHUB_RUN_ID', ''), environment.get('GITHUB_RUN_ATTEMPT', '')
    require(re.fullmatch('[1-9][0-9]*', run_id) and re.fullmatch('[1-9][0-9]*', attempt),
            'Invalid current run identity')
    require(type(run) is dict and run.get('id') == int(run_id) and run.get('run_attempt') == int(attempt)
            and run.get('head_sha') == head and run.get('event') == 'workflow_dispatch'
            and run.get('head_branch') == ref[11:] and run.get('path') == WORKFLOW
            and run.get('repository', {}).get('full_name') == REPOSITORY
            and run.get('head_repository', {}).get('full_name') == REPOSITORY
            and run.get('status') == 'in_progress' and run.get('conclusion') is None,
            'Authenticated current run differs from the job source')
    require(type(jobs) is list and len(jobs) == 1 and type(jobs[0]) is dict, 'Ambiguous current job')
    job = jobs[0]
    require(job.get('name') == JOB and job.get('run_id') == int(run_id)
            and job.get('run_attempt') == int(attempt) and job.get('head_sha') == head
            and type(job.get('id')) is int and job['id'] > 0
            and type(job.get('runner_id')) is int and job['runner_id'] > 0
            and job.get('runner_name') == environment.get('RUNNER_NAME') and bool(job.get('runner_name'))
            and job.get('labels') == ['xcode-27']
            and job.get('status') == 'in_progress' and job.get('conclusion') is None,
            'Authenticated current standard xcode-27 job differs')
    started = datetime.fromisoformat(job['started_at'].replace('Z', '+00:00'))
    require(started.tzinfo is not None, 'Actual job start must be timezone aware')
    controls = {name: committed(root, name) for name in (SCRIPT, RETAINER, WORKFLOW, TRANSPORT, INTERRUPTION)}
    require(controls[TRANSPORT]['sha256'] == TRANSPORT_SHA256
            and controls[INTERRUPTION]['sha256'] == INTERRUPTION_SHA256, 'Original transport/drain code changed')
    return {'repository': REPOSITORY, 'source_sha': head, 'run_id': int(run_id), 'run_attempt': int(attempt),
            'job_id': job['id'], 'job': JOB, 'runner_id': job['runner_id'], 'runner_name': job['runner_name'],
            'runner_labels': job['labels'], 'job_started_at': job['started_at'], 'workflow_path': WORKFLOW,
            'workflow_ref': environment['GITHUB_WORKFLOW_REF'], 'head_branch': ref[11:],
            'reserved_other_bytes': int(raw_reserved), 'execution_inputs': controls}


def authenticated(root, environment):
    require(platform.system() == 'Darwin' and platform.machine() == 'arm64' and environment.get('GH_TOKEN'),
            'The real authorized Apple execution context is required')
    event_path = Path(environment['GITHUB_EVENT_PATH'])
    require(event_path.is_file() and not event_path.is_symlink(), 'Original dispatch event is unavailable')
    event = json.loads(event_path.read_bytes())
    transport = load_transport(root)
    api = transport.GitHub()
    run, jobs = observe(api, environment)
    return identity(root, environment, event, run, jobs), run, jobs, event, transport, api


class Budget:
    def __init__(self, context, *, wall=None, monotonic=None):
        wall = time.time() if wall is None else wall
        monotonic = time.monotonic() if monotonic is None else monotonic
        started = datetime.fromisoformat(context['job_started_at'].replace('Z', '+00:00')).timestamp()
        elapsed = wall - started
        require(0 <= elapsed < HOSTED_SECONDS, 'Actual job start/remaining hosted time is invalid')
        self.deadline = monotonic + HOSTED_SECONDS - elapsed
        self.started_at = context['job_started_at']

    def decision(self, phase, *, now=None):
        now = time.monotonic() if now is None else now
        require(phase in PHASE_SECONDS, 'Unknown original phase')
        remaining = self.deadline - now
        required = PHASE_SECONDS[phase] + RETENTION_SECONDS + FINAL_MARGIN_SECONDS
        return {'phase': phase, 'job_started_at': self.started_at, 'hosted_ceiling_seconds': HOSTED_SECONDS,
                'remaining_seconds': max(0, remaining), 'phase_envelope_seconds': PHASE_SECONDS[phase],
                'private_retention_reserve_seconds': RETENTION_SECONDS, 'final_margin_seconds': FINAL_MARGIN_SECONDS,
                'required_seconds': required, 'admitted': remaining >= required,
                'original_child_deadlines_changed': False,
                'combined_worst_case_completion_guaranteed': False}


def process_snapshot():
    text = subprocess.check_output(['/bin/ps', '-axo', 'pid=,ppid=,pgid=,lstart='], text=True, timeout=15)
    rows = {}
    for line in text.splitlines():
        parts = line.split(None, 3)
        if len(parts) == 4:
            pid, parent, group = map(int, parts[:3])
            rows[pid] = {'pid': pid, 'parent': parent, 'group': group, 'started': parts[3]}
    return rows


class OwnedGroups:
    """Record process births beneath one actually spawned child, never by name."""
    def __init__(self, process, snapshot=process_snapshot):
        self.process, self.snapshot = process, snapshot
        self.known, self.groups = {}, set()
        self.root_seen = False
        self.refresh()

    def refresh(self):
        rows = self.snapshot()
        leader = rows.get(self.process.pid)
        if not self.root_seen and leader is not None:
            require(leader['group'] == self.process.pid and leader['parent'] == os.getpid(),
                    'The recorded child did not create its own process group')
            self.known[leader['pid']] = leader['started']
            self.root_seen = True
        owned = {pid for pid, started in self.known.items() if pid in rows and rows[pid]['started'] == started}
        changed = True
        while changed:
            changed = False
            for pid, row in rows.items():
                if pid not in owned and row['parent'] in owned:
                    require(pid != os.getpid() and row['group'] != os.getpgrp(), 'Wrapper group cannot become a child')
                    self.known[pid] = row['started']
                    owned.add(pid)
                    changed = True
        self.groups.update(rows[pid]['group'] for pid in owned)
        return rows

    def admitted_groups(self):
        rows = self.refresh()
        admitted, refused = {}, {}
        for group in self.groups:
            members = [row for row in rows.values() if row['group'] == group]
            if not members:
                continue
            if group == os.getpgrp() or any(self.known.get(row['pid']) != row['started'] for row in members):
                refused[group] = 'A current process birth is not in the owned descendant record'
            else:
                admitted[group] = members
        return admitted, refused

    def drain(self, interruption, *, grace=120, kill_wait=10):
        # Give original Python finally/child-group handlers their own cleanup
        # opportunity, then close only independently recorded surviving groups.
        class Group:
            def __init__(self, group): self.pid = group
            def poll(self): return None
        receipts = []
        # Leave the rest of the 300-second infrastructure margin for the last
        # bounded ps probes and receipt writes, regardless of group count.
        drain_deadline = time.monotonic() + 240
        def sleep(seconds):
            self.refresh()
            time.sleep(seconds)
        admitted, refused = self.admitted_groups()
        if self.process.pid in admitted:
            receipts.append(interruption.stop_owned_process_group(self.process, grace_seconds=grace,
                kill_wait_seconds=kill_wait, sleep_fn=sleep))
        admitted, current_refused = self.admitted_groups()
        refused.update(current_refused)
        for group in sorted(admitted):
            # Revalidate births immediately before signalling; never a saved PID alone.
            current, rejected = self.admitted_groups()
            refused.update(rejected)
            if group in current:
                if time.monotonic() + 30 >= drain_deadline:
                    refused[group] = 'Owned process drain reached its infrastructure margin'
                    continue
                receipts.append(interruption.stop_owned_process_group(Group(group), grace_seconds=10,
                    kill_wait_seconds=5, sleep_fn=sleep))
        remaining, rejected = self.admitted_groups()
        refused.update(rejected)
        return {'status': 'OWNED_GROUPS_DRAINED' if not remaining and not refused else 'OWNED_DRAIN_UNVERIFIED',
                'groups': sorted(self.groups), 'known_process_births': self.known,
                'receipts': receipts, 'remaining_groups': sorted(remaining), 'refused_groups': refused,
                'off_group_simulator_agents': 'NOT_INDEPENDENTLY_VERIFIED'}


def supervised(root, argv, log, receipt, deadline, interruption, *, environment=None):
    """The outer infrastructure bound never replaces a child's original timeout."""
    require(time.monotonic() < deadline, 'Infrastructure deadline has already expired')
    require(not log.exists() and not log.is_symlink() and not receipt.exists() and not receipt.is_symlink(),
            'Never replace an existing command or receipt')
    log.parent.mkdir(parents=True, exist_ok=True)
    result = {'command': argv, 'started_at': utc_now(), 'status': 'STARTED_NOT_ACCEPTED',
              'original_child_deadlines_changed': False, 'native_acceptance_inferred': False}
    process = tracker = None
    caught = None
    try:
        with log.open('x') as stream:
            process = subprocess.Popen(argv, cwd=root, env=environment, stdout=stream,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            result['owned_child_pid'] = process.pid
            tracker = OwnedGroups(process)
            while process.poll() is None:
                tracker.refresh()
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    result['status'] = 'INFRASTRUCTURE_BUDGET_EXHAUSTED'
                    break
                try:
                    process.wait(timeout=min(1, remaining))
                except subprocess.TimeoutExpired:
                    pass
            if result['status'] == 'STARTED_NOT_ACCEPTED':
                result['status'] = 'ORIGINAL_COMMAND_RETURNED'
            result['returncode_before_cleanup'] = process.poll()
            result['owned_cleanup'] = tracker.drain(interruption)
            result['returncode_after_cleanup'] = process.poll()
    except BaseException as error:
        caught = error
        result['status'] = 'INFRASTRUCTURE_INTERRUPTED'
        result['error_type'] = type(error).__name__
        if tracker is not None:
            result['owned_cleanup'] = tracker.drain(interruption)
        elif process is not None:
            # The directly created new session is still known even if ps failed.
            result['owned_cleanup'] = {'status': 'OWNED_DRAIN_UNVERIFIED', 'root_group':
                interruption.stop_owned_process_group(process, grace_seconds=120, kill_wait_seconds=10)}
    finally:
        result['finished_at'] = utc_now()
        if log.is_file(): result['log'] = record(log)
        write_new(receipt, result)
    if caught is not None:
        raise caught
    require(result.get('owned_cleanup', {}).get('status') == 'OWNED_GROUPS_DRAINED',
            'Original child groups did not close; retention must not claim a stable closure')
    return result


def oracle_inputs(root, core):
    manifest = committed(root, CORE_MANIFEST)
    require(manifest['sha256'] == CORE_MANIFEST_SHA256, 'Original canonical Core manifest changed')
    helper = runpy.run_path(str(root / 'Scripts/CI/reader-v40-natural-inspector-catalog.py'))
    files = helper['qualified_core_sources'](core, root / CORE_DIR, root / CORE_MANIFEST)
    return {path.relative_to(root).as_posix(): committed(root, path.relative_to(root).as_posix()) for path in files}


def frozen_inputs(root):
    profile = committed(root, UI_INPUTS)
    core = runpy.run_path(str(root / UI_DRIVER))['load_core']()
    context = core.source_context(require_frozen=True)
    oracle = oracle_inputs(root, core)
    additions = set(REQUIRED_PROFILE_INPUTS)
    require(additions <= set(context['execution_inputs']), 'Frozen UI profile omits a current execution input')
    for name in additions:
        require(context['execution_inputs'][name] == committed(root, name), 'Frozen current input bytes differ')
    routes = runpy.run_path(str(root / 'Scripts/CI/original_editor_sdk_routes.py'))['load'](root)
    require(routes.get('transport_kind') == 'github-actions-private-release-assets',
            'Complete genuine private hosted SDK routes are required')
    require('--final-product-source' in (root / INSTALLER).read_text(), 'Original source-route repair is not integrated')
    return {'committed_ui_profile': profile, 'original_frozen_ui_source': context, 'original_sdk_routes': routes,
            'canonical_inspector_sources': oracle, 'new_final_profile_generated': False}


def prepare(root, context, run, jobs, budget, interruption):
    directory = root / OUT
    require(not directory.exists() and not directory.is_symlink(), 'The current job evidence directory must be fresh')
    for name in ('build/DerivedData', 'build/hq-stage2', 'build/artifacts/reader-full-v40-ui-observation'):
        require(not (root / name).exists() and not (root / name).is_symlink(), 'Prior native output cannot be reused')
    require(not list((root / 'build/artifacts').glob('native-v40-integrated-*')), 'Prior installer output cannot be borrowed')
    directory.mkdir(parents=True)
    write_new(directory / 'CONTEXT.json', {'context': context, 'observed_run': run, 'observed_jobs': jobs})
    result = {'status': 'PREPARE_FAILED_NO_NATIVE_EXECUTION', 'context': context,
              'native_executed': False, 'full_v40_ui_acceptance': False}
    try:
        result['source'] = frozen_inputs(root)
        require(committed(root, OWNER_APPROVAL)['sha256'] == OWNER_APPROVAL_SHA256,
                'Original immutable owner approval wrapper changed')
        owner_dir = directory / 'owner-approval'
        require(not owner_dir.exists() and not owner_dir.is_symlink(), 'Never replace original owner evidence')
        owner_command = [sys.executable, '-I', OWNER_APPROVAL, '--repo', str(root),
                         '--expected-sha', context['source_sha'], '--repository', REPOSITORY,
                         '--out-dir', str(owner_dir)]
        owner = supervised(root, owner_command, directory / 'owner-approval.log',
                           directory / 'owner-approval-command.json',
                           min(time.monotonic() + 900, budget.deadline - RETENTION_SECONDS - FINAL_MARGIN_SECONDS),
                           interruption)
        require(owner['status'] == 'ORIGINAL_COMMAND_RETURNED' and owner['returncode_before_cleanup'] == 0,
                'Original owner verification did not complete successfully')
        gate_path = owner_dir / 'owner-approval-gate.json'
        gate = json.loads(gate_path.read_bytes())
        report_path = owner_dir / 'boundary-guard-report.json'
        require(gate.get('status') == 'OWNER_APPROVAL_VERIFIED'
                and gate.get('candidate_sha') == context['source_sha']
                and gate.get('repository') == REPOSITORY
                and gate.get('boundary_report_sha256') == record(report_path)['sha256'],
                'Original actual-H owner gate differs')
        result['original_owner_approval'] = {'gate': record(gate_path), 'boundary_report': record(report_path)}
        result['status'] = 'FROZEN_INPUTS_ADMITTED_NO_NATIVE_EXECUTION'
        config = json.loads((root / 'Scripts/CI/hq-stage2-focused-apple.inputs.json').read_bytes())
        rebuild = config.get('rebuild_zayit_framework', False)
        require(type(rebuild) is bool, 'Zayit rebuild selection is not a source-pinned boolean')
        if os.environ.get('GITHUB_OUTPUT'):
            with open(os.environ['GITHUB_OUTPUT'], 'a') as stream:
                stream.write('rebuild_zayit=' + str(rebuild).lower() + '\n')
        return result
    except BaseException as error:
        result['status'] = 'PREPARE_FAILED_NO_NATIVE_EXECUTION'
        result['error_type'] = type(error).__name__
        raise
    finally:
        write_new(directory / 'PREPARE.json', result)


def phase_space(root, phase, context):
    reserved = context['reserved_other_bytes'] + RETENTION_DISK_BYTES
    work = INSTALL_WORK_BYTES + OS_MARGIN_BYTES if phase == 'install' else UI_WORK_BYTES
    free = shutil.disk_usage(root).free
    return {'phase': phase, 'free_bytes': free, 'required_bytes': work + reserved,
            'original_work_and_os_floor_bytes': work, 'external_reservation_bytes': context['reserved_other_bytes'],
            'private_retention_workspace_bytes': RETENTION_DISK_BYTES, 'admitted': free >= work + reserved}


def installer_result(root, before, source):
    after = set((root / 'build/artifacts').glob('native-v40-integrated-*/RESULT.json'))
    fresh = after - before
    require(len(fresh) == 1, 'Exactly one new original installer receipt is required')
    path = fresh.pop()
    proof = record(path)
    value = json.loads(path.read_bytes())
    require(value.get('status') == 'ORIGINAL_INTEGRATED_V40_NATIVE_PASS'
            and value.get('checkout_sha') == source and value.get('output') == str(path.parent)
            and value.get('owned_simulator_cleanup') == 'SHUTDOWN_RETAINED_FOR_ADDITIONAL_ACCEPTANCE'
            and value.get('native_exit') == value.get('evidence_admission_exit') == 0,
            'Original same-source installer did not pass with a retained owned simulator')
    udid = value.get('created_owned_simulator')
    require(type(udid) is str and str(uuid.UUID(udid)).upper() == udid, 'Original owned UDID is invalid')
    return path, udid, proof


def run_phases(root, context, budget, interruption):
    directory = root / OUT
    prior = json.loads((directory / 'PREPARE.json').read_bytes())
    require(prior.get('status') == 'FROZEN_INPUTS_ADMITTED_NO_NATIVE_EXECUTION'
            and prior.get('context') == context and prior.get('source') == frozen_inputs(root),
            'Frozen source or actual job changed after preparation')
    require(prior.get('original_owner_approval') == {
                'gate': record(directory / 'owner-approval/owner-approval-gate.json'),
                'boundary_report': record(directory / 'owner-approval/boundary-guard-report.json')},
            'Original owner verification receipts changed after preparation')
    result = {'status': 'ORCHESTRATION_INCOMPLETE', 'context': context, 'phases': [],
              'full_native116_acceptance': False, 'full_release114_acceptance': False,
              'full_performance_acceptance': False, 'physical_ipad_acceptance': False,
              'original_receipts_modified': False, 'full_v40_ui_acceptance': False,
              'simulator_state_will_not_survive_ephemeral_runner': True}
    install_path = udid = install_proof = None
    before = set((root / 'build/artifacts').glob('native-v40-integrated-*/RESULT.json'))
    try:
        for phase in ('build', 'install', 'ui'):
            decision = budget.decision(phase)
            write_new(directory / (phase + '-budget.json'), decision)
            if not decision['admitted']:
                result.update(status='INFRASTRUCTURE_BUDGET_EXHAUSTED', refused_phase=phase)
                result['phases'].append({'phase': phase, 'status': 'NOT_STARTED_BUDGET_REFUSAL', 'budget': decision})
                return result
            if phase != 'build':
                space = phase_space(root, phase, context)
                write_new(directory / (phase + '-space.json'), space)
                if not space['admitted']:
                    result.update(status='INFRASTRUCTURE_CAPACITY_REFUSAL', refused_phase=phase)
                    result['phases'].append({'phase': phase, 'status': 'NOT_STARTED_CAPACITY_REFUSAL', 'space': space})
                    return result
            if phase == 'build':
                argv = [sys.executable, 'Scripts/CI/hq-stage2-focused-apple.py', '--build-for-testing',
                        '--derived-data', 'build/DerivedData', '--original-editor-routes',
                        '--simulator-data-profile', 'production']
            elif phase == 'install':
                argv = [sys.executable, INSTALLER, '--expected-sha', context['source_sha'],
                        '--reserved-other-bytes', str(context['reserved_other_bytes'] + RETENTION_DISK_BYTES),
                        '--os-margin-bytes', str(OS_MARGIN_BYTES), '--final-product-source']
            else:
                require(record(install_path) == install_proof, 'Original installer receipt changed before UI')
                argv = [sys.executable, UI_DRIVER, 'execute', '--owned-simulator', udid,
                        '--installation-result', str(install_path), '--inspector-core-source', str(root / CORE_DIR)]
            observed = supervised(root, argv, directory / (phase + '.log'), directory / (phase + '-command.json'),
                                  min(time.monotonic() + PHASE_SECONDS[phase],
                                      budget.deadline - RETENTION_SECONDS - FINAL_MARGIN_SECONDS), interruption)
            result['phases'].append({'phase': phase, **observed})
            if observed['status'] != 'ORIGINAL_COMMAND_RETURNED':
                result['status'] = observed['status']
                return result
            if observed['returncode_before_cleanup'] != 0:
                result.update(status='ORIGINAL_COMMAND_NONZERO', stopped_phase=phase)
                return result
            if phase == 'build':
                build = json.loads((root / 'build/hq-stage2/result.json').read_bytes())
                require(build.get('status') == 'SIMULATOR_BUILD_FOR_REAL_UI_PASS'
                        and build.get('checkout_sha') == context['source_sha'], 'No same-source original app/UI build')
                result['original_build'] = record(root / 'build/hq-stage2/result.json')
                # The original later verifiers re-observe these files. Keep
                # their genuine compiler-time bytes through the existing helper.
                runpy.run_path(str(root / 'Scripts/CI/run-current-miniapps-native.py'))[
                    'preserve_original_build_audits'](root, directory)
            elif phase == 'install':
                install_path, udid, install_proof = installer_result(root, before, context['source_sha'])
                result['original_installation'] = {'path': str(install_path), **install_proof, 'owned_simulator': udid}
            else:
                ui_dir = root / 'build/artifacts/reader-full-v40-ui-observation'
                ui = json.loads((ui_dir / 'result.json').read_bytes())
                gate = json.loads((ui_dir / 'v40-natural-inspector-final-gate.json').read_bytes())
                require(ui.get('status') == 'ORIGINAL_UI_OBSERVATIONS_COMPLETE_METRICS_REVIEW_REQUIRED'
                        and ui.get('source', {}).get('checkout_sha') == context['source_sha']
                        and ui.get('reused_external_owned_simulator') == udid and gate.get('status') == 'MET',
                        'Original retained UI and complete natural Inspector gate did not pass')
                require(record(install_path) == install_proof, 'Original installer receipt changed during UI')
                result['original_ui'] = record(ui_dir / 'result.json')
                result['original_natural_gate'] = record(ui_dir / 'v40-natural-inspector-final-gate.json')
                result.update(status='ORIGINAL_INSTALL_AND_UI_COMPLETE_PRIVATE_RETENTION_REQUIRED',
                              full_v40_ui_acceptance=True)
        return result
    except BaseException as error:
        result.update(status='ORCHESTRATION_ERROR_OR_INTERRUPTION', error_type=type(error).__name__)
        raise
    finally:
        result['finished_at'] = utc_now()
        write_new(directory / 'RESULT.json', result)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('phase', choices=('prepare', 'execute', 'retain'))
    args = parser.parse_args()
    context, run, jobs, event, transport, api = authenticated(ROOT, os.environ)
    budget = Budget(context)
    interruption = load_module(ROOT, INTERRUPTION, 'full_v40_original_interruption', INTERRUPTION_SHA256)
    controller = interruption.InterruptController().install()
    try:
        if args.phase == 'prepare':
            prepare(ROOT, context, run, jobs, budget, interruption)
            return 0
        if args.phase == 'execute':
            result = run_phases(ROOT, context, budget, interruption)
            return 0 if result['status'] == 'ORIGINAL_INSTALL_AND_UI_COMPLETE_PRIVATE_RETENTION_REQUIRED' else 1
        # Retention logs are outside the archived roots, so the archive cannot
        # include a log that its own upload process is still modifying.
        directory = ROOT / SUPERVISOR_OUT
        directory.mkdir(parents=True, exist_ok=False)
        observed = supervised(ROOT, [sys.executable, RETAINER], directory / 'retention.log',
                              directory / 'retention-command.json', budget.deadline - FINAL_MARGIN_SECONDS,
                              interruption)
        return 0 if observed['status'] == 'ORIGINAL_COMMAND_RETURNED' and observed['returncode_before_cleanup'] == 0 else 1
    finally:
        controller.restore()


if __name__ == '__main__':
    raise SystemExit(main())
