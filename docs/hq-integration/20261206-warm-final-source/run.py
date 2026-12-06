import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path;root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
ev=P("/Users/m1/builds/otz-warm-final-source-e4c21e0a-01")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="root-reviewed-warm-final-source01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)

base="efe73c96baf08ac80fde47a83bdc80fcdb8bd6ea";g5="c40a081ccfcf0790d0adf3fa6d65a7189495447e";host="20ad470a24e50d522dc579a2a0a6f518915cefe3";branch="otz/continuation-next-e4c21e0a"
expected={"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift":"9edcd10731432ab1121debe4192f9897479d4a71c85f31ad25def0a4d0df8d82","Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift":"b26448a6bfc1689a48bd488312a01b2a676bbaff8b090b180d529b44f686f939","Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift":"9cdd4020a5a55f28687aeec86640a89409ea2e2e5dc1e755d7d5f56aedb78122"}
events=[];result={"status":"RUNNING","started":s.utc(),"base":base,"g5":g5,"host_publication":host,"lease":str(lease),"free_before":free,"peer_bytes":peers,"growth_budget_bytes":growth,"native_tests_replayed":False,"full_app_accepted":False}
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
 run(["fetch","--no-tags","origin",g5,host])
 for old,new,source_paths in [("7972b2499ced3dc80b8339a8dba8ab280a6776a2",g5,set(list(expected)[:2])),("5526b2aa08a31c628f108bec62f61b40f0ada3ed",host,{list(expected)[2]})]:
  names=run(["diff","--name-only",old,new]).splitlines()
  assert {p for p in names if p.startswith("Source/")}==source_paths,names
  assert all(p in source_paths or p.startswith("Tests/HQ/") or p.startswith("docs/hq-integration/") for p in names),names
 run(["merge","--no-ff","--no-edit",g5,"-m","Integrate original revision-directory and exact close-retry recovery"])
 run(["merge","--no-ff","--no-edit",host,"-m","Integrate original Study host source-publication and retained-action fences"])
 names=run(["diff","--name-only",base,"HEAD"]).splitlines()
 assert {p for p in names if p.startswith("Source/")}==set(expected)
 for p,h in expected.items():assert hashlib.sha256((root/p).read_bytes()).hexdigest()==h,p
 assert hashlib.sha256((root/"Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift").read_bytes()).hexdigest()=="d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325"
 assert run(["status","--porcelain=v1"])==""
 result.update(status="SOURCE_MERGED",source_merge_head=run(["rev-parse","HEAD"]),changed_paths=names,product_sha256=expected)
 wr("INTEGRATION.json",result)
 target=root/"docs/hq-integration/20261206-warm-final-source";target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/"README.md").write_text("# Original warm-route source freeze\n\nRoot reviewed and integrated G5 c40a081c and Study Host20ad470a onto efe73c96. Only the three listed production blobs change; all match their reviewed/native-component sources exactly. Existing product, SDK/Pods/SPM pins, native/UI tests and CI acceptance gates remain inherited.\n\nG5 preserves the original captured local history writer, receipt and database lifetime. Explicit Retry Close may repeat that same idempotent local write after a failed generation without repeating native SDK mutation or allocating a new identity. The original directory creation now accepts only CocoaError.fileWriteFileExists, followed unconditionally by the unchanged path/type/symlink guard. Original3/11 baseline failure, isolated directory-only6/8, final14/14 with119 assertions and additional4/4 with16 assertions are preserved. No native suite was replayed by root.\n\nStudy Host uses the original identity-only isCurrent predicate before presenting text, old errors or controls. Current loading/error/empty semantics and original scheduling remain. Retained actions bind original loadKey/active Study authority. Whole original controller plus exact exported host predicates/actions passed633 checks; all24 original menu controls passed. The first report-parser failure and byte-bound continuation are retained. These are component proofs, not rendered UI or whole-host iOS acceptance.\n\nAt19:03 UTC the Mac2 original warm application route regained20.6GB with no actual compiler peers. It already retains genuine Xcode27.2 and qualified original dependencies/DD. This source is supplied for original preparation and the unchanged full application/native gates; it does not itself assert App, UI, Study22, SDK Release, signing or new TestFlight success.\n")
 run(["add","--sparse","--","docs/hq-integration/20261206-warm-final-source"])
 run(["commit","-m","Record latest accepted product source for original warm full-app route"])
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
print(json.dumps({k:v for k,v in result.items() if k!="changed_paths"}))
