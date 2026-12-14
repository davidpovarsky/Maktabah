"""Finite Mac2 wrapper for one unchanged original MiniApps44 acceptance run.

Preparation status: PREPARED_NOT_ENTERED. The execution owner must supply the
finite RAM/NEW forecast; no numeric capacity default is inferred from35/45.
The real source Git snapshot and frozen root owner/resource join must already
exist. This file neither materializes a checkout nor reserves an allocation.
The original Apple gate, BASE d7c and600/30/150/90s commands are unchanged.
"""
from pathlib import Path
import argparse
import datetime
import fcntl
import hashlib
import json
import math
import os
import re
import signal
import stat
import subprocess
import sys
import time
import traceback

ROOT = Path('/Users/m1/builds/otz-reader-menu-source-maya-v5-7f1757a3-attempt04')
SOURCE = ROOT / 'source'
OUTPUT = ROOT / 'original44'
EVIDENCE = ROOT / 'controller44'
OWNER = 'agent-65bbc5d07ae5449bb53d47a1fcb97f7a'
UPSTREAM_COMMIT = 'a5e9336e0a8aba0e91b746de97ce5ae281b0fb9d'
BASELINE_COMMIT = 'd7c032f6000baca5e8e10e43968d4dca222bd231'
BASELINE_BLOB = '57770e2735417b85a3f59ad078d736706bc2dd4f'
BASELINE_SHA256 = 'a7c5969a9e601861f4e1cf2696eb74d553031fc9b617c307ca4c03683bf5695e'
ARCHIVE_SHA256 = '05fc8ff79080a60da843c16532b71378a705b05cd2dba434cb9f31ba9f5f7ee0'
SNAPSHOT_RECEIPT_SHA256 = 'eef2268570fcd3f857584a92f677c71a3d4497848f75dbd92a163ce3c2079bef'
SNAPSHOT_HEAD = 'bcd4aab22e4efd7c72829311deaf4b6671fc3e34'
SNAPSHOT_TREE = '19056684c1adfc85b4c4cf780668a6e010f9dfb7'
INPUTS_SHA256 = 'a45223ea60a3e6d8e09f5940d26effaf3378a629fd381173abe8d236f56f26a5'
WRAPPER = 'Source/UI/iOS/Wrappers/iOSIbarotTextView.swift'
RUNNER = 'Tests/HQ/reader-annotation-menu/run_native.py'
ORACLE = 'Tests/HQ/reader-annotation-menu/CASE-ORACLE.json'
GIB = 1024 ** 3
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--source-head', required=True)
parser.add_argument('--input-archive', required=True, type=Path)
parser.add_argument('--input-archive-sha256', required=True)
parser.add_argument('--source-inputs', required=True, type=Path)
parser.add_argument('--source-inputs-sha256', required=True)
parser.add_argument('--forecast-json', required=True, type=Path)
parser.add_argument('--forecast-sha256', required=True)
parser.add_argument('--work-seconds', required=True, type=int)
options = parser.parse_args()

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def command(args, timeout=15):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT, timeout=timeout).strip()

def observe_resources():
    disk = os.statvfs('/System/Volumes/Data')
    memory = int(command(['/usr/sbin/sysctl', '-n', 'hw.memsize']))
    pressure = int(command(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level']))
    raw = command(['/usr/bin/memory_pressure', '-Q'])
    match = re.search(r'System-wide memory free percentage:\s*(\d+)%', raw)
    assert match, 'Original availability measurement missing'
    return {'observed_at': utc(), 'free_disk_bytes': disk.f_bavail * disk.f_frsize,
            'memory_available_bytes': memory * int(match.group(1)) // 100,
            'pressure': pressure, 'memory_report': raw}

def admission():
    current = observe_resources()
    current['required_ram_bytes'] = int(sum(x['ram_gib'] for x in FORECAST.values()) * GIB)
    current['required_disk_bytes'] = int(sum(x['new_gib'] for x in FORECAST.values()) * GIB)
    current['accepted'] = (current['pressure'] < 4 and current['memory_available_bytes'] >= current['required_ram_bytes']
                           and current['free_disk_bytes'] >= current['required_disk_bytes'])
    return current

def process_table():
    raw = command(['/bin/ps', '-axo', 'pid=,ppid=,pgid=,rss=,lstart=,command='])
    result = []
    for line in raw.splitlines():
        parts = line.split(None, 9)
        if len(parts) < 10:
            continue
        result.append({'pid': int(parts[0]), 'ppid': int(parts[1]), 'pgid': int(parts[2]),
                       'rss_bytes': int(parts[3]) * 1024, 'start': ' '.join(parts[4:9]), 'command': parts[9]})
    return result

def owned_group(pgid):
    return [x for x in process_table() if x['pgid'] == pgid]

def retained_bytes():
    return sum(p.stat().st_size for p in ROOT.rglob('*') if p.is_file() and not p.is_symlink())

def terminate_owned_group(pgid, child, known):
    for sig, grace in ((signal.SIGTERM, 10), (signal.SIGKILL, 10)):
        members = owned_group(pgid)
        if not members:
            break
        known_member = any((row['pid'], row['start']) in known for row in members)
        live_original_leader = child.poll() is None and any(
            row['pid'] == child.pid and row['ppid'] == os.getpid() for row in members)
        if not known_member and not live_original_leader:
            raise RuntimeError('Unproved process-group identity; refusing to signal an unknown group')
        os.killpg(pgid, sig)
        end = time.monotonic() + grace
        while time.monotonic() < end:
            child.poll()
            if not owned_group(pgid):
                break
            time.sleep(.1)
    child.wait(timeout=10)
    return owned_group(pgid)

def frozen_json(path, expected_sha):
    assert re.fullmatch(r'[0-9a-f]{64}', expected_sha)
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == expected_sha, str(path)
    value = json.loads(raw)
    assert isinstance(value, dict)
    return raw, value

def join_is_current():
    reviewed = datetime.datetime.fromisoformat(OWNER_JOIN['reviewed_at'].replace('Z', '+00:00'))
    assert reviewed.tzinfo is not None
    age = (datetime.datetime.now(datetime.timezone.utc) - reviewed).total_seconds()
    return 0 <= age <= 3600

def observed_descendants(pgid, known):
    # Keep positive PID/birth witnesses even if an owned descendant creates a
    # different group or gets reparented. This never grants signalling authority
    # over another group; the original group's safe cleanup remains unchanged.
    rows = process_table()
    owned = {row['pid']: row for row in rows
             if row['pgid'] == pgid or (row['pid'], row['start']) in known}
    while True:
        added = [row for row in rows if row['pid'] not in owned and row['ppid'] in owned]
        if not added:
            return list(owned.values())
        owned.update((row['pid'], row) for row in added)

def verify_source():
    actual_head = command(['/usr/bin/git', '--no-optional-locks', '-C', str(SOURCE), 'rev-parse', 'HEAD'], timeout=90)
    assert actual_head == options.source_head, 'Actual input-snapshot HEAD changed'
    assert command(['/usr/bin/git', '--no-optional-locks', '-C', str(SOURCE), 'status', '--porcelain', '--untracked-files=all'], timeout=90) == ''
    for relative, item in INPUTS.items():
        path = SOURCE / relative
        assert SOURCE.resolve() in path.resolve().parents and path.is_file() and not path.is_symlink(), relative
        raw = path.read_bytes()
        assert len(raw) == item['bytes'] and hashlib.sha256(raw).hexdigest() == item['sha256'], relative
        assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == item['git_blob'], relative
        expected_executable = item['mode'] == '100755'
        assert item['mode'] in ('100644', '100755')
        assert bool(stat.S_IMODE(path.stat().st_mode) & 0o111) == expected_executable, relative
    baseline = subprocess.check_output(['/usr/bin/git', '--no-optional-locks', '-C', str(SOURCE),
        'show', BASELINE_COMMIT + ':' + WRAPPER], timeout=90)
    assert hashlib.sha256(baseline).hexdigest() == BASELINE_SHA256
    assert hashlib.sha1(b'blob ' + str(len(baseline)).encode() + b'\0' + baseline).hexdigest() == BASELINE_BLOB
    return {'actual_input_snapshot_head': actual_head, 'input_file_count': len(INPUTS),
            'source_inputs_sha256': INPUTS_SHA256, 'source_unchanged': True,
            'baseline_commit': BASELINE_COMMIT, 'baseline_wrapper_blob': BASELINE_BLOB}

assert sys.platform == 'darwin', 'The unchanged original runner requires Apple SDKs'
assert os.getuid() == 501 and os.geteuid() == 501, 'Use original normal m1 user'
assert command(['/bin/hostname']) == 'b9c3396a-d75c-4700-870e-9cb7387c97ae', 'This preparation is scoped to the verified current Mac2 route'
assert re.fullmatch(r'[0-9a-f]{40}', options.source_head), 'Supply the actual new Git input-snapshot HEAD'
assert options.source_head == SNAPSHOT_HEAD
assert options.source_head != UPSTREAM_COMMIT, 'Do not label a derived157-file snapshot as the full application commit'
assert options.input_archive_sha256 == ARCHIVE_SHA256 and sha(options.input_archive) == ARCHIVE_SHA256
assert options.source_inputs_sha256 == INPUTS_SHA256
inputs_raw, INPUTS = frozen_json(options.source_inputs, options.source_inputs_sha256)
assert len(INPUTS) == 157 and sum(item['bytes'] for item in INPUTS.values()) == 2054374
forecast_raw, packet = frozen_json(options.forecast_json, options.forecast_sha256)
assert packet['owner'] == OWNER and packet['hostname'] == 'b9c3396a-d75c-4700-870e-9cb7387c97ae'
assert packet['source_root'] == str(SOURCE) and packet['source_head'] == options.source_head
FORECAST = packet['forecast']
RETURNS = packet['returns']
OWNER_JOIN = packet['owner_join']
assert isinstance(FORECAST, dict) and len(FORECAST) > 1 and isinstance(RETURNS, dict)
assert OWNER_JOIN['reviewer'] == OWNER and isinstance(OWNER_JOIN['reference'], str) and OWNER_JOIN['reference'].strip()
for name, item in FORECAST.items():
    assert isinstance(name, str) and name.strip() and isinstance(item, dict)
    for field in ('ram_gib', 'new_gib'):
        assert type(item[field]) in (int, float) and math.isfinite(item[field]) and item[field] >= 0
    assert isinstance(item['reference'], str) and item['reference'].strip(), name
assert FORECAST['own']['ram_gib'] > 0 and FORECAST['own']['new_gib'] > 0
OWN_RAM_BYTES = int(FORECAST['own']['ram_gib'] * GIB)
OWN_NEW_BYTES = int(FORECAST['own']['new_gib'] * GIB)
assert packet['work_seconds'] == options.work_seconds
# Preserve room for the complete original600+30+150 command sequence; the
# root-approved finite envelope must also cover original preparation metadata.
assert 780 < options.work_seconds, 'Explicit finite work envelope must cover the complete original command sequence'
assert join_is_current(), 'Current original owner join required'
assert SOURCE.is_dir() and not SOURCE.is_symlink() and (SOURCE / '.git').is_dir() and not (SOURCE / '.git').is_symlink(), 'Root must materialize a real isolated Git snapshot first'
snapshot_raw, snapshot = frozen_json(ROOT / 'INPUT-SNAPSHOT.json', SNAPSHOT_RECEIPT_SHA256)
assert snapshot['owner'] == OWNER and snapshot['kind'] == 'GENUINE_DERIVED_ACCEPTANCE_INPUT_SNAPSHOT'
assert snapshot['actual_head'] == SNAPSHOT_HEAD and snapshot['actual_tree'] == SNAPSHOT_TREE
assert snapshot['upstream_provenance_commit'] == UPSTREAM_COMMIT and snapshot['upstream_head_claimed'] is False
assert snapshot['source_files'] == 157 and snapshot['source_bytes'] == 2054374 and snapshot['all_inputs_exact'] is True
assert snapshot['source_inputs_sha256'] == INPUTS_SHA256 and snapshot['git_status_clean'] is True
assert snapshot['baseline_commit'] == BASELINE_COMMIT and snapshot['baseline_blob'] == BASELINE_BLOB
assert snapshot['baseline_git_show_verified'] is True and snapshot['baseline_git_path_objects'] == 7
assert not OUTPUT.exists() and not EVIDENCE.exists(), 'Preserve every prior acceptance attempt'
preflight = admission()
print(json.dumps({'stage': 'admission', 'result': preflight, 'forecast_sha256': options.forecast_sha256,
                  'owner_join': OWNER_JOIN, 'accepted_returns': RETURNS,
                  'actual_input_snapshot_head': options.source_head}), flush=True)
if not preflight['accepted']:
    raise SystemExit('Fresh complete original resource join refused; no runner/compiler dispatch')

lock = (ROOT / 'component44.lock').open('a+')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
EVIDENCE.mkdir(exist_ok=False)
(EVIDENCE / 'controller.py').write_bytes(Path(__file__).read_bytes())
(EVIDENCE / 'FORECAST.json').write_bytes(forecast_raw)
(EVIDENCE / 'SOURCE-INPUTS.json').write_bytes(inputs_raw)
(EVIDENCE / 'INPUT-SNAPSHOT.json').write_bytes(snapshot_raw)
state = {'owner': OWNER, 'started_at': utc(), 'controller_pid': os.getpid(),
         'scope': 'ORIGINAL_MINIAPPS44_FOUNDATION_COMPONENT_WITH_ORIGINAL_HEADLESS_PORTS',
         'source_kind': 'DERIVED_INPUT_SNAPSHOT_NOT_FULL_APP_CHECKOUT',
         'actual_input_snapshot_head': options.source_head, 'upstream_source_commit': UPSTREAM_COMMIT,
         'baseline_commit': BASELINE_COMMIT, 'archive_sha256': ARCHIVE_SHA256,
         'source_inputs_sha256': INPUTS_SHA256, 'forecast': FORECAST, 'accepted_returns': RETURNS,
         'snapshot_receipt_sha256': SNAPSHOT_RECEIPT_SHA256,
         'owner_join': OWNER_JOIN, 'forecast_sha256': options.forecast_sha256, 'admission': preflight,
         'work_seconds': options.work_seconds, 'original_timeouts_seconds': {'compile': 600, 'binary_path': 30, 'cases': 150, 'git': 90},
         'runs': [], 'status': 'RUNNING', 'app_build_pass': False, 'native_pass': False,
         'physical_device_pass': False, 'testflight_pass': False}

def save():
    temporary = EVIDENCE / 'RESULT.pending.json'
    temporary.write_text(json.dumps(state, ensure_ascii=False, indent=2) + '\n')
    os.replace(temporary, EVIDENCE / 'RESULT.json')

save()
env = os.environ.copy()
env['DEVELOPER_DIR'] = '/Applications/Xcode.app/Contents/Developer'
env['PYTHONDONTWRITEBYTECODE'] = '1'
env['TMPDIR'] = str(EVIDENCE / 'tmp')
Path(env['TMPDIR']).mkdir()
env['CLANG_MODULE_CACHE_PATH'] = str(EVIDENCE / 'clang-module-cache')
deadline = time.monotonic() + options.work_seconds
peak = 0
peak_new = 0
try:
    state['source_before'] = verify_source()
    oracle = json.loads((SOURCE / ORACLE).read_text())
    expected = oracle['cases']
    assert len(expected) == len(set(expected)) == 44
    assert oracle['baseline_source_commit'] == BASELINE_COMMIT and oracle['baseline_wrapper_git_blob'] == BASELINE_BLOB
    assert oracle['candidate_all_pass'] is True and oracle['baseline_failures_must_match_exactly'] is True
    assert oracle['expected_baseline_fail'] == ['miniapps_replaced_reader_same_bytes_refused', 'miniapps_parent_aba_refused']
    assert oracle['expected_baseline_pass'] == [name for name in expected if name not in oracle['expected_baseline_fail']]
    assert len(oracle['expected_baseline_pass']) == 42
    current = admission()
    assert current['accepted'] and join_is_current(), 'Original entry resource/owner join refused'
    peak_new = retained_bytes()
    state['retained_inputs_evidence_before_dispatch_bytes'] = peak_new
    assert peak_new <= OWN_NEW_BYTES, 'Approved NEW envelope does not cover the existing owned inputs/evidence'
    args = ['/usr/bin/python3', str(SOURCE / RUNNER), '--output', str(OUTPUT)]
    rec = {'phase': 'original_runner_baseline_and_candidate', 'started_at': utc(), 'command': args,
           'admission': current, 'expected': expected, 'observed_children': [],
           'peak_group_rss_bytes': 0, 'spawned': False, 'group_return_proved': False, 'finalizer_errors': []}
    state['runs'].append(rec)
    with (EVIDENCE / 'original-driver.log').open('wb') as log:
        child = None
        known = {}
        next_resource_sample = 0
        try:
            child = subprocess.Popen(args, cwd=SOURCE, stdin=subprocess.DEVNULL, stdout=log,
                                     stderr=subprocess.STDOUT, env=env, start_new_session=True)
            rec.update(spawned=True, pid=child.pid, pgid=child.pid)
            save()
            while child.poll() is None:
                processes = observed_descendants(child.pid, known)
                for proc in processes:
                    known[(proc['pid'], proc['start'])] = proc
                rss = sum(proc['rss_bytes'] for proc in processes)
                peak = max(peak, rss)
                rec['peak_group_rss_bytes'] = max(rec['peak_group_rss_bytes'], rss)
                if rss > OWN_RAM_BYTES:
                    raise RuntimeError('Owned process descendants exceeded the approved RAM forecast')
                if time.monotonic() >= next_resource_sample:
                    peak_new = max(peak_new, retained_bytes())
                    if peak_new > OWN_NEW_BYTES:
                        raise RuntimeError('Owned retained inputs/build/evidence exceeded the approved NEW envelope')
                    if int(command(['/usr/sbin/sysctl', '-n', 'kern.memorystatus_vm_pressure_level'])) >= 4:
                        raise RuntimeError('Original memory-pressure gate no longer admits this phase')
                    if not join_is_current():
                        raise RuntimeError('Owner-join reporting window elapsed during this phase')
                    next_resource_sample = time.monotonic() + 1
                if time.monotonic() >= deadline:
                    raise RuntimeError('Approved finite work deadline reached')
                time.sleep(.2)
            rec['exit_code'] = child.wait()
        finally:
            if child is not None:
                try:
                    rec['remaining_group'] = terminate_owned_group(child.pid, child, known)
                    rec['reaped_exit_code'] = child.wait(timeout=10)
                    rec['remaining_known_children'] = [row for row in process_table() if (row['pid'], row['start']) in known]
                    rec['group_return_proved'] = rec['remaining_group'] == [] and rec['remaining_known_children'] == []
                    if rec['remaining_known_children']:
                        rec['finalizer_errors'].append('Known owned descendant remains; no foreign-group signal or resource return claimed')
                except BaseException as closure_error:
                    rec['group_return_proved'] = False
                    rec['finalizer_errors'].append(repr(closure_error))
            rec['observed_children'] = list(known.values())
            rec['observed_pgids'] = sorted({row['pgid'] for row in known.values()})
            rec['finished_at'] = utc()
            save()
    assert rec['group_return_proved'] is True, 'Owned group and known descendants not explicitly proved closed'
    result_path = OUTPUT / 'RESULT.json'
    result = json.loads(result_path.read_text())
    rec['result_path'] = str(result_path)
    rec['result_sha256'] = sha(result_path)
    rec['original_status'] = result.get('status')
    rec['original_error'] = result.get('error')
    rec['original_commands'] = result.get('commands')
    save()
    assert rec['exit_code'] == 0 and result['status'] == 'PASS_ORIGINAL_MENU_SOURCE_OWNERSHIP_COMPONENT'
    assert result['source_commit'] == options.source_head and result['source_unchanged'] is True
    expected_inputs = {path: {'bytes': item['bytes'], 'sha256': item['sha256']} for path, item in INPUTS.items()}
    assert result['source_inputs'] == result['source_after'] == expected_inputs
    assert result['baseline_source_commit'] == BASELINE_COMMIT and result['baseline_wrapper'] == WRAPPER
    assert result['original_accepted_cases_replayed'] == 40
    assert result['shells']['baseline']['wrapper_sha256'] == BASELINE_SHA256
    assert result['shells']['candidate']['wrapper_sha256'] == INPUTS[WRAPPER]['sha256']
    rows = result['cases']
    assert len(rows) == 88
    for phase in ('baseline', 'candidate'):
        selected = [row for row in rows if row['phase'] == phase]
        assert [row['name'] for row in selected] == expected
        passed = [row['name'] for row in selected if row['status'] == 'PASS']
        failed = [row['name'] for row in selected if row['status'] != 'PASS']
        if phase == 'baseline':
            assert passed == oracle['expected_baseline_pass'] and failed == oracle['expected_baseline_fail']
        else:
            assert passed == expected and failed == []
    rec['qualification'] = 'PASS_ORIGINAL_42_2_TO_44_SOURCE_COMPONENT'
    state['status'] = 'PASS_ORIGINAL_MINIAPPS44_COMPONENT'
except BaseException as error:
    state['status'] = 'FAILED'
    state['error'] = repr(error)
    state['traceback'] = traceback.format_exc()
finally:
    state['finished_at'] = utc()
    state['finalizer_errors'] = []
    try:
        state['source_after'] = verify_source()
    except BaseException as final_error:
        state['finalizer_errors'].append('source_after: ' + repr(final_error))
    try:
        state['resource_after'] = observe_resources()
    except BaseException as final_error:
        state['finalizer_errors'].append('resource_after: ' + repr(final_error))
    state['peak_owned_descendant_rss_bytes'] = peak
    try:
        state['retained_inputs_build_evidence_bytes'] = retained_bytes()
        state['peak_retained_inputs_build_evidence_bytes'] = max(peak_new, state['retained_inputs_build_evidence_bytes'])
        if state['peak_retained_inputs_build_evidence_bytes'] > OWN_NEW_BYTES:
            state['finalizer_errors'].append('Final retained inputs/build/evidence exceed the approved NEW envelope')
    except BaseException as final_error:
        state['finalizer_errors'].append('retained_bytes: ' + repr(final_error))
    spawned_runs = [r for r in state['runs'] if r.get('spawned') is True]
    state['physical_process_return'] = all(r.get('group_return_proved') is True for r in spawned_runs)
    state['root_controller_closure_pending'] = True
    state['remaining_forecast_ram_bytes'] = OWN_RAM_BYTES
    state['remaining_forecast_new_bytes'] = OWN_NEW_BYTES
    if state['finalizer_errors'] or not state['physical_process_return']:
        state['status'] = 'FAILED'
    try:
        save()
    finally:
        fcntl.flock(lock, fcntl.LOCK_UN)
        lock.close()
print(json.dumps({'status': state['status'], 'result': str(EVIDENCE / 'RESULT.json'),
                  'sha256': sha(EVIDENCE / 'RESULT.json'), 'original_output': str(OUTPUT),
                  'actual_input_snapshot_head': options.source_head,
                  'physical_process_return': state['physical_process_return'],
                  'root_controller_closure_pending': True}), flush=True)
raise SystemExit(0 if state['status'] == 'PASS_ORIGINAL_MINIAPPS44_COMPONENT' else 1)
