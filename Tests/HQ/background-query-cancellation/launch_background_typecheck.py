#!/usr/bin/env python3
"""Finite SSH carrier for the original BackgroundQueries controller.

This carrier adds fresh host admission and an outer 160s watchdog/20s closure
reserve. It never signals a peer. The tested source, oracle and inner controller
are pinned before entry and are not rewritten by this file.
"""
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time

root = Path(sys.argv[1]).resolve()
assert root == Path('/Users/m1/builds/otz-maya-v5-background-query-7f1757a3-attempt01')
assert subprocess.check_output(['hostname'], text=True, timeout=3).strip() == '1f624907-58ac-4503-b147-02480113b67a'
controller = root / 'run_background_typecheck.py'
assert hashlib.sha256(controller.read_bytes()).hexdigest() == '0c8197b55268400f39a1431830c56a23e4f6085d98d21cbf33319da7a585239f'
assert not (root / 'TYPECHECK02-DISPATCH.json').exists() and not (root / 'typecheck02').exists()
GiB, MiB = 1024**3, 1024**2

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def census():
    raw = subprocess.check_output(['ps', '-axo', 'pid=,ppid=,pgid=,rss=,lstart=,comm='], text=True, timeout=3)
    result = []
    for line in raw.splitlines():
        f = line.split(None, 9)
        if len(f) == 10:
            result.append(dict(pid=int(f[0]), ppid=int(f[1]), pgid=int(f[2]), rss=int(f[3])*1024, birth=' '.join(f[4:9]), command=f[9]))
    assert result, 'empty process census'
    return result

def descendants(rows, seeds):
    ids = set(seeds)
    while True:
        found = {r['pid'] for r in rows if r['ppid'] in ids}
        if found <= ids:
            return [r for r in rows if r['pid'] in ids]
        ids |= found

initial = census()
peers = []
# Original, source-backed GSD allocation is charged only if its exact anchor is
# alive in this same snapshot. A process group alone never establishes custody.
gsd = next((r for r in initial if r['pid'] == 15611 and r['birth'] == 'Mon Dec 14 20:53:13 2026'), None)
if gsd:
    profile = Path('/Users/m1/builds/gsd-workspace-routing-naama-v5-c82b4f9b/bft-fresh-fit.json')
    assert hashlib.sha256(profile.read_bytes()).hexdigest() == 'f3f95c9dfe145ccfc7dbf4fa4cbc0ebcc55cd43e3f7ffa7625c46f8b84e85b46'
    peer_controller = profile.parent / 'run_bft.py'
    assert hashlib.sha256(peer_controller.read_bytes()).hexdigest() == '6ff76cc50a1c1bf3974092d941b21a1299caaa0ffba51714e2c0f0297584d526'
    peers.append(dict(anchor=gsd, RAM=6*GiB, NEW=6*GiB, profile=str(profile), descendants=descendants(initial, {gsd['pid']})))
# Omer's source-backed, finite native01 allocation is distinct from closed BFT04.
omer = next((r for r in initial if r['pid'] == 22635 and r['birth'] == 'Mon Dec 14 21:07:58 2026'), None)
if omer:
    profile = Path('/Users/m1/builds/vreader-omer-v5-epub-anchor-7f1757a3/epub-preimage-native01-profile.json')
    assert hashlib.sha256(profile.read_bytes()).hexdigest() == 'e71628b9fb0bf583c73b9ae257092a3e5f90b7704fb2c40decfd907911209de9'
    peer_controller = profile.parent / 'run-epub-preimage-native01.py'
    assert hashlib.sha256(peer_controller.read_bytes()).hexdigest() == 'f4e433cff4c14199ce3995d0fc41045ca3e59a790a0bbfa3002fdec07fab441c'
    peers.append(dict(anchor=omer, RAM=4*GiB, NEW=2*GiB, profile=str(profile), descendants=descendants(initial, {omer['pid']})))
joined = {r['pid'] for peer in peers for r in peer['descendants']}
original_interesting = {'swiftc', 'swift-frontend', 'clang', 'clang++', 'xcodebuild', 'rclone', 'tar', 'zstd'}
interesting = original_interesting | {'swift-build', 'swift-test', 'xctest', 'simctl', 'ld', 'ld64', 'lld'}
unknown = [r for r in initial if Path(r['command']).name in interesting and r['pid'] not in joined]
vm = subprocess.check_output(['vm_stat'], text=True, timeout=3)
page = int(re.search(r'page size of (\d+) bytes', vm).group(1))
vm_available = sum(int(re.search(r'Pages '+name+r':\s+(\d+)', vm).group(1)) for name in ('free','inactive','speculative'))*page
memory = int(subprocess.check_output(['/usr/sbin/sysctl', '-n', 'hw.memsize'], text=True, timeout=3))
memory_report = subprocess.check_output(['/usr/bin/memory_pressure', '-Q'], text=True, timeout=3)
match = re.search(r'System-wide memory free percentage:\s*(\d+)%', memory_report)
assert match, 'Original availability measurement missing'
available = memory * int(match.group(1)) // 100
disk = os.statvfs(root)
free_disk = disk.f_bavail*disk.f_frsize
pressure = int(subprocess.check_output(['sysctl','-n','kern.memorystatus_vm_pressure_level'], text=True, timeout=3))
forecast = {'own':{'RAM':2*GiB,'NEW':512*MiB},'OS':{'RAM':3*GiB,'NEW':7*GiB},'retained_OTZ':{'RAM':0,'NEW':6*GiB},'unknown_background':{'RAM':512*MiB,'NEW':8*MiB},'provider':{'RAM':128*MiB,'NEW':4*MiB}}
required_ram = sum(x['RAM'] for x in forecast.values()) + sum(x['RAM'] for x in peers)
required_disk = sum(x['NEW'] for x in forecast.values()) + sum(x['NEW'] for x in peers)
admission = dict(at=now(), host='1f624907-58ac-4503-b147-02480113b67a', route='original d_povarsky strict SSH fleet-mac1', available_RAM=available, memory_report=memory_report, vm_available_RAM_informational_only=vm_available, free_disk=free_disk, pressure=pressure, forecast=forecast, required_RAM=required_ram, required_disk=required_disk, peers=peers, unknown_compilers=unknown, vm_stat=vm, original_interesting=sorted(original_interesting), interesting=sorted(interesting), whole_seconds=180, carrier_work_seconds=160, carrier_closure_reserve_seconds=20)
(root/'TYPECHECK02-ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert not unknown, 'unqualified live compiler/runtime peer'
assert available >= required_ram and free_disk >= required_disk and pressure == 1, 'fresh cofit refusal'

started = time.monotonic()
known, groups = {}, set()
child = None
record = dict(started=now(), status='ENTERED', physical_process_return=False, forced_cleanup=[], observations=[], own_budget=forecast['own'])
def own(rows):
    seeds = {r['pid'] for r in rows if known.get(r['pid']) == r['birth']}
    if child is not None and child.poll() is None:
        seeds.add(child.pid)
    selected = descendants(rows,seeds)
    for r in selected:
        known[r['pid']] = r['birth']
        groups.add(r['pgid'])
    return selected

try:
    with (root/'typecheck02-controller.stdout').open('wb') as out, (root/'typecheck02-controller.stderr').open('wb') as err:
        child = subprocess.Popen(['python3',str(controller),'--root',str(root)],stdout=out,stderr=err,start_new_session=True,cwd=root)
        current = census()
        matching = own(current)
        identity = next((r for r in matching if r['pid'] == child.pid),None)
        assert identity is not None, 'controller identity missing'
        dispatch = dict(identity, root=str(root), started=record['started'], forecast=forecast['own'], whole_seconds=180)
        (root/'TYPECHECK02-DISPATCH.json').write_text(json.dumps(dispatch,indent=2)+'\n')
        print(json.dumps({'dispatch':dispatch}),flush=True)
        while child.poll() is None:
            assert time.monotonic()-started < 160, 'outer finite watchdog'
            current = census()
            matching = own(current)
            live_joined = set()
            for peer in peers:
                anchor = peer['anchor']
                if any(r['pid'] == anchor['pid'] and r['birth'] == anchor['birth'] for r in current):
                    live_joined.update(r['pid'] for r in descendants(current, {anchor['pid']}))
            own_ids = {r['pid'] for r in matching}
            unknown = [r for r in current if Path(r['command']).name in interesting and r['pid'] not in own_ids | live_joined]
            assert not unknown, 'new compiler/archive process lacks source-backed join'
            rss = sum(r['rss'] for r in matching) + sum(r['rss'] for r in current if r['pid'] == os.getpid())
            assert rss <= 2*GiB, 'combined own RAM cap exceeded'
            record['observations'].append(dict(at=now(),owned=matching,combined_RSS=rss))
            try:
                child.wait(timeout=.3)
            except subprocess.TimeoutExpired:
                pass
        record['exit_code'] = child.returncode
        record['physical_process_return'] = True
        record['status'] = 'RETURNED' if child.returncode == 0 else 'FAILED'
except BaseException as error:
    record['status'] = 'FAILED'
    record['error'] = repr(error)
finally:
    # Only PID+birth identities proven by this child ancestry may be signalled.
    # PG membership is recorded for closure, never used as adoption authority.
    try:
        live = own(census())
        for r in live:
            if known.get(r['pid']) == r['birth']:
                try:
                    os.kill(r['pid'],signal.SIGKILL)
                    record['forced_cleanup'].append(r)
                except ProcessLookupError:
                    pass
        if child is not None:
            child.wait(timeout=5)
            record['physical_process_return'] = True
        checks=[]
        for index in range(2):
            current=census()
            matches=own(current)
            checks.append(dict(at=now(),owned=matches,remaining_groups=[r for r in current if r['pgid'] in groups]))
            if index==0:
                time.sleep(.2)
        record['closure']=checks
        closed=all(not c['owned'] and not c['remaining_groups'] for c in checks)
        record['future_RAM']=record['future_NEW']=0 if closed else None
        if not closed or record['forced_cleanup']:
            record['status']='FAILED'
    except BaseException as error:
        record['status']='FAILED'
        record['closure_error']=repr(error)
        record['future_RAM']=record['future_NEW']=None
    record['known_identities']=known
    record['owned_groups']=sorted(groups)
    record['seconds']=time.monotonic()-started
    record['finished']=now()
    if record['seconds']>=180:
        record['status']='FAILED'
    (root/'TYPECHECK02-PHYSICAL-RETURN.json').write_text(json.dumps(record,indent=2)+'\n')
    print(json.dumps({k:record.get(k) for k in ['status','exit_code','error','closure_error','seconds','physical_process_return','future_RAM','future_NEW']}),flush=True)
sys.exit(0 if record['status']=='RETURNED' else 1)

