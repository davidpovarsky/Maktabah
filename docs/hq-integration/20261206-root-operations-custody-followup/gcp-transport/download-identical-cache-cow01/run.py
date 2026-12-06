import pathlib,sys,json,os,fcntl,hashlib,time,datetime,socket,traceback,signal
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as ms
import storage_pressure_v4 as pressure
base=pathlib.Path('/Users/m1/builds/otz-capacity-download-cow-e4c21e0a-01')
base.mkdir(exist_ok=False)
def utc():return datetime.datetime.now(datetime.timezone.utc).isoformat()
assert hashlib.sha256(pathlib.Path(ms.__file__).read_bytes()).hexdigest()=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
expected_policy={'109bcd84-6a7a-475f-9c53-0cf427912d04':'565313b2f060b9babb3b12528442630b5a887da15b1304d6a50d13617fb1ca1c','b9c3396a-d75c-4700-870e-9cb7387c97ae':'6444822d29833c700ef25d8cc73c9afc474d589a6b66851bee5d1f237f3218c3'}[socket.gethostname()]
assert hashlib.sha256(pathlib.Path(pressure.__file__).read_bytes()).hexdigest()==expected_policy
r={'schema':1,'host':socket.gethostname(),'started':utc(),'scope':'invoke unchanged installed downloaded-archive COW dedup only; exact same name/size/full hash/metadata, original one-hour age and protected/pin/activity guards; separate files preserved; no deletion','before':ms.free(),'events':[]}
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
 r['result']=pressure.download_dedup(ms,time.monotonic()+140,True,r['events'])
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
