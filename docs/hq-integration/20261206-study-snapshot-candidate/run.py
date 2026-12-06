import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
ev=P("/Users/m1/builds/otz-study-snapshot-integration-e4c21e0a-01")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-reviewed-study-snapshot-integration01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)

base="d05f03e20fcc8cefe3bd550bb33a5ba1489f10d5";repair="5526b2aa08a31c628f108bec62f61b40f0ada3ed";proof="95d74d21faa2c2bc7e570d64de8b0f2be7e80597";branch="otz/continuation-next-e4c21e0a"
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"repair":repair,"proof":proof,"lease":str(lease),"free_before":free,"peer_bytes":peers,"growth_budget_bytes":growth,"native_tests_replayed":False,"full_app_accepted":False,"new_testflight_accepted":False}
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
 run(["fetch","--no-tags","origin",repair,proof])
 ancestry=run(["log","--format=%H","1e9a950f83a04713496b15ff50b7a1798975c17c.."+repair]).splitlines()
 assert set(ancestry)=={"8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6","dc8d72b013f2205c5438eaa526620f00f16eb26e",repair},ancestry
 product="Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift"
 changed=run(["diff","--name-only","1e9a950f83a04713496b15ff50b7a1798975c17c",repair]).splitlines()
 assert [p for p in changed if p.startswith("Source/")]==[product]
 assert all(p==product or p.startswith("Tests/HQ/study-layout/") or p.startswith("docs/hq-integration/") for p in changed),changed
 proof_paths=run(["diff","--name-only","6704c18e3abbef1ddb476db7890c39050ca3e63b",proof]).splitlines()
 assert proof_paths and all(p.startswith("docs/hq-integration/20261206-mac1-consumer-study272-e4c21e0a/") for p in proof_paths)
 run(["merge","--no-ff","--no-edit",repair,"-m","Integrate exact-source Study linked-text publication fencing"])
 run(["merge","--no-ff","--no-edit",proof,"-m","Preserve genuine Xcode27.2 compile and simulator-platform qualification"])
 paths=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert [p for p in paths if p.startswith("Source/")]==[product]
 assert all(p==product or p.startswith("Tests/HQ/study-layout/") or p.startswith("docs/hq-integration/") for p in paths),paths
 actual=hashlib.sha256((root/product).read_bytes()).hexdigest()
 assert actual=="d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325"
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=paths,product_path=product,product_sha256=actual)
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-study-snapshot-candidate";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/"README.md").write_text("# Study linked-text snapshot integration\n\nThe root reviewed the complete production diff and integrated exact clean tip5526b2a plus the original required-platform evidence95d74d2 onto d05f03e2. The sole production delta is LibraryStudyLinkedTexts.swift, SHA256 d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325. Its lineage is exactly the accepted cache1e9, minimal checked Sendable8e4, snapshotdc8 and proof5526; no failed explicit-inout source is included.\n\nA request plus fresh publication UUID now owns loaded text/errors and retained annotation authority. The original three-provider budget, original helper, ordering and cancellation remain. The existing unchanged568 assertions passed on actual Mac1 against177 expected stale-state baseline failures. The complete final file additionally compiled and linked on actual Xcode27.2/27B52 with SDK27.2 and IOSSIMULATOR platform, empty stderr; the inherited macOS SDKROOT warning and failed/held earlier attempts are preserved. Neither accepted suite was replayed by integration.\n\nThis is source/component acceptance. The separate host-wide stale-source presentation fix remains under its own proof and is not included. Full application/native UI, original Study22, SDK Release, signing and a new TestFlight build remain required. 11301 remains the last verified actual TestFlight build.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-study-snapshot-candidate"])
 run(["commit","-m","Record reviewed Study publication fix and exact Xcode27.2 proof"])
 head=run(["rev-parse","HEAD"])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==base
 run(["push","origin","HEAD:refs/heads/"+branch])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==head
 assert run(["status","--porcelain=v1"])==""
 result.update(status="PUBLISHED_STUDY_SNAPSHOT_CANDIDATE",head=head,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status="FAILED_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result["status"]=="PUBLISHED_STUDY_SNAPSHOT_CANDIDATE" else 1);s.atomic(lease,rec)
print(json.dumps({k:v for k,v in result.items() if k!="changed_paths"}))
