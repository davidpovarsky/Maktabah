from pathlib import Path
import datetime,fcntl,gzip,hashlib,json,os,shutil,subprocess,sys,types,traceback
PY="/opt/homebrew/opt/python@3.12/bin/python3.12"
if not sys.executable.startswith("/opt/homebrew/"):os.execv(PY,[PY,"-B",__file__])
B=Path("/Users/m1/builds/otz-integration-release-82e3b3e5");C=B/"resume-e4c21e0a-native-source-01";O=C/"warm-source-preparation09"
W=Path("/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source")
H=B/"runtime-execution/hq-debug-app-e4c21e0a-10";P=C/"final-source09-publication01"
DEST=W/"docs/hq-integration/20261206-final-source09-preparation";BRANCH="otz/final-source09-proof-e4c21e0a"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(raw):return hashlib.sha256(raw).hexdigest()
def write(p,v):p.write_text(json.dumps(v,sort_keys=True,indent=2)+"\n")
def git(*args):
 p=subprocess.run(["git",*args],cwd=W,env={**os.environ,"GIT_TERMINAL_PROMPT":"0","GIT_ATTR_NOSYSTEM":"1"},capture_output=True,text=True,timeout=180)
 with (P/"git-commands.jsonl").open("a") as f:f.write(json.dumps({"args":args,"exit":p.returncode,"stdout":p.stdout,"stderr":p.stderr})+"\n")
 assert p.returncode==0,"git command failed: "+str(args)
 return p.stdout
assert W.is_dir() and not P.exists() and not DEST.exists()
source=json.loads((O/"RESULT.json").read_bytes())
assert source["status"]=="ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS" and source["exit_code"]==0 and source["child_pid"] is None and source["state"]=="finished"
assert source["prepared_checkout_sha"]==source["remote_verified"]=="2bf288ebceb5a6e4e8c2e6818de964462d2ea18e"
assert digest((O/"original-full-source-result.json").read_bytes())==source["source_result_sha256"]=="5fa7927fb004292705d9fcac198e692fc093cc3c4202daaa13679bebb24132f4"
assert json.loads((O/"RESOURCE-GUARD-RESULT.json").read_bytes())["status"]=="ORIGINAL_SOURCE_PHASE_CLOSED_NO_PAUSE"
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=W,text=True).strip()=="7e9909992589ce51a06dc3937a110fb9235f3a84"
assert subprocess.check_output(["git","status","--porcelain=v1","--untracked-files=all"],cwd=W)==b""
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project="Maktabah / Otzaria",profile="otz-final-source09-evidence-publication-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
peers=storage.leases();free=shutil.disk_usage(W).free
required=64*1024**2+4*1024**3+sum(max(0,int(v.get("estimate_incremental_bytes",0))) for v in peers)
assert free>=required
P.mkdir()
record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"running","started":now(),"estimate_incremental_bytes":64*1024**2,"scope":"Evidence-only publication; no application consumer, source, controller, gate or native mutation","source":"7e9909992589ce51a06dc3937a110fb9235f3a84"}
storage.atomic(lease,record);write(P/"ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"own_bytes":64*1024**2,"peers":peers})
rc=1
try:
 git("switch","-c",BRANCH)
 DEST.mkdir(parents=True);inputs={}
 for p in O.iterdir():
  if p.is_file():inputs["raw/source09/"+p.name]=p
 for p in (O/"original-provider-evidence-delivery").iterdir():
  if p.is_file():inputs["raw/source09/original-provider-evidence-delivery/"+p.name]=p
 inputs["raw/source09/warm-source-preparation09.py"]=C/"warm-source-preparation09.py"
 inputs["raw/source09/SPEC.json"]=C/"warm-source-preparation09-launch01/SPEC.json"
 inputs["raw/source09/REVIEW.json"]=C/"source-review-plan06-7e990999/REVIEW.json"
 inputs["raw/source09/SOURCE-MATERIALIZATION-SIZE.json"]=C/"final-source-review06-execution01/SOURCE-MATERIALIZATION-SIZE.json"
 for n in ["SPEC.json","wait-for-original-preparation-capacity.py","supervise-original-hq-debug-app.py","coordinator-template.py","INITIAL-LAUNCH-OBSERVATION.json","CONTROLLER-MATERIALIZATION-CLOSED.json","WATCHER-LAUNCHED.json","FAILED-CONTROLLER-MATERIALIZATION01.json","failed-controller-materialization01.py"]:
  inputs["raw/hq10-controller/"+n]=H/n
 assert sum(p.stat().st_size for p in inputs.values())<32*1024**2
 rows=[]
 for relative,p in sorted(inputs.items()):
  raw=p.read_bytes();original=digest(raw);compressed=relative.endswith(".log") or relative.endswith("original-full-source-result.json")
  target=DEST/(relative+".gz" if compressed else relative);target.parent.mkdir(parents=True,exist_ok=True)
  payload=gzip.compress(raw,mtime=0) if compressed else raw
  if compressed:assert gzip.decompress(payload)==raw
  target.write_bytes(payload);assert digest(p.read_bytes())==original
  rows.append({"path":target.relative_to(DEST).as_posix(),"bytes":len(payload),"sha256":digest(payload),"original_source_path":str(p),"original_bytes":len(raw),"original_sha256":original,"lossless_gzip":compressed})
 write(DEST/"FILES.json",{"schema":"otzaria.final-source09-proof-files/1","files":rows,"actual_source_phase_result":"ORIGINAL_FINAL_SOURCE_PREPARER_AND_FULL_VERIFIER_PASS","native_acceptance":False})
 binding={"published_product_source":source["source"],"prepared_checkout_sha":source["prepared_checkout_sha"],"prepared_branch":"otz/resume-native-7e990999-e4c21e0a","source_review_sha256":"d828e02a526ba24a4d65647190da0da9d0d25f62a5ca769ee4e08cc8807bbaea","original_full_source_result_sha256":source["source_result_sha256"],"prepared_manifest_sha256":source["manifest_sha256"],"accepted_product_rows":32,"new_accepted_product_rows_from_7fb":17,"ordered_original_profile_input_count":115,"new_runtime_consumed_derivation_closure":27,"compressed_original_input":{"bytes":7774478,"sha256":"e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3","installed_exclusively":True},"source_phase_started":source["started"],"source_phase_finished":source["finished"],"source_phase_lease":source["job_key"],"retained_dd_inode":29752340,"native_or_UI_or_release_or_TestFlight_accepted":False,"hq10_controllers":json.loads((H/"WATCHER-LAUNCHED.json").read_bytes()),"files_sha256":digest((DEST/"FILES.json").read_bytes())}
 write(DEST/"SOURCE-BINDINGS.json",binding)
 handoff="""# Final source09 preparation and HQ10 handoff

The genuine original source preparer and complete original source verifier passed on Mac2. Prepared application commit2bf288ebceb5a6e4e8c2e6818de964462d2ea18e is published and independently remote verified on otz/resume-native-7e990999-e4c21e0a. Its accepted product source is7e9909992589ce51a06dc3937a110fb9235f3a84.

## Source scope

The original review has32 accepted product rows, including all17 newly accepted rows since7fb. The unchanged original preparer consumes115 ordered source inputs, including the complete27-file fresh original two-provider derivation closure. The original source phase ran22:56:35–23:08:52 UTC6December2026 and closed its original lease with exit0 and no live child.

Only the original six metadata outputs were generated and committed. SOURCE-BINDINGS.json pins those identities and the complete8,881,186-byte verifier result, preserved as lossless gzip. FILES.json binds every copied original record, raw source path, original SHA256, stored SHA256 and lossless compression boundary. Empty original logs remain authentic empty payloads after decompression.

The missing7,774,478-byte compressed original Otzaria evidence was copied exclusively to the original ignored canonical input path. The three reader delivery receipts were copied byte for byte. The original audit passed all23 files and all7 exact provider/test objects. It explicitly did not claim a complete three-provider oracle or native UI acceptance.

HQ09 generated inputs, its complete failed report, original Pods and resolved package checkout were preserved with their actual inodes before source switching. Warm DerivedData inode29752340, its keep record and ancestor retention pins remain unchanged.

## Actual resource and controller handoff

Source-only admission retained256MiB plus4GiB OS and every actual peer reservation. Attribution receipts observed about94MB of new source/Git/evidence allocation during the phase; hostwide multi-GB free-space churn was not inferred to be application growth. The additional original-floor guard finished without pausing any process. Its observations and closed result are retained.

HQ10 uses the existing HQ09 supervisor, admission watcher and capacity coordinator with only the new attempt/profile names and exact prepared source/result/review bindings. The first controller materialization failed before a lease or native process because the original storage planner requires an already existing isolated workspace. The exact failed script and raw error are preserved. Corrected ordering admits only64MiB metadata staging and preserves every downstream gate.

The finite HQ10 watcher started23:12:44UTC as PID27773. Original preparation admission is5GiB remaining growth plus4GiB OS and all live peers; separate compiler admission remains10GiB plus4GiB OS and live peers. Initial capacity was insufficient, so no app preparation or compiler was launched by this handoff. Read the current owned HQ10 runtime directory for its actual state; this packet is not a terminal HQ result.

## Remaining original gates

Full app build, original hosted bootstrap and embedded observer, genuine Study22, complete native product/annotation/system acceptance, original SDK Release variants, signing, archive, upload and actual TestFlight group availability remain unaccepted. No old acceptance is relabelled to this new source. Existing authorization covers continuing the original pipeline when actual resource and product gates pass.
"""
 (DEST/"HANDOFF.md").write_text(handoff)
 git("diff","--check");git("add","--sparse","--",str(DEST.relative_to(W)))
 git("commit","-m","Preserve final source09 original preparation and HQ10 handoff evidence [skip ci]")
 head=git("rev-parse","HEAD").strip();assert git("status","--porcelain=v1","--untracked-files=all")==""
 git("push","origin","HEAD:refs/heads/"+BRANCH)
 remote=git("ls-remote","origin","refs/heads/"+BRANCH).split()[0];assert remote==head
 record.update(status="SOURCE09_AND_HQ10_HANDOFF_EVIDENCE_PUBLISHED",commit=head,branch=BRANCH,remote_verified=head,packet=str(DEST),packet_files=len(rows)+3,files_manifest_sha256=digest((DEST/"FILES.json").read_bytes()),product_source_unchanged=True,prepared_consumer_unchanged=True);rc=0
except BaseException as e:
 record.update(status="FAILED",error=type(e).__name__+": "+str(e));traceback.print_exc()
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_bytes_after=shutil.disk_usage(W).free)
 storage.atomic(lease,record);write(P/"RESULT.json",record);lock.close();print(json.dumps(record))
raise SystemExit(rc)
