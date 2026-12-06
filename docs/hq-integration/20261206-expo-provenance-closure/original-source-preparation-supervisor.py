from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,stat,subprocess,sys,time,traceback,types
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
BASE=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01")
OUT=BASE/"warm-source-preparation07"
REVIEW=BASE/"source-review-plan04-ef56/REVIEW.json"
REVIEW_SHA="4f16851bb0deef3da4d85376b6c02424e3c11891437d28f6caee99104bfc47a1"
SOURCE="ef56aa2107fa8c240929a89f9aa036d3f4750b14"
OLD="04ec272b5d80e7edd294b232560a0532311feaaf"
BRANCH="otz/resume-native-ef56-e4c21e0a"
TRACKED=["Maktabah.xcodeproj/project.pbxproj","Source/PrivacyInfo.xcprivacy"]
GENERATED=TRACKED+[".xcode.env",".xcode.env.local","GoogleService-Info.plist","Maktabah.xcworkspace/contents.xcworkspacedata","Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved","Podfile.lock","app.json","babel.config.js","metro.config.js","node_modules","package.json"]
OUTPUTS=["Scripts/CI/final-integration-source.inputs.json","Scripts/CI/hq-stage2-focused-apple.inputs.json","Scripts/CI/hq-stage2-otzaria-test-additions.json","Scripts/CI/reader-full-v32-ui-observation.inputs.json","Scripts/CI/reader-full-v40-ui-observation.inputs.json","Tests/HQ/system-integration/release/phase-source/r5-prepared.json"]
MANIFEST="Scripts/CI/final-integration-source.inputs.json"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+"\n")
def git(*a):return subprocess.check_output(["git","-c","gc.auto=0",*a],cwd=ROOT,env={**os.environ,"GIT_ATTR_NOSYSTEM":"1"},timeout=120)
def original_command(argv,label,env=None):
 with (OUT/label).open("xb") as log:
  p=subprocess.Popen(argv,cwd=ROOT,env=env or {**os.environ,"GIT_ATTR_NOSYSTEM":"1","PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT)
  record["child_pid"]=p.pid;storage.atomic(lease,record);result=p.wait()
 record["child_pid"]=None;storage.atomic(lease,record)
 assert result==0,label+" failed"
def identity(p):
 s=p.lstat()
 return {"device":s.st_dev,"inode":s.st_ino,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,"bytes":s.st_size,"mtime_ns":s.st_mtime_ns,"symlink":os.readlink(p) if p.is_symlink() else None,"sha256":None if p.is_symlink() else digest(p)}
OUT.mkdir(exist_ok=False)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(ROOT),project="Maktabah / Otzaria",profile="otz-original-warm-source-preparation07-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
lease=None;rc=1;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"phase":"original-source-only-preparation","source":SOURCE,"future_compiler_forecast_bytes":10*1024**3,"native_build_admitted":False,"runtime_accepted":False}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(ROOT).free
 required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,command"]).decode()
 process_hits=[line for line in ps.splitlines()[1:] if str(ROOT) in line and str(os.getpid())!=line.split(None,1)[0]]
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"peers":peers,"current_source_only_bytes":64*1024**2,"os_margin_bytes":4*1024**3,"future_compiler_forecast_bytes":10*1024**3,"future_compiler_admitted":False,"process_references":process_hits,"original_contract":"Original source-preparation-02 uses separate64MiB +4GiB OS +actual peers; no native/compiler launch is part of this phase."})
 assert free>=required and not process_hits and not any(x.get("workspace")==str(ROOT) for x in peers)
 assert git("rev-parse","HEAD").decode().strip()==OLD
 assert digest(REVIEW)==REVIEW_SHA and json.loads(REVIEW.read_bytes())["application_source_sha"]==SOURCE
 assert set(git("status","--porcelain=v1","--untracked-files=all").decode().splitlines())=={" M "+p for p in TRACKED}|{"?? "+p for p in GENERATED if p not in TRACKED}|{" M Vendor/HanlinSDK"}
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
 record["state"]="running";storage.atomic(lease,record);save("START.json",record)
 old=ROOT/"build/hq-stage2";pods=ROOT/"Pods";dd=ROOT/"build/DerivedData"
 assert all(p.is_dir() and not p.is_symlink() and p.resolve()==p for p in [old,pods,dd])
 old_raw=(old/"result.json").read_bytes();report=json.loads(old_raw)
 assert hashlib.sha256(old_raw).hexdigest()=="1197b8259229c07739d05a2f9517840fd60f6a21e9147dd301164e594398e57f" and report["status"]=="FAILED" and report["checkout_sha"]==OLD
 for p,label in [(old,"HQ"),(pods,"Pods")]:
  q=subprocess.run(["/usr/sbin/lsof","-nP","+D",str(p)],capture_output=True,text=True,timeout=40)
  save(label+"-OPEN-HANDLES.json",{"exit_code":q.returncode,"stdout":q.stdout,"stderr":q.stderr})
  assert q.returncode==1 and not q.stdout
 config=json.loads((ROOT/"Scripts/CI/hq-stage2-focused-apple.inputs.json").read_bytes())
 sys.path.insert(0,str(ROOT/"Scripts/CI"))
 gate=runpy.run_path(str(ROOT/"Scripts/CI/final_integration_source.py"));gate["prepared_native_host_source"]=(config,report)
 failure=None
 try:runpy.run_path(str(ROOT/"Scripts/CI/reviewed_composed_notebook_vendor.py"))["application_host_status"](ROOT,gate)
 except RuntimeError as e:
  failure=str(e);(OUT/"ORIGINAL-AUTHENTICATION-FAILURE.log").write_text(traceback.format_exc())
 assert failure=="Original generated Expo source changed"
 proof=json.loads((BASE/"expo-original-wrapper-reproduction02/AFTER.json").read_bytes())
 for name,row in proof["outputs"].items():assert digest(ROOT/name)==row["sha256"]
 save("HISTORICAL-AUTHENTICATION-STATE.json",{"status":"ORIGINAL_GATE_REJECTED_PRESERVED_FAILED_PREPARATION","error":failure,"old_result_sha256":digest(old/"result.json"),"source":OLD,"actual_original_wrapper_result_sha256":digest(BASE/"expo-original-wrapper-reproduction02/RESULT.json"),"not_relabelled_accepted":True,"next_action":"Preserve failed original outputs unchanged; use fresh actual resolver on reviewed final source."})
 rows=[{"path":name,"tracked":name in TRACKED,**identity(ROOT/name)} for name in GENERATED]
 physical={"derived_data_path":str(dd),"derived_data_inode":dd.stat().st_ino,"pods_inode":pods.stat().st_ino,"hq_inode":old.stat().st_ino,"source_pin_sha256":digest(ROOT/".storage-pin"),"acceptance":"None. Original failed cache retained for Xcode's normal validity checks only."}
 save("CUSTODY-PLAN.json",{"source":OLD,"generated_outputs":rows,"old_hq_target":str(OUT/"failed-original-hq-e4-05"),"old_pods_target":str(OUT/"failed-original-Pods-e4-05"),"old_result_sha256":digest(old/"result.json"),"physical":physical,"no_source_discarded":True})
 for row in rows:
  p=ROOT/row["path"];q=OUT/"generated-inputs"/row["path"];q.parent.mkdir(parents=True,exist_ok=True);p.rename(q)
  assert identity(q)=={k:v for k,v in row.items() if k not in ["path","tracked"]}
 pods.rename(OUT/"failed-original-Pods-e4-05");old.rename(OUT/"failed-original-hq-e4-05")
 original_command(["git","restore","--source="+OLD,"--worktree","--",*TRACKED],"restore-original-canonical-inputs.log")
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert dd.stat().st_ino==physical["derived_data_inode"] and (OUT/"failed-original-Pods-e4-05").stat().st_ino==physical["pods_inode"] and (OUT/"failed-original-hq-e4-05").stat().st_ino==physical["hq_inode"]
 assert digest(OUT/"failed-original-hq-e4-05/result.json")==hashlib.sha256(old_raw).hexdigest() and digest(ROOT/".storage-pin")==physical["source_pin_sha256"]
 save("CUSTODY-READY.json",{"status":"FAILED_ORIGINAL_OUTPUTS_PRESERVED_WITH_SAME_INODES","generated_files":len(rows),"old_result_sha256":hashlib.sha256(old_raw).hexdigest(),"physical":physical,"new_source_not_yet_prepared":True})
 original_command(["git","fetch","--no-tags","origin",SOURCE],"fetch-final-frozen-source.log")
 assert git("rev-parse",SOURCE+"^{commit}").decode().strip()==SOURCE
 assert git("rev-parse",OLD+":Vendor/HanlinSDK")==git("rev-parse",SOURCE+":Vendor/HanlinSDK")
 original_command(["git","switch","-c",BRANCH,SOURCE],"switch-final-frozen-source.log")
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert digest(ROOT/MANIFEST)==json.loads(REVIEW.read_bytes())["previous_manifest_sha256"]
 record.update(phase="original-final-source-preparer",source=SOURCE);storage.atomic(lease,record)
 original_command([sys.executable,"-B","Scripts/CI/prepare-system-phase-source.py","--root",str(ROOT),"--review",str(REVIEW),"--review-sha256",REVIEW_SHA],"original-source-preparer.log")
 assert set(git("status","--porcelain=v1","--untracked-files=all").decode().splitlines())=={" M "+p for p in OUTPUTS}|{" M Vendor/HanlinSDK"}
 save("PREPARER-OUTPUTS.json",{"source":SOURCE,"review_sha256":REVIEW_SHA,"files":{p:{"bytes":(ROOT/p).stat().st_size,"sha256":digest(ROOT/p)} for p in OUTPUTS},"native_build_accepted":False})
 original_command(["git","add","--sparse","--",*OUTPUTS],"stage-prepared-source-metadata.log")
 original_command(["git","commit","-m","Bind final ef56 continuation to original full application source gates [skip ci]"],"commit-prepared-source-metadata.log")
 head=git("rev-parse","HEAD").decode().strip()
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 record.update(phase="original-full-source-verifier",checkout_sha=head,manifest_sha256=digest(ROOT/MANIFEST));storage.atomic(lease,record)
 verify_code="from pathlib import Path;import json,runpy,sys;root=Path("+repr(str(ROOT))+");sys.path.insert(0,str(root/'Scripts/CI'));v=runpy.run_path(str(root/'Scripts/CI/final_integration_source.py'))['verify'](root,"+repr(MANIFEST)+","+repr(digest(ROOT/MANIFEST))+");Path("+repr(str(OUT/"original-full-source-result.json"))+").write_text(json.dumps(v,sort_keys=True,indent=2)+'\\n')"
 original_command([sys.executable,"-B","-c",verify_code],"original-full-source-verifier.log")
 assert git("rev-parse","HEAD").decode().strip()==head and git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 original_command(["git","push","origin","HEAD:refs/heads/"+BRANCH],"publish-prepared-source.log")
 remote=git("ls-remote","origin","refs/heads/"+BRANCH).decode().split()[0];assert remote==head
 record.update(status="ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS",prepared_checkout_sha=head,remote_verified=head,source_result_sha256=digest(OUT/"original-full-source-result.json"),source_status=" M Vendor/HanlinSDK\n",custody_complete=True,native_build_admitted=False)
 rc=0
except BaseException as e:
 traceback.print_exc();record.update(status="FAILED",error=type(e).__name__+": "+str(e));save("FAILURE.json",{"at":now(),"error":record["error"],"custody_preserved":True})
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_after=shutil.disk_usage(ROOT).free)
 if lease:storage.atomic(lease,record)
 save("RESULT.json",record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
