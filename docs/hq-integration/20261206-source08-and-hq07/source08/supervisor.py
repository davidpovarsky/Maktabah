from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys,time,traceback,types
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
BASE=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01")
OUT=BASE/"warm-source-preparation08"
REVIEW=Path(sys.argv[1]);REVIEW_SHA=sys.argv[2];SOURCE=sys.argv[3]
OLD="ef56aa2107fa8c240929a89f9aa036d3f4750b14"
BRANCH="otz/resume-native-"+SOURCE[:8]+"-e4c21e0a"
OUTPUTS=["Scripts/CI/final-integration-source.inputs.json","Scripts/CI/hq-stage2-focused-apple.inputs.json","Scripts/CI/hq-stage2-otzaria-test-additions.json","Scripts/CI/reader-full-v32-ui-observation.inputs.json","Scripts/CI/reader-full-v40-ui-observation.inputs.json","Tests/HQ/system-integration/release/phase-source/r5-prepared.json"]
MANIFEST="Scripts/CI/final-integration-source.inputs.json"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):
 with p.open("rb") as f:return hashlib.file_digest(f,"sha256").hexdigest()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+"\n")
def git(*a):return subprocess.check_output(["git","-c","gc.auto=0",*a],cwd=ROOT,env={**os.environ,"GIT_ATTR_NOSYSTEM":"1"},timeout=120)
def original_command(argv,label):
 with (OUT/label).open("xb") as log:
  p=subprocess.Popen(argv,cwd=ROOT,env={**os.environ,"GIT_ATTR_NOSYSTEM":"1","GIT_TERMINAL_PROMPT":"0","PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT)
  record["child_pid"]=p.pid;storage.atomic(lease,record);result=p.wait()
 record["child_pid"]=None;storage.atomic(lease,record)
 assert result==0,label+" failed"
OUT.mkdir(exist_ok=False)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(ROOT),project="Maktabah / Otzaria",profile="otz-original-warm-source-preparation08-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
lease=None;rc=1;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"phase":"original-source-only-continuation","source":SOURCE,"future_compiler_forecast_bytes":10*1024**3,"native_build_admitted":False,"runtime_accepted":False}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(ROOT).free
 required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,command"]).decode()
 hits=[line for line in ps.splitlines()[1:] if str(ROOT) in line and str(os.getpid())!=line.split(None,1)[0]]
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"peers":peers,"current_source_only_bytes":64*1024**2,"os_margin_bytes":4*1024**3,"future_compiler_forecast_bytes":10*1024**3,"future_compiler_admitted":False,"process_references":hits,"scope":"Original source-only continuation after retained07 failure. No generated-input custody repeated; no npm, Pods, dependency resolver, compiler or native runtime launched."})
 assert free>=required and not hits and not any(x.get("workspace")==str(ROOT) for x in peers)
 assert git("rev-parse","HEAD").decode().strip()==OLD
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert digest(REVIEW)==REVIEW_SHA and json.loads(REVIEW.read_bytes())["application_source_sha"]==SOURCE
 assert len(SOURCE)==40 and all(x in "0123456789abcdef" for x in SOURCE)
 assert (ROOT/"build/DerivedData").stat().st_ino==29752340
 previous=BASE/"warm-source-preparation07"
 custody=json.loads((previous/"CUSTODY-READY.json").read_bytes())
 assert custody["status"]=="FAILED_ORIGINAL_OUTPUTS_PRESERVED_WITH_SAME_INODES"
 assert (previous/"failed-original-Pods-e4-05").stat().st_ino==29436674
 assert (previous/"failed-original-hq-e4-05").stat().st_ino==30057982
 assert digest(previous/"failed-original-hq-e4-05/result.json")=="1197b8259229c07739d05a2f9517840fd60f6a21e9147dd301164e594398e57f"
 assert digest(ROOT/".storage-pin")=="c7961a346bec7ac9fe9694d7c49f3823b69c873ec3898bdc10760daf10522526"
 assert not (ROOT/"Pods").exists() and not (ROOT/"build/hq-stage2").exists()
 (OUT/"REVIEW.json").write_bytes(REVIEW.read_bytes())
 save("PRIOR-CUSTODY.json",{"path":str(previous),"custody_sha256":digest(previous/"CUSTODY-READY.json"),"failure_sha256":digest(previous/"RESULT.json"),"derived_data_inode":29752340,"pods_inode":29436674,"hq_inode":30057982,"all_prior_artifacts_retained":True})
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
 record["state"]="running";storage.atomic(lease,record);save("START.json",record)
 original_command(["git","fetch","--no-tags","origin",SOURCE],"fetch-final-frozen-source.log")
 assert git("rev-parse",SOURCE+"^{commit}").decode().strip()==SOURCE
 assert git("rev-parse",OLD+":Vendor/HanlinSDK")==git("rev-parse",SOURCE+":Vendor/HanlinSDK")
 original_command(["git","switch","-c",BRANCH,SOURCE],"switch-final-frozen-source.log")
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 assert digest(ROOT/MANIFEST)==json.loads(REVIEW.read_bytes())["previous_manifest_sha256"]
 assert digest(ROOT/"Scripts/CI/reviewed_selected15_vendor.py")=="ef46804339d331717dfbafb012def7f25fd1d885279b2d25513301d9fa6bf192"
 sys.path.insert(0,str(ROOT/"Scripts/CI"))
 binding=runpy.run_path(str(ROOT/"Scripts/CI/final_integration_source.py"))
 original_preparer=runpy.run_path(str(ROOT/"Scripts/CI/prepare-system-phase-source.py"))
 review=json.loads(REVIEW.read_bytes())
 transition=binding["application_vendor_transition"](ROOT,SOURCE,review["reviewed_vendor_source"])
 assert transition is not None
 provenance=list(original_preparer["VENDOR_PROVENANCE"])
 provenance+= [name for name in transition["profile_input_paths"] if name not in provenance]
 save("ORIGINAL-PROVENANCE-PREFLIGHT.json",{"source":SOURCE,"review_sha256":REVIEW_SHA,"original_preparer_sha256":digest(ROOT/"Scripts/CI/prepare-system-phase-source.py"),"declared_input_module_sha256":digest(ROOT/"Scripts/CI/reviewed_selected15_vendor.py"),"reviewed_count":len(review["profile_input_additions"]),"original_count":len(provenance),"equal":review["profile_input_additions"]==provenance,"original_inputs":provenance})
 assert review["profile_input_additions"]==provenance and len(provenance)==87
 record.update(phase="original-final-source-preparer",source=SOURCE);storage.atomic(lease,record)
 original_command([sys.executable,"-B","Scripts/CI/prepare-system-phase-source.py","--root",str(ROOT),"--review",str(REVIEW),"--review-sha256",REVIEW_SHA],"original-source-preparer.log")
 assert set(git("status","--porcelain=v1","--untracked-files=all").decode().splitlines())=={" M "+p for p in OUTPUTS}|{" M Vendor/HanlinSDK"}
 save("PREPARER-OUTPUTS.json",{"source":SOURCE,"review_sha256":REVIEW_SHA,"files":{p:{"bytes":(ROOT/p).stat().st_size,"sha256":digest(ROOT/p)} for p in OUTPUTS},"native_build_accepted":False})
 original_command(["git","add","--sparse","--",*OUTPUTS],"stage-prepared-source-metadata.log")
 original_command(["git","commit","-m","Bind accepted "+SOURCE[:8]+" continuation to original complete application source gates [skip ci]"],"commit-prepared-source-metadata.log")
 head=git("rev-parse","HEAD").decode().strip()
 assert git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 record.update(phase="original-full-source-verifier",checkout_sha=head,manifest_sha256=digest(ROOT/MANIFEST));storage.atomic(lease,record)
 code="from pathlib import Path;import json,runpy,sys;root=Path("+repr(str(ROOT))+");sys.path.insert(0,str(root/'Scripts/CI'));v=runpy.run_path(str(root/'Scripts/CI/final_integration_source.py'))['verify'](root,"+repr(MANIFEST)+","+repr(digest(ROOT/MANIFEST))+");Path("+repr(str(OUT/"original-full-source-result.json"))+").write_text(json.dumps(v,sort_keys=True,indent=2)+'\\n')"
 original_command([sys.executable,"-B","-c",code],"original-full-source-verifier.log")
 assert git("rev-parse","HEAD").decode().strip()==head and git("status","--porcelain=v1","--untracked-files=all")==b" M Vendor/HanlinSDK\n"
 original_command(["git","push","origin","HEAD:refs/heads/"+BRANCH],"publish-prepared-source.log")
 remote=git("ls-remote","origin","refs/heads/"+BRANCH).decode().split()[0];assert remote==head
 record.update(status="ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS",prepared_checkout_sha=head,remote_verified=head,source_result_sha256=digest(OUT/"original-full-source-result.json"),source_status=" M Vendor/HanlinSDK\n",custody_complete=True,native_build_admitted=False)
 rc=0
except BaseException as e:
 traceback.print_exc();record.update(status="FAILED",error=type(e).__name__+": "+str(e));save("FAILURE.json",{"at":now(),"error":record["error"],"prior_custody_preserved":True})
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_after=shutil.disk_usage(ROOT).free)
 if lease:storage.atomic(lease,record)
 save("RESULT.json",record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
