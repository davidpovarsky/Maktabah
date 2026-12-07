#!/opt/homebrew/opt/python@3.12/libexec/bin/python3
"""Own one exact original HQ Debug app build; preserve original compiler and admission gates."""
import argparse,datetime,fcntl,hashlib,json,os,pathlib,platform,shutil,signal,stat,subprocess,sys,time,types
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
def owned(root,relative,exists=True):
 p=P(relative)
 assert not p.is_absolute() and p.parts and all(x not in ('.','..') for x in p.parts)
 path=root/p
 assert path.resolve().is_relative_to(root) and not any(v.is_symlink() for v in (path,*path.parents) if v.is_relative_to(root))
 assert not exists or path.exists()
 return path
def identity(path):
 s=path.lstat()
 assert stat.S_ISREG(s.st_mode)
 return {'device':s.st_dev,'inode':s.st_ino,'mode':s.st_mode,'uid':s.st_uid,'gid':s.st_gid,'bytes':s.st_size,'mtime_ns':s.st_mtime_ns,'sha256':digest(path)}
def preserved_failure(root,s):
 assert s['preparedCompileManifest']=='build/hq11-preserved-9227dcfc04/capture.json'
 assert s['preparedCompileSHA256']=='dbfdb82a48238e48bca81911327122b175bcbbec80932c62aa728fa02cb99a82'
 path=owned(root,s['preparedCompileManifest'])
 assert digest(path)==s['preparedCompileSHA256']
 v=json.loads(path.read_bytes())
 assert v['schema']=='otzaria.original-prepared-compiler-retry/1' and v['status']=='ORIGINAL_PREPARATION_CAPTURED_AFTER_COMPILER_FAILURE'
 assert v['root']==str(root) and v['captured_checkout_sha']=='2bf288ebceb5a6e4e8c2e6818de964462d2ea18e'
 assert v['app_build_accepted'] is False and v['runtime_accepted'] is False
 assert v['helper_sha256']==digest(owned(root,'Scripts/CI/prepared_compile_retry.py'))=='b8da910fc60eefadaaa7be4f4ee34bba7dec114717334019afb77082905792e8'
 old=owned(root,v['prior_build']['path'])
 assert digest(old)==v['prior_build']['sha256']=='3aefdbf65ac6e45ea4812961a7b518055c335e5c43814d8c68dfc9c24849dfd0'
 assert digest(owned(root,'build/hq-stage2/result.json'))==digest(old)
 prior=json.loads(old.read_bytes())
 assert prior['status']=='FAILED' and prior['runtime']=='NOT_RUN' and prior['archive'] is False and prior['distribution'] is False
 assert v['compiler_command']==prior['commands'][-1]
 return v
def preserve_capacity_observation(root,out,capture):
 relative='build/hq-stage2/compiler-capacity-observations.jsonl'
 path=owned(root,relative)
 saved_name=capture['prior_evidence']+'/compiler-capacity-observations.jsonl'
 saved=owned(root,saved_name)
 expected=capture['evidence_inventory'][saved_name]
 assert expected['kind']=='file' and digest(saved)==expected['sha256']
 before=identity(path)
 assert before['sha256']==expected['sha256'] and before['bytes']==expected['bytes']
 custody=out/'prior-compiler-capacity-observation'
 assert not custody.exists() and not custody.is_symlink()
 custody.mkdir()
 receipt={'status':'ORIGINAL_OBSERVATION_VERIFIED_BEFORE_RENAME','original_path':str(path),'historical_path':str(custody/path.name),'captured_path':str(saved),'identity':before,'original_compiler_gate_unchanged':True}
 atomic(out/'PRIOR-CAPACITY-OBSERVATION.json',receipt)
 assert identity(owned(root,relative))==before
 assert out.resolve(strict=True)==out and not (custody/path.name).exists()
 path.rename(custody/path.name)
 after=identity(custody/path.name)
 assert after==before and not path.exists()
 receipt.update(status='ORIGINAL_OBSERVATION_RETAINED_EXACT_INODE',retained_identity=after,retained_at=now())
 atomic(out/'PRIOR-CAPACITY-OBSERVATION.json',receipt)
 return receipt
def current_capacity_observation(path,root,expected,capacity):
 raw=owned(root,path.relative_to(root).as_posix()).read_bytes()
 if b'\n' not in raw:return None
 complete=raw.rsplit(b'\n',1)[0]
 if not complete.strip():return None
 row=json.loads(complete.splitlines()[-1])
 assert row['checkout_sha']==expected
 plan_path=P(row['plan'])
 assert plan_path.parent==capacity and plan_path.is_file() and not plan_path.is_symlink()
 assert row['plan_sha256']==digest(plan_path)
 return row
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--spec',required=True);a=ap.parse_args()
 sp=P(a.spec).resolve(strict=True);s=json.loads(sp.read_bytes());out=sp.parent;root=P(s['workspace']).resolve(strict=True)
 assert platform.system()=='Darwin' and not (out/'SUPERVISOR-RESULT.json').exists()
 expected=s['expectedSHA'];assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
 assert digest(P(s['fullSourceResultPath']))==s['fullSourceResultSHA256']
 assert digest(P(s['sourceReviewPath']))==s['sourceReview']
 for n in ['GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT','RUNTIME27_RELEASE_STAGE','RUNTIME27_LOCAL_CONTEXT','RUNTIME27_LOCAL_CONTEXT_SHA256']:
  assert not os.environ.get(n),n
 assert digest(root/'Scripts/CI/hq-stage2-focused-apple.py')=='a094ecf2f3d07351ad752c3a680d59f5136d005324e0cc72e185e89d2c3e074a'
 assert digest(root/'Scripts/CI/original-editor-application50b-debug03.inputs.json')=='7faf1e90de35290158024edd351b035220e0d49ada4bc2e4635f0b2b41e2ee3a'
 assert (s['initialPreparationGrowthBytes'],s['compilerRemainingBytes'],s['marginBytes'],s['maximumElapsedSeconds'])==(5*1024**3,10*1024**3,4*1024**3,9000),'Original capacity and finite deadline must remain unchanged'
 capture=preserved_failure(root,s)
 sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
 plan=storage.plan(types.SimpleNamespace(workspace=str(root),project='Maktabah / Otzaria',profile='original-hq-debug-app-9227dcfc-12',dependency_file=[str(root/'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved')]))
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
 capacity=root/'build/hq-debug-app-9227dcfc-12-capacity';assert not capacity.exists();capacity.mkdir()
 cp={'schema':'otzaria.compiler-capacity-plan/1','checkout_sha':expected,'revision':1,'phase_authorized':False,'compiler_remaining_bytes':s['compilerRemainingBytes'],'margin_bytes':margin,'other_phases':[{'phase':v.get('profile',v['job_key']),'remaining_bytes':max(0,int(v.get('estimate_incremental_bytes',0))),'evidence':'Live original mac-storage lease '+v['job_key']} for v in foreign],'reason':'Initial preparation only. The original compiler gate remains held until root rechecks actual preparation, free bytes and peer leases. Compiler forecast retains original measured8.05GB SDK outputs plus additional app/UI/native module headroom.'}
 atomic(capacity/'0001.json',cp)
 cmd=[sys.executable,'-B','Scripts/CI/hq-stage2-focused-apple.py','--build-for-testing','--derived-data','build/DerivedData','--simulator-data-profile','miniTest10','--original-editor-admission','Scripts/CI/original-editor-application50b-debug03.inputs.json','--local-engine-artifacts',s['localEngineArtifacts'],'--compiler-capacity-plans',str(capacity),'--prepared-compile-manifest',s['preparedCompileManifest'],'--prepared-compile-sha256',s['preparedCompileSHA256']]
 rec={**plan,'state':'preparing','pid':os.getpid(),'owner':'/root/build_release','conversation_id':'conv-9227dcfc3ed74da0baa2c7a3511287d1','started':now(),'expected_sha':expected,'argv':cmd,'phase':'original-HQ-input-preparation','estimate_incremental_bytes':own,'before_bytes':available,'margin_bytes':margin,'foreign_growth':remaining,'initial_required_bytes':own+margin+remaining,'spec_sha256':digest(sp),'supervisor_sha256':digest(P(__file__)),'capacity_plan_directory':str(capacity),'maximum_elapsed_seconds':s['maximumElapsedSeconds'],'app_acceptance':False,'release_acceptance':False}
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
  assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
  capture=preserved_failure(root,s)
  rec['prior_capacity_observation']=preserve_capacity_observation(root,out,capture)
  with (out/'hq.stdout.log').open('xb') as log:
   assert not signals,'Do not launch a new child after an interruption'
   child=subprocess.Popen(cmd,cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   rec['child_pid']=child.pid;rec['child_process_group']=child.pid;storage.atomic(lp,rec);atomic(out/'RUNNING.json',rec)
   original_capacity=root/'build/hq-stage2/compiler-capacity-observations.jsonl'
   while child.poll() is None:
    if original_capacity.exists() and rec['phase']=='original-HQ-input-preparation':
     observed=current_capacity_observation(original_capacity,root,expected,capacity)
     if observed is not None:
      rec['first_current_capacity_observation']=observed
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
    rec['original_hq_result_current_attempt']=v.get('checkout_sha')==expected
    if rc==0 and not rec['original_hq_result_current_attempt']:rc=1;rec.update(exit_code=1,supervisor_error='HQ result belongs to an earlier checkout')
   except (OSError,ValueError,TypeError,AttributeError) as error:
    rec['original_hq_result_read_error']=type(error).__name__+': '+str(error)
    if rc==0:rc=1;rec['exit_code']=1
  if not alive:rec.update(child_pid=None,estimate_incremental_bytes=0)
  storage.atomic(lp,rec);atomic(out/'SUPERVISOR-RESULT.json',rec);storage.log({'action':'original-hq-debug-app-finished',**rec});lock.close()
 return rc if rc>=0 else 128-rc
if __name__=='__main__':raise SystemExit(main())