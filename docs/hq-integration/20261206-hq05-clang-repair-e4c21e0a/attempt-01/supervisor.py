from pathlib import Path
import datetime,fcntl,json,os,shutil,signal,subprocess,sys,types,traceback
O=Path(__file__).parent
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(n,v):(O/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(O),project='Maktabah / Otzaria',
 profile='otz-clang-ownership-regression-e4c21e0a-01',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=storage.leases();growth=512*1024**2;margin=4*1024**3;free=shutil.disk_usage(O).free
required=growth+margin+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'state':'preparing','started':now(),
 'estimate_incremental_bytes':growth,'free_bytes':free,'required_bytes':required,'margin_bytes':margin}
save('CAPACITY.json',{**rec,'peers':peers})
process=None;lease=None;code=1
try:
 assert free>=required,'Focused phase does not fit actual free+peer+margin'
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists();rec['state']='running';storage.atomic(lease,rec)
 with (O/'stdout.log').open('xb') as log:
  process=subprocess.Popen(['/opt/homebrew/bin/python3.12','-B',str(O/'worker.py')],stdout=log,stderr=subprocess.STDOUT,
   env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'),start_new_session=True)
  rec['child_pid']=process.pid;storage.atomic(lease,rec)
  code=process.wait(timeout=420)
except BaseException as e:
 rec['error']=type(e).__name__+': '+str(e);traceback.print_exc()
 if process is not None and process.poll() is None:
  os.killpg(process.pid,signal.SIGTERM)
  try:process.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);process.wait(timeout=10)
finally:
 rec.update(state='finished',finished=now(),exit_code=code,estimate_incremental_bytes=0,child_pid=None,free_bytes_after=shutil.disk_usage(O).free)
 if lease is not None:storage.atomic(lease,rec)
 save('SUPERVISOR-RESULT.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(code)
