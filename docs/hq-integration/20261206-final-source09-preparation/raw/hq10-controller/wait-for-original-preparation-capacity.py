from pathlib import Path
import datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,time,types,traceback
OUT=Path(__file__).resolve().parent
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
SOURCE="2bf288ebceb5a6e4e8c2e6818de964462d2ea18e"
PY="/opt/homebrew/opt/python@3.12/bin/python3.12"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(name,value):
 p=OUT/name;q=p.with_name(p.name+".tmp-"+str(os.getpid()));q.write_text(json.dumps(value,sort_keys=True,indent=2)+"\n");q.replace(p)
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(OUT),project="Maktabah / Otzaria",profile="otz-hq10-admission-watcher-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
lease=None;rc=1;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"scope":"Metadata-only finite admission watcher; no native/compiler reservation yet","source":SOURCE,"maximum_wait_seconds":1800}
try:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=storage.leases();free=shutil.disk_usage(ROOT).free
 required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 write("WATCHER-ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"peers":peers,"own_bytes":64*1024**2,"os_margin_bytes":4*1024**3})
 assert free>=required
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists();record["state"]="running";storage.atomic(lease,record);write("WATCHER-START.json",record)
 deadline=time.monotonic()+1800
 while time.monotonic()<deadline:
  peers=storage.leases();free=shutil.disk_usage(ROOT).free
  assert free>=4*1024**3+64*1024**2,"Original OS floor reached; no app launch"
  required=5*1024**3+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
  ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,command"],text=True,timeout=10)
  native=[l for l in ps.splitlines()[1:] if "/xcodebuild " in l or "/swift-frontend -frontend " in l or "/swiftc -" in l]
  # Initial app preparation is deliberately not launched over an active native
  # compiler. Original supervisor still performs its separate fresh peer check.
  observation={"at":now(),"free_bytes":free,"original_preparation_required_bytes":required,"actual_native_process_count":len(native),"native_processes":[l[:512] for l in native],"peers":peers,"state":"READY_FOR_ORIGINAL_INITIAL_ADMISSION" if free>=required and not native else "WAITING_FOR_ORIGINAL_PREPARATION_CAPACITY"}
  write("WATCHER-OBSERVATION.json",observation)
  with (OUT/"WATCHER-OBSERVATIONS.jsonl").open("a") as f:f.write(json.dumps({"at":observation["at"],"free_bytes":free,"required_bytes":required,"actual_native_process_count":len(native),"state":observation["state"]})+"\n")
  if free<required or native:time.sleep(15);continue
  assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()==SOURCE
  assert subprocess.check_output(["git","status","--porcelain=v1","--untracked-files=all"],cwd=ROOT)==b" M Vendor/HanlinSDK\n"
  assert not (ROOT/"build/hq-stage2").exists() and not (ROOT/"Pods").exists() and not (ROOT/"build/SourcePackages/checkouts/TorahInspectorKit").exists()
  assert (ROOT/"build/DerivedData").stat().st_ino==29752340
  spec=json.loads((OUT/"SPEC.json").read_bytes())
  assert spec["expectedSHA"]==SOURCE and spec["initialPreparationGrowthBytes"]==5*1024**3 and spec["compilerRemainingBytes"]==10*1024**3 and spec["marginBytes"]==4*1024**3
  assert digest(Path(spec["fullSourceResultPath"]))==spec["fullSourceResultSHA256"]
  assert digest(Path(spec["sourceReviewPath"]))==spec["sourceReview"]
  with (OUT/"supervisor.stdout.log").open("xb") as log:
   child=subprocess.Popen([PY,"-B",str(OUT/"supervise-original-hq-debug-app.py"),"--spec",str(OUT/"SPEC.json")],cwd=OUT,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  record.update(supervisor_pid=child.pid,launched_at=now());write("WATCHER-LAUNCH.json",{**record,"observation":observation})
  for attempt in range(30):
   if (OUT/"RUNNING.json").exists() or child.poll() is not None:break
   time.sleep(1)
  if (OUT/"RUNNING.json").exists():
   running=json.loads((OUT/"RUNNING.json").read_bytes());assert running["pid"]==child.pid and running["expected_sha"]==SOURCE and running.get("child_pid")
   raw=(OUT/"coordinator-template.py").read_text().replace("__SUPERVISOR_PID__",str(child.pid)).replace("__HQ_PID__",str(running["child_pid"]))
   path=OUT/"coordinate-original-compiler-capacity.py";compile(raw,str(path),"exec");assert not path.exists();path.write_text(raw)
   with (OUT/"coordinator.stdout.log").open("xb") as log:
    coord=subprocess.Popen([PY,"-B",str(path)],cwd=OUT,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
   record.update(status="ORIGINAL_HQ_AND_CAPACITY_COORDINATOR_LAUNCHED",hq_pid=running["child_pid"],coordinator_pid=coord.pid,coordinator_sha256=digest(path),original_compiler_gate_unchanged=True)
  else:
   record.update(status="ORIGINAL_SUPERVISOR_LAUNCHED_NO_COMPILER_AUTHORIZATION",supervisor_exit=child.poll())
  rc=0;break
 else:
  record.update(status="FINITE_INITIAL_ADMISSION_HOLD",no_app_process_launched=True);rc=75
except BaseException as error:
 record.update(status="NO_NEW_ADMISSION",error=type(error).__name__+": "+str(error));traceback.print_exc()
finally:
 record.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0)
 if lease:storage.atomic(lease,record)
 write("WATCHER-RESULT.json",record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
