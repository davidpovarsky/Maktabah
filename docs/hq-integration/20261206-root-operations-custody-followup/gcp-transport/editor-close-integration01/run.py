import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True
P=pathlib.Path;root=P('/Users/m1/builds/otz-resume-integration-e4c21e0a');ev=P('/Users/m1/builds/otz-editor-close-integration-e4c21e0a-01')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='root-editor-close-integration01',dependency_file=[]))
lock=(s.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,('CAPACITY_HOLD',free,peers,growth)
ev.mkdir(exist_ok=False)
lease=s.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':s.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};s.atomic(lease,rec)
base='8e7f12845a3880c773a8245988d43c6ad681f9c8';incoming='23e7ac72b6aead003ca5e6301ae67a17f5826763';incoming_base='32218fca0edc3e8ff7a2ae550aba4cedc330df41'
branch='otz/continuation-product-next-e4c21e0a';frozen='7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f';frozen_branch='otz/continuation-next-e4c21e0a'
expected=json.loads("{\"Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPresentationHost.swift\":\"a41be47476a1be76097a16c96a04fbdec84825ef4209c7b5e5640714bc464a80\",\"Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift\":\"d785f2389474bd84a096a5c06e9d5644e8ee0a04c47ce22c0743e0c7968bf527\",\"Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationEditorUI.swift\":\"fd96fb1608f8d52683727388bbc5f50cf692c66e08b8eaff6774230803b71396\"}");preserved=json.loads("{\"Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift\":\"354b3ccbbf11db94d9ce528a062113a9f1cef4a1f5840cce26df70875749da6b\",\"Source/ChavrusaText/ReaderHost/ChavrusaReaderHost.swift\":\"cbcc2b173d467ea4b42e163c94dd8c4ea6c5d7f814e26511ac9c2ad32a9472a7\",\"Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift\":\"d4ea9de8be673e83f1b50017a33947259d545d441d0eebac715f9b976c122887\",\"Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift\":\"95dba7ae71b73f30a2f54a1113a89270e78f6dac266cc3eb34fec8a3bd0af86e\",\"Source/Features/Reader/Models/ReaderState.swift\":\"97e1c88b8bd8083be9d24be5c716cbcb78d7247b51fc2d83caa58d5d5adc7456\",\"Source/Features/Reader/ViewModel/BookTOCViewModel.swift\":\"ac787bb0c178712c8ccc0d4f20c7197c7ca7e8bb1f2a6625a8ee526a3c79a18a\",\"Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift\":\"2e67a42d6c24154239f95b758dd5b68fab6f48fceaaedff84c7f217f2e4aa589\",\"Source/Features/Reader/ViewModel/ReaderViewModel.swift\":\"2d3096ebf5965c72cbdfb2ebda8405140df9ead28f853db3594cdce1245c00dd\",\"Source/LibraryBackend/BackendCoordinator.swift\":\"65710ceeb2b0c1e51af222848903530c4066c46c71bfbfab36ba5be6ee0fb919\",\"Source/UI/iOS/Managers/iOSNavigationManager.swift\":\"614a7aa7c23a4b28e3d8197910bcbc5d27afbbeb59249ec5a5f85a328d607d00\",\"Source/UI/iOS/Managers/iOSReaderSessionManager.swift\":\"76edad50b8a384ecd0cdd3223232edebe51dddc259aa58983c3052cdd7e85482\",\"Source/UI/iOS/Managers/BootstrapManager.swift\":\"4b3970fef94f04d6f42e99b1510017191b9f1d11ecf5eba9e33ee8898907a536\",\"Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift\":\"c74c2d2ab01321f0bbfcb2fefe61a07b370637ab50a7fa782c537e5648d61a41\",\"Podfile\":\"76df2328289aceaf79848f6c04787a2922653fef7853df408e3933d3a8639018\",\"Scripts/CI/glog-textual-headers.rb\":\"ed41e4f5d1c25e822e5e2cc892d28e0ea3a9fe5b9493a2e4c4036167259ccdc0\",\"Scripts/CI/prepared_native_host_source.py\":\"c506a6038048967fb0b1071c1dcf093c015282b8d8651c36c6bb469b65832906\",\"Scripts/CI/reviewed_selected15_vendor.py\":\"6c7689b2ac01e66ba3537e34cd7aa2b44f305d8d3e2e6fe39302cfef65826ce1\",\"Scripts/CI/test-glog-textual-headers.rb\":\"e3e436c0bb772f984babe648f3bb1d535b4c724661632e6b5b7e6bdc6ea23e6b\",\"Scripts/CI/test-prepared-native-host-source.py\":\"841a036889cf56be274f025ef623393c81435b80acfbae394d692b74883a8e08\",\"Source/Otzaria/Search/OtzariaTextSearchViewModel.swift\":\"ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3\",\"Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift\":\"3b1d2471ee009f58d462e7a0377701b6e33921610b01b289ece322630fd76458\"}");objects=json.loads("{\"Maktabah-iOSNativeTests/StudyLayoutEmbeddedOracleTests.swift\":\"887c4868b646de768a9e9d7108161db86b3604b9\",\"Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift\":\"1f8e48c75023f40642ad087b1082aa836e6437f8\",\"Source/LibraryBackend\":\"0ee4f5993efb2725459be7d0ceffef8e9b9ec3d0\",\"Source/Otzaria\":\"14cec6c840817f411edb1a862c3ed1bf16617cee\",\"Source/Sefaria\":\"480a5436e2b31504d65a336a401db87820fc2425\",\"Source/SefariaEmbedded\":\"d94fc0bafa8cac414e74686fa88ca098a726163c\",\"Vendor/SefariaMobile/Upstream\":\"2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c\"}")
events=[];result={'status':'RUNNING','started':s.utc(),'base':base,'incoming':incoming,'derivation_source':base,'lease':str(lease),'free_before':free,'peer_bytes':peers,'growth_bytes':growth,'native_tests_replayed':False,'derivation_relabelled':False}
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
 assert code==0,{'args':args,'stderr':ep.read_text()[:2500]}
 return op.read_text().strip()
def sha_at(head,path):return hashlib.sha256(subprocess.run(['git','-C',str(root),'show',head+':'+path],capture_output=True,check=True).stdout).hexdigest()
try:
 assert run(['status','--porcelain=v1'])=='' and run(['rev-parse','HEAD'])==base and run(['branch','--show-current'])==branch
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==frozen
 run(['fetch','--no-tags','origin',incoming])
 changed=run(['diff','--name-only',incoming_base,incoming]).splitlines()
 assert {p for p in changed if p.startswith('Source/')}==set(expected),changed
 assert all(p in expected or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in changed),changed
 for p,h in expected.items():assert sha_at(incoming,p)==h,p
 run(['merge','--no-ff','--no-edit',incoming,'-m','Release unavailable retained editors through their captured original close contracts'])
 changed=run(['diff','--name-only',base,'HEAD']).splitlines()
 assert {p for p in changed if p.startswith('Source/')}==set(expected)
 assert all(p in expected or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in changed)
 for p,h in {**expected,**preserved}.items():assert sha_at('HEAD',p)==h,p
 for p,h in objects.items():assert run(['rev-parse','HEAD:'+p])==h==run(['rev-parse',base+':'+p]),p
 run(['diff','--check',base,'HEAD','--','Source','Scripts','Tests'])
 assert run(['status','--porcelain=v1'])==''
 result.update(status='SOURCE_MERGED',source_merge_head=run(['rev-parse','HEAD']),product_hashes=expected,provider_objects=objects,changed_paths=changed)
 wr('INTEGRATION.json',result)
 dest=root/'docs/hq-integration/20261206-editor-close-integration';dest.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,dest/p.name)
 (dest/'README.md').write_text("""# Original retained-editor close integration

Root reviewed the complete13,597-byte three-file product diff, the exact original registry/scene-close context, final10,397-byte HANDOFF, original model Observation declarations and all seven existing Hebrew catalog entries. An unavailable retained editor now exposes an explicit confirmed discard via its exact original model. A refusal or throw preserves custody. The invalid owner remains invalid, and closure cannot release a replacement presentation. The same action stays reachable after the original sidebar/window is hidden.

Actual component proof46/46 with685assertions and a separately executed observation-only6/6 with73assertions passed. The original host file typechecked under its true iOS guards with the real27.2 SDK and original deployment target. These proofs use declared SDK/session/view/storage ports; they do not execute a genuine native rich editor or simulator UI. No fictional old-source close API was fabricated, no accepted46 case or unchanged shell was replayed for Observation, and no full-app or SDK/UI acceptance is inferred.

Exact three Source hashes match the published23e7ac72 proof; all prior accepted Source/CI hashes remain. Every one of the seven provider/test objects equals the genuine original-derivation freeze8e7f12845a3880c773a8245988d43c6ad681f9c8. This independent consumer-UI delta is explicitly outside that input-contract scope. The derivation remains attributed to8e7; it is not relabelled as execution on this later source.

Final original source preparation and full app/hosted/Study gates wait for the reviewed committed derivation intake and exact115-input closure. Old frozen7fb/preparedcfd and HQ09 remain historical and unchanged. SDK Release, signature/export/upload and actual TestFlight group membership remain open;11301 is still the last verified Chavruta build.

UD-G4 remains open. The core agent continues the substantive original local-to-Notebook draft-preserving handoff and retains the separate general Pinkha/Notebook rich-checkpoint/projection dependency.
""")
 run(['add','--sparse','--','docs/hq-integration/20261206-editor-close-integration']);run(['commit','-m','Record reviewed editor-close proof and unchanged provider derivation objects'])
 final=run(['rev-parse','HEAD'])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 run(['push','origin','HEAD:refs/heads/'+branch])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==final
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==frozen
 assert run(['status','--porcelain=v1'])==''
 result.update(status='PUBLISHED_EDITOR_CLOSE_INTEGRATION',head=final,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr('RESULT.json',result)
 rec.update(state='finished',finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result['status']=='PUBLISHED_EDITOR_CLOSE_INTEGRATION' else 1);s.atomic(lease,rec);lock.close()
print(json.dumps({k:v for k,v in result.items() if k not in ['changed_paths','product_hashes','provider_objects']}),flush=True)
