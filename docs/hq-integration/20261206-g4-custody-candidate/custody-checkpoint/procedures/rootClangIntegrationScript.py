import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
ev=P("/Users/m1/builds/otz-clang-integration-e4c21e0a-01");ev.mkdir(exist_ok=False)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-reviewed-clang-integration01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)
base="f016fdc12f5bbfa334018937d24830e47434eb32";repair="85cc79d272f24dd4484a2b767f8748e5c3e84776";proof="239377b362dd8bfa2947c950485ba8acbd18b69e";branch="otz/continuation-next-e4c21e0a"
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"repair":repair,"proof_cherry_pick":proof,"lease":str(lease),"free_before":free,"growth_budget_bytes":growth,"peer_bytes":peers,"native_tests_replayed":False,"full_app_accepted":False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
def run(args):
 n=len(events)+1
 p=subprocess.run(["git","-C",str(root),*args],capture_output=True,text=True,timeout=180,env={**os.environ,"GIT_TERMINAL_PROMPT":"0"})
 (ev/(str(n).zfill(2)+".stdout")).write_text(p.stdout);(ev/(str(n).zfill(2)+".stderr")).write_text(p.stderr)
 events.append({"args":args,"returncode":p.returncode});wr("COMMANDS.json",events)
 assert p.returncode==0,{"args":args,"stderr":p.stderr}
 return p.stdout.strip()
try:
 assert run(["status","--porcelain=v1"])==""
 assert run(["rev-parse","HEAD"])==base and run(["branch","--show-current"])==branch
 proof_paths=run(["diff-tree","--no-commit-id","--name-only","-r",proof]).splitlines()
 assert len(proof_paths)==10 and all(x.startswith("docs/hq-integration/20261206-host-clang26-portable-mac1/") for x in proof_paths)
 run(["merge","--no-ff","--no-edit",repair,"-m","Integrate verified original Application Clang ownership repair"])
 run(["cherry-pick","-x",proof])
 paths=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert all(x.startswith("Scripts/CI/") or x.startswith("docs/hq-integration/") for x in paths)
 ci=[x for x in paths if x.startswith("Scripts/CI/")];assert len(ci)==6,ci
 assert hashlib.sha256((root/"Source/Otzaria/Reading/OtzariaLineSourcesService.swift").read_bytes()).hexdigest()=="e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd"
 for path in ci:
  actual=subprocess.check_output(["git","-C",str(root),"rev-parse","HEAD:"+path],text=True).strip()
  original=subprocess.check_output(["git","-C",str(root),"rev-parse",repair+":"+path],text=True).strip()
  assert actual==original,path
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=paths,ci_files=ci)
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-clang-candidate-next";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/"README.md").write_text("# Next candidate: original Clang ownership\n\nMerged immutable repair85cc79d (producte1154ab) and cherry-picked evidence-only239377b onto f016fdc. The unaccepted LinkedTexts preparation b7cffbaf is not an ancestor introduced by this cherry-pick and its product delta is not included.\n\nAll six CI files match the reviewed repair Git blobs exactly. The actual26-case host-Clang proof is reused, along with Mac2's15 original maps/93 matching declarations and original Xcode target-order witnesses. All32 module maps/33 header roots and original native embedding/single-implementation symbol gates remain required. No full app, UI, Study22, SDKRelease, signing or new TestFlight acceptance is inferred.\n\nThe full HQ05 compiler failure remains in the lossless evidence packet, as do failed/held fixture attempts and the actual Apple11301 group check. The existing accepted Study graph/cache product bytes are unchanged by this integration. New application source preparation and full native acceptance remain the build owner's next work after actual resource admission.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-clang-candidate-next"])
 run(["commit","-m","Record exact Clang repair integration and preserved native gates"])
 head=run(["rev-parse","HEAD"])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==base
 run(["push","origin","HEAD:refs/heads/"+branch])
 assert run(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==head
 assert run(["status","--porcelain=v1"])==""
 result.update(status="PUBLISHED_REVIEWED_CLANG_CANDIDATE",head=head,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status="FAILED_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result["status"]=="PUBLISHED_REVIEWED_CLANG_CANDIDATE" else 1);s.atomic(lease,rec)
summary={k:v for k,v in result.items() if k!="changed_paths"};summary["changed_path_count"]=len(result.get("changed_paths",[]));print(json.dumps(summary))
