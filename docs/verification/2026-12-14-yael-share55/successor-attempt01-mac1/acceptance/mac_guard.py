"""Finite source-component carrier. Only authenticated descendants are owned."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
from entry import capacity as joined_capacity, unknown_compilers
from process_custody import ProcessCustody, snapshot, require_phase_custody

root = Path(sys.argv[1]).resolve()
admission = json.loads((root / 'ADMISSION.json').read_text())
assert admission['agent_id'] == 'agent-cfb3fbf4cb3d4e55a600079c057abe9e'
assert admission['operator_agent_id'] == 'agent-5825c837e44b4244a90dcd86eebe1b4a'
assert root.name == 'otz-yael-share-v4-d6a5d86b-20261214-attempt01-mac1'
assert os.getuid() == 501
assert admission['controller_identity']['pid'] == os.getpid()
deadline = admission['deadline_epoch']
terminal_reserve = 15
work_deadline = deadline - terminal_reserve
budget_rss = 512 * 2**20
budget_new = 128 * 2**20
receipt_reserve = 2**20
custody = ProcessCustody(admission['controller_identity'])
probes = {}
probe_rss = 0
active = None
result = {'owner': admission['agent_id'], 'operator': admission['operator_agent_id'],
          'entry_utc': admission['entry_utc'], 'controller_pid': os.getpid(),
          'controller_birth': custody.controller['birth'], 'status': 'ENTERED',
          'observed_peak_rss_bytes': 0, 'maximum_new_allocated_bytes': 0, 'samples': 0,
          'terminal_reserve_seconds': terminal_reserve, 'terminal_errors': []}


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def rows():
    global probe_rss
    current, probe = snapshot()
    probe_rss = probe['rss'] if probe else 0
    if probe:
        probes[(probe['pid'], probe['birth'])] = probe
    return current


def sync_phase_groups():
    path = root / 'CARRIER-PHASES.json'
    if not path.exists():
        return None
    value = json.loads(path.read_text())
    for group in value['recorded_groups']:
        if type(group) is not int or group <= 1 or group == custody.controller['pgid']:
            raise RuntimeError('invalid_recorded_phase_group')
        # This is a closure obligation only, never a custody grant.
        custody.groups.add(group)
    return value


def observe(current, refuse_ambiguity=True):
    sync_phase_groups()
    authenticated, ambiguous = custody.observe(current)
    if ambiguous:
        result.setdefault('ownership_ambiguous_phase_groups', []).append({'utc': now(), 'members': ambiguous})
        if refuse_ambiguity:
            raise RuntimeError('ownership_ambiguous_recorded_phase_group; no adoption or signal by PG alone')
    return authenticated, ambiguous


def allocated():
    seen = set()
    total = 0
    for path in [root, *root.rglob('*')]:
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        identity = (info.st_dev, info.st_ino)
        if identity not in seen:
            total += info.st_blocks * 512
            seen.add(identity)
    return total


def budgeted_new():
    return allocated() + admission['entry_transport_allocated_bytes'] + receipt_reserve


def stop_owned():
    # A group with no live birth/ancestry anchor remains an unresolved closure
    # obligation. Never signal that group or adopt its members.
    for sig in [signal.SIGTERM, signal.SIGKILL]:
        if time.time() >= deadline - 3:
            raise RuntimeError('terminal_reserve_exhausted_before_cleanup')
        current, _ = observe(rows(), refuse_ambiguity=False)
        for row in current:
            if row['pid'] == os.getpid():
                continue
            try:
                os.kill(row['pid'], sig)
            except ProcessLookupError:
                pass
        if active:
            try:
                active.wait(timeout=1)
            except subprocess.TimeoutExpired:
                pass


def internal_closure():
    current = rows()
    authenticated, ambiguous = observe(current, refuse_ambiguity=False)
    return {'utc': now(), 'remaining': [r for r in authenticated if r['pid'] != os.getpid()],
            'ambiguous_recorded_group_members': ambiguous,
            'all_recorded_groups_absent': all(r['pgid'] not in custody.groups for r in current)}


try:
    result['capacity'] = joined_capacity(admission['resource_join'])
    initial = rows()
    own, _ = observe(initial)
    unknown = unknown_compilers(initial, admission['resource_join'], {r['pid'] for r in own})
    if unknown:
        raise RuntimeError('unknown_compiler_requires_join:' + json.dumps(unknown))
    if time.time() >= work_deadline:
        raise RuntimeError('whole_deadline_before_entry')
    for name, expected in admission['input_sha256'].items():
        if hashlib.sha256((root / name).read_bytes()).hexdigest() != expected:
            raise RuntimeError('source_mismatch:' + name)
    command = [sys.executable, str(root / 'acceptance/phase_driver.py'), '--swiftc', admission['swiftc'],
               '--sdk', admission['sdk'], '--out', str(root / 'evidence')]
    with (root / 'driver.log').open('x') as log:
        active = subprocess.Popen(command, cwd=root, stdout=log, stderr=subprocess.STDOUT,
                                  start_new_session=True, env={**os.environ, 'TMPDIR': str(root / 'tmp'),
                                  'CLANG_MODULE_CACHE_PATH': str(root / 'evidence/module-cache'),
                                  'PYTHONDONTWRITEBYTECODE': '1'})
        custody.groups.add(active.pid)
        result['driver_pid'] = active.pid
        print(json.dumps({'event': 'ACTUAL_ENTRY', 'controller_pid': os.getpid(), 'driver_pid': active.pid,
                          'utc': now(), 'deadline_epoch': deadline}), flush=True)
        while active.poll() is None:
            current = rows()
            own, _ = observe(current)
            unknown = unknown_compilers(current, admission['resource_join'], {r['pid'] for r in own})
            if unknown:
                raise RuntimeError('new_unknown_compiler:' + json.dumps(unknown))
            rss = sum(r['rss'] for r in own) + probe_rss
            new = budgeted_new()
            result['samples'] += 1
            result['observed_peak_rss_bytes'] = max(result['observed_peak_rss_bytes'], rss)
            result['maximum_new_allocated_bytes'] = max(result['maximum_new_allocated_bytes'], new)
            if rss > budget_rss or new > budget_new:
                raise RuntimeError('owned_resource_budget_exceeded')
            if time.time() >= work_deadline:
                raise RuntimeError('whole_deadline_exceeded')
            time.sleep(0.1)
        result['driver_exit'] = active.returncode
    phase_record = sync_phase_groups()
    own, _ = observe(rows())
    if any(r['pid'] != os.getpid() for r in own):
        raise RuntimeError('owned_descendant_remains_after_driver')
    result['phase_barriers'] = phase_record
    require_phase_custody(phase_record)
    if phase_record['status'] == 'REFUSED_PHASE_CLOSURE':
        raise RuntimeError('missing_or_refused_carrier_phase_closure')
    component_path = root / 'evidence/result.json'
    component = json.loads(component_path.read_text()) if component_path.exists() else {}
    result['component'] = component
    result['status'] = 'COMPONENT_PASS' if active.returncode == 0 and component.get('result') == 'COMPONENT_PASS' else 'COMPONENT_FAILED'
except BaseException as error:
    result['status'] = 'REFUSED_OR_ABORTED'
    result['error'] = str(error)
finally:
    result['component_execution_status'] = result['status']
    try:
        current, _ = observe(rows(), refuse_ambiguity=False)
        if any(r['pid'] != os.getpid() for r in current):
            stop_owned()
        if active and active.poll() is None:
            raise RuntimeError('original_driver_not_reaped')
    except BaseException as error:
        result['terminal_errors'].append(str(error))
        # The original unreaped Popen child still has a stable parent-owned
        # identity even when a process snapshot fails. Stop that child only;
        # descendant/PG closure stays unknown until independently observed.
        if active and active.poll() is None:
            try:
                active.kill()
                active.wait(timeout=1)
            except BaseException as cleanup_error:
                result['terminal_errors'].append('direct_child_cleanup:' + str(cleanup_error))
    result['phase_custody_complete'] = active is None
    if active is not None:
        try:
            phase_record = sync_phase_groups()
            require_phase_custody(phase_record)
            result['phase_barriers'] = phase_record
            result['phase_custody_complete'] = True
        except BaseException as error:
            result['terminal_errors'].append('phase_custody_incomplete:' + str(error))
    for key in ['closure1', 'closure2']:
        try:
            result[key] = internal_closure()
            item = result[key]
            if item['remaining'] or item['ambiguous_recorded_group_members'] or not item['all_recorded_groups_absent']:
                result['terminal_errors'].append(key + '_not_closed')
        except BaseException as error:
            result[key] = {'utc': now(), 'observation_failed': str(error)}
            result['terminal_errors'].append(key + '_observation_failed')
    result['seen_identities'] = list(custody.seen.values())
    result['reaped_observation_identities'] = list(probes.values())
    result['known_process_groups'] = sorted(custody.groups)
    result['final_allocated_bytes'] = allocated()
    result['final_budgeted_new_bytes'] = budgeted_new()
    result['source_input_sha256'] = {name: hashlib.sha256((root / name).read_bytes()).hexdigest()
                                     for name in admission['input_sha256']}
    result['source_unchanged'] = result['source_input_sha256'] == admission['input_sha256']
    result['completed_utc'] = now()
    result['completed_within_whole_budget'] = time.time() <= deadline
    result['rss_monitor_scope'] = '100ms sampled controller/descendants, retained PID births and live-anchored groups; not a continuous maximum'
    if not result['source_unchanged']:
        result['status'] = 'SOURCE_INPUT_CHANGED'
    elif result['terminal_errors']:
        result['status'] = 'TERMINAL_CLOSURE_FAILED'
    elif not result['completed_within_whole_budget']:
        result['status'] = 'WHOLE_DEADLINE_EXCEEDED'
    elif result['final_budgeted_new_bytes'] > budget_new:
        result['status'] = 'OWNED_RESOURCE_BUDGET_EXCEEDED'
    with (root / 'RESULT.json').open('x') as output:
        output.write(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print(json.dumps(result, ensure_ascii=False), flush=True)
    sys.exit(0 if result['status'] == 'COMPONENT_PASS' else 1)
