from pathlib import Path
import ast,datetime,fcntl,hashlib,json,os,runpy,shutil,stat,subprocess,sys,traceback,types
PY='/opt/homebrew/opt/python@3.12/bin/python3.12'
if sys.executable!=PY:os.execv(PY,[PY,'-B',__file__])
W=Path('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source')
READER=Path('/Users/m1/builds/otz-study-original-provider-derivation-e4c21e0a/source')
C=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01')
OUT=C/'study-derivation-input-closure03'
DECL='15e21f9990656108f754bbf381ab201b1d9ae6ae';SOURCE='129ac4bcac7c3e79f44c0271186faedd109b71a0';DERIVED='8e7f12845a3880c773a8245988d43c6ad681f9c8'
EXPECTED=json.loads("[\"Scripts/CI/study_layout_source_contract.py\",\"Scripts/CI/study_layout_original_derivation.py\",\"Scripts/CI/study-original-provider-derivation.inputs.json\",\"Tests/HQ/study-layout/original-provider-derivation/prepare_original_recipe_review.py\",\"Tests/HQ/study-layout/original-provider-derivation/run_original_provider_derivation.py\",\"Tests/HQ/study-layout/original-provider-derivation/ORIGINAL-CUSTODY.json\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/derive_original_extended_oracle.py\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/paired-mode/derive_original_paired_mode_oracle.py\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-final-flat-46ff0188/seal_final_original_provider_pack.py\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-RESULT.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-ADMISSION.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-LEASE-CLOSED.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-COMMAND.json\",\"docs/hq-integration/20261206-original-provider-derivation/RECIPE-REVIEW.json\",\"docs/hq-integration/20261206-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json\",\"docs/hq-integration/20261206-original-provider-derivation/RAW-INPUT-APPLICABILITY.json\",\"docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json\",\"docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDERR.txt\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDERR.txt\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDERR.txt\"]")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(raw):return hashlib.sha256(raw).hexdigest()
def git(root,*a):return subprocess.check_output(['git','-c','gc.auto=0',*a],cwd=root,env={**os.environ,'GIT_NO_LAZY_FETCH':'1','GIT_TERMINAL_PROMPT':'0'},timeout=45)
def save(n,v):(OUT/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
def blob(root,ref,name):
 line=git(root,'ls-tree','-l',ref,'--',name).decode().strip()
 left,path=line.split('\t');mode,kind,oid,size=left.split()
 assert path==name and kind=='blob'
 raw=git(root,'cat-file','blob',oid);assert len(raw)==int(size)
 return raw,{'path':name,'mode':mode,'kind':kind,'object':oid,'bytes':len(raw),'sha256':sha(raw)}
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project='Maktabah / Otzaria',profile='otz-study-input-closure03-e4c21e0a',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');lease=None;rc=1
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':64*1024**2,'declaration_source':DECL,'reader_source':SOURCE,'scope':'Read-only actual committed-input closure audit; no original derivation replay, source preparation, compiler or native/runtime acceptance'}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(W).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
 save('ADMISSION.json',{'at':now(),'free_bytes':free,'required_bytes':required,'incremental_bytes':64*1024**2,'os_margin_bytes':4*1024**3,'peers':peers})
 assert free>=required and not any(x.get('workspace')==str(W) for x in peers)
 assert git(W,'rev-parse','HEAD').decode().strip()==DECL and git(W,'status','--porcelain=v1','--untracked-files=all')==b''
 reader_head_before=git(READER,'rev-parse','HEAD').decode().strip()
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists()
 rec['state']='running';storage.atomic(lease,rec);save('START.json',rec)
 verifier_raw,verifier_row=blob(READER,SOURCE,'Scripts/CI/study_layout_original_derivation.py')
 constant_nodes=[n for n in ast.parse(verifier_raw).body if isinstance(n,ast.Assign)]
 namespace={}
 exec(compile(ast.Module(body=constant_nodes,type_ignores=[]),'immutable-verifier-constants','exec'),{'__builtins__':{'tuple':tuple,'range':range}},namespace)
 runtime=['Scripts/CI/study_layout_source_contract.py','Scripts/CI/study_layout_original_derivation.py',namespace['CONTRACT']]
 producers=[namespace['PRODUCER_ROOT']+n for n in namespace['PRODUCER_NAMES']]
 proofs=[namespace['PROOF_ROOT']+n for n in namespace['PROOF_NAMES']]
 actual=runtime+producers+proofs
 assert actual==EXPECTED and len(set(actual))==27
 contract_raw,contract_row=blob(READER,SOURCE,namespace['CONTRACT']);contract=json.loads(contract_raw)
 assert set(contract['proofs'])==set(namespace['PROOF_NAMES']) and set(contract['producerFiles'])==set(namespace['PRODUCER_NAMES'])
 assert contract['derivationSource']==DERIVED and contract['nativeUIAcceptance'] is False
 rows=[]
 for name in actual:
  raw,row=blob(READER,SOURCE,name);p=READER/name
  assert p.is_file() and not p.is_symlink() and p.resolve()==p and p.read_bytes()==raw
  if name.startswith(namespace['PRODUCER_ROOT']):expected=contract['producerFiles'][name[len(namespace['PRODUCER_ROOT']):]]
  elif name.startswith(namespace['PROOF_ROOT']):expected=contract['proofs'][name[len(namespace['PROOF_ROOT']):]]
  else:expected=None
  if expected is not None:assert expected=={'bytes':len(raw),'sha256':sha(raw)}
  rows.append(row)
 empties=[r for r in rows if r['bytes']==0]
 assert len(empties)==3 and all(r['path'].endswith('-STDERR.txt') and r['object']=='e69de29bb2d1d6434b8b29ae775ad8c2e48c5391' and r['sha256']=='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855' for r in empties)
 decl_raw,decl_row=blob(W,DECL,'Scripts/CI/reviewed_selected15_vendor.py')
 tree=ast.parse(decl_raw)
 local=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='LOCAL_RELEASE_INPUTS' for t in n.targets))
 assert local[-27:]==actual and len(local)==46 and len(set(local))==46
 old_review=json.loads((C/'source-review-plan05-7fb6edf9/REVIEW.json').read_bytes())
 sys.path.insert(0,str(W/'Scripts/CI'))
 gate=runpy.run_path(str(W/'Scripts/CI/final_integration_source.py'))
 preparer=runpy.run_path(str(W/'Scripts/CI/prepare-system-phase-source.py'))
 transition=gate['application_vendor_transition'](W,DECL,old_review['reviewed_vendor_source']);assert transition is not None
 provenance=list(preparer['VENDOR_PROVENANCE']);provenance +=[n for n in transition['profile_input_paths'] if n not in provenance]
 assert len(provenance)==115 and len(set(provenance))==115 and all(provenance.count(n)==1 for n in actual)
 previous=[n for n in provenance if n not in actual]
 assert len(previous)==88 and [n for n in previous if n!='Scripts/CI/glog-textual-headers.rb']==old_review['profile_input_additions']
 provider={p:git(READER,'rev-parse',SOURCE+':'+p).decode().strip() for p in contract['providerObjects']}
 derived={p:git(READER,'rev-parse',DERIVED+':'+p).decode().strip() for p in contract['providerObjects']}
 assert len(provider)==7 and provider==derived==contract['providerObjects']
 audit=json.loads(git(READER,'show',SOURCE+':'+namespace['PROOF_ROOT']+'SOURCE-CONTRACT-AUDIT.json'))
 audit_source=[]
 for name,binding in audit['files'].items():
  raw,row=blob(READER,SOURCE,name);assert {'bytes':len(raw),'sha256':sha(raw)}==binding['current']
  assert any(name.startswith(prefix+'/') for prefix in [*old_review['application_trees'],'Maktabah-iOSNativeTests']), name
  audit_source.append(row)
 assert git(READER,'rev-parse',SOURCE+':Maktabah-iOSNativeTests').decode().strip()==old_review['native_test_tree']
 reader_head_after=git(READER,'rev-parse','HEAD').decode().strip()
 # The independently owned live branch may advance; every consumed immutable blob and physical byte is bound above.
 assert git(READER,'diff',SOURCE,reader_head_after,'--',*actual)==b''
 result={'status':'EXACT_ACTUAL_INTAKE_CLOSURE_AND_ORIGINAL_ORDER_PASS','declaration_source':DECL,'reader_source':SOURCE,'reader_head_before':reader_head_before,'reader_head_after':reader_head_after,'derivation_source':DERIVED,'declaration':decl_row,'input_rows':rows,'actual_consumed_paths':actual,'runtime_count':len(runtime),'producer_count':len(producers),'proof_count':len(proofs),'authentic_empty_proofs':empties,'original_provenance':provenance,'provenance_count':len(provenance),'all_previous88_preserved_in_order':True,'provider_objects_equal':provider,'audited_source_files_covered_by_original_application_and_native_test_trees':audit_source,'source_preparer_sha256':sha((W/'Scripts/CI/prepare-system-phase-source.py').read_bytes()),'supporting_only_paths_excluded':['RAW-ARCHIVE-MANIFEST.json','DERIVATION-RAW.tgz','HANDOFF.md'],'original_derivation_replayed':False,'reader_negative_controls_status':'PENDING_OWNER_REPORT','native_or_UI_acceptance':False}
 save('CLOSURE.json',result)
 rec.update(status=result['status'],closure_sha256=sha((OUT/'CLOSURE.json').read_bytes()),actual_input_count=27,original_provenance_count=115,empty_proof_files=3,provider_objects_equal=True,native_or_UI_acceptance=False)
 rc=0
except BaseException as e:
 traceback.print_exc();rec.update(status='FAILED',error=type(e).__name__+': '+str(e))
finally:
 rec.update(state='finished',finished=now(),exit_code=rc,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(W).free)
 if lease:storage.atomic(lease,rec)
 save('RESULT.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(rc)
