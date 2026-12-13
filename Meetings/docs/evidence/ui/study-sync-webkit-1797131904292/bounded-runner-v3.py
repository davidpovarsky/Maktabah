from pathlib import Path
import os,sys,json,time,subprocess,signal,hashlib,datetime
ROOT=Path('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
engine=sys.argv[1];assert engine in ('firefox','webkit')
options=sys.argv[2:];assert options==(['--firefox-loopback-fixture'] if engine=='firefox' else [])
driver=ROOT/'tests/e2e/study-sync-engines.mjs'
assert hashlib.sha256(driver.read_bytes()).hexdigest()=='edefd645f43ce2d2f20cef78ee791bac4cdbd014f44d18aabb7d9441923e1395'
folder=ROOT/'.runtime/engine-ui'/(engine+'-fixture-v3')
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
loaded_receipt=ROOT/'docs/evidence/backend/end-before-rtc-1797131536557811862/broker-restart.json'
loaded_bytes=loaded_receipt.read_bytes()
assert hashlib.sha256(loaded_bytes).hexdigest()=='4dde32067eed37cf5e4d0f9f1113b86db7d05edb905de431d4cc414bf5554334'
loaded=json.loads(loaded_bytes); loaded_broker=loaded['newBroker']
assert loaded['status']=='PASS' and living(loaded_broker)
assert loaded['brokerSourceSHA256']==hashlib.sha256((ROOT/'server/broker.py').read_bytes()).hexdigest()
existing_results={str(f) for f in (ROOT/'docs/evidence/ui').glob('study-sync-'+engine+'-*/result.json')}
record={'engine':engine,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'timeoutSeconds':180,'driverSHA256':hashlib.sha256(driver.read_bytes()).hexdigest(),'timedOut':False,'explicitProfileOptions':options,'loadedBrokerReceipt':{'path':str(loaded_receipt.relative_to(ROOT)),'sha256':hashlib.sha256(loaded_bytes).hexdigest(),'process':loaded_broker,'brokerSourceSHA256':loaded['brokerSourceSHA256']}}
with (folder/'driver.log').open('x') as log:
 child=subprocess.Popen(['/usr/local/bin/node',str(driver),engine,*options],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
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
 record['resultFiles']=[str(f.relative_to(ROOT)) for f in sorted((ROOT/'docs/evidence/ui').glob('study-sync-'+engine+'-*/result.json')) if str(f) not in existing_results]
 record['loadedBrokerUnchanged']=bool(living(loaded_broker)) and loaded['brokerSourceSHA256']==hashlib.sha256((ROOT/'server/broker.py').read_bytes()).hexdigest()
 record['resultHashes']={rel:hashlib.sha256((ROOT/rel).read_bytes()).hexdigest() for rel in record['resultFiles']}
 (folder/'runner-result.json').write_text(json.dumps(record,indent=2)+'\n')
