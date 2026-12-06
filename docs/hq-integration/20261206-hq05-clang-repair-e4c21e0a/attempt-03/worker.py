from pathlib import Path
import datetime,hashlib,json,subprocess,sys,os
W=Path('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source')
R=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
O=Path(__file__).parent
tmp=O/'tmp';tmp.mkdir();os.environ['TMPDIR']=str(tmp.resolve(strict=True))
sys.path.insert(0,str(W/'Scripts/CI'))
import original_editor_host_clang_context as host
tests=['test_original_editor_application_clang_context.py','test_original_editor_sdk_routes.py',
       'test_original_editor_hosted_device_signature.py']
results=[]
for name in tests:
 with (O/(name+'.log')).open('wb') as f:
  r=subprocess.run([sys.executable,'-B',str(W/'Scripts/CI'/name)],cwd=W,stdout=f,stderr=subprocess.STDOUT,timeout=90)
 results.append({'test':name,'exit_code':r.returncode})
 print(json.dumps(results[-1]),flush=True)
report=json.loads((R/'build/hq-stage2/result.json').read_bytes())
admitted=report['original_editor_distribution']
observed=host.project_application_context(R,R/admitted['distribution_root'],
 admitted['clang_import_context'],admitted['host_clang_context'],
 admitted['shared_package_policy']['identical_revisions'],admitted['shared_host_sources'])
(O/'ACTUAL-PROJECTED-CONTEXT.json').write_text(json.dumps(observed,sort_keys=True,indent=2)+'\n')
actual=host.observe_application_maps(R,observed,R/'build/DerivedData/Build/Intermediates.noindex','iphonesimulator')
(O/'ACTUAL-GENERATED-MAPS.json').write_text(json.dumps(actual,sort_keys=True,indent=2)+'\n')
previous=json.loads((O.parent/'clang-ownership-e4c21e0a-02/RESULT.json').read_bytes())
assert previous['modified_sources']['Scripts/CI/hq-original-editor-app-target.rb']==hashlib.sha256((W/'Scripts/CI/hq-original-editor-app-target.rb').read_bytes()).hexdigest()
assert previous['modified_sources']['Scripts/CI/original_editor_device_signature.py']==hashlib.sha256((W/'Scripts/CI/original_editor_device_signature.py').read_bytes()).hexdigest()
results.extend([{**row,'reuse':'EXACT_UNCHANGED_SOURCE_FROM_ATTEMPT02'} for row in previous['tests'] if row['test'] in ['original-ruby-syntax','test_original_editor_device_signature.py']])
code=0 if all(v['exit_code']==0 for v in results) else 1
result={'status':'TARGETED_CONTROLS_AND_ACTUAL_DECLARATION_PROJECTION_PASS' if code==0 else 'TARGETED_CONTROL_FAILURE',
 'scope':'SOURCE_DECLARATIONS_AND_FOCUSED_COMPILER_ONLY_NOT_APP_OR_RUNTIME_ACCEPTANCE','tests':results,
 'actual_generated_maps':actual,'source_sha_before_edit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=W,text=True).strip(),
 'modified_sources':{str(p.relative_to(W)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [
 W/'Scripts/CI/original_editor_host_clang_context.py',W/'Scripts/CI/hq-original-editor-app-target.rb',
 W/'Scripts/CI/hq-original-editor-distribution.py',W/'Scripts/CI/original_editor_device_signature.py']},
 'finished':datetime.datetime.now(datetime.timezone.utc).isoformat()}
(O/'RESULT.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':result['status'],'tests':results}),flush=True)
raise SystemExit(code)
