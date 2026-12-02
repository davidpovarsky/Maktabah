import os,sys,subprocess,json,hashlib,runpy,time,traceback
from pathlib import Path
r=Path('/mnt/development/projects/worktrees/Maktabah-otz-pro03-next-r2-20261201')
head='6383060db961e5e881e4c1fe2ca9e55876b77907';expected='6a84cfb4d25e260cc2d4097a2d1fb6db9caffc9e83d9c1993d105c5cb6558ec0'
os.environ.update(GIT_ATTR_NOSYSTEM='1',GIT_TERMINAL_PROMPT='0',GIT_OPTIONAL_LOCKS='0',GIT_NO_LAZY_FETCH='1')
sys.dont_write_bytecode=True
def g(*a):return subprocess.check_output(['git','-c','gc.auto=0','-C',str(r),*a],timeout=90)
def sh(b):return hashlib.sha256(b).hexdigest()
out=r/'build/otz-pro03-combined-source-20261202/full-original-gate-attempt1';out.mkdir(parents=True,exist_ok=False)
record={'head':head,'application_source':'4e7262920401d3cc8766b116f854404f45bf0f63','started_at':time.time(),'source_only':True,'native_executions':0,'sdk_admission_granted':False}
materialized=[]
try:
 assert g('rev-parse','HEAD').decode().strip()==head
 assert not g('status','--porcelain')
 for p,h in {'Scripts/CI/final_integration_source.py':'f5185dd3ebde805bf50b7eb026d73d1d8d88a6c9382977f382658fb782042d55','Scripts/CI/reviewed_system_vendor.py':'e814101c0bee93a66618bc42c7a27543f22162e4d057326153e405d84b4d0f00'}.items():
  b=(r/p).read_bytes();assert b==g('show',head+':'+p) and sh(b)==h,p
 candidates=set()
 def collect(v):
  if isinstance(v,str):
   if v.startswith(('.github/','Scripts/','docs/','Source/','Vendor/','Tests/','Maktabah-iOS')) and '\n' not in v and ' ' not in v and '..' not in Path(v).parts:candidates.add(v)
  elif isinstance(v,dict):
   for k,x in v.items():collect(k);collect(x)
  elif isinstance(v,(list,tuple,set)):
   for x in v:collect(x)
 bindings=['Scripts/CI/final-integration-source.inputs.json','Scripts/CI/hq-stage2-focused-apple.inputs.json','Scripts/CI/hq-stage2-otzaria-test-additions.json','Scripts/CI/reviewed-vendor-source.inputs.json','Scripts/CI/reviewed-vendor-semantics.inputs.json','Scripts/CI/reviewed-hanlin-consumer.inputs.json','Scripts/CI/reviewed-system-vendor.inputs.json']
 for p in bindings:
  b=g('show',head+':'+p);collect(json.loads(b));candidates.add(p)
 for row in g('ls-tree','-r','-z',head,'--','Vendor').split(b'\0'):
  if row:
   meta,name=row.decode().split('\t',1)
   if meta.split()[1]=='blob':candidates.add(name)
 for name in sorted(candidates):
  entry=g('ls-tree',head,'--',name).decode().strip()
  if not entry:continue
  meta,observed=entry.split('\t',1);mode,kind,obj=meta.split()
  if kind!='blob':continue
  assert observed==name and mode in ['100644','100755'],name
  path=r/name
  assert not any((r/Path(*Path(name).parts[:i])).is_symlink() for i in range(1,len(Path(name).parts)+1)),name
  if path.exists():
   assert path.is_file() and g('hash-object','--no-filters',str(path)).decode().strip()==obj,name
   continue
  raw=g('cat-file','blob',obj)
  path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(raw);path.chmod(0o755 if mode=='100755' else 0o644)
  assert g('hash-object','--no-filters',str(path)).decode().strip()==obj,name
  materialized.append({'path':name,'mode':mode,'object':obj,'bytes':len(raw),'sha256':sh(raw)})
 (out/'EXACT-MATERIALIZATION.json').write_text(json.dumps({'head':head,'files':materialized},indent=2)+'\n')
 assert not g('status','--porcelain')
 sys.path.insert(0,str(r/'Scripts/CI'))
 module=runpy.run_path(str(r/'Scripts/CI/final_integration_source.py'))
 value=module['verify'](r,r/'Scripts/CI/final-integration-source.inputs.json',expected)
 result=(json.dumps(value,ensure_ascii=False,sort_keys=True,indent=2)+'\n').encode();(out/'ORIGINAL_RESULT.json').write_bytes(result)
 assert g('rev-parse','HEAD').decode().strip()==head and not g('status','--porcelain')
 record.update(status='PASS',manifest_sha256=expected,original_result_sha256=sh(result),source_rows=value['additional_product_objects_verified'],new_native_build_required=value['new_native_build_required'],native_stageb_qualified=value['native_stageb_qualified'],original_verifier_sha256=sh((r/'Scripts/CI/final_integration_source.py').read_bytes()))
except Exception as exc:
 record.update(status='FAIL',error=type(exc).__name__+': '+str(exc),traceback=traceback.format_exc())
finally:
 record.update(finished_at=time.time(),materialized_original_inputs=len(materialized))
 (out/'RESULT.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(record,ensure_ascii=False))
raise SystemExit(0 if record.get('status')=='PASS' else 1)
