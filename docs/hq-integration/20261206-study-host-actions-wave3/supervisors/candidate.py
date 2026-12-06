from pathlib import Path
import os,sys,json,hashlib,subprocess,fcntl,types,importlib.util,traceback,time,resource,signal
sys.dont_write_bytecode=True;os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-study-actions-wave3-82e3b3e5');r=base/'source';stage='candidate'
out=base/stage
if out.exists():raise RuntimeError('Preserve existing stage evidence')
out.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
sp=importlib.util.spec_from_file_location('study_actions_candidate_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(sp);sys.modules[sp.name]=m;sp.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-host-actions-wave3-candidate-20261206',dependency_file=[]))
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
 baseline=json.loads((base/'baseline/RESULT.json').read_bytes())
 if (baseline['actual']['passed'],baseline['actual']['failed'])!=(5,7):raise RuntimeError('Require genuine original baseline')
 pairs=json.loads("[[\"Button(text(\\\"Move Earlier\\\", \\\"\u05d4\u05e7\u05d3\u05de\u05d4 \u05d1\u05e1\u05d3\u05e8\\\")) { moveGroup(at: index, by: -1) }\",\"Button(text(\\\"Move Earlier\\\", \\\"\u05d4\u05e7\u05d3\u05de\u05d4 \u05d1\u05e1\u05d3\u05e8\\\")) { [sourceKey = model.requestKey] in moveGroup(id, by: -1, sourceKey: sourceKey) }\"],[\"Button(text(\\\"Move Later\\\", \\\"\u05d3\u05d7\u05d9\u05d9\u05d4 \u05d1\u05e1\u05d3\u05e8\\\")) { moveGroup(at: index, by: 1) }\",\"Button(text(\\\"Move Later\\\", \\\"\u05d3\u05d7\u05d9\u05d9\u05d4 \u05d1\u05e1\u05d3\u05e8\\\")) { [sourceKey = model.requestKey] in moveGroup(id, by: 1, sourceKey: sourceKey) }\"],[\"Button(text(\\\"Default Commentaries\\\", \\\"\u05de\u05e4\u05e8\u05e9\u05d9 \u05d1\u05e8\u05d9\u05e8\u05ea \u05d4\u05de\u05d7\u05d3\u05dc\\\")) {\\n                        var next = preferences;\",\"Button(text(\\\"Default Commentaries\\\", \\\"\u05de\u05e4\u05e8\u05e9\u05d9 \u05d1\u05e8\u05d9\u05e8\u05ea \u05d4\u05de\u05d7\u05d3\u05dc\\\")) { [sourceKey = model.requestKey] in\\n                        guard model.requestKey == sourceKey, model.isCurrent(viewModel) else { return }\\n                        var next = preferences;\"],[\"Button(text(\\\"Clear Selection\\\", \\\"\u05e0\u05d9\u05e7\u05d5\u05d9 \u05d4\u05d1\u05d7\u05d9\u05e8\u05d4\\\")) {\\n                        var next = preferences;\",\"Button(text(\\\"Clear Selection\\\", \\\"\u05e0\u05d9\u05e7\u05d5\u05d9 \u05d4\u05d1\u05d7\u05d9\u05e8\u05d4\\\")) { [sourceKey = model.requestKey] in\\n                        guard model.requestKey == sourceKey, model.isCurrent(viewModel) else { return }\\n                        var next = preferences;\"],[\"    private func moveGroup(at index: Int, by delta: Int) {\\n        var groups = selected\\n        guard groups.indices.contains(index), groups.indices.contains(index + delta) else { return }\",\"    private func moveGroup(_ id: String, by delta: Int, sourceKey: String) {\\n        guard model.requestKey == sourceKey, model.isCurrent(viewModel) else { return }\\n        var groups = selected\\n        guard let index = groups.firstIndex(of: id), groups.indices.contains(index + delta) else { return }\"]]")
 original=host.read_text();candidate=original
 for old,new in pairs:
  if candidate.count(old)!=1:raise RuntimeError('Ambiguous owned action source anchor')
  candidate=candidate.replace(old,new,1)
 inverse=candidate
 for old,new in reversed(pairs):
  if inverse.count(new)!=1:raise RuntimeError('Ambiguous source inverse')
  inverse=inverse.replace(new,old,1)
 if inverse!=original:raise RuntimeError('Whole source inverse differs')
 host.write_text(candidate)
 m.atomic(base/'SOURCE-DELTA.json',{'before_sha256':hashlib.sha256(original.encode()).hexdigest(),'after_sha256':hashlib.sha256(candidate.encode()).hexdigest(),'whole_file_inverse_exact':True,'sole_product_path':str(host.relative_to(r)),'scope':'Wave3 original Move/Default/Clear callbacks only; first-candidate Toggle guard remains unchanged'})
 exporter=r/'Tests/HQ/study-layout/export_study_host_action_tests.py'
 if hashlib.sha256(exporter.read_bytes()).hexdigest()!='3ecfad4e85186a8ced6662f60bc6d8c61b6ecb24a869583cac0ac887a2756ed0':raise RuntimeError('Do not change the fixed control cohort')
 cmd=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(exporter),'--source',str(host),'--controller',str(controller),'--output',str(generated)]
 exp=subprocess.run(cmd,capture_output=True,text=True,timeout=15);(out/'export.log').write_text(exp.stdout+exp.stderr)
 if exp.returncode:raise RuntimeError('Original source export failed')
 old_receipt=json.loads((base/'baseline/StudyHostMenuActionsControls.json').read_bytes());new_receipt=json.loads(generated.with_suffix('.json').read_bytes())
 if old_receipt['case_bodies_sha256']!=new_receipt['case_bodies_sha256']:raise RuntimeError('Changed assertions')
 for k in ['__GROUP__','__SELECTED__','__PROPERTIES__']:
  if old_receipt['fragment_sha256'][k]!=new_receipt['fragment_sha256'][k]:raise RuntimeError('Changed unchanged original model/getter input')
 prior=Path('/Users/m1/builds/otz-integration-study-menu-82e3b3e5')
 prior_exporter=prior/'source/Tests/HQ/study-layout/export_study_host_selection_tests.py'
 if hashlib.sha256(prior_exporter.read_bytes()).hexdigest()!='9ad840441a9e265adb58a66c9db68cc6ba2242695bbe2ec7a606c1ddf4788f71':raise RuntimeError('Original accepted Toggle exporter changed')
 target=base/'toggle-reuse/StudyHostSelectionBindingTests.swift'
 q=subprocess.run(['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(prior_exporter),'--source',str(host),'--controller',str(controller),'--output',str(target)],capture_output=True,text=True,timeout=15)
 if q.returncode:raise RuntimeError('Accepted Toggle scope source comparison failed')
 prior_input=json.loads((prior/'candidate/StudyHostSelectionBindingTests.json').read_bytes());current_input=json.loads(target.with_suffix('.json').read_bytes())
 prior_result=json.loads((prior/'candidate/RESULT.json').read_bytes())
 if prior_result['passed']!=12 or prior_result['failed']!=0:raise RuntimeError('Missing actual prior native component receipt')
 if current_input['generated_sha256']!=prior_input['generated_sha256'] or hashlib.sha256(target.read_bytes()).hexdigest()!=prior_input['generated_sha256']:raise RuntimeError('Previous native Toggle compiled inputs changed')
 m.atomic(base/'TOGGLE-REUSE.json',{'scope':'Exactly same generated native SwiftUI.Binding fixture and controller input as accepted553319ca component; no native rerun and no full-host/UI credit','previous_commit':'553319ca861c80ffcfe51bdfa971e33fe76f43b7','previous_source_sha256':prior_input['source_sha256'],'current_source_sha256':current_input['source_sha256'],'generated_sha256':current_input['generated_sha256'],'prior_log_sha256':prior_result['raw_sha256'],'prior_native_cases':12,'native_cases_replayed':0})
 diff=subprocess.run(['git','diff','--check'],cwd=r,capture_output=True,text=True,timeout=15)
 if diff.returncode:raise RuntimeError(diff.stdout+diff.stderr)
 (base/'PRODUCT.diff').write_text(subprocess.run(['git','diff','--','Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift'],cwd=r,capture_output=True,text=True,timeout=15).stdout)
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
 if len(actual['cases'])!=12 or actual['passed']!=12 or actual['failed']!=0 or execution['returncode']!=0:raise RuntimeError('Candidate original callbacks must pass all twelve cases')
 result={'source_sha256':hashlib.sha256(host.read_bytes()).hexdigest(),'controller_sha256':hashlib.sha256(controller.read_bytes()).hexdigest(),'compiler':compiler.stdout.strip(),'DEVELOPER_DIR':env['DEVELOPER_DIR'],'compile':compile_result,'execution':execution,'actual':actual,'peak_child_rss_bytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'artifact_sha256':hashlib.sha256(exe.read_bytes()).hexdigest()}
 m.atomic(out/'RESULT.json',result);print(json.dumps(result),flush=True);rc=0
except BaseException as error:
 m.atomic(out/'FAILURE.json',{'error':str(error),'traceback':traceback.format_exc()})
 print(json.dumps({'error':str(error),'compile_stderr':(out/'compile.stderr').read_text(errors='replace')[-7000:] if (out/'compile.stderr').exists() else None}),flush=True)
 raise
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0);m.atomic(lp,lease);m.log({'event':'study-host-actions-wave3-candidate-finished','workspace':str(base),'job_key':plan['job_key'],'exit_code':rc});fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
