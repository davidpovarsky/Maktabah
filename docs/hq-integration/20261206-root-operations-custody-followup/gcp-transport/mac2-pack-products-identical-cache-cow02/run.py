import os,sys,pathlib,json,fcntl,time,hashlib,datetime,socket,traceback,signal
sys.dont_write_bytecode=True
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as m
base=pathlib.Path('/Users/m1/builds/otz-capacity-pack-products-cow-e4c21e0a-02');base.mkdir(exist_ok=False)
data=pathlib.Path(m.__file__).read_bytes();policy=hashlib.sha256(data).hexdigest()
assert policy=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
(base/'installed-mac-storage.py').write_bytes(data)
r={'host':socket.gethostname(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'mode':'original_pack_products_dedup_apply','scope':'unchanged original pack/products categories; byte-identical COW only; six-hour stable regular files; original protected/pin/busy/cache-owner checks; full hashes and exact metadata; no file-content or path deletion','before':m.free(),'events':[],'policySHA256':policy,'phases':[]}
locks=[]
def lock_timeout(signum,frame):raise TimeoutError('Original maintenance owner did not release within45 seconds')
signal.signal(signal.SIGALRM,lock_timeout)
try:
 for p in (m.STATE/'maintenance.lock',m.CACHE/'.scaleway-cache-maintenance.lock'):
  f=p.open('a');locks.append(f)
  start=time.monotonic();signal.setitimer(signal.ITIMER_REAL,45)
  try:fcntl.flock(f,fcntl.LOCK_EX)
  finally:signal.setitimer(signal.ITIMER_REAL,0)
  r.setdefault('lockWaits',[]).append({'path':str(p),'seconds':time.monotonic()-start})
 for category in ['pack','products']:
  start=len(r['events'])
  phase={'category':category,'before':m.free(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat()}
  phase['result']=m.dedup(category,time.monotonic()+140,True,r['events'])
  phase.update(after=m.free(),ended=datetime.datetime.now(datetime.timezone.utc).isoformat(),events=len(r['events'])-start)
  r['phases'].append(phase)
  (base/'PROGRESS.json').write_text(json.dumps(r,indent=2)+'\n')
 r['status']='COMPLETED'
except (BlockingIOError,TimeoutError) as e:r['status']='HOLD_EXISTING_MAINTENANCE_OWNER';r['hold_reason']=str(e)
except Exception as e:r['status']='FAILED_PRESERVED';r['error']=repr(e);r['traceback']=traceback.format_exc()
finally:
 r['after']=m.free();r['actualFreeDelta']=r['after']-r['before'];r['ended']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 for f in reversed(locks):f.close()
 p=base/'RESULT.json';p.write_text(json.dumps(r,indent=2,ensure_ascii=False)+'\n')
 print(json.dumps(r),flush=True)
 print(json.dumps({'resultPath':str(p),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}),flush=True)
