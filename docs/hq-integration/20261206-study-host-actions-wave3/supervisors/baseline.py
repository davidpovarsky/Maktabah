from pathlib import Path
import os,sys,json,hashlib,subprocess,fcntl,types,importlib.util,traceback,time,resource,signal
sys.dont_write_bytecode=True;os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-study-actions-wave3-82e3b3e5');r=base/'source';stage='baseline'
out=base/stage
if out.exists():raise RuntimeError('Preserve existing stage evidence')
out.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
sp=importlib.util.spec_from_file_location('study_actions_baseline_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(sp);sys.modules[sp.name]=m;sp.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-host-actions-wave3-baseline-20261206',dependency_file=[]))
lock=open(m.STATE/'locks'/plan['workspace_lock_key'],'a+');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get('workspace')!=str(base)];free=m.free();reserved=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)
admission={'at':m.utc(),'free_bytes':free,'peer_remaining_bytes':reserved,'own_incremental_bytes':own,'os_margin_bytes':4*1024**3,'required_bytes':reserved+own+4*1024**3,'status':'ADMITTED' if free>=reserved+own+4*1024**3 else 'HOLD'}
m.atomic(out/'ADMISSION.json',admission);print(json.dumps(admission),flush=True)
if admission['status']!='ADMITTED':raise SystemExit(79)
lp=m.STATE/'leases'/(plan['job_key']+'.json');lease={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-callback-regression'};m.atomic(lp,lease);rc=99
try:
 host=r/'Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift';controller=r/'Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift'
 if hashlib.sha256(host.read_bytes()).hexdigest()!='8862e3f57c36bf645a4c65348837f25117005ec47da908b80ab40a423df3f589':raise RuntimeError('Unexpected original source')
 generated=base/'generated/StudyHostMenuActionsControls.swift'
 for p in [generated,generated.with_suffix('.json')]:(out/p.name).write_bytes(p.read_bytes())
 env=dict(os.environ,GIT_OPTIONAL_LOCKS='0')
 compiler=subprocess.run(['xcrun','swiftc','--version'],env=env,capture_output=True,text=True,timeout=15)
 (out/'compiler.log').write_text(compiler.stdout+compiler.stderr)
 if compiler.returncode:raise RuntimeError('Compiler identity failed')
 def invoke(argv,name,timeout):
  start=time.monotonic()
  with (out/(name+'.stdout')).open('wb') as stdout,(out/(name+'.stderr')).open('wb') as stderr:
   child=subprocess.Popen(argv,cwd=r,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
   lease['child_pid']=child.pid;m.atomic(lp,lease)
   try:code=child.wait(timeout=timeout)
   except subprocess.TimeoutExpired:
    os.killpg(child.pid,signal.SIGTERM)
    try:child.wait(timeout=10)
    except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
    raise
   finally:lease.pop('child_pid',None);m.atomic(lp,lease)
  return {'argv':argv,'returncode':code,'elapsed_seconds':time.monotonic()-start,'stdout_sha256':hashlib.sha256((out/(name+'.stdout')).read_bytes()).hexdigest(),'stderr_sha256':hashlib.sha256((out/(name+'.stderr')).read_bytes()).hexdigest()}
 exe=out/'StudyHostMenuActionsControls'
 compile_result=invoke(['xcrun','swiftc','-parse-as-library','-swift-version','6','-strict-concurrency=complete','-module-cache-path',str(base/'module-cache'),str(generated),'-o',str(exe)],'compile',300)
 m.atomic(out/'COMPILE.json',compile_result)
 if compile_result['returncode']:raise RuntimeError('Native callback fixture compilation failed; no case credit')
 execution=invoke([str(exe)],'run',30)
 actual=json.loads((out/'run.stdout').read_bytes())
 if len(actual['cases'])!=12 or actual['passed']!=5 or actual['failed']!=7 or execution['returncode']!=1:raise RuntimeError('Unexpected original callback baseline outcome')
 result={'source_sha256':hashlib.sha256(host.read_bytes()).hexdigest(),'controller_sha256':hashlib.sha256(controller.read_bytes()).hexdigest(),'compiler':compiler.stdout.strip(),'DEVELOPER_DIR':env['DEVELOPER_DIR'],'compile':compile_result,'execution':execution,'actual':actual,'peak_child_rss_bytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'artifact_sha256':hashlib.sha256(exe.read_bytes()).hexdigest()}
 m.atomic(out/'RESULT.json',result);print(json.dumps(result),flush=True);rc=0
except BaseException as error:
 m.atomic(out/'FAILURE.json',{'error':str(error),'traceback':traceback.format_exc()})
 print(json.dumps({'error':str(error),'compile_stderr':(out/'compile.stderr').read_text(errors='replace')[-7000:] if (out/'compile.stderr').exists() else None}),flush=True)
 raise
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0);m.atomic(lp,lease);m.log({'event':'study-host-actions-wave3-baseline-finished','workspace':str(base),'job_key':plan['job_key'],'exit_code':rc});fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
