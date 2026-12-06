import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
ev=P("/Users/m1/builds/otz-g4-custody-integration-e4c21e0a-01")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-reviewed-g4-custody-integration01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)
base="7972b2499ced3dc80b8339a8dba8ab280a6776a2";g4="102a619aa4a9ff3e86c4b1f53850ab9af4e55e1e";buildproof="6704c18e3abbef1ddb476db7890c39050ca3e63b";branch="otz/continuation-next-e4c21e0a"
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"g4":g4,"build_proof":buildproof,"lease":str(lease),"free_before":free,"growth_budget_bytes":growth,"peer_bytes":peers,"native_tests_replayed":False,"full_app_accepted":False,"new_testflight_accepted":False}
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
 run(["fetch","--no-tags","origin",g4,buildproof])
 g4paths=run(["diff","--name-only","b474116f4cb515190f7323c480e15d1b0ceb12cb",g4]).splitlines()
 expected={"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorMount.swift","Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift","Source/ChavrusaText/Annotations/LocalEditor/OriginalAnnotationEditor.xcstrings"}
 assert set(x for x in g4paths if x.startswith("Source/"))==expected
 assert all(x in expected or x.startswith("docs/hq-integration/") or x.startswith("Tests/HQ/") for x in g4paths),g4paths
 for p in expected:assert run(["rev-parse",g4+":"+p])==run(["rev-parse","495226c18c5756d9b6a27ded3e09482b3f3ad940:"+p]),p
 bp=run(["diff","--name-only","85cc79d272f24dd4484a2b767f8748e5c3e84776",buildproof]).splitlines()
 assert len(bp)==36 and all(x.startswith("docs/hq-integration/20261206-mac1-consumer-study272-e4c21e0a/") for x in bp),bp
 run(["merge","--no-ff","--no-edit",g4,"-m","Integrate original editor retry save recovery with exact native evidence"])
 run(["merge","--no-ff","--no-edit",buildproof,"-m","Preserve genuine Mac1 consumer staging and Xcode27.2 diagnostic evidence"])
 paths=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert set(x for x in paths if x.startswith("Source/"))==expected
 for p in expected:assert run(["rev-parse","HEAD:"+p])==run(["rev-parse",g4+":"+p])
 assert hashlib.sha256((root/"Source/Otzaria/Reading/OtzariaLineSourcesService.swift").read_bytes()).hexdigest()=="e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd"
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=paths,g4_production_paths=sorted(expected))
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-g4-custody-candidate";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 checkpoint=P("/Users/m1/builds/otz-custody-and-g4-review-e4c21e0a-01")
 shutil.copytree(checkpoint,target/"custody-checkpoint",ignore=shutil.ignore_patterns(".storage-pin"))
 retirement=P("/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a/mac1-duplicate-retirement-01")
 shutil.copytree(retirement,target/"mac1-duplicate-retirement")
 (target/"README.md").write_text("# G4 source and SDK custody continuation\n\nExact G4 tip 102a619a is merged onto 7972b249. All three production blobs match the reviewed implementation 495226c1. The existing native 14/14 with 163 assertions and close-boundary 8/8 evidence is reused without replay; target membership and actual caller closure are in the G4 packet. This does not close the broader original-editor task or assert signed App Group/full-app/UI acceptance.\n\nBuild evidence 6704c18e is docs only. It preserves independent Mac1 consumer staging, full genuine 27.2 original/failed-inout diagnostics, a candidate admission HOLD, and the measured 12GiB preparation forecast. No unaccepted LinkedTexts product lineage is merged by this step.\n\nThe custody checkpoint preserves exact procedures, original metadata, source and restored snapshots, encrypted archive full readback, failed/held attempts, and published-source review. The subsequent Mac1 backup duplicate retirement removed only root-owned fully archived payload/readback duplicates. Its measured physical free-space change is 2,618,314,752 bytes; it does not represent SDK native qualification or transfer producer host identity. Original local archive, ZIP and qualification receipt remained retained at that point.\n\nFull original application native gates, Study22, SDK Release, signing and TestFlight remain required. 11301 remains the last actual verified TestFlight build.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-g4-custody-candidate"])
 run(["diff","--cached","--stat"])
 run(["commit","-m","Record accepted G4 integration and complete SDK custody continuation"])
 head=run(["rev-parse","HEAD"])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==base
 run(["push","origin","HEAD:refs/heads/"+branch])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==head
 assert run(["status","--porcelain=v1"])==""
 result.update(status="PUBLISHED_G4_AND_CUSTODY_CANDIDATE",head=head,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status="FAILED_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result["status"]=="PUBLISHED_G4_AND_CUSTODY_CANDIDATE" else 1);s.atomic(lease,rec)
print(json.dumps({k:v for k,v in result.items() if k!="changed_paths"}))
