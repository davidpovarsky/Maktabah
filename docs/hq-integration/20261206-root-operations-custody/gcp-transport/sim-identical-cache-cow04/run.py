import os,sys,pathlib,json,fcntl,time,hashlib,datetime,socket,traceback
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
base=pathlib.Path('/Users/m1/builds/otz-capacity-sim-cow-e4c21e0a-04');base.mkdir(exist_ok=False)
data=pathlib.Path(m.__file__).read_bytes();policy=hashlib.sha256(data).hexdigest()
assert policy=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9',policy
(base/'installed-mac-storage.py').write_bytes(data)
r={'host':socket.gethostname(),'started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'mode':'original_sim_dedup_apply','scope':'unchanged original controller; byte-identical COW only; six-hour stable files; shutdown device state rechecked; source+destination full hashes, ACL/xattrs/mode/owner/flags/birthtime preserved; no database, device or data-container deletion','before':m.free(),'events':[],'policySHA256':policy}
locks=[]
try:
 for p in (m.STATE/'maintenance.lock',m.CACHE/'.scaleway-cache-maintenance.lock'):
  f=p.open('a');locks.append(f);fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
 r['result']=m.dedup('sim',time.monotonic()+140,True,r['events'])
 r['status']='COMPLETED'
except BlockingIOError:r['status']='HOLD_EXISTING_MAINTENANCE_OWNER'
except Exception as e:r['status']='FAILED_PRESERVED';r['error']=repr(e);r['traceback']=traceback.format_exc()
finally:
 r['after']=m.free();r['actualFreeDelta']=r['after']-r['before'];r['ended']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 for f in reversed(locks):f.close()
 p=base/'RESULT.json';p.write_text(json.dumps(r,indent=2,ensure_ascii=False)+'\n')
 print(json.dumps(r),flush=True)
 print(json.dumps({'resultPath':str(p),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}),flush=True)
