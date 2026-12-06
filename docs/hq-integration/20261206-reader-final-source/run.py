import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a");ev=P("/Users/m1/builds/otz-reader-final-source-e4c21e0a-01")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-reader-menu-toc87-source01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)
base="ef56aa2107fa8c240929a89f9aa036d3f4750b14";menu="1ae37ee59fdc7066c547034856e599a79f2e41ad";toc="6a36ed34fe665b0f36287e3d60982cd9142c8fd1";decl="29e7b8e9db56813b448cfa14fb4679d9ba58ca9a";branch="otz/continuation-next-e4c21e0a"
expected={"Source/UI/iOS/Wrappers/iOSIbarotTextView.swift":"a7c5969a9e601861f4e1cf2696eb74d553031fc9b617c307ca4c03683bf5695e","Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift":"d77f0dbfde095de2379fddeb12fa6ab201bc750c8c390809446b5d8a8d6b80ab","Source/Features/Reader/ViewModel/BookTOCViewModel.swift":"f23544927cc280322765ffcb1ee632c5bb6e632e8c3ec5fa35656f0428a84deb","Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift":"3b1d2471ee009f58d462e7a0377701b6e33921610b01b289ece322630fd76458","Source/Features/Reader/ViewModel/ReaderViewModel.swift":"7cd89e2e14541b17df487fd4daa94a59a7223a803931ee0cc397656832e21710","Scripts/CI/reviewed_selected15_vendor.py":"ef46804339d331717dfbafb012def7f25fd1d885279b2d25513301d9fa6bf192"}
menu_paths={"Source/UI/iOS/Wrappers/iOSIbarotTextView.swift","Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift"}
toc_paths={p for p in expected if p.startswith("Source/")}-menu_paths;ci_path="Scripts/CI/reviewed_selected15_vendor.py"
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"reader_menu":menu,"reader_toc":toc,"provenance_declaration":decl,"lease":str(lease),"free_before":free,"peer_bytes":peers,"growth_budget_bytes":growth,"native_tests_replayed":False,"full_app_accepted":False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
def run(args):
 n=len(events)+1
 with (ev/(str(n).zfill(2)+".stdout")).open("w") as out,(ev/(str(n).zfill(2)+".stderr")).open("w") as err:
  p=subprocess.Popen(["git","-C",str(root),*args],stdout=out,stderr=err,env={**os.environ,"GIT_TERMINAL_PROMPT":"0"})
  rec.update(child_pid=p.pid);s.atomic(lease,rec)
  try:code=p.wait(timeout=240)
  except subprocess.TimeoutExpired:p.terminate();p.wait(timeout=20);raise
  finally:rec.update(child_pid=None);s.atomic(lease,rec)
 events.append({"args":args,"returncode":code});wr("COMMANDS.json",events)
 assert code==0,{"args":args,"stderr":(ev/(str(n).zfill(2)+".stderr")).read_text()[:3000]}
 return (ev/(str(n).zfill(2)+".stdout")).read_text().strip()
try:
 assert run(["status","--porcelain=v1"])==""
 assert run(["rev-parse","HEAD"])==base and run(["branch","--show-current"])==branch
 run(["fetch","--no-tags","origin",menu,toc,decl])
 for old,head,paths in [("72a11731c222f971bcaab29d75892924459401a9",menu,menu_paths),("52bc1cb3217b0bf8bc231be38c4237257cc6980f",toc,toc_paths)]:
  names=run(["diff","--name-only",old,head]).splitlines()
  assert {p for p in names if p.startswith("Source/")}==paths,names
  assert all(p in paths or p.startswith("Tests/HQ/") or p.startswith("docs/hq-integration/") for p in names),names
 names=run(["diff","--name-only",base,decl]).splitlines()
 assert {p for p in names if p.startswith("Scripts/")}=={ci_path},names
 assert all(p==ci_path or p.startswith("docs/hq-integration/") for p in names),names
 run(["merge","--no-ff","--no-edit",decl,"-m","Declare original Expo target generator in exact release-input provenance"])
 run(["merge","--no-ff","--no-edit",menu,"-m","Integrate original Reader menu retained-source and database lifetime authority"])
 run(["merge","--no-ff","--no-edit",toc,"-m","Preserve original Reader TOC structure and navigation continuity"])
 names=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert {p for p in names if p.startswith("Source/")}==menu_paths|toc_paths
 assert {p for p in names if p.startswith("Scripts/")}=={ci_path}
 for p,h in expected.items():assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
 inherited={"Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift":"e1e56550cdfb47ffa1e79269557f5baf4c8fdb8bf194df0f04d94f1d6a983e59","Source/LibraryBackend/StudyLayout/LibraryStudySourcePane.swift":"3dc0e8bfe2a4f18efe59ce8e22e2731156dd6e992bb3666eabe6ea3eb45a26c6","Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift":"5612428ebfb757e37382d582c48fb519a5c83de8480a3a78795bb7f1efa085d8","Source/LibraryBackend/StudyLayout/LibraryStudyColumns.swift":"d53dcf9df599beafc0718ef517e781bd9296113438f281b81e124832db741d0e","Scripts/CI/hq-stage2-focused-apple.py":"629ed4a269460357a008834d976281df11eb52a73b7b638b602427f6da569202","Scripts/CI/prepared_native_host_source.py":"bb66ae9948b418977efe3a82184382892014a2d21919ad93e4da076d06c3178a","Scripts/CI/original_expo_provider_generation.py":"b1c51262efa61a027aaee6ca66f2456e04a0b1bcbb97db07fb55e6259c273e62","Scripts/CI/test_original_expo_provider_generation.py":"09d081a5edd9cb8506210902abc9452bb108f0b6a0615146c5bff73388f36f94","Scripts/CI/test-prepared-native-host-source.py":"3ff1fc034eb9976ea904d45f8e5208887d557bbc8e37fc4cf77277634f439cf0","Scripts/CI/fixtures/original-expo-provider-generation.json":"fc5f3a36ce99a4b0894162794cdc4c65da51e283824acd3c6749f8a14b0a0c11","Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift":"d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325"}
 for p,h in inherited.items():assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
 run(["diff","--check",base,"HEAD","--","Source","Scripts","Tests"])
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=names,reviewed_sha256=expected,inherited_sha256=inherited)
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-reader-final-source";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/"README.md").write_text("# Reviewed original Reader menus, TOC continuity and exact Expo provenance\n\nThis candidate integrates menu1ae37ee5, TOC6a36ed34 and the authoritative release-input declaration29e7b8e9 onto ef56aa21. Root independently read the complete five production Swift diffs and original definitions/lock order/geometry/source contracts. All five final product blobs and the one CI declaration match their reviewed/native component SHA256 bindings. Existing pane/Host/LinkedTexts/G4/G5/Expo source remains byte-identical.\n\nReader menu actions retain the actual original Reader callback, source text, selected record, database handle and lifetime. One-way observations prevent A-to-B-to-A rearming; selection/window/scene/render/request changes retire the retained menu. Dispatch uses the original SQLite recursive serialization with released lifetime checks and the original DB-before-state lock order. Original Store writes and post-COMMIT publication remain unchanged. Actual Xcode27.2/Swift6.4.2 component proof passed40/40 and211 assertions; baseline8passed/32expectedfailed. Actual Store/Repository/SQLite and complete original local packages ran; UIKit/render/presentation ports are explicit. Full app native menu add/edit/delete, selection and window-lifecycle behavior remains a mandatory acceptance gate.\n\nTOC continuity preserves the same original TOC owner/tree/selected alternate structure during ordinary section navigation. Forced reload/retry still resolves fresh source. The existing onStructureChanged callback now drives original navigationItems and retires older default-list completions through the existing coordinator. Source/provider generation changes retire pending results; explicit empty structures remain empty. All219 original matched candidate predicates passed on27.2;34 changed-loader original lifecycle assertions passed. The baseline totals123pass/96expectedfail. Its native02 remains FAILED:198 exact unaffected assertion IDs were reused by source/oracle hashes, while18 original error/cancellation IDs and the same3 fixture-health IDs ran with corrected one-shot setup. No original ID or predicate was removed.\n\nOriginal source preparation07 correctly failed BEFORE metadata/resolver/native work because the authoritative LOCAL_RELEASE_INPUTS still listed86 entries while the reviewed new Expo helper required87. The sole CI change appends original_expo_provider_generation.py beside prepared_native_host_source.py. Original prepare-system-phase-source.py and exact list-equality guards are unchanged. Prior failed HQ/Pods/generated files already remain in same-inode custody; do not repeat that move. Resume source preparation from this exact new SHA with original87-input verification, then original5Gi preparation and10Gi warm native plus4Gi OS/actual peers.\n\nThe genuine whole Xcode27.2 installation evidence is separately published at232e9099967a99fbd62c3752ffeb1e1cc625a045 on otz/xcode272-custody-e4c21e0a; it transfers no SDK host qualification. Source inspection/component results here do not claim full application, original UI, Study22, SDK Release, signing or upload.11301 remains the last actually verified TestFlight/Chavruta build. All original acceptance gates remain required.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-reader-final-source"])
 run(["commit","-m","Record latest reviewed Reader source and exact original87-input continuation"])
 head=run(["rev-parse","HEAD"])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==base
 run(["push","origin","HEAD:refs/heads/"+branch])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==head
 assert run(["status","--porcelain=v1"])==""
 result.update(status="PUBLISHED_WARM_APPLICATION_SOURCE",head=head,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status="FAILED_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result["status"]=="PUBLISHED_WARM_APPLICATION_SOURCE" else 1);s.atomic(lease,rec)
print(json.dumps({k:v for k,v in result.items() if k not in ["changed_paths","reviewed_sha256","inherited_sha256"]}))
