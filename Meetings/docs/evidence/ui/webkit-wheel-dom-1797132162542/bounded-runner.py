from pathlib import Path
import os,sys,json,time,subprocess,signal,hashlib,datetime
ROOT=Path('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
engine='webkit-wheel-dom'
driver=ROOT/'tests/e2e/wheel-local-echo-dom.mjs'
assert hashlib.sha256(driver.read_bytes()).hexdigest()=='9c97ee4d9b3446270b7e87d7f20ff6731af6c1993fe54940af343e252c6306e3'
folder=ROOT/'.runtime/engine-ui'/engine
folder.mkdir(parents=True,exist_ok=False)
def procinfo(pid):
 try:
  s=Path('/proc')/str(pid)/'stat';t=s.read_text();f=t[t.rfind(')')+2:].split()
  return {'pid':pid,'ppid':int(f[1]),'start':f[19],'state':f[0]}
 except (OSError,ValueError,IndexError):return None
def living(record):
 r=procinfo(record['pid']);return r and r['start']==record['start'] and r['state']!='Z'
def snapshot():
 out={}
 for f in Path('/proc').iterdir():
  if f.name.isdigit():
   r=procinfo(int(f.name))
   if r:out[r['pid']]=r
 return out
record={'engine':engine,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'timeoutSeconds':45,'driverSHA256':hashlib.sha256(driver.read_bytes()).hexdigest(),'timedOut':False}
with (folder/'driver.log').open('x') as log:
 child=subprocess.Popen(['/usr/local/bin/node',str(driver)],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 record['driverPID']=child.pid;known={};deadline=time.monotonic()+45
 (folder/'runner-start.json').write_text(json.dumps(record,indent=2)+'\n')
 while child.poll() is None and time.monotonic()<deadline:
  allp=snapshot(); parents={child.pid}
  while True:
   found={pid for pid,r in allp.items() if r['ppid'] in parents and pid not in parents}
   if not found:break
   parents.update(found)
  for pid in parents-{child.pid}:
   if pid in allp:known[pid]=allp[pid]
  time.sleep(.4)
 if child.poll() is None:
  record['timedOut']=True
  targets=[procinfo(child.pid)]+list(known.values())
  for item in targets:
   if item and living(item):
    try:os.kill(item['pid'],signal.SIGTERM)
    except ProcessLookupError:pass
  until=time.monotonic()+3
  while time.monotonic()<until and any(living(x) for x in targets if x):time.sleep(.1)
  for item in targets:
   if item and living(item):
    try:os.kill(item['pid'],signal.SIGKILL)
    except ProcessLookupError:pass
  try:child.wait(timeout=3)
  except subprocess.TimeoutExpired:pass
 record['returncode']=child.poll()
 record['remainingObservedOwnedDescendants']=[r['pid'] for r in known.values() if living(r)]
 record['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 record['resultFiles']=[str(f.relative_to(ROOT)) for f in sorted((ROOT/'docs/evidence/ui').glob('webkit-wheel-dom-*/result.json'))]
 (folder/'runner-result.json').write_text(json.dumps(record,indent=2)+'\n')
