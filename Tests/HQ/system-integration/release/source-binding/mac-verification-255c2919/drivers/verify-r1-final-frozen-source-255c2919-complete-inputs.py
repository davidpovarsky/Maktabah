import sys,os,pathlib,subprocess,json,hashlib,runpy,time,traceback
if sys.version_info<(3,12):os.execv('/opt/homebrew/bin/python3.12',['/opt/homebrew/bin/python3.12',__file__])
r=pathlib.Path('/Users/m1/builds/otzaria-system-integration-20261130/native-r1')
pre=pathlib.Path('/Users/m1/builds/otzaria-system-release-preflight-33gglhby')
head='255c2919ed57c9158500f32b5cd4bba17e52e380'
out=r/'build/system-r1-final-source-255c2919-complete-inputs';out.mkdir(exist_ok=False)
script=pre/'verify-r1-final-frozen-source-255c2919-complete-inputs.py';script.write_bytes(pathlib.Path(__file__).read_bytes())
os.environ.update(GIT_ATTR_NOSYSTEM='1',EXPECTED_CHECKOUT_SHA=head,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer')
os.chdir(r);sys.path.insert(0,str(r/'Scripts/CI'))
def g(*a,raw=False):
 p=subprocess.run(['git','-C',str(r),*a],capture_output=True,timeout=90)
 assert p.returncode==0,p.stderr.decode(errors='replace')[-1600:]
 return p.stdout if raw else p.stdout.decode().strip()
def sha(raw):return hashlib.sha256(raw).hexdigest()
def save(name,obj):(out/name).write_text(json.dumps(obj,ensure_ascii=False,indent=2,default=str)+'\n')
receipt={'started_at':time.time(),'checkout':g('rev-parse','HEAD'),'script_sha256':sha(script.read_bytes()),'source_only':True,'native_app_build':'NOT_RUN','native_ui':'NOT_RUN','performance':'NOT_RUN','prior_materialization_failure':'build/system-r1-final-source-255c2919/RESULT.json'}
try:
 assert receipt['checkout']==head
 binding=runpy.run_path(str(r/'Scripts/CI/final_integration_source.py'))
 study=runpy.run_path(str(r/'Scripts/CI/production-study-v40-ui.py'))
 perf=runpy.run_path(str(r/'Scripts/CI/reader-v40-perbook-mode-performance.py'))
 candidate=set()
 def collect(v):
  if isinstance(v,str):
   if v.startswith(('.github/','Scripts/','docs/','Source/','Vendor/','Tests/','Maktabah-iOS')) and '\n' not in v and ' ' not in v:candidate.add(v)
  elif isinstance(v,dict):
   for k,x in v.items():collect(k);collect(x)
  elif isinstance(v,(list,tuple,set)):
   for x in v:collect(x)
 for name in ['final-integration-source.inputs.json','hq-stage2-focused-apple.inputs.json','reader-full-v32-ui-observation.inputs.json','reader-full-v40-ui-observation.inputs.json']:
  collect(json.loads((r/'Scripts/CI'/name).read_text()))
 for m in [binding,study,perf]:
  for k,v in m.items():
   if not k.startswith('__'):collect(v)
 materialized=[]
 for name in sorted(candidate):
  path=r/name
  if path.exists():
   assert not path.is_symlink(),name
   continue
  entry=g('ls-tree','HEAD','--',name)
  if not entry:continue
  prefix,observed=entry.split('\t',1);mode,kind,obj=prefix.split()
  if kind!='blob':continue
  assert observed==name and mode in ['100644','100755'],name
  size=int(g('cat-file','-s',obj))
  import shutil
  assert size+2*1024*1024*1024<shutil.disk_usage(r).free,('insufficient physical staging margin',name,size)
  raw=g('cat-file','blob',obj,raw=True);assert len(raw)==size
  path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(raw);path.chmod(0o755 if mode=='100755' else 0o644)
  assert g('hash-object','--no-filters',str(path))==obj
  materialized.append({'path':name,'object':obj,'mode':mode,'bytes':size,'sha256':sha(raw)})
 save('exact-registered-input-materialization.json',{'source':head,'count':len(materialized),'files':materialized,'changes_to_git_source':False})
 receipt['materialized_exact_registered_inputs']=len(materialized)
 checks={}
 def check(name,fn):
  start=time.monotonic()
  try:
   value=fn();save(name+'.json',value);checks[name]={'status':'PASS','seconds':round(time.monotonic()-start,3)};return value
  except Exception as exc:
   value={'status':'FAIL','error':type(exc).__name__+': '+str(exc),'traceback':traceback.format_exc()}
   save(name+'.json',value);checks[name]={'status':'FAIL','error':value['error'],'seconds':round(time.monotonic()-start,3)};return None
 cfg=json.loads((r/'Scripts/CI/hq-stage2-focused-apple.inputs.json').read_text())
 v=check('final-integration-source',lambda:binding['verify'](r,r/cfg['final_product_source']['manifest'],cfg['final_product_source']['sha256']))
 if v:receipt['verified_product_records']=v['additional_product_objects_verified']
 v32=runpy.run_path(str(r/'Scripts/CI/reader-full-v32-ui-observation.py'))
 check('reader-v32-frozen-inputs',lambda:v32['source_context'](True))
 v40=runpy.run_path(str(r/'Scripts/CI/reader-full-v40-ui-observation.py'));core=v40['load_core']()
 check('reader-v40-frozen-inputs',lambda:core.source_context(require_frozen=True))
 _,study_core=study['load_core']()
 phases=study['PHASES'];unique=set()
 for phase in phases:
  value=check('study-'+phase+'-frozen-inputs',lambda phase=phase:study['source_context'](study_core,phase,True))
  if value:unique.update(value['executed_case_ids'])
 receipt['production_study_source_phases']=len(phases);receipt['production_study_unique_selectors']=len(unique)
 perf_core=perf['support']('reader-full-v40-ui-observation.py').load_core()
 pv=check('perf-original-frozen-inputs',lambda:perf['source_context'](perf_core,True))
 if pv:receipt['performance_registered_measurement_selectors']=len(pv['selected_measurement_cases'])
 receipt['checks']=checks
 assert all(c['status']=='PASS' for c in checks.values()),'Canonical frozen-source check failed'
 receipt['status']='ORIGINAL_CANONICAL_SOURCE_CHECKS_PASS_NATIVE_NOT_RUN'
except Exception as exc:
 receipt.update(status='FAIL',error=type(exc).__name__+': '+str(exc),traceback=traceback.format_exc())
finally:
 receipt['finished_at']=time.time()
 if 'materialized' in locals():save('exact-registered-input-materialization.json',{'source':head,'count':len(materialized),'files':materialized,'changes_to_git_source':False})
 save('RESULT.json',receipt)
 print(json.dumps({k:v for k,v in receipt.items() if k!='traceback'},ensure_ascii=False))
sys.exit(0 if receipt['status']=='ORIGINAL_CANONICAL_SOURCE_CHECKS_PASS_NATIVE_NOT_RUN' else 1)
