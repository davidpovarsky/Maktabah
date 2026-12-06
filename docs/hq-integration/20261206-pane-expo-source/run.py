import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a");ev=P("/Users/m1/builds/otz-pane-expo-source-e4c21e0a-01")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-pane-expo-original-producer-source01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)
base="72a11731c222f971bcaab29d75892924459401a9";pane="52bc1cb3217b0bf8bc231be38c4237257cc6980f";expo="331346378989aed25a982c8a64b91199811ba7c4";branch="otz/continuation-next-e4c21e0a"
expected={"Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift":"e1e56550cdfb47ffa1e79269557f5baf4c8fdb8bf194df0f04d94f1d6a983e59","Source/LibraryBackend/StudyLayout/LibraryStudySourcePane.swift":"3dc0e8bfe2a4f18efe59ce8e22e2731156dd6e992bb3666eabe6ea3eb45a26c6","Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift":"5612428ebfb757e37382d582c48fb519a5c83de8480a3a78795bb7f1efa085d8","Source/LibraryBackend/StudyLayout/LibraryStudyColumns.swift":"d53dcf9df599beafc0718ef517e781bd9296113438f281b81e124832db741d0e","Scripts/CI/hq-stage2-focused-apple.py":"629ed4a269460357a008834d976281df11eb52a73b7b638b602427f6da569202","Scripts/CI/prepared_native_host_source.py":"bb66ae9948b418977efe3a82184382892014a2d21919ad93e4da076d06c3178a","Scripts/CI/original_expo_provider_generation.py":"b1c51262efa61a027aaee6ca66f2456e04a0b1bcbb97db07fb55e6259c273e62","Scripts/CI/test_original_expo_provider_generation.py":"09d081a5edd9cb8506210902abc9452bb108f0b6a0615146c5bff73388f36f94","Scripts/CI/test-prepared-native-host-source.py":"3ff1fc034eb9976ea904d45f8e5208887d557bbc8e37fc4cf77277634f439cf0","Scripts/CI/fixtures/original-expo-provider-generation.json":"fc5f3a36ce99a4b0894162794cdc4c65da51e283824acd3c6749f8a14b0a0c11"}
source_paths={p for p in expected if p.startswith("Source/")};ci_paths=set(expected)-source_paths
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"pane_authority":pane,"original_expo_producers":expo,"lease":str(lease),"free_before":free,"peer_bytes":peers,"growth_budget_bytes":growth,"native_tests_replayed":False,"full_app_accepted":False}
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
 run(["fetch","--no-tags","origin",pane,expo])
 names=run(["diff","--name-only","20ad470a24e50d522dc579a2a0a6f518915cefe3",pane]).splitlines()
 assert {p for p in names if p.startswith("Source/")}==source_paths,names
 assert all(p in source_paths or p.startswith("Tests/HQ/") or p.startswith("docs/hq-integration/") for p in names),names
 names=run(["diff","--name-only",base,expo]).splitlines()
 assert {p for p in names if p.startswith("Scripts/")}==ci_paths,names
 assert all(p in ci_paths or p.startswith("docs/hq-integration/") for p in names),names
 run(["merge","--no-ff","--no-edit",pane,"-m","Integrate original Study pane actions and gesture source authority"])
 run(["merge","--no-ff","--no-edit",expo,"-m","Bind original Expo target producers to exact PBX commands and entitlement sources"])
 names=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert {p for p in names if p.startswith("Source/")}==source_paths
 assert {p for p in names if p.startswith("Scripts/")}==ci_paths
 for p,h in expected.items():assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
 inherited={"Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift":"d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325","Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift":"9edcd10731432ab1121debe4192f9897479d4a71c85f31ad25def0a4d0df8d82","Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift":"b26448a6bfc1689a48bd488312a01b2a676bbaff8b090b180d529b44f686f939"}
 for p,h in inherited.items():assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
 run(["diff","--check",base,"HEAD","--","Source","Scripts","Tests"])
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=names,reviewed_sha256=expected,inherited_sha256=inherited)
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-pane-expo-source";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/"README.md").write_text("# Reviewed original Study panes and Expo target producers\n\nThis candidate integrates accepted pane authority52bc1cb3 and final original Expo producer proof33134637 onto72a11731. Root checked all four Source and six CI/fixture blobs against the producer bindings. No Vendor/Pods/PBX/entitlement source, SDK pin or application acceptance target changes.\n\nThe original Study panes retain the existing host loadKey authority for source/commentary controls, selectors and scrolling. Pull navigation captures authority at gesture start, retires on source changes and preserves native geometry/thresholds. Matched original component controls passed447/447; the baseline retained180 expected failures. Original Host633, selection/menu24 and selector13 predicates were reused by their evidence, not replayed. These component results do not assert rendered iOS acceptance.\n\nHQ05 originally ran each real Expo PBX producer. Five targets consequently contain the three tracked App Groups while NativeTests has no entitlement input. The old unconditional whole-provider equality falsely rejected this legitimate5+1 output. The new observer executes the exact original /bin/sh phase including its bash login wrapper and original cwd/PODS_ROOT/SRCROOT. It pins the actual script prelude, seven package arguments and original autolinking generator. Every target's JSON literal must equal its tracked immutable source entitlement. All other provider bytes remain strictly identical. Complete captured output bytes, target IDs, source SHA, command, phase, scripts and inputs remain immutable after capture.\n\nEvidence includes31 target/negative controls plus17 existing prepared-source integration controls, then only five newly required exact-wrapper/context controls. Six actual original PBX wrapper executions reproduced all existing target output bytes. Earlier assertion/fixture failures are retained. No existing test was weakened, no stale provider was substituted, and the old failed HQ report is not relabeled successful.\n\nThe new candidate requires fresh original preparation followed by unchanged native full-app, hosted UI, Study22, Release, signing, upload and real TestFlight group validation.11301 remains the latest actually verified TestFlight build at publication. Original79-pin/47-SDK qualification is inherited only as its original input evidence.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-pane-expo-source"])
 run(["commit","-m","Record reviewed pane authority and exact original Expo producer source freeze"])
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
