from pathlib import Path
import os,sys,json,hashlib,subprocess,fcntl,types,importlib.util,traceback,time,re,resource,platform
sys.dont_write_bytecode=True;os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-study-menu-82e3b3e5');r=base/'source';stage='baseline02'
out=base/stage
if out.exists():raise RuntimeError('Preserve existing baseline')
out.mkdir()
guard=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guard))
sp=importlib.util.spec_from_file_location('study_menu_baseline02_storage',guard/'mac_storage.py');m=importlib.util.module_from_spec(sp);sys.modules[sp.name]=m;sp.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='study-host-menu-baseline02-20261205',dependency_file=[]))
lock=open(m.STATE/'locks'/plan['workspace_lock_key'],'a+');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get('workspace')!=str(base)];free=m.free();reserved=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers)
a={'at':m.utc(),'free_bytes':free,'peer_remaining_bytes':reserved,'own_incremental_bytes':own,'os_margin_bytes':4*1024**3,'required_bytes':reserved+own+4*1024**3,'status':'ADMITTED' if free>=reserved+own+4*1024**3 else 'HOLD','peers':[{'job_key':x.get('job_key'),'workspace':x.get('workspace'),'estimate_incremental_bytes':x.get('estimate_incremental_bytes')} for x in peers]}
m.atomic(out/'ADMISSION.json',a);print(json.dumps(a),flush=True)
if a['status']!='ADMITTED':raise SystemExit(79)
lp=m.STATE/'leases'/(plan['job_key']+'.json');lease={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-binding-regression'};m.atomic(lp,lease);rc=99
try:
 host=r/'Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift';controller=r/'Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift'
 if hashlib.sha256(host.read_bytes()).hexdigest()!='224cd286e4617367e4d3a12ff5bbcc699ff365007fd84763869b4f56eb0f049c':raise RuntimeError('Not original baseline')
 pkg=base/'package';generated=pkg/'Tests/StudyHostSelectionBindingTests.swift'
 exporter=r/'Tests/HQ/study-layout/export_study_host_selection_tests.py'
 before=list((base/'baseline/fixture-backup').glob('*.bak.*'))
 if len(before)!=1:raise RuntimeError('Expected the single preserved fixture correction')
 original=before[0].read_text();fixed=exporter.read_text()
 if original.replace('@MainActor private final class MenuSelectionProbe {','@MainActor private struct MenuSelectionProbe {')!=fixed:raise RuntimeError('Only the fixture host kind may change')
 m.atomic(base/'FIXTURE-CORRECTION.json',{'change':'Test boundary class to struct, matching actual SwiftUI host; twelve assertions/method bodies unchanged','before_sha256':hashlib.sha256(original.encode()).hexdigest(),'after_sha256':hashlib.sha256(fixed.encode()).hexdigest(),'first_attempt_native_test_methods_executed':0,'report_parser':'Literal closing-bracket regex corrected; no test assertion changes'})
 expcmd=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(exporter),'--source',str(host),'--controller',str(controller),'--output',str(generated)]
 export=subprocess.run(expcmd,capture_output=True,text=True,timeout=15)
 (out/'export.log').write_text(export.stdout+export.stderr)
 if export.returncode:raise RuntimeError('Original body export failed')
 for p in [generated,generated.with_suffix('.json'),pkg/'Package.swift']:(out/p.name).write_bytes(p.read_bytes())
 env=dict(os.environ,GIT_OPTIONAL_LOCKS='0',CLANG_MODULE_CACHE_PATH=str(base/'clang-module-cache'),SWIFTPM_MODULECACHE_OVERRIDE=str(base/'swift-module-cache'))
 compiler=subprocess.run(['xcrun','swift','--version'],env=env,capture_output=True,text=True,timeout=15)
 (out/'compiler.log').write_text(compiler.stdout+compiler.stderr)
 if compiler.returncode:raise RuntimeError('Compiler inventory failed')
 cmd=['xcrun','swift','test','--package-path',str(pkg),'--scratch-path',str(base/'swift-build'),'--jobs','1','--filter','StudyHostSelectionBindingTests']
 m.atomic(out/'COMMAND.json',{'argv':cmd,'cwd':str(r),'DEVELOPER_DIR':env['DEVELOPER_DIR'],'CLANG_MODULE_CACHE_PATH':env['CLANG_MODULE_CACHE_PATH'],'SWIFTPM_MODULECACHE_OVERRIDE':env['SWIFTPM_MODULECACHE_OVERRIDE'],'platform':platform.platform(),'native_scope':'macOS SwiftUI.Binding component only'})
 start=time.monotonic()
 with (out/'raw.log').open('wb') as log:
  child=subprocess.Popen(cmd,cwd=r,env=env,stdout=log,stderr=subprocess.STDOUT)
  lease['child_pid']=child.pid;m.atomic(lp,lease)
  code=child.wait(timeout=480)
 lease.pop('child_pid',None);m.atomic(lp,lease)
 raw=(out/'raw.log').read_bytes();txt=raw.decode(errors='replace')
 cases=re.findall(r"Test Case .* (test[A-Za-z0-9_]+)\]' (passed|failed)",txt)
 if not cases:
  cases=re.findall(r"Test Case '[^']* (test[A-Za-z0-9_]+)\]' (passed|failed)",txt)
 result={'source_sha256':hashlib.sha256(host.read_bytes()).hexdigest(),'controller_sha256':hashlib.sha256(controller.read_bytes()).hexdigest(),'returncode':code,'elapsed_seconds':time.monotonic()-start,'raw_sha256':hashlib.sha256(raw).hexdigest(),'cases':cases,'passed':sum(v=='passed' for _,v in cases),'failed':sum(v=='failed' for _,v in cases),'compiler':compiler.stdout.strip(),'peak_child_rss_bytes':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'rendered_menu':False,'full_application_acceptance':False}
 m.atomic(out/'RESULT.json',result);print(json.dumps(result),flush=True);print('\n'.join(txt.splitlines()[-22:]),flush=True)
 if code!=1 or len(cases)!=12 or result['passed']!=8 or result['failed']!=4:raise RuntimeError('Baseline does not match expected twelve-case source reproduction; preserve raw')
 rc=0
except BaseException as e:
 m.atomic(out/'FAILURE.json',{'error':str(e),'traceback':traceback.format_exc()});raise
finally:
 lease.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0);m.atomic(lp,lease);m.log({'event':'study-host-menu-baseline-finished','workspace':str(base),'job_key':plan['job_key'],'exit_code':rc});fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
