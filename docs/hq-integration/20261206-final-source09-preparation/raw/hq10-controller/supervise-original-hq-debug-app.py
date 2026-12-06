#!/opt/homebrew/opt/python@3.12/libexec/bin/python3
"""Own one exact original HQ Debug app build; preserve original compiler and admission gates."""
import argparse,datetime,fcntl,hashlib,json,os,pathlib,platform,shutil,signal,subprocess,sys,time,types
P=pathlib.Path
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def atomic(path,value):
 tmp=path.with_name(path.name+'.tmp-'+str(os.getpid()))
 with tmp.open('x') as f:json.dump(value,f,sort_keys=True,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
 tmp.replace(path)
def digest(path):
 h=hashlib.sha256()
 with path.open('rb') as f:
  for b in iter(lambda:f.read(4*1024**2),b''):h.update(b)
 return h.hexdigest()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--spec',required=True);a=ap.parse_args()
 sp=P(a.spec).resolve(strict=True);s=json.loads(sp.read_bytes());out=sp.parent;root=P(s['workspace']).resolve(strict=True)
 assert platform.system()=='Darwin' and not (out/'SUPERVISOR-RESULT.json').exists()
 expected=s['expectedSHA'];assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
 assert digest(P(s['fullSourceResultPath']))==s['fullSourceResultSHA256']
 assert digest(P(s['sourceReviewPath']))==s['sourceReview']
 for n in ['GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT','RUNTIME27_RELEASE_STAGE','RUNTIME27_LOCAL_CONTEXT','RUNTIME27_LOCAL_CONTEXT_SHA256']:
  assert not os.environ.get(n),n
 assert digest(root/'Scripts/CI/hq-stage2-focused-apple.py')=='629ed4a269460357a008834d976281df11eb52a73b7b638b602427f6da569202'
 assert digest(root/'Scripts/CI/original-editor-application50b-debug03.inputs.json')=='7faf1e90de35290158024edd351b035220e0d49ada4bc2e4635f0b2b41e2ee3a'
 assert not (root/'build/hq-stage2').exists(),'Preserve previous original HQ evidence; no overwrite'
 sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
 plan=storage.plan(types.SimpleNamespace(workspace=str(root),project='Maktabah / Otzaria',profile='original-hq-debug-app-e4c21e0a-10',dependency_file=[str(root/'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved')]))
 lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists()
 assert storage.pinned(root)
 foreign=[v for v in storage.leases() if v.get('workspace')!=str(root)]
 for index, observed in enumerate(foreign):
  if observed.get('job_key') and observed.get('profile'):
   continue
  matches=[]
  for lease_path in (storage.STATE/'leases').glob('*.json'):
   if lease_path.is_symlink() or not lease_path.is_file():continue
   try:
    actual=json.loads(lease_path.read_bytes())
   except (OSError,ValueError):continue
   if actual==observed:matches.append(lease_path)
  assert len(matches)==1,'Cannot bind live foreign capacity record to its actual lease file'
  foreign[index]={**observed,'job_key':observed.get('job_key') or matches[0].stem,'profile':observed.get('profile') or matches[0].stem,'observed_lease_path':str(matches[0])}
 remaining=sum(max(0,int(v.get('estimate_incremental_bytes',0))) for v in foreign)
 own=s['initialPreparationGrowthBytes'];margin=s['marginBytes'];available=shutil.disk_usage(root).free
 capacity=root/'build/hq-debug-app-e4c21e0a-10-capacity';assert not capacity.exists();capacity.mkdir()
 cp={'schema':'otzaria.compiler-capacity-plan/1','checkout_sha':expected,'revision':1,'phase_authorized':False,'compiler_remaining_bytes':s['compilerRemainingBytes'],'margin_bytes':margin,'other_phases':[{'phase':v.get('profile',v['job_key']),'remaining_bytes':max(0,int(v.get('estimate_incremental_bytes',0))),'evidence':'Live original mac-storage lease '+v['job_key']} for v in foreign],'reason':'Initial preparation only. The original compiler gate remains held until root rechecks actual preparation, free bytes and peer leases. Compiler forecast retains original measured8.05GB SDK outputs plus additional app/UI/native module headroom.'}
 atomic(capacity/'0001.json',cp)
 cmd=[sys.executable,'-B','Scripts/CI/hq-stage2-focused-apple.py','--build-for-testing','--derived-data','build/DerivedData','--simulator-data-profile','miniTest10','--original-editor-admission','Scripts/CI/original-editor-application50b-debug03.inputs.json','--local-engine-artifacts',s['localEngineArtifacts'],'--compiler-capacity-plans',str(capacity)]
 rec={**plan,'state':'preparing','pid':os.getpid(),'owner':'/root/build_release','conversation_id':'conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3','started':now(),'expected_sha':expected,'argv':cmd,'phase':'original-HQ-input-preparation','estimate_incremental_bytes':own,'before_bytes':available,'margin_bytes':margin,'foreign_growth':remaining,'initial_required_bytes':own+margin+remaining,'spec_sha256':digest(sp),'supervisor_sha256':digest(P(__file__)),'capacity_plan_directory':str(capacity),'maximum_elapsed_seconds':s['maximumElapsedSeconds'],'app_acceptance':False,'release_acceptance':False}
 atomic(out/'INITIAL-CAPACITY.json',{**rec,'foreign_leases':foreign})
 if available<own+margin+remaining:
  rec.update(state='held',finished=now(),reason='INITIAL_PHASE_CAPACITY');atomic(out/'SUPERVISOR-RESULT.json',rec);lock.close();return 75
 rec['state']='running';storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
 env=os.environ.copy();env.pop('SDKROOT',None);env.update(s['environment']);env['EXPECTED_CHECKOUT_SHA']=expected;env['PYTHONDONTWRITEBYTECODE']='1'
 child=None;rc=125;start=time.monotonic();signals=[]
 def forward(signum,frame):
  signals.append({'signal':signum,'at':now()})
  if child is not None and child.poll() is None:os.killpg(child.pid,signal.SIGINT)
 signal.signal(signal.SIGINT,forward);signal.signal(signal.SIGTERM,forward)
 try:
  with (out/'hq.stdout.log').open('xb') as log:
   child=subprocess.Popen(cmd,cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   rec['child_pid']=child.pid;rec['child_process_group']=child.pid;storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
   original_capacity=root/'build/hq-stage2/compiler-capacity-observations.jsonl'
   while child.poll() is None:
    if original_capacity.exists() and rec['phase']=='original-HQ-input-preparation':
     rec.update(phase='original-compiler-capacity-gate-and-build',estimate_incremental_bytes=s['compilerRemainingBytes'])
     storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
    low_space=shutil.disk_usage(root).free<margin
    if low_space or time.monotonic()-start>s['maximumElapsedSeconds']:
     rec['supervisor_stop_reason']='OS_MARGIN_REACHED' if low_space else 'EXPLICIT_FINITE_DEADLINE'
     rec['supervisor_deadline_reached']=now();os.killpg(child.pid,signal.SIGINT)
     try:child.wait(timeout=120)
     except subprocess.TimeoutExpired:
      os.killpg(child.pid,signal.SIGTERM)
      try:child.wait(timeout=60)
      except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
     raise RuntimeError('Owned original HQ execution stopped: '+rec['supervisor_stop_reason'])
    time.sleep(5)
   rc=child.returncode
 except BaseException as e:
  rec['supervisor_error']=type(e).__name__+': '+str(e)
  if child is not None and child.poll() is None:os.killpg(child.pid,signal.SIGINT);child.wait()
  if child is not None and child.returncode is not None:rc=child.returncode or 1
 finally:
  alive=child is not None and child.poll() is None
  rec.update(state='running' if alive else 'finished',finished=None if alive else now(),exit_code=rc,child_still_alive=alive,elapsed_seconds=round(time.monotonic()-start,3),signals=signals,free_bytes_after=shutil.disk_usage(root).free)
  result=root/'build/hq-stage2/result.json'
  if result.exists():
   try:
    raw=result.read_bytes();v=json.loads(raw)
    rec['original_hq_result']={'path':str(result),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),**{k:v.get(k) for k in ['status','scope','checkout_sha','error','runtime','archive','distribution']}}
   except (OSError,ValueError,TypeError,AttributeError) as error:
    rec['original_hq_result_read_error']=type(error).__name__+': '+str(error)
    if rc==0:rc=1;rec['exit_code']=1
  if not alive:rec.update(child_pid=None,estimate_incremental_bytes=0)
  storage.atomic(lp,rec);atomic(out/'SUPERVISOR-RESULT.json',rec);storage.log({'action':'original-hq-debug-app-finished',**rec});lock.close()
 return rc if rc>=0 else 128-rc
if __name__=='__main__':raise SystemExit(main())