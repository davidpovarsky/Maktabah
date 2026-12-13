"""GCP-only finite execution of the unchanged original Swift component runners.

Preparation only until root reviews and supplies the frozen runtime and join
receipts. One suite per invocation; independent root closure is still required.
The Swift acquisition root is separate from this controller's 128MiB scope.
"""
from pathlib import Path
import argparse
import ast
import datetime
import fcntl
import hashlib
import json
import math
import os
import re
import signal
import subprocess
import sys
import tarfile
import time
import traceback

ROOT = Path('/mnt/development/projects/otz-maya-v2-6302672b/inspector35-45-linux01')
ARCHIVE = Path('/var/lib/sentinelx/uploads/otz-maya-v2-6302672b-inspector-source.tar.gz')
ARCHIVE_SHA = 'c220e79843d54298f2ab9ff475bd15a29fd26f9d962eb49d39960e8d719cf222'
RECEIPT_SHA = 'c51e1e6b414e3e4ace9cdd0a9622ba188955aff64b2bfa724815d900a6130869'
SESSION_SHA = 'dd9d49a26d98ce2ad3c6d5747ae55891356807de410b9afcd5894b0777b9ec95'
OWNER = 'agent-65fd71f2fada479eba99a2d312831a30'
GIB = 1024 ** 3
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('suite', choices=('inspector', 'note'))
parser.add_argument('--swift-bin', required=True, type=Path)
parser.add_argument('--toolchain-receipt', required=True, type=Path)
parser.add_argument('--toolchain-receipt-sha256', required=True)
parser.add_argument('--toolchain-closure', required=True, type=Path)
parser.add_argument('--toolchain-closure-sha256', required=True)
parser.add_argument('--forecast-json', required=True, type=Path)
parser.add_argument('--forecast-sha256', required=True)
options = parser.parse_args()
SUITE = options.suite

def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def command(args, timeout=15):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT, timeout=timeout).strip()

def frozen_json(path, expected_sha):
    assert re.fullmatch(r'[0-9a-f]{64}', expected_sha), 'A real frozen SHA256 is required'
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == expected_sha, str(path)
    value = json.loads(raw)
    assert isinstance(value, dict), str(path)
    return raw, value

def timestamp(value):
    result = datetime.datetime.fromisoformat(value.replace('Z', '+00:00'))
    assert result.tzinfo is not None, 'Owner join requires an explicit timezone'
    return result

def observe_resources():
    disk = os.statvfs(ROOT.parent)
    raw = Path('/proc/meminfo').read_text()
    match = re.search(r'^MemAvailable:\s*(\d+)\s+kB$', raw, re.M)
    assert match, 'Linux MemAvailable measurement missing'
    return {'observed_at': utc(), 'free_disk_bytes': disk.f_bavail * disk.f_frsize,
            'disk_observation_path': str(ROOT.parent),
            'memory_available_bytes': int(match.group(1)) * 1024,
            'memory_measurement': '/proc/meminfo:MemAvailable', 'memory_report': raw}

def admission(owned_rss_bytes=0):
    assert type(owned_rss_bytes) is int and owned_rss_bytes >= 0
    current = observe_resources()
    current['full_forecast_ram_bytes'] = int(sum(x['ram_gib'] for x in FORECAST.values()) * GIB)
    # MemAvailable already excludes allocated memory. Credit only this live
    # group's measured RSS; every peer's future forecast remains fully charged.
    current['observed_owned_group_rss_bytes'] = owned_rss_bytes
    current['owned_ram_already_allocated_bytes'] = min(GIB, owned_rss_bytes)
    current['required_remaining_own_ram_bytes'] = GIB - current['owned_ram_already_allocated_bytes']
    current['required_ram_bytes'] = current['full_forecast_ram_bytes'] - current['owned_ram_already_allocated_bytes']
    current['required_disk_bytes'] = int(sum(x['new_gib'] for x in FORECAST.values()) * GIB)
    current['owner_join_age_seconds'] = (datetime.datetime.now(datetime.timezone.utc)
                                         - timestamp(OWNER_JOIN['reviewed_at'])).total_seconds()
    current['accepted'] = (0 <= current['owner_join_age_seconds'] <= 3600
                           and current['memory_available_bytes'] >= current['required_ram_bytes']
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

assert sys.platform == 'linux', 'This controller is scoped to GCP Linux'
assert os.getuid() == 999 and os.geteuid() == 999, 'Use the agreed normal GCP UID 999'
assert command(['/bin/hostname']) == 'development-server'
assert sha(ARCHIVE) == ARCHIVE_SHA
assert options.swift_bin.is_absolute(), 'SWIFT_BIN must be an absolute frozen path'
SWIFT_BIN = options.swift_bin.resolve(strict=True)
assert ROOT.resolve() not in (SWIFT_BIN, *SWIFT_BIN.parents), 'Toolchain must remain outside the 128MiB suite root'
assert SWIFT_BIN not in ROOT.resolve().parents, 'Toolchain and suite roots must be disjoint'
for executable in ('swift', 'swiftc'):
    assert (SWIFT_BIN / executable).is_file() and os.access(SWIFT_BIN / executable, os.X_OK), executable
runtime_raw, runtime_receipt = frozen_json(options.toolchain_receipt, options.toolchain_receipt_sha256)
closure_raw, runtime_closure = frozen_json(options.toolchain_closure, options.toolchain_closure_sha256)
assert runtime_receipt['status'] == 'ACQUIRED_VERIFIED_EXTRACTED'
assert runtime_receipt['owner']['agent_id'] == OWNER
assert Path(runtime_receipt['swift_bin']).resolve(strict=True) == SWIFT_BIN
assert runtime_receipt['finalizer_errors'] == []
runtime_return = runtime_receipt['physical_process_return']
assert all(runtime_return[key] is True for key in (
    'all_owned_children_reaped', 'all_owned_process_groups_absent_two_samples', 'root_lock_released'))
assert type(runtime_return['controller_pid']) is int and runtime_return['controller_pid'] > 0
assert str(runtime_return['controller_start_ticks']).isdigit() and int(runtime_return['controller_start_ticks']) > 0
assert runtime_closure['result_sha256'] == options.toolchain_receipt_sha256
assert runtime_closure['controller_pid'] == runtime_return['controller_pid']
assert runtime_closure['controller_start_ticks'] == runtime_return['controller_start_ticks']
assert all(runtime_closure[key] is True for key in (
    'controller_identity_absent', 'owned_process_groups_absent', 'lock_free'))
timestamp(runtime_closure['observed_at'])
forecast_raw, forecast_packet = frozen_json(options.forecast_json, options.forecast_sha256)
assert forecast_packet['hostname'] == 'development-server'
assert forecast_packet['owner'] == OWNER
FORECAST = forecast_packet['forecast']
RETURNS = forecast_packet['returns']
OWNER_JOIN = forecast_packet['owner_join']
assert isinstance(FORECAST, dict) and len(FORECAST) > 1, 'Named GCP peers/margins must be explicit'
assert isinstance(RETURNS, dict)
assert isinstance(OWNER_JOIN, dict) and OWNER_JOIN['reviewer'] == OWNER
assert isinstance(OWNER_JOIN['reference'], str) and OWNER_JOIN['reference'].strip()
timestamp(OWNER_JOIN['reviewed_at'])
for name, item in FORECAST.items():
    assert isinstance(name, str) and name.strip() and isinstance(item, dict)
    for field in ('ram_gib', 'new_gib'):
        assert type(item[field]) in (int, float) and math.isfinite(item[field]) and item[field] >= 0
    assert isinstance(item['reference'], str) and item['reference'].strip(), name
assert FORECAST['own']['ram_gib'] == 1 and FORECAST['own']['new_gib'] == .125
preflight = admission()
print(json.dumps({'stage': 'admission', 'suite': SUITE, 'result': preflight,
                  'forecast_sha256': options.forecast_sha256, 'owner_join': OWNER_JOIN,
                  'accepted_returns': RETURNS, 'swift_bin': str(SWIFT_BIN),
                  'toolchain_receipt_sha256': options.toolchain_receipt_sha256,
                  'toolchain_closure_sha256': options.toolchain_closure_sha256}), flush=True)
if not preflight['accepted']:
    raise SystemExit('Fresh complete resource join refused; no extraction/compiler dispatch')

ROOT.mkdir(parents=True, exist_ok=True)
lock = (ROOT / 'component.lock').open('a+')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
if not (ROOT / 'INPUT-SNAPSHOTS.json').exists():
    with tarfile.open(ARCHIVE, 'r:gz') as tar:
        for entry in tar.getmembers():
            assert entry.isfile() or entry.isdir(), entry.name
            target = (ROOT / entry.name).resolve()
            assert ROOT.resolve() in target.parents, entry.name
        tar.extractall(ROOT)
assert sha(ROOT / 'INPUT-SNAPSHOTS.json') == RECEIPT_SHA
snapshots = json.loads((ROOT / 'INPUT-SNAPSHOTS.json').read_text())

def verify_sources():
    for phase, record in snapshots['snapshots'].items():
        root = ROOT / 'snapshots' / phase
        assert command(['/usr/bin/git', '--no-optional-locks', '-C', str(root), 'rev-parse', 'HEAD']) == record['head']
        assert command(['/usr/bin/git', '--no-optional-locks', '-C', str(root), 'status', '--porcelain']) == ''
        for item in record['inputs']:
            p = root / item['path']
            assert p.stat().st_size == item['bytes'] and sha(p) == item['sha256'], item['path']
    return {'file_count': 50, 'unchanged': True, 'receipt_sha256': RECEIPT_SHA}

verify_sources()
evidence = ROOT / (SUITE + '-pair01')
evidence.mkdir(exist_ok=False)
(evidence / 'controller.py').write_bytes(Path(__file__).read_bytes())
(evidence / 'FORECAST.json').write_bytes(forecast_raw)
(evidence / 'TOOLCHAIN-RECEIPT.json').write_bytes(runtime_raw)
(evidence / 'TOOLCHAIN-CLOSURE.json').write_bytes(closure_raw)
state = {'owner': OWNER, 'suite': SUITE, 'started_at': utc(), 'controller_pid': os.getpid(),
         'source_commit': 'd7c032f6000baca5e8e10e43968d4dca222bd231',
         'input_snapshot_heads': {p: r['head'] for p, r in snapshots['snapshots'].items()},
         'boundary': snapshots['boundary'], 'forecast': FORECAST, 'accepted_returns': RETURNS,
         'platform': 'linux', 'hostname': 'development-server', 'uid': os.getuid(),
         'owner_join': OWNER_JOIN, 'forecast_sha256': options.forecast_sha256,
         'swift_bin': str(SWIFT_BIN), 'toolchain_receipt_sha256': options.toolchain_receipt_sha256,
         'toolchain_closure_sha256': options.toolchain_closure_sha256,
         'admission': preflight, 'runs': [], 'status': 'RUNNING', 'native_pass': False, 'physical_device_pass': False}

def save():
    temporary = evidence / 'RESULT.pending.json'
    temporary.write_text(json.dumps(state, ensure_ascii=False, indent=2) + '\n')
    os.replace(temporary, evidence / 'RESULT.json')

save()
env = os.environ.copy()
env.pop('DEVELOPER_DIR', None)
env['PATH'] = str(SWIFT_BIN) + os.pathsep + env.get('PATH', os.defpath)
env['TMPDIR'] = str(evidence / 'tmp')
Path(env['TMPDIR']).mkdir()
env['CLANG_MODULE_CACHE_PATH'] = str(evidence / 'clang-module-cache')
deadline = time.monotonic() + 360
runner = 'tools/hq-native-inspector-ownership.py' if SUITE == 'inspector' else 'tools/hq-hanlin-note-draft-selection.py'
original_count = 17 if SUITE == 'inspector' else 39
peak = 0
peak_new = 0
try:
    for phase in ('baseline', 'candidate'):
        current = admission()
        assert current['accepted'], 'Phase resource join refused'
        verify_sources()
        source = ROOT / 'snapshots' / phase
        out = evidence / phase
        args = ['/usr/bin/python3', str(source / runner), '--artifacts-dir', str(out)]
        if SUITE == 'note':
            args += ['--source', str(source), '--expected-session-sha256', SESSION_SHA]
        tree = ast.parse((source / runner).read_text())
        expected = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
                        and any(isinstance(t, ast.Name) and t.id == 'EXPECTED' for t in n.targets))
        rec = {'phase': phase, 'started_at': utc(), 'admission': current, 'command': args, 'expected': expected,
               'observed_children': [], 'peak_group_rss_bytes': 0,
               'spawned': False, 'group_return_proved': False, 'finalizer_errors': []}
        state['runs'].append(rec)
        with (evidence / (phase + '-driver.log')).open('wb') as log:
            child = None
            known = {}
            next_resource_sample = 0
            try:
                child = subprocess.Popen(args, cwd=source, stdin=subprocess.DEVNULL, stdout=log,
                                         stderr=subprocess.STDOUT, env=env, start_new_session=True)
                rec.update(spawned=True, pid=child.pid, pgid=child.pid)
                save()
                while child.poll() is None:
                    processes = owned_group(child.pid)
                    for proc in processes:
                        known[(proc['pid'], proc['start'])] = proc
                    rss = sum(proc['rss_bytes'] for proc in processes)
                    peak = max(peak, rss)
                    rec['peak_group_rss_bytes'] = max(rec['peak_group_rss_bytes'], rss)
                    if rss > GIB:
                        raise RuntimeError('Owned process group exceeded 1GiB RSS forecast')
                    if time.monotonic() >= next_resource_sample:
                        peak_new = max(peak_new, retained_bytes())
                        if peak_new > int(.125 * GIB):
                            raise RuntimeError('Owned retained inputs/evidence exceeded 128MiB NEW forecast')
                        rec['last_resource_observation'] = admission(owned_rss_bytes=rss)
                        if not rec['last_resource_observation']['accepted']:
                            raise RuntimeError('Current Linux memory/disk/owner join no longer admits the owned phase')
                        next_resource_sample = time.monotonic() + 1
                    if time.monotonic() >= deadline:
                        raise RuntimeError('Finite pair deadline reached')
                    time.sleep(.2)
                rec['exit_code'] = child.wait()
            finally:
                if child is not None:
                    try:
                        rec['remaining_group'] = terminate_owned_group(child.pid, child, known)
                        rec['reaped_exit_code'] = child.wait(timeout=10)
                        rec['group_return_proved'] = rec['remaining_group'] == []
                    except BaseException as closure_error:
                        rec['group_return_proved'] = False
                        rec['finalizer_errors'].append(repr(closure_error))
                rec['observed_children'] = list(known.values())
                rec['finished_at'] = utc()
                save()
        assert rec['group_return_proved'] is True, 'Owned group not explicitly proved closed'
        result_path = out / 'RESULT.json'
        result = json.loads(result_path.read_text())
        rec['result_path'] = str(result_path)
        rec['result_sha256'] = sha(result_path)
        rec['compile_exit'] = result.get('compile_exit')
        rec['passed'] = result.get('passed', [])
        rec['failed'] = result.get('failed', [])
        rec['executed'] = re.findall(r'^(?:PASS|FAIL) (.+)$', (out / 'tests.log').read_text(), re.M) if (out / 'tests.log').exists() else []
        save()
        assert rec['compile_exit'] == 0, 'Actual original Swift compile failed'
        assert rec['executed'] == expected, 'Original exact case list did not execute'
        assert all(name in rec['passed'] for name in expected[:original_count]), 'An original accepted control regressed'
        if phase == 'baseline':
            assert rec['exit_code'] != 0 and rec['failed'], 'Baseline did not reproduce any new regression'
            rec['qualification'] = 'EXPECTED_RED_WITH_ALL_ORIGINAL_CONTROLS_PASS'
        else:
            assert rec['exit_code'] == 0 and not rec['failed'] and rec['passed'] == expected
            rec['qualification'] = 'PASS_EXACT_SOURCE_COMPONENT'
        save()
    state['status'] = 'PASS_COMPONENT_RED_GREEN'
except BaseException as error:
    state['status'] = 'FAILED'
    state['error'] = repr(error)
    state['traceback'] = traceback.format_exc()
finally:
    state['finished_at'] = utc()
    state['finalizer_errors'] = []
    try:
        state['source_after'] = verify_sources()
    except BaseException as final_error:
        state['finalizer_errors'].append('source_after: ' + repr(final_error))
    try:
        state['resource_after'] = observe_resources()
    except BaseException as final_error:
        state['finalizer_errors'].append('resource_after: ' + repr(final_error))
    state['peak_group_rss_bytes'] = peak
    try:
        state['retained_inputs_evidence_bytes'] = retained_bytes()
        state['peak_retained_inputs_evidence_bytes'] = max(peak_new, state['retained_inputs_evidence_bytes'])
    except BaseException as final_error:
        state['finalizer_errors'].append('retained_bytes: ' + repr(final_error))
    spawned_runs = [r for r in state['runs'] if r.get('spawned') is True]
    state['physical_process_return'] = all(r.get('group_return_proved') is True for r in spawned_runs)
    state['root_controller_closure_pending'] = True
    state['remaining_forecast_ram_bytes'] = GIB
    state['remaining_forecast_new_bytes'] = int(.125 * GIB)
    if state['finalizer_errors'] or not state['physical_process_return']:
        state['status'] = 'FAILED'
    try:
        save()
    finally:
        fcntl.flock(lock, fcntl.LOCK_UN)
        lock.close()
print(json.dumps({'status': state['status'], 'suite': SUITE, 'result': str(evidence / 'RESULT.json'),
                  'sha256': sha(evidence / 'RESULT.json'), 'runs': [{k: r.get(k) for k in ('phase', 'exit_code', 'compile_exit', 'qualification', 'failed')} for r in state['runs']],
                  'peak_group_rss_bytes': peak, 'physical_process_return': state['physical_process_return']}), flush=True)
raise SystemExit(0 if state['status'] == 'PASS_COMPONENT_RED_GREEN' else 1)
