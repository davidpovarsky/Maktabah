import sys,os,pathlib,subprocess,json,hashlib,runpy,time,traceback,stat
if sys.version_info<(3,12):os.execv('/opt/homebrew/bin/python3.12',['/opt/homebrew/bin/python3.12',__file__])
r=pathlib.Path('/Users/m1/builds/otzaria-system-integration-20261130/native-r1')
pre=pathlib.Path('/Users/m1/builds/otzaria-system-release-preflight-33gglhby')
head='255c2919ed57c9158500f32b5cd4bba17e52e380';base='ec8a92f5f74d05ce8ac4a17ad8932df66f8e6744'
out=r/'build/system-r1-final-source-255c2919';out.mkdir(exist_ok=False)
script=pre/'verify-r1-final-frozen-source-255c2919.py';script.write_bytes(pathlib.Path(__file__).read_bytes())
os.environ.update(GIT_ATTR_NOSYSTEM='1',EXPECTED_CHECKOUT_SHA=head,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer')
os.chdir(r);sys.path.insert(0,str(r/'Scripts/CI'))
def g(*a,raw=False):
 p=subprocess.run(['git','-C',str(r),*a],capture_output=True,timeout=90)
 assert p.returncode==0,p.stderr.decode(errors='replace')[-1600:]
 return p.stdout if raw else p.stdout.decode().strip()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(name,obj):(out/name).write_text(json.dumps(obj,ensure_ascii=False,indent=2,default=str)+'\n')
receipt={'started_at':time.time(),'checkout_before':g('rev-parse','HEAD'),'script_sha256':digest(script),'source_only':True,'native_app_build':'NOT_RUN','native_ui':'NOT_RUN','performance':'NOT_RUN'}
try:
 assert receipt['checkout_before']==base
 b=pre/'r1-255c2919-from-ec8a92f5.bundle'
 assert digest(b)=='751995c64506672855bf6fbd4ffa766109ccce31c5885f15b33b1dc3cc4cf036'
 generated=['Maktabah.xcodeproj/project.pbxproj','Source/PrivacyInfo.xcprivacy']
 receipt['generated_inputs_before']={p:digest(r/p) for p in generated}
 g('bundle','verify',str(b));g('fetch',str(b),'HEAD')
 assert g('rev-parse','FETCH_HEAD')==head
 for p in ['Source','Vendor','Maktabah.xcodeproj','Podfile','Scripts/Native/react-native-host-config.cjs']:
  assert g('rev-parse',base+':'+p)==g('rev-parse',head+':'+p),p
 g('switch','-c','diagnostic-r1-finaltoc-255c2919',head)
 for p,h in receipt['generated_inputs_before'].items():assert digest(r/p)==h,p
 p='docs/hq-integration/wave2-20261127/library/sqlite-wait-collector/source-controls.py'
 path=r/p;expected_mode=g('ls-tree','HEAD','--',p).split()[0]
 assert path.read_bytes()==g('show','HEAD:'+p,raw=True)
 before=stat.S_IMODE(path.stat().st_mode);target=0o755 if expected_mode=='100755' else 0o644
 if before!=target:path.chmod(target)
 receipt['exact_file_mode_restore']={'path':p,'sha256':digest(path),'git_mode':expected_mode,'before':oct(before),'after':oct(stat.S_IMODE(path.stat().st_mode))}
 assert set(g('diff','--name-only').splitlines())==set(generated)
 receipt['checkout_after']=g('rev-parse','HEAD')
 checks={}
 def check(name,fn):
  start=time.monotonic()
  try:
   value=fn();save(name+'.json',value);checks[name]={'status':'PASS','seconds':round(time.monotonic()-start,3)}
   return value
  except Exception as exc:
   value={'status':'FAIL','error':type(exc).__name__+': '+str(exc),'traceback':traceback.format_exc()}
   save(name+'.json',value);checks[name]={'status':'FAIL','error':value['error'],'seconds':round(time.monotonic()-start,3)};return None
 cfg=json.loads((r/'Scripts/CI/hq-stage2-focused-apple.inputs.json').read_text())
 module=runpy.run_path(str(r/'Scripts/CI/final_integration_source.py'))
 v=check('final-integration-source',lambda:module['verify'](r,r/cfg['final_product_source']['manifest'],cfg['final_product_source']['sha256']))
 if v:receipt['verified_product_records']=v['additional_product_objects_verified']
 v32=runpy.run_path(str(r/'Scripts/CI/reader-full-v32-ui-observation.py'))
 check('reader-v32-frozen-inputs',lambda:v32['source_context'](True))
 v40=runpy.run_path(str(r/'Scripts/CI/reader-full-v40-ui-observation.py'));core=v40['load_core']()
 check('reader-v40-frozen-inputs',lambda:core.source_context(require_frozen=True))
 study=runpy.run_path(str(r/'Scripts/CI/production-study-v40-ui.py'))
 study_core=study['load_core']()
 phases=study['PHASES'];unique=set()
 for phase in phases:
  value=check('study-'+phase+'-frozen-inputs',lambda phase=phase:study['source_context'](study_core,phase,True))
  if value:unique.update(value['executed_case_ids'])
 receipt['production_study_source_phases']=len(phases);receipt['production_study_unique_selectors']=len(unique)
 perf=runpy.run_path(str(r/'Scripts/CI/reader-v40-perbook-mode-performance.py'))
 perf_core=perf['support']('reader-full-v40-ui-observation.py').load_core()
 pv=check('perf-original-frozen-inputs',lambda:perf['source_context'](perf_core,True))
 if pv:receipt['performance_registered_measurement_selectors']=len(pv['selected_measurement_cases'])
 receipt['checks']=checks
 assert all(c['status']=='PASS' for c in checks.values()),'Canonical frozen-source check failed'
 receipt['status']='ORIGINAL_CANONICAL_SOURCE_CHECKS_PASS_NATIVE_NOT_RUN'
except Exception as exc:
 receipt.update(status='FAIL',error=type(exc).__name__+': '+str(exc),traceback=traceback.format_exc())
finally:
 receipt['finished_at']=time.time();save('RESULT.json',receipt)
 print(json.dumps({k:v for k,v in receipt.items() if k not in ['traceback','generated_inputs_before']},ensure_ascii=False))
sys.exit(0 if receipt['status']=='ORIGINAL_CANONICAL_SOURCE_CHECKS_PASS_NATIVE_NOT_RUN' else 1)
