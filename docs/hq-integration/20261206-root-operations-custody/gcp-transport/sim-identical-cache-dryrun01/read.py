import os,sys,pathlib,json,fcntl,time,hashlib,datetime,socket
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
r={'host':socket.gethostname(),'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'mode':'original_sim_dedup_dry_run','before':m.free(),'events':[]}
locks=[]
try:
 for p in (m.STATE/'maintenance.lock',m.CACHE/'.scaleway-cache-maintenance.lock'):
  f=p.open('a');locks.append(f);fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
 r['policySHA256']=hashlib.sha256(pathlib.Path(m.__file__).read_bytes()).hexdigest()
 r['result']=m.dedup('sim',time.monotonic()+55,False,r['events'])
 r['status']='COMPLETED'
except BlockingIOError:r['status']='HOLD_EXISTING_MAINTENANCE_OWNER'
except Exception as e:r['status']='FAILED_CLOSED';r['error']=repr(e)
finally:
 r['after']=m.free()
 for f in reversed(locks):f.close()
print(json.dumps(r),flush=True)
