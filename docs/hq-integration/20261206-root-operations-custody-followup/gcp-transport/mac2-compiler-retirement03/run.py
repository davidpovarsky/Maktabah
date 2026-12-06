import pathlib,sys,json,os,fcntl,hashlib,time,datetime,socket,traceback,signal
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as ms
import storage_pressure_v4 as pressure
base=pathlib.Path('/Users/m1/builds/otz-capacity-compiler-retirement-e4c21e0a-03')
base.mkdir(exist_ok=False)
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert hashlib.sha256(pathlib.Path(ms.__file__).read_bytes()).hexdigest()=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
assert hashlib.sha256(pathlib.Path(pressure.__file__).read_bytes()).hexdigest()=='6444822d29833c700ef25d8cc73c9afc474d589a6b66851bee5d1f237f3218c3'
r={'schema':1,'host':socket.gethostname(),'started':utc(),'scope':'invoke unchanged installed pressure-first completed compiler-cache cleanup only; preserve all source, Products, evidence, archives, pins, package caches and active work','before':ms.free(),'events':[]}
for name in ('mac_storage.py','storage_pressure_v4.py','RETIREMENT-V4.1.md'):
 p=pathlib.Path('/Users/m1/.local/share/mac-storage')/name
 data=p.read_bytes();(base/name).write_bytes(data)
 r.setdefault('installedPolicy',[]).append({'name':name,'sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data)})
locks=[]
def lock_timeout(signum,frame):raise TimeoutError('Original maintenance owner did not release within45 seconds')
signal.signal(signal.SIGALRM,lock_timeout)
try:
 for p in (ms.STATE/'maintenance.lock',ms.CACHE/'.scaleway-cache-maintenance.lock'):
  f=p.open('a');locks.append(f)
  start=time.monotonic();signal.setitimer(signal.ITIMER_REAL,45)
  try:fcntl.flock(f,fcntl.LOCK_EX)
  finally:signal.setitimer(signal.ITIMER_REAL,0)
  r.setdefault('lockWaits',[]).append({'path':str(p),'seconds':time.monotonic()-start})
 r['result']=pressure.completed(ms,time.monotonic()+55,True,r['events'],ms.free()<ms.URGENT,False)
 r['status']='COMPLETED'
except (BlockingIOError,TimeoutError) as e:r['status']='HOLD_EXISTING_MAINTENANCE_OWNER';r['hold_reason']=str(e)
except Exception as e:
 r['status']='FAILED';r['error']=type(e).__name__+': '+str(e);r['traceback']=traceback.format_exc()
finally:
 r['after']=ms.free();r['actualFreeDelta']=r['after']-r['before'];r['ended']=utc()
 for f in reversed(locks):f.close()
 p=base/'RESULT.json';p.write_text(json.dumps(r,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(r),flush=True)
 print(json.dumps({'resultPath':str(p),'resultSHA256':hashlib.sha256(p.read_bytes()).hexdigest()}),flush=True)
