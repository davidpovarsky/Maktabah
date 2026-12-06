from pathlib import Path
import ast,datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,traceback,types
PY='/opt/homebrew/opt/python@3.12/bin/python3.12'
if sys.executable!=PY:os.execv(PY,[PY,'-B',__file__])
W=Path('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source')
OUT=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/study-derivation-input-declaration01')
OLD='84622a499d6192de66be9367668fb7a15b54a6bf'
BRANCH='otz/study-derivation-inputs-e4c21e0a'
NAME='Scripts/CI/reviewed_selected15_vendor.py'
ADDITIONS=json.loads("[\"Scripts/CI/study_layout_source_contract.py\",\"Scripts/CI/study_layout_original_derivation.py\",\"Scripts/CI/study-original-provider-derivation.inputs.json\",\"Tests/HQ/study-layout/original-provider-derivation/prepare_original_recipe_review.py\",\"Tests/HQ/study-layout/original-provider-derivation/run_original_provider_derivation.py\",\"Tests/HQ/study-layout/original-provider-derivation/ORIGINAL-CUSTODY.json\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/derive_original_extended_oracle.py\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-original/paired-mode/derive_original_paired_mode_oracle.py\",\"Tests/HQ/study-layout/original-provider-derivation/recipes/source-inputs/extended-final-flat-46ff0188/seal_final_original_provider_pack.py\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-RESULT.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-ADMISSION.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-LEASE-CLOSED.json\",\"docs/hq-integration/20261206-original-provider-derivation/DERIVATION-COMMAND.json\",\"docs/hq-integration/20261206-original-provider-derivation/RECIPE-REVIEW.json\",\"docs/hq-integration/20261206-original-provider-derivation/SOURCE-CONTRACT-AUDIT.json\",\"docs/hq-integration/20261206-original-provider-derivation/RAW-INPUT-APPLICABILITY.json\",\"docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-SEALER-AUDIT.json\",\"docs/hq-integration/20261206-original-provider-derivation/ORIGINAL-CUSTODY-RECOVERY.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-01-STDERR.txt\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-02-STDERR.txt\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-CONTEXT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDOUT.json\",\"docs/hq-integration/20261206-original-provider-derivation/STAGE-03-STDERR.txt\"]")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def write(n,v):(OUT/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
def git(*args):return subprocess.check_output(['git','-c','gc.auto=0',*args],cwd=W,env={**os.environ,'GIT_TERMINAL_PROMPT':'0','GIT_ATTR_NOSYSTEM':'1'},timeout=120)
def declaration(raw):
 tree=ast.parse(raw)
 nodes=[n for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='LOCAL_RELEASE_INPUTS' for t in n.targets)]
 assert len(nodes)==1
 value=ast.literal_eval(nodes[0].value)
 assert isinstance(value,list) and all(isinstance(x,str) for x in value)
 return tree,nodes[0],value
OUT.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project='Maktabah / Otzaria',profile='otz-study-derivation-input-declaration01-e4c21e0a',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');lease=None;rc=1
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':64*1024**2,'scope':'Additive source-input declaration only; no source preparation/resolver/compiler/native/runtime acceptance'}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(W).free
 required=64*1024**2+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
 write('ADMISSION.json',{'at':now(),'free_bytes':free,'required_bytes':required,'peers':peers,'incremental_bytes':64*1024**2,'os_margin_bytes':4*1024**3})
 assert free>=required and not any(x.get('workspace')==str(W) for x in peers)
 assert git('rev-parse','HEAD').decode().strip()==OLD and git('status','--porcelain=v1','--untracked-files=all')==b''
 raw=(W/NAME).read_bytes();assert sha(raw)=='6c7689b2ac01e66ba3537e34cd7aa2b44f305d8d3e2e6fe39302cfef65826ce1'
 tree,node,before=declaration(raw)
 assert len(ADDITIONS)==27 and len(set(ADDITIONS))==27 and not set(before)&set(ADDITIONS)
 assert len(before)==19
 lease=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists()
 rec['state']='running';storage.atomic(lease,rec);write('START.json',rec)
 git('switch','-c',BRANCH,OLD)
 old=b'    "Scripts/CI/glog-textual-headers.rb"\n]'
 assert raw.count(old)==1
 tail='    "Scripts/CI/glog-textual-headers.rb",\n    # Bind only the exact original-provider runtime and derivation evidence inputs.\n'
 tail+=''.join('    '+json.dumps(p)+',\n' for p in ADDITIONS)
 tail+=']'
 new=raw.replace(old,tail.encode())
 (W/NAME).write_bytes(new)
 newtree,newnode,after=declaration(new)
 assert after==before+ADDITIONS
 oldcheck=ast.dump(tree,include_attributes=False)
 newnode.value=node.value
 assert ast.dump(newtree,include_attributes=False)==oldcheck
 assert git('diff','--name-only').decode().splitlines()==[NAME]
 preparer=git('show','HEAD:Scripts/CI/prepare-system-phase-source.py')
 assert sha(preparer)=='a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821'
 proof={'before_source':OLD,'before_sha256':sha(raw),'after_sha256':sha(new),'before_local_inputs':before,'added_inputs':ADDITIONS,'after_local_inputs':after,'exact_order_preserved':True,'no_other_AST_change':True,'original_preparer_sha256':sha(preparer),'original_preparer_unchanged':True,'three_empty_stderr_inputs_preserved_as_paths':True,'scope':'Declaration only. Actual reader contract/receipt Git-object closure is pending its immutable published binding; no full source/native acceptance is claimed.'}
 write('DECLARATION-PROOF.json',proof)
 (OUT/'IMPLEMENTATION.patch').write_bytes(git('diff','--',NAME))
 git('add','--sparse','--',NAME)
 git('commit','-m','Bind complete original Study derivation inputs to application source preparation')
 head=git('rev-parse','HEAD').decode().strip();assert git('status','--porcelain=v1','--untracked-files=all')==b''
 git('push','origin','HEAD:refs/heads/'+BRANCH)
 remote=git('ls-remote','origin','refs/heads/'+BRANCH).decode().split()[0];assert remote==head
 rec.update(status='EXACT_ADDITIVE_INPUT_DECLARATION_PUBLISHED',source=head,remote_verified=head,branch=BRANCH,changed_files=[NAME],source_sha256=sha(new),added_inputs=len(ADDITIONS),local_inputs=len(after),original_preparer_unchanged=True,actual_binding_verification='PENDING_READER_IMMUTABLE_SOURCE',native_acceptance=False)
 rc=0
except BaseException as e:
 traceback.print_exc();rec.update(status='FAILED',error=type(e).__name__+': '+str(e))
finally:
 rec.update(state='finished',finished=now(),exit_code=rc,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(W).free)
 if lease:storage.atomic(lease,rec)
 write('RESULT.json',rec);lock.close();print(json.dumps(rec),flush=True)
raise SystemExit(rc)
