from pathlib import Path
import datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,types,traceback
PY="/opt/homebrew/opt/python@3.12/bin/python3.12"
if not sys.executable.startswith("/opt/homebrew/"):os.execv(PY,[PY,"-B",__file__])
C=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01")
W=Path("/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source")
D=W/"docs/hq-integration/20261206-final-source09-preparation";O=C/"final-source09-publication02"
R=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(b):return hashlib.sha256(b).hexdigest()
def write(p,v):p.write_text(json.dumps(v,sort_keys=True,indent=2)+"\n")
def git(*args):
 p=subprocess.run(["git",*args],cwd=W,capture_output=True,text=True,timeout=180)
 with (O/"git-commands.jsonl").open("a") as f:f.write(json.dumps({"argv":args,"exit":p.returncode,"stdout":p.stdout,"stderr":p.stderr})+"\n")
 assert p.returncode==0,str(args);return p.stdout
assert not O.exists()
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=W,text=True).strip()=="ebe765e22ff4acd998313adca104a3ef7cf4cd59"
assert subprocess.check_output(["git","status","--porcelain=v1","--untracked-files=all"],cwd=W)==b""
state=json.loads((C/"source09-managed-sdk-state01.json").read_bytes())
original=C/"warm-source-preparation09/original-full-source-result.json"
assert sha(original.read_bytes())==state["original_complete_verifier_result_sha256"]
v=json.loads(original.read_bytes())["reviewed_vendor_source"]["original_hanlin_application"]
expected={**v["profileQualification"]["generatedSHA256"],**v["nativeManagedSourceSHA256"]}
assert set(state["modified_files"])=={"Package.swift","docs/agent-sdk/unified-package-manifest.json","Packages/HanlinExpoRuntime/Sources/ExpoWidgets/Resources/ExpoWidgets.bundle/original-runtime-receipt.json"}
for n,row in state["modified_files"].items():assert expected[n]==row["materialized_sha256"]==sha((R/"Vendor/HanlinSDK"/n).read_bytes())
assert state["app_status"]==" M Vendor/HanlinSDK\n" and state["materialized_sdk_head"]=="50b69740252c519d46a46ec0e766b17cf25c8064"
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project="Maktabah / Otzaria",profile="otz-final-source09-managed-sdk-evidence-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
peers=storage.leases();free=shutil.disk_usage(W).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
assert free>=required
O.mkdir();record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"running","started":now(),"estimate_incremental_bytes":64*1024**2,"scope":"Docs-only exact managed SDK state binding; no new verifier/native acceptance or consumer change"}
storage.atomic(lease,record);write(O/"ADMISSION.json",{"free_bytes":free,"required_bytes":required,"peers":peers})
rc=1
try:
 d=D/"raw/managed-sdk";d.mkdir()
 raw=(C/"source09-managed-sdk-state01.json").read_bytes();(d/"STATE01.json").write_bytes(raw)
 binding={"at":now(),"source_state_sha256":sha(raw),"original_complete_verifier_result_sha256":sha(original.read_bytes()),"original_source_verifier_scope":"ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY","application_head":state["application_head"],"application_status":state["app_status"],"tracked_gitlink_equals_materialized_sdk_head":True,"sdk_revision":state["materialized_sdk_head"],"tracked_modified_files":state["modified_files"],"untracked_entries":[],"original_generator_expected_sha256":{n:expected[n] for n in state["modified_files"]},"original_generator_profile_status":v["profileQualification"]["status"],"original_generator_receipt_sha256":v["profileQualification"]["receiptSHA256"],"original_installation_sha256":v["originalInstallationSHA256"],"original_native_installation_sha256":v["originalNativeInstallationSHA256"],"all_three_materialized_bytes_match_existing_verifier_receipt":True,"new_native_acceptance":False,"new_application_admission":False,"consumer_claimed_clean":False}
 write(d/"ORIGINAL-MATERIALIZATION-BINDING.json",binding)
 note="""# Intended managed SDK state

The prepared consumer is deliberately not described as clean. Its application porcelain is exactly one modified submodule entry for Vendor/HanlinSDK.

Both the application's tracked gitlink and the actual submodule HEAD equal50b69740252c519d46a46ec0e766b17cf25c8064. There is no revision divergence and no untracked submodule entry. Exactly three tracked files have original managed materialization differences: Package.swift, docs/agent-sdk/unified-package-manifest.json, and the ExpoWidgets original-runtime-receipt.json.

Every changed byte identity matches the already completed original source verifier result5fa7927f: the first two equal profileQualification.generatedSHA256 from QUALIFIED_ORIGINAL_GENERATOR; the runtime receipt equals nativeManagedSourceSHA256. STATE01 retains both Git-tracked and materialized hashes and exact porcelain. ORIGINAL-MATERIALIZATION-BINDING records the explicit equality and original installation receipts.

This is physical installation/source inventory evidence only. The original result still reports native_qualified=false, nativeAcceptance=false, originalAppAdmission=false and PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE. No submodule source was reset, committed, cleaned or altered during this observation.
"""
 (D/"MANAGED-SDK-STATE.md").write_text(note)
 p=D/"FILES.json";index=json.loads(p.read_bytes())
 for f in [d/"STATE01.json",d/"ORIGINAL-MATERIALIZATION-BINDING.json",D/"MANAGED-SDK-STATE.md"]:
  raw=f.read_bytes();index["files"].append({"path":f.relative_to(D).as_posix(),"bytes":len(raw),"sha256":sha(raw),"original_source_path":str(C/"source09-managed-sdk-state01.json") if f.name=="STATE01.json" else str(f),"original_bytes":len(raw),"original_sha256":sha(raw),"lossless_gzip":False})
 write(p,index);b=D/"SOURCE-BINDINGS.json";x=json.loads(b.read_bytes());x.update(files_sha256=sha(p.read_bytes()),managed_sdk_state="EXACT_ORIGINAL_MATERIALIZATION_WITH_THREE_TRACKED_DIFFERENCES",consumer_claimed_clean=False);write(b,x)
 git("diff","--check");git("add","--sparse","--",str(D.relative_to(W)));git("commit","-m","Bind intended managed SDK differences to exact original source receipt [skip ci]")
 head=git("rev-parse","HEAD").strip();assert git("status","--porcelain=v1","--untracked-files=all")==""
 git("push","origin","HEAD:refs/heads/otz/final-source09-proof-e4c21e0a")
 assert git("ls-remote","origin","refs/heads/otz/final-source09-proof-e4c21e0a").split()[0]==head
 record.update(status="MANAGED_SDK_ORIGINAL_STATE_EVIDENCE_PUBLISHED",commit=head,branch="otz/final-source09-proof-e4c21e0a",files_sha256=sha((D/"FILES.json").read_bytes()),original_state_sha256=sha((d/"STATE01.json").read_bytes()),binding_sha256=sha((d/"ORIGINAL-MATERIALIZATION-BINDING.json").read_bytes()),consumer_unchanged=True);rc=0
except BaseException as e:record.update(status="FAILED",error=type(e).__name__+": "+str(e));traceback.print_exc()
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0)
 storage.atomic(lease,record);write(O/"RESULT.json",record);lock.close();print(json.dumps(record))
raise SystemExit(rc)
