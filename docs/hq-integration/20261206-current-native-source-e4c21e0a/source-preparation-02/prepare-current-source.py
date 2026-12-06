from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys,time,traceback
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
CUSTODY=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01')
OUT=CUSTODY/'source-preparation-02'
SOURCE='2c6baa7f7fb20444ff4ebc9b6383f6f30e6b6445'
MANIFEST='Scripts/CI/final-integration-source.inputs.json'
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(v,msg):
 if not v:raise RuntimeError(msg)
def git(*args):return subprocess.check_output(['git','-c','gc.auto=0',*args],cwd=ROOT,env=dict(os.environ,GIT_ATTR_NOSYSTEM='1'),timeout=120)
def text(*args):return git(*args).decode().strip()
def sha(raw):return hashlib.sha256(raw).hexdigest()
def save(name,v):
 raw=(json.dumps(v,ensure_ascii=False,sort_keys=True,indent=2)+'\n').encode();(OUT/name).write_bytes(raw);return raw
def obj(rev,path):
 return SOURCE_OBJECT(ROOT,rev,path)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as storage
from types import SimpleNamespace
plan=storage.plan(SimpleNamespace(workspace=str(ROOT),project='Maktabah / Otzaria',profile='otz-current-source-preparation-e4c21e0a-02',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
require(text('rev-parse','HEAD')==SOURCE,'Frozen source changed')
require(git('status','--porcelain=v1','--untracked-files=all')==b' M Vendor/HanlinSDK\n','Unexpected source changes')
foreign=[v for v in storage.leases() if v.get('workspace')!=str(ROOT)]
required=64*1024**2+4*1024**3+sum(max(0,int(v.get('estimate_incremental_bytes',0))) for v in foreign)
require(shutil.disk_usage(ROOT).free>=required,'Source preparation capacity unavailable')
record={**plan,'state':'running','pid':os.getpid(),'started':now(),'owner':'/root/build_release','conversation_id':'conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3','run':'chat-43c217cccd3e479badf828b9b8c9d7a1','source':SOURCE,'phase':'original-source-preparation','estimate_incremental_bytes':64*1024**2,'required_bytes':required,'foreign':foreign,'before_bytes':shutil.disk_usage(ROOT).free,'native_build':False,'runtime':False,'upload':False}
lp=storage.STATE/'leases'/(plan['job_key']+'.json');require(not lp.exists(),'Preparer lease exists');storage.atomic(lp,record);save('START.json',record)
rc=1;start=time.monotonic()
try:
 sys.path.insert(0,str(ROOT/'Scripts/CI'))
 SOURCE_OBJECT=runpy.run_path(str(ROOT/'Scripts/CI/final_integration_source.py'))['source_object']
 raw=git('show','HEAD:'+MANIFEST);previous=json.loads(raw)
 paths={
 'Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift':('b87628ddbfacf89e2efa38df3621a5105b460e39','Use the preferred original Notebook owner for unsaved first drafts.'),
 'Source/Features/Library/Database/LibraryDataManager.swift':('482aa198780c4c98e5e9c7eb228cb84391c6b6c0','Keep native source/load epoch and generic catalog validation/publication in their original actor turn.'),
 'Source/Features/Reader/ViewModel/BookAnnotationsViewModel.swift':('7d89b2c26e499dcd6cb498fee10607de85826aed','Keep annotation reads with their original book and connection; reject cancelled or superseded completions.'),
 'Source/Features/Search/ViewModel/Extensions/Search+Execution.swift':('b8e7daf60dbf54bc620ca948316f1d64b7c05531','Retire superseded search starters before actor prechecks can dispatch original engine work.'),
 'Source/LibraryBackend/LibraryOfflineAvailabilityController.swift':('04eb8a7d1799236ccd5e3316e537c4c7cc4f32af','Retain offline refresh and cleanup request ownership across asynchronous work.'),
 'Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift':('968a7b987929b76a876df5b0ed5c59f2737de557','Keep default saving with its original study work and category.'),
 'Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift':('ca9d177751bc1f40b4b3cdd1c83a7cce92939df0','Share bounded original Study resource hydration across requests while preserving original resource validation and cancellation ownership.'),
 'Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift':('58ef0c935245e096c6476231b2ac18944f72eb0f','Preserve original installation ownership and retain index removal ownership across selection awaits.'),
 'Source/Otzaria/Search/OtzariaTextSearchViewModel.swift':('58ef0c935245e096c6476231b2ac18944f72eb0f','Keep index removal lifecycle bound to the admitted source and selection.'),
 'Source/ZayitSearch/UnifiedSearchWorkspaceView.swift':('58ef0c935245e096c6476231b2ac18944f72eb0f','Dispatch original index removal using the captured source owner and prevent cross-selection completion.')
 }
 actual=text('diff','--name-only',previous['application_source_sha'],SOURCE,'--',*previous['product_roots']).splitlines()
 require(actual==sorted(paths),'Product delta differs from the reviewed ten paths')
 require(not text('diff','--name-only',previous['application_source_sha'],SOURCE,'--','Maktabah-iOSNativeTests'),'Native test tree changed')
 components={('resume_20261206_'+rev[:12]):rev for rev in dict.fromkeys([v[0] for v in paths.values()]+['daa5d4cba5ef993d005b572252cb6f053c22c259','b6d7e15e6e594a9502c04f3cb76c198fc0949249','3e01b81cf8d5af979d1b6999ec43753304788c68','cad204c273a0b52f948efac8ac9145da8308d830'])}
 rows=[]
 for path in sorted(paths):
  rev,reason=paths[path];git('merge-base','--is-ancestor',rev,SOURCE);require(obj(SOURCE,path)==obj(rev,path),'Reviewed component object mismatch '+path)
  rows.append({'path':path,'before':obj(previous['application_source_sha'],path),'after':obj(SOURCE,path),'adoption':'UNCHANGED_COMPONENT_OBJECT','component':'resume_20261206_'+rev[:12],'reason':reason})
 for name,rev in components.items():
  require(name not in previous['accepted_components'],'Prior attribution would be replaced');git('merge-base','--is-ancestor',rev,SOURCE)
 review=json.loads((Path('/Users/m1/builds/otz-integration-release-82e3b3e5/native-inputs-source-binding-7e13-02/REVIEW.json')).read_bytes())
 provenance=review['profile_input_additions']
 new='Scripts/CI/prepared_native_host_source.py'
 require(new not in provenance,'Prepared helper already present in prior review')
 provenance.insert(provenance.index('Scripts/CI/local-application-sdk-ownership-review-f34d0ffe.json')+1,new)
 review.update(application_source_sha=SOURCE,application_trees={p:text('rev-parse',SOURCE+':'+p) for p in previous['product_roots']},native_test_tree=text('rev-parse',SOURCE+':Maktabah-iOSNativeTests'),previous_manifest_sha256=sha(raw),new_components=components,reviewed_product_delta=rows,reviewed_native_test_delta=[],build_input_updates={})
 review['project_review_scope']='Frozen2c6baa includes the nine previously accepted product fixes from08452, the original58ef index-removal ownership fix and ca9d bounded shared Study hydration, adopted as exact original component objects on ten product paths. All historical attributions are retained, including the native-library publication and managed-installation components folded into current file objects. Canonical Xcode project, Vendor, UI/native test trees, original SDK/engine/corpus contracts and test selectors are unchanged. cad204 adds explicit authenticated original generated-host preparation proof, preserving clean-source validation and every original build/native/runtime/release gate. Source-only control evidence is in the committed prepared-host handoff; no app/native/TestFlight acceptance is inferred. The new prepared-source helper is added at its exact original provenance position.'
 review_raw=save('REVIEW.json',review);digest=sha(review_raw);(OUT/'REVIEW.sha256').write_text(digest+'\n')
 command=[sys.executable,'-B','Scripts/CI/prepare-system-phase-source.py','--root',str(ROOT),'--review',str(OUT/'REVIEW.json'),'--review-sha256',digest]
 record.update(argv=command,review_sha256=digest,reviewed_product_paths=len(rows),new_components=len(components))
 storage.atomic(lp,record)
 with (OUT/'original-preparer.log').open('xb') as log:
  child=subprocess.Popen(command,cwd=ROOT,env=dict(os.environ,GIT_ATTR_NOSYSTEM='1',PYTHONDONTWRITEBYTECODE='1'),stdout=log,stderr=subprocess.STDOUT)
  record['child_pid']=child.pid;storage.atomic(lp,record);exit_code=child.wait()
 require(exit_code==0,'Original source preparer failed; see retained log')
 expected=['Scripts/CI/final-integration-source.inputs.json','Scripts/CI/hq-stage2-focused-apple.inputs.json','Scripts/CI/hq-stage2-otzaria-test-additions.json','Scripts/CI/reader-full-v32-ui-observation.inputs.json','Scripts/CI/reader-full-v40-ui-observation.inputs.json','Tests/HQ/system-integration/release/phase-source/r5-prepared.json']
 status=git('status','--porcelain=v1','--untracked-files=all').decode().splitlines()
 require(set(status)=={' M '+p for p in expected}|{' M Vendor/HanlinSDK'},'Unexpected preparer output delta')
 save('PREPARER-OUTPUTS.json',{'source':SOURCE,'review_sha256':digest,'files':[{'path':p,'bytes':(ROOT/p).stat().st_size,'sha256':sha((ROOT/p).read_bytes())} for p in expected],'status':status,'native_build':False})
 subprocess.run(['git','add','--',*expected],cwd=ROOT,check=True)
 subprocess.run(['git','commit','-m','Bind frozen continuation source to original full application gates [skip ci]'],cwd=ROOT,check=True)
 head=text('rev-parse','HEAD');require(git('status','--porcelain=v1','--untracked-files=all')==b' M Vendor/HanlinSDK\n','Source status changed after metadata commit')
 record.update(phase='original-full-source-verification',checkout_sha=head,child_pid=None,manifest_sha256=sha((ROOT/MANIFEST).read_bytes()))
 storage.atomic(lp,record);save('SOURCE-VERIFY-START.json',record)
 sys.path.insert(0,str(ROOT/'Scripts/CI'));os.environ['GIT_ATTR_NOSYSTEM']='1'
 value=runpy.run_path(str(ROOT/'Scripts/CI/final_integration_source.py'))['verify'](ROOT,MANIFEST,record['manifest_sha256'])
 full=save('original-full-source-result.json',value)
 require(text('rev-parse','HEAD')==head,'Source changed during full verification')
 record.update(status='ORIGINAL_FULL_SOURCE_VERIFIER_PASS',output_bytes=len(full),output_sha256=sha(full),summary={k:value.get(k) for k in ['additional_product_objects_verified','native_stageb_qualified','new_native_build_required','new_runtime_acceptance_required']},source_status=git('status','--porcelain=v1','--untracked-files=all').decode())
 rc=0
except BaseException as e:
 (OUT/'error.log').write_text(traceback.format_exc());record.update(status='FAILED',error=type(e).__name__+': '+str(e))
finally:
 record.update(state='finished',finished=now(),elapsed_seconds=round(time.monotonic()-start,3),exit_code=rc,after_bytes=shutil.disk_usage(ROOT).free)
 storage.atomic(lp,record);save('RESULT.json',record);lock.close();print(json.dumps(record,ensure_ascii=False),flush=True)
raise SystemExit(rc)
