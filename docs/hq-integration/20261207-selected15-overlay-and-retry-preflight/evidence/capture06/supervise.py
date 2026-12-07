import pathlib,sys,os,json,subprocess,types,fcntl,shutil,datetime,traceback,signal
root=pathlib.Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
out=pathlib.Path(__file__).parent
helper=out/'run.py'
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(root),project='Maktabah / Otzaria',profile='hq11-retained-retry-admission-9227dcfc06',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lp=storage.STATE/'leases'/(plan['job_key']+'.json')
assert not lp.exists()
foreign=[v for v in storage.leases() if v.get('workspace')!=str(root)]
growth=sum(max(0,int(v.get('estimate_incremental_bytes',0))) for v in foreign)
own=512*1024**2;margin=4*1024**3;free=shutil.disk_usage(root).free
if free<own+margin+growth:
 (out/'SUPERVISOR-RESULT.json').write_text(json.dumps({'status':'CAPACITY_HELD','free_bytes':free,'required_bytes':own+margin+growth,'app_acceptance':False,'child_started':False},indent=2)+'\n')
 lock.close();sys.exit(75)
record={**plan,'state':'running','pid':os.getpid(),'owner':'/root/build_release','conversation_id':'conv-9227dcfc3ed74da0baa2c7a3511287d1','estimate_incremental_bytes':own,'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'before_free_bytes':free,'foreign_growth':growth,'margin_bytes':margin,'app_acceptance':False}
storage.atomic(lp,record)
p=None
try:
 env=os.environ.copy()
 spec=pathlib.Path('/Users/m1/builds/otz-integration-release-82e3b3e5/runtime-execution/hq-debug-app-e4c21e0a-11/SPEC.json')
 env.update(json.loads(spec.read_bytes())['environment'])
 p=subprocess.Popen([sys.executable,'-B',str(helper)],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,env=env,text=True,start_new_session=True)
 record['child_pid']=p.pid;storage.atomic(lp,record)
 output,_=p.communicate(timeout=600);(out/'capture.log').write_text(output);print(output,flush=True);record['exit_code']=p.returncode
except BaseException as e:
 if p is not None and p.poll() is None:
  os.killpg(p.pid,signal.SIGTERM)
  try:p.wait(timeout=30)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
 record.update(exit_code=1,error=str(e),traceback=traceback.format_exc())
 print(record['traceback'],flush=True)
finally:
 record.update(state='finished',child_pid=None,estimate_incremental_bytes=0,finished_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),after_free_bytes=shutil.disk_usage(root).free)
 storage.atomic(lp,record);(out/'SUPERVISOR-RESULT.json').write_text(json.dumps(record,indent=2)+'\n');lock.close()
sys.exit(record['exit_code'])
