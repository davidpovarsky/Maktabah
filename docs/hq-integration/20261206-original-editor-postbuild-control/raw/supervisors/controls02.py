from pathlib import Path
import sys,os,json,subprocess,importlib.util,types,fcntl,hashlib,time,re
sys.dont_write_bytecode=True;sys.path.insert(0,'/Users/m1/.local/share/mac-storage');os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-editor-postbuild-82e3b3e5');root=base/'source'
spec=importlib.util.spec_from_file_location('otz_reader_storage','/Users/m1/.local/share/mac-storage/mac_storage.py');m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init();plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='reader-editor-postbuild-controls02',dependency_file=[]));lock=open(m.STATE/'locks'/plan['workspace_lock_key'],'a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB);peers=[v for v in m.leases() if v.get('workspace')!=str(base)];own=512*1024**2;free=m.free();required=sum(v.get('estimate_incremental_bytes',0) for v in peers)+own+4*1024**3;assert free>=required,'Original capacity admission blocked';lease=m.STATE/'leases'/(plan['job_key']+'.json');record={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-python-metadata-controls'};m.atomic(lease,record);m.log(record);code=1
try:
 fixture=root/'Tests/HQ/original-editor-postbuild-provenance-45c2.json';previous=fixture.read_bytes();before=json.loads(previous)
 actual=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer/build/application50b-postbuild01-evidence/postbuild-execution.json');raw=actual.read_bytes();assert hashlib.sha256(raw).hexdigest()=='4ab6220bbae7ff2fd22154b0bf24d19e95c5c70b85f9313f50e4b486643171b0';post=json.loads(raw)
 diff=[]
 for name,row in post['original_inputs']['compiler_graph_inputs'].items():
  old=before['postbuild']['original_inputs']['compiler_graph_inputs'][name]
  if old!=row:diff.append({'path':name,'previous_mtime_ns':old['mtime_ns'],'actual_mtime_ns':row['mtime_ns']})
 corrected={**before,'postbuild':post};(base/'candidate01/FIXTURE-before-correction.json').write_bytes(previous)
 correction={'reason':'V8 JSON numeric transport rounded nanosecond integers; restore direct Python parsing of exact original source bytes','actual_receipt_sha256':hashlib.sha256(raw).hexdigest(),'affected_graph_timestamps':diff,'production_source_modified':False,'temporary_directory_fix':'Set explicit physical TMPDIR beneath owned candidate02; preserve original alias-rejection guards and old test bodies'}
 (base/'candidate01/FIXTURE-CORRECTION.json').write_text(json.dumps(correction,indent=2)+'\n');fixture.write_text(json.dumps(corrected,indent=2,sort_keys=True)+'\n')
 out=base/'candidate02';out.mkdir();tmp=out/'tmp';tmp.mkdir()
 env={**os.environ,'PYTHONDONTWRITEBYTECODE':'1','TMPDIR':str(tmp.resolve())}
 (out/'ADMISSION.json').write_text(json.dumps({'utc':m.utc(),'free':free,'required':required,'own':own,'peers':[{'job':v.get('job_key'),'remaining':v.get('estimate_incremental_bytes',0)} for v in peers],'TMPDIR':env['TMPDIR']},indent=2)+'\n')
 py='/opt/homebrew/opt/python@3.12/libexec/bin/python3';commands=[('same-six',[py,'-B',str(base/'baseline/postbuild_rejection_baseline.py'),str(root)]),('current-and-legacy',[py,'-B','-m','unittest','test_original_editor_postbuild_control','test_original_editor_external_debug_control','test_original_editor_archived_application_admission','test_original_editor_local_admission'])];results=[]
 for label,argv in commands:
  started=time.monotonic()
  with (out/(label+'-stdout.log')).open('wb') as stdout,(out/(label+'-stderr.log')).open('wb') as stderr:
   child=subprocess.Popen(argv,stdout=stdout,stderr=stderr,cwd=str(root/'Scripts/CI'),env=env);record['child_pid']=child.pid;m.atomic(lease,record)
   try:rc=child.wait(timeout=60)
   except subprocess.TimeoutExpired:child.kill();child.wait();raise
  text=(out/(label+'-stderr.log')).read_text();matches=re.findall(r'Ran (\d+) tests?',text)
  results.append({'label':label,'argv':argv,'returncode':rc,'seconds':time.monotonic()-started,'tests':int(matches[-1]) if matches else None,'stdout_sha256':hashlib.sha256((out/(label+'-stdout.log')).read_bytes()).hexdigest(),'stderr_sha256':hashlib.sha256((out/(label+'-stderr.log')).read_bytes()).hexdigest()})
 result={'utc':m.utc(),'commands':results,'fixture_sha256':hashlib.sha256(fixture.read_bytes()).hexdigest(),'production_source_unchanged_since_candidate01':True,'native_builds':0,'native_acceptance':False};(out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result));assert all(x['returncode']==0 for x in results),'Focused controls failed; preserve result';code=0
finally:
 record.update(state='finished',exit_code=code,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0);record.pop('child_pid',None);m.atomic(lease,record);m.log(record);fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
