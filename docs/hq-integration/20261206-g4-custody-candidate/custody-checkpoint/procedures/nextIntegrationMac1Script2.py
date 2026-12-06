import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,socket,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path
root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
ev=P("/Users/m1/builds/otz-next-integration-e4c21e0a-02");ev.mkdir(exist_ok=False)
(ev/".storage-pin").write_text("Root next-candidate integration evidence; preserve.\n")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="next-reviewed-source-integration-resume02",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peer=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=1024**3
assert free>=growth+peer+4*1024**3,("CAPACITY_HOLD",free,peer,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False};s.atomic(lease,rec)
events=[]
result={"status":"RUNNING","host":socket.gethostname(),"started":s.utc(),"root":str(root),"base":"b474116f4cb515190f7323c480e15d1b0ceb12cb","lease":str(lease),"free_before":free,"growth_budget_bytes":growth,"peer_bytes":peer,"native_tests_rerun":False}
def wr(name,obj):(ev/name).write_text(json.dumps(obj,indent=2,sort_keys=True)+"\n")
def run(args,timeout=120):
 n=len(events)+1;args=["git","-C",str(root),*args]
 with (ev/(str(n).zfill(2)+".stdout")).open("w") as o,(ev/(str(n).zfill(2)+".stderr")).open("w") as e:
  p=subprocess.Popen(args,stdout=o,stderr=e,env={**os.environ,"GIT_TERMINAL_PROMPT":"0"})
  rec.update(child_pid=p.pid);s.atomic(lease,rec)
  try:code=p.wait(timeout=timeout)
  except subprocess.TimeoutExpired:
   p.terminate();p.wait(timeout=20);raise
  finally:rec.update(child_pid=None);s.atomic(lease,rec)
 v={"args":args,"returncode":code,"stdout_file":str(n).zfill(2)+".stdout","stderr_file":str(n).zfill(2)+".stderr"}
 events.append(v);wr("COMMANDS.json",events)
 assert code==0,v
 return (ev/v["stdout_file"]).read_text().strip()
try:
 assert run(["status","--porcelain=v1"])==""
 assert run(["branch","--show-current"])=="otz/continuation-next-e4c21e0a"
 branches=[
 ("otz/continuation-next-e4c21e0a","b474116f4cb515190f7323c480e15d1b0ceb12cb"),
 ("otz/reader-study-capabilities-e4c21e0a","1e9a950f83a04713496b15ff50b7a1798975c17c"),
 ("otz/full-v40-reader-recovery-e4c21e0a","8261090d525d36c2a1776ca82ae2ba5a2fcd943d")]
 for _,h in branches:run(["merge-base","--is-ancestor",h,"HEAD"])
 result["resumed_attempt"]="otz-next-integration-e4c21e0a-01"
 result["prior_failure"]="Integration guard counted the two committed cache fixture files as production; all source merges succeeded, no tests or product code failed. Prior evidence retained."
 files=run(["diff","--name-only",result["base"],"HEAD"]).splitlines()
 product=[p for p in files if p.startswith("Source/")]
 allowed_tests={"Tests/HQ/study-layout/StudyTextCapabilitiesChecks.swift","Tests/HQ/study-layout/study_text_capabilities_checks.py"}
 assert all(p.startswith("docs/") or p.startswith("Source/") or p in allowed_tests for p in files),files
 assert {p for p in files if p.startswith("Tests/")}==allowed_tests
 assert product==["Source/Otzaria/Reading/OtzariaLineSourcesService.swift"],product
 actual=hashlib.sha256((root/product[0]).read_bytes()).hexdigest()
 assert actual=="e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd"
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED_PENDING_PUBLICATION",merged=[h for _,h in branches[1:]],source_merge_head=run(["rev-parse","HEAD"]),changed_paths=files,product_sha256=actual,scope="Source integration and reuse of exact accepted native component evidence; no full-app or UI acceptance.")
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-candidate-next";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file() and p.name!=".storage-pin":shutil.copy2(p,target/p.name)
 shutil.copytree("/Users/m1/builds/otz-next-integration-e4c21e0a-01",target/"attempt01",ignore=shutil.ignore_patterns(".storage-pin"))
 (target/"README.md").write_text("# Reviewed next candidate\n\nThe root integrated the exact published Study capabilities cache1e9a950 and capacity/reader evidence8261090 onto b474116. The sole new production delta in this step is OtzariaLineSourcesService.swift, SHA256 e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd. The19 actual native controls and2,415 complete original requests per sample are reused from their immutable packet; no tests were replayed.\n\nThe earlier HQ05 full-app source04ec remains frozen with its real Clang duplicate-map failure. This source merge does not qualify a full app, original Study22, SDK Release, signing, or a new TestFlight build. The builder owns a separate exact Clang fix; G4 and linked-text publication changes remain pending their own proof.\n\nIntegration ran on Mac1 through authorized pinned SSH because Mac2 had fallen below the original4GiB operating margin while a foreign Lorvex Release remained active. No foreign process, worktree or simulator was changed. The prior Mac1 continuation branch remains preserved at ee5287224ab17190c5821ae968d287ca3f5d8283.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-candidate-next"])
 run(["commit","-m","Record reviewed Study cache integration and exact acceptance boundaries"])
 head=run(["rev-parse","HEAD"])
 expected=run(["ls-remote","--heads","origin","refs/heads/"+branches[0][0]]).split()[0];assert expected==result["base"],expected
 run(["push","origin","HEAD:refs/heads/"+branches[0][0]],timeout=180)
 published=run(["ls-remote","--heads","origin","refs/heads/"+branches[0][0]]).split()[0];assert published==head
 assert run(["status","--porcelain=v1"])==""
 result.update(status="PUBLISHED_SOURCE_INTEGRATION_PASS",head=head,branch=branches[0][0],remote_verified=True,dirty=False)
except BaseException as e:
 result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="PUBLISHED_SOURCE_INTEGRATION_PASS" else 1);s.atomic(lease,rec)
print(json.dumps(result),flush=True)
