import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True
P=pathlib.Path
root=P('/Users/m1/builds/otz-resume-integration-e4c21e0a')
ev=P('/Users/m1/builds/otz-toc-cancellation-integration-e4c21e0a-01')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as s
s.init()
plan=s.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='root-toc-cancellation-source01',dependency_file=[]))
lock=(s.STATE/'locks'/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free(); peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in s.leases()); growth=512*1024**2
assert free>=4*1024**3+peers+growth,('CAPACITY_HOLD',free,peers,growth)
ev.mkdir(exist_ok=False)
lease=s.STATE/'leases'/(plan['job_key']+'.json')
rec={**plan,'state':'running','pid':os.getpid(),'started':s.utc(),'estimate_incremental_bytes':growth,'ephemeral':False}
s.atomic(lease,rec)
base='32218fca0edc3e8ff7a2ae550aba4cedc330df41'
frozen='7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f'
frozen_branch='otz/continuation-next-e4c21e0a'
branch='otz/continuation-product-next-e4c21e0a'
cancel='18630a44821aaf95ecb1a130d56abf6eec4c8793'
toc='2a4cd730955f33c6e2ab73434ecda07152a4d404'
expected=json.loads("{\"Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift\":\"354b3ccbbf11db94d9ce528a062113a9f1cef4a1f5840cce26df70875749da6b\",\"Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift\":\"cbcc2b173d467ea4b42e163c94dd8c4ea6c5d7f814e26511ac9c2ad32a9472a7\",\"Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift\":\"d4ea9de8be673e83f1b50017a33947259d545d441d0eebac715f9b976c122887\",\"Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift\":\"95dba7ae71b73f30a2f54a1113a89270e78f6dac266cc3eb34fec8a3bd0af86e\",\"Source/Features/Reader/Models/ReaderState.swift\":\"97e1c88b8bd8083be9d24be5c716cbcb78d7247b51fc2d83caa58d5d5adc7456\",\"Source/Features/Reader/ViewModel/BookTOCViewModel.swift\":\"ac787bb0c178712c8ccc0d4f20c7197c7ca7e8bb1f2a6625a8ee526a3c79a18a\",\"Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift\":\"2e67a42d6c24154239f95b758dd5b68fab6f48fceaaedff84c7f217f2e4aa589\",\"Source/Features/Reader/ViewModel/ReaderViewModel.swift\":\"2d3096ebf5965c72cbdfb2ebda8405140df9ead28f853db3594cdce1245c00dd\",\"Source/LibraryBackend/BackendCoordinator.swift\":\"65710ceeb2b0c1e51af222848903530c4066c46c71bfbfab36ba5be6ee0fb919\",\"Source/UI/iOS/Managers/iOSNavigationManager.swift\":\"614a7aa7c23a4b28e3d8197910bcbc5d27afbbeb59249ec5a5f85a328d607d00\",\"Source/UI/iOS/Managers/iOSReaderSessionManager.swift\":\"76edad50b8a384ecd0cdd3223232edebe51dddc259aa58983c3052cdd7e85482\",\"Source/UI/iOS/Managers/BootstrapManager.swift\":\"4b3970fef94f04d6f42e99b1510017191b9f1d11ecf5eba9e33ee8898907a536\",\"Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift\":\"c74c2d2ab01321f0bbfcb2fefe61a07b370637ab50a7fa782c537e5648d61a41\"}")
events=[]
result={'status':'RUNNING','started':s.utc(),'base':base,'cancellation':cancel,'toc_restoration':toc,'frozen_release_source':frozen,'frozen_prepared_source':'cfd745723ca6ed532b6c7b39e01c34c922bb42e1','lease':str(lease),'free_before':free,'peer_bytes':peers,'growth_bytes':growth,'native_tests_replayed':False,'release_retargeted':False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
def run(args):
 n=len(events)+1;op=ev/(str(n).zfill(3)+'.stdout');ep=ev/(str(n).zfill(3)+'.stderr')
 with op.open('w') as out,ep.open('w') as err:
  p=subprocess.Popen(['git','-C',str(root),*args],stdout=out,stderr=err,env={**os.environ,'GIT_TERMINAL_PROMPT':'0'})
  rec.update(child_pid=p.pid);s.atomic(lease,rec)
  try:code=p.wait(timeout=240)
  except subprocess.TimeoutExpired:p.terminate();p.wait(timeout=20);raise
  finally:rec.update(child_pid=None);s.atomic(lease,rec)
 events.append({'args':args,'returncode':code});wr('COMMANDS.json',events)
 assert code==0,{'args':args,'stderr':ep.read_text()[:2000]}
 return op.read_text().strip()
def sha_at(head,path):
 return hashlib.sha256(subprocess.run(['git','-C',str(root),'show',head+':'+path],capture_output=True,check=True).stdout).hexdigest()
try:
 assert run(['status','--porcelain=v1'])==''
 assert run(['rev-parse','HEAD'])==base
 assert run(['branch','--show-current'])==branch
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==frozen
 cancel_paths={p for p in expected if p.endswith('BootstrapManager.swift') or p.endswith('OtzariaLibraryUpdateView.swift')}
 toc_paths=set(expected)-cancel_paths
 for incoming,scope,title in [(cancel,cancel_paths,'Preserve installation cancellation ownership and progress lifetime'),(toc,toc_paths,'Restore durable reader TOC selection through original session owners')]:
  run(['fetch','--no-tags','origin',incoming])
  run(['merge-base','--is-ancestor',frozen,incoming])
  paths=run(['diff','--name-only',frozen,incoming]).splitlines()
  assert {p for p in paths if p.startswith('Source/')}==scope,paths
  assert all(p in scope or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in paths),paths
  for p in scope:assert sha_at(incoming,p)==expected[p],p
  run(['merge','--no-ff','--no-edit',incoming,'-m',title])
 changed=run(['diff','--name-only',base,'HEAD']).splitlines()
 assert {p for p in changed if p.startswith('Source/')}==set(expected),changed
 assert all(p in expected or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in changed),changed
 for p,h in expected.items():assert sha_at('HEAD',p)==h,p
 assert sha_at('HEAD','Source/Otzaria/Search/OtzariaTextSearchViewModel.swift')=='ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3'
 assert sha_at('HEAD','Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift')=='3b1d2471ee009f58d462e7a0377701b6e33921610b01b289ece322630fd76458'
 run(['diff','--check',base,'HEAD','--','Source','Scripts','Tests'])
 assert run(['status','--porcelain=v1'])==''
 result.update(status='SOURCE_MERGED',source_merge_head=run(['rev-parse','HEAD']),product_sha256=expected,changed_paths=changed)
 wr('INTEGRATION.json',result)
 target=root/'docs/hq-integration/20261206-toc-cancellation-integration'
 target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/'README.md').write_text("""# Reviewed original installation cancellation and durable TOC restoration

Root integrated cancellation18630a44821aaf95ecb1a130d56abf6eec4c8793 and corrected TOC2a4cd730955f33c6e2ab73434ecda07152a4d404 into the next-product32218 source. Exact13 Source hashes were checked against both published inputs and the resulting merge. Existing accepted R03 search and Reader+Content bytes remain exact. Component suites were not replayed.

## Installation cancellation
Each original caller cancels only its own parent task, whose original adapter cancels its captured child. Early cancellation is checked before exclusive resource admission. Settings progress is fenced by its captured UUID; cancel retires progress while keeping isInstalling/resource ownership until the original operation drains. Root explicitly reviewed startUpdate's !isInstalling gate, which prevents a new attempt before the previous defer retires. Bootstrap's defer also requires the same existing generation. Promotion/activation/rollback and original adapters/models/policies remain unchanged.

Native25/25 cases and203 assertions passed. The comparison baseline passed12 with13 expected failures. Both source variants compiled with the original strict Swift6 settings on Xcode27.2; the raw7fb compile initially failed ImplicitStrongCapture and was retained. The baseline and candidate both received the identical explicit [self] capture correction. No claim that unmodified7fb compiled. The exact21 native input files, failed first attempt, successful second attempt, all owner drain records and complete344-member raw archive remain in the incoming Git proof. No native exclusivity/performance claim; the real foreign xcodebuild was recorded.

## Durable TOC selection
The additive optional Codable selection is owned by backend/work/structure and is captured through original iOS/macOS/study sessions. Restoration is one-shot, tied to the intended book and locator, preserved across current failure/cancellation, and retired on accepted load or owner replacement. Ordinary content navigation remains unchanged.

Root found a refusal edge in the first reviewed version: seeding a macOS restore before the original content route rejected an invalid backend/locator could erase a live or pending choice. Final15886649 copies the exact original pre-adoption guard ahead of seeding; original beginMacBackendContent and legacy restore spans remain byte-exact. The narrow988-byte refusal diff SHA256ea0b751b71c78c4810a67f0ed201f00619273405a4b32530ec64733a7a395f3e was reviewed.

The final refusal-only native run passed93/93 assertions against57 baseline passes and36 expected failures. Earlier evidence remains separately scoped:21 corrected original backend-route controls passed, while270 unaffected controls were reused. The original failed run containing18 wrong-route fixture cases is retained and excluded. These are not one fresh aggregated run, and health checks are not counted twice.

## Remaining application acceptance
HQ09 on frozen7fb/preparedcfd failed at glog's nested module import after actual full application compilation began. Its complete logs/result and closed lease remain preserved. The frozen branch and prepared tree are not retargeted by this integration. A separately reviewed original CocoaPods producer repair and new exact combined-source preparation are required before full app, hosted/Study, original SDK Release, signing and TestFlight acceptance. This component integration grants none of those credits.11301 remains the last actually verified TestFlight build in Chavruta.
""")
 run(['add','--sparse','--','docs/hq-integration/20261206-toc-cancellation-integration'])
 run(['commit','-m','Record reviewed cancellation and durable TOC source integration'])
 final=run(['rev-parse','HEAD'])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 run(['push','origin','HEAD:refs/heads/'+branch])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==final
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==frozen
 assert run(['status','--porcelain=v1'])==''
 result.update(status='PUBLISHED_NEXT_PRODUCT_SOURCE',head=final,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:
 result.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr('RESULT.json',result)
 rec.update(state='finished',finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result['status']=='PUBLISHED_NEXT_PRODUCT_SOURCE' else 1);s.atomic(lease,rec)
 lock.close()
print(json.dumps({k:v for k,v in result.items() if k not in ['changed_paths','product_sha256']}),flush=True)
