from pathlib import Path
import os,sys,json,time,subprocess,signal,hashlib,datetime,sqlite3
ROOT=Path('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
engine=sys.argv[1];assert len(sys.argv)==2 and engine in ('webkit','chromium')
driver=ROOT/'tests/e2e/study-sync-scroll-final.mjs'
assert hashlib.sha256(driver.read_bytes()).hexdigest()=='1ed432675114685d415161c4032990bff44f941006e0e8a8e465c6718587a9af'
folder=ROOT/'.runtime/engine-ui'/(engine+'-final410485')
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
binding_path=ROOT/'docs/evidence/build/final410485/scroll-final-binding.json'
binding_bytes=binding_path.read_bytes()
assert hashlib.sha256(binding_bytes).hexdigest()=='b9d5ba5152c188a804a338389065d906e8e80ed70c6850de852bb1fa557d29a6'
binding=json.loads(binding_bytes)
for key in ('loadedWebReceipt','loadedBrokerReceipt'):
 locator=binding[key];raw=(ROOT/locator['path']).read_bytes()
 assert hashlib.sha256(raw).hexdigest()==locator['sha256'] and living(locator['process'])
for rel,value in binding['expectedBackendSource'].items():assert hashlib.sha256((ROOT/rel).read_bytes()).hexdigest()==value
def room_count():
 db=sqlite3.connect((ROOT/'.runtime/acceptance/meetings.sqlite3').as_uri()+'?mode=ro',uri=True)
 now=int(time.time());used=db.execute('SELECT count(*) FROM rooms WHERE issued>=?',(now-86400,)).fetchone()[0];db.close()
 return {'observedUnix':now,'used':used,'limit':16,'remaining':16-used,'readOnly':True}
capacity_before=room_count()
assert capacity_before['used']==binding['expectedUsedRoomReservationsBeforeEngine'][engine] and capacity_before['remaining']>=1
existing_results={str(f) for f in (ROOT/'docs/evidence/ui').glob('study-sync-scroll-final-'+engine+'-*/result.json')}
record={'engine':engine,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'timeoutSeconds':180,'driverSHA256':hashlib.sha256(driver.read_bytes()).hexdigest(),'timedOut':False,'bindingPath':str(binding_path.relative_to(ROOT)),'bindingSHA256':hashlib.sha256(binding_bytes).hexdigest(),'loadedWeb':binding['loadedWebReceipt'],'loadedBroker':binding['loadedBrokerReceipt'],'capacityBefore':capacity_before,'noAutomaticRetry':True}
with (folder/'driver.log').open('x') as log:
 child=subprocess.Popen(['/usr/local/bin/node',str(driver),engine,'--binding',str(binding_path.relative_to(ROOT))],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 record['driverPID']=child.pid;known={};deadline=time.monotonic()+180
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
 record['resultFiles']=[str(f.relative_to(ROOT)) for f in sorted((ROOT/'docs/evidence/ui').glob('study-sync-scroll-final-'+engine+'-*/result.json')) if str(f) not in existing_results]
 record['resultHashes']={rel:hashlib.sha256((ROOT/rel).read_bytes()).hexdigest() for rel in record['resultFiles']}
 record['loadedWebUnchanged']=bool(living(binding['loadedWebReceipt']['process']))
 record['loadedBrokerUnchanged']=bool(living(binding['loadedBrokerReceipt']['process'])) and all(hashlib.sha256((ROOT/rel).read_bytes()).hexdigest()==value for rel,value in binding['expectedBackendSource'].items())
 record['capacityAfter']=room_count()
 (folder/'runner-result.json').write_text(json.dumps(record,indent=2)+'\n')
