#!/usr/bin/env python3
"""Bounded original mac_storage admission, workspace lock and component lease."""
import pathlib, subprocess, json, os, sys, importlib.util, fcntl, types, hashlib, traceback, re, signal

W = pathlib.Path('/Users/m1/builds/otz-reader-unit-mode-9227dcfc')
R = W / 'source'
phase, source_head, preparation_sha = sys.argv[1:4]
assert phase in ['candidate01', 'typecheck01', 'supplement01']
P, E, O = W / ('packet-' + phase), W / ('supervisor-' + phase), W / ('native-' + phase)
assert not E.exists() and not O.exists()
E.mkdir()
(E / 'SUPERVISOR.py').write_bytes(pathlib.Path(__file__).read_bytes())
mp = pathlib.Path('/Users/m1/.local/share/mac-storage/mac_storage.py')
sys.path.insert(0, str(mp.parent))
sp = importlib.util.spec_from_file_location('reader_unit_storage', mp)
m = importlib.util.module_from_spec(sp); sys.modules[sp.name] = m; sp.loader.exec_module(m); m.init()
plan = m.plan(types.SimpleNamespace(workspace=str(W), project='Maktabah / Otzaria',
    profile='reader-unit-mode-' + phase + '-9227dcfc', dependency_file=[]))
lock = (m.STATE / 'locks' / plan['workspace_lock_key']).open('a')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(P / 'PREPARATION.json') == preparation_sha
q = subprocess.run(['git', 'rev-parse', 'HEAD'], cwd=R, capture_output=True, text=True, timeout=8)
assert q.returncode == 0 and q.stdout.strip() == source_head
q = subprocess.run(['git', 'diff', '--name-only', '--', 'Source', 'Tests/HQ/reader'], cwd=R,
                   capture_output=True, text=True, timeout=8)
assert q.returncode == 0 and not q.stdout.strip()
peers, free, growth = m.leases(), m.free(), 512 * 1024**2
ps = subprocess.run(['/bin/ps', '-axo', 'pid,ppid,comm'], capture_output=True, text=True, timeout=8)
assert ps.returncode == 0
(E / 'PROCESSES.txt').write_text(ps.stdout)
native = [x for x in ps.stdout.splitlines() if x.split() and pathlib.Path(x.split()[-1]).name
          in ['xcodebuild', 'swiftc', 'swift-frontend', 'clang', 'clang++']]
lease_pids = {int(p[k]) for p in peers for k in ['pid', 'child_pid'] if p.get(k)}
unleased = [x for x in native if int(x.split()[0]) not in lease_pids and int(x.split()[1]) not in lease_pids]
foreign_forecast = 1024**3 if unleased else 0
required = 4 * 1024**3 + growth + sum(max(0, int(x.get('estimate_incremental_bytes', 0))) for x in peers) + foreign_forecast
vm = subprocess.run(['/usr/bin/vm_stat'], capture_output=True, text=True, timeout=8)
assert vm.returncode == 0
(E / 'VM-STAT.txt').write_text(vm.stdout)
page = int(re.search(r'page size of (\d+) bytes', vm.stdout).group(1))
pages = {a: int(b) for a, b in re.findall(r'^(.+?):\s+(\d+)\.', vm.stdout, re.M)}
ram = sum(pages.get(k, 0) for k in ['Pages free', 'Pages inactive', 'Pages speculative']) * page
ad = {'time': m.utc(), 'source': source_head, 'profile': plan['profile'], 'ownerPID': os.getpid(),
      'freeBytes': free, 'requiredBytes': required, 'ownGrowthBytes': growth, 'OSMarginBytes': 4 * 1024**3,
      'peers': peers, 'nativeProcesses': native, 'observedUnleased': unleased,
      'ourUnleasedForecastBytes': foreign_forecast, 'reclaimableRAMBytes': ram,
      'requiredRAMBytes': 1024**3, 'storageSHA256': sha(mp),
      'scope': '95 original Reader unit-mode component checks; unrelated accepted suites not rerun'}
(E / 'ADMISSION.json').write_text(json.dumps(ad, indent=2) + '\n')
if free < required or ram < 1024**3:
    (E / 'HOLD.json').write_text(json.dumps({'status': 'HELD_BEFORE_LEASE_OR_COMPILER', **ad}, indent=2) + '\n')
    print(json.dumps({'status': 'HELD', 'freeBytes': free, 'requiredBytes': required, 'RAM': ram}), flush=True)
    lock.close(); raise SystemExit(3)
lease = m.STATE / 'leases' / (plan['job_key'] + '.json')
rec = {**plan, 'state': 'running', 'pid': os.getpid(), 'started': m.utc(),
       'estimate_incremental_bytes': growth, 'before_bytes': free, 'ephemeral': False,
       'conversation_id': 'conv-9227dcfc3ed74da0baa2c7a3511287d1',
       'owner': 'agent-9a4bfcbe50cc4de58d41dbb18c8cbf85'}
m.atomic(lease, rec); code = 1; child = None
try:
    command = ['/opt/homebrew/bin/python3.12', str(R / 'Tests/HQ/reader/ReaderUnitModePublicationControls.py'),
               'run', '--packet', str(P), '--output', str(O), '--preparation-sha256', preparation_sha]
    (E / 'COMMAND.json').write_text(json.dumps(command, indent=2) + '\n')
    with (E / 'driver.stdout').open('w') as out, (E / 'driver.stderr').open('w') as err:
        child = subprocess.Popen(command, cwd=W, stdout=out, stderr=err, start_new_session=True)
        rec['child_pid'] = child.pid; m.atomic(lease, rec)
        (E / 'STARTED.json').write_text(json.dumps({'time': m.utc(), 'ownerPID': os.getpid(),
            'childPID': child.pid, 'lease': plan['job_key']}, indent=2) + '\n')
        code = child.wait(timeout=250)
    result = json.loads((O / 'RESULT.json').read_bytes()) if (O / 'RESULT.json').exists() else {'status': 'NO_RESULT'}
    print(json.dumps({'status': result['status'], 'exit': code, 'checks': result.get('checks'),
        'compile': result.get('compileExit'), 'runtime': result.get('runtimeExit'),
        'resultSHA256': sha(O / 'RESULT.json') if (O / 'RESULT.json').exists() else None}), flush=True)
except BaseException:
    if child is not None and child.poll() is None:
        os.killpg(child.pid, signal.SIGTERM)
        try: child.wait(timeout=10)
        except subprocess.TimeoutExpired: os.killpg(child.pid, signal.SIGKILL); child.wait(timeout=10)
    (E / 'FAILURE.txt').write_text(traceback.format_exc()); traceback.print_exc(); code = 1
finally:
    rec.update(state='finished', finished=m.utc(), exit_code=code,
               estimate_incremental_bytes=0, child_pid=None, after_bytes=m.free())
    m.atomic(lease, rec)
    (E / 'LEASE-CLOSED.json').write_text(json.dumps(rec, indent=2) + '\n')
    lock.close()
    print(json.dumps({'closedLease': plan['job_key'], 'exit': code, 'finished': rec['finished']}), flush=True)
raise SystemExit(code)
