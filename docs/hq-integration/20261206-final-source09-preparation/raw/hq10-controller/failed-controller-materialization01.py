from pathlib import Path
import datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,types
PY="/opt/homebrew/opt/python@3.12/bin/python3.12"
if not sys.executable.startswith("/opt/homebrew/"):os.execv(PY,[PY,"-B",__file__])
R=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
B=Path("/Users/m1/builds/otz-integration-release-82e3b3e5")
C=B/"resume-e4c21e0a-native-source-01";O=C/"warm-source-preparation09"
P=B/"runtime-execution/hq-debug-app-e4c21e0a-10";prior=P.parent/"hq-debug-app-e4c21e0a-09"
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
s=json.loads((O/"RESULT.json").read_bytes())
assert s["status"]=="ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS" and s["exit_code"]==0 and s["state"]=="finished" and s["child_pid"] is None and s["estimate_incremental_bytes"]==0
assert s["source"]=="7e9909992589ce51a06dc3937a110fb9235f3a84"
head=s["prepared_checkout_sha"];assert s["remote_verified"]==head
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=R,text=True).strip()==head
assert subprocess.check_output(["git","status","--porcelain=v1","--untracked-files=all"],cwd=R)==b" M Vendor/HanlinSDK\n"
assert not (R/"build/hq-stage2").exists() and not (R/"Pods").exists() and not (R/"build/SourcePackages/checkouts/TorahInspectorKit").exists()
assert (R/"build/DerivedData").stat().st_ino==29752340
assert sha(R/"build/DerivedData/.storage-keep")=="377cbe6a4f780c9ae480962c27048702aa2576c9f3bd31866fe4a056cb087e43"
assert sha(O/"original-full-source-result.json")==s["source_result_sha256"]
review=C/"source-review-plan06-7e990999/REVIEW.json"
assert sha(review)=="d828e02a526ba24a4d65647190da0da9d0d25f62a5ca769ee4e08cc8807bbaea"
closed=json.loads((prior/"SUPERVISOR-RESULT.json").read_bytes())
assert closed["state"]=="finished" and closed["exit_code"]==1 and not closed["child_still_alive"] and closed["child_pid"] is None and closed["estimate_incremental_bytes"]==0
assert sha(prior/"supervise-original-hq-debug-app.py")==closed["supervisor_sha256"]
for filename in ("WATCHER-RESULT.json","COMPILER-COORDINATOR-RESULT.json"):
 assert (prior/filename).is_file()
names=("wait-for-original-preparation-capacity.py","supervise-original-hq-debug-app.py","coordinator-template.py")
payloads={n:(prior/n).read_text() for n in names}
before={n:sha(prior/n) for n in names}
for n,raw in payloads.items():
 raw=raw.replace("e4c21e0a-09","e4c21e0a-10").replace("hq09","hq10").replace("cfd745723ca6ed532b6c7b39e01c34c922bb42e1",head)
 compile(raw,str(P/n),"exec");payloads[n]=raw
 assert "cfd745723ca6ed532b6c7b39e01c34c922bb42e1" not in raw
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(P),project="Maktabah / Otzaria",profile="otz-hq10-controller-materialization-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
peers=storage.leases();assert not any(x.get("workspace")==str(R) for x in peers)
free=shutil.disk_usage(R).free
required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
assert free>=required,"Metadata controller admission only; unchanged5/10Gi native gates remain downstream"
P.mkdir(exist_ok=False)
record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"running","started":now(),"estimate_incremental_bytes":64*1024**2,"source":head,"scope":"Metadata-only HQ10 controller materialization and watcher handoff; no original native preparation admission","free_bytes":free,"required_bytes":required}
storage.atomic(lease,record);rc=1
try:
 for name,raw in payloads.items():(P/name).write_text(raw)
 spec=json.loads((prior/"SPEC.json").read_bytes())
 assert spec["initialPreparationGrowthBytes"]==5*1024**3 and spec["compilerRemainingBytes"]==10*1024**3 and spec["marginBytes"]==4*1024**3 and spec["maximumElapsedSeconds"]==9000
 spec.update(expectedSHA=head,fullSourceResultPath=str(O/"original-full-source-result.json"),fullSourceResultSHA256=s["source_result_sha256"],sourceReviewPath=str(review),sourceReview=sha(review))
 (P/"SPEC.json").write_text(json.dumps(spec,sort_keys=True,indent=2)+"\n")
 observation={"at":now(),"source_product":s["source"],"prepared_source":head,"source09_result_sha256":sha(O/"RESULT.json"),"source_review_sha256":sha(review),"source09_verifier_sha256":s["source_result_sha256"],"prior_hq09_closed_result_sha256":sha(prior/"SUPERVISOR-RESULT.json"),"original_controller_sha256":before,"controller_changes":"Only attempt/profile names and exact source/result/review bindings. Metadata staging permits the unchanged watcher to observe original5GiB preparation capacity; no native phase is admitted by staging.","native_preparation_admitted":False,"original_preparation_bytes":5*1024**3,"original_compiler_bytes":10*1024**3,"os_margin_bytes":4*1024**3,"free_bytes":free,"required_metadata_bytes":required,"peer_leases":peers,"controller_sha256":{n:sha(P/n) for n in names},"spec_sha256":sha(P/"SPEC.json"),"retained_dd_inode":29752340}
 (P/"INITIAL-LAUNCH-OBSERVATION.json").write_text(json.dumps(observation,sort_keys=True,indent=2)+"\n");rc=0
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0)
 storage.atomic(lease,record);(P/"CONTROLLER-MATERIALIZATION-CLOSED.json").write_text(json.dumps(record,sort_keys=True,indent=2)+"\n");lock.close()
assert rc==0
with (P/"watcher.stdout.log").open("xb") as log:
 child=subprocess.Popen([PY,"-B",str(P/"wait-for-original-preparation-capacity.py")],cwd=P,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
launch={"at":now(),"out":str(P),"watcher_pid":child.pid,"source":head,"product_source":s["source"],"controller_sha256":observation["controller_sha256"],"metadata_lease_closed":record["job_key"],"initial_preparation_admitted_by_original_supervisor_pending":True}
(P/"WATCHER-LAUNCHED.json").write_text(json.dumps(launch,sort_keys=True,indent=2)+"\n")
print(json.dumps(launch))
