from pathlib import Path
import datetime,fcntl,hashlib,json,os,shlex,shutil,signal,subprocess,sys,types,traceback
PY="/opt/homebrew/opt/python@3.12/bin/python3.12"
if not sys.executable.startswith("/opt/homebrew/"):os.execv(PY,[PY,"-B",__file__])
BASE=Path("/Users/m1/builds/otz-integration-release-82e3b3e5")
OLD=BASE/"asc-baseline-e4c21e0a-04";OUT=BASE/"asc-baseline-e4c21e0a-05"
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,v):(OUT/n).write_text(json.dumps(v,sort_keys=True,indent=2)+"\n")
source="2bf288ebceb5a6e4e8c2e6818de964462d2ea18e"
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()==source
assert sha(ROOT/"Scripts/CI/wait-for-testflight-build.py")=="8f2e997aaa0246ef3ab379d422dc58c25a986c084914ba17e328772cd581c4b2"
oldraw=(OLD/"run-original-asc-baseline.py").read_text();assert oldraw.count("04ec272b5d80e7edd294b232560a0532311feaaf")==1
raw=oldraw.replace("04ec272b5d80e7edd294b232560a0532311feaaf",source)
compile(raw,str(OUT/"run-original-asc-baseline.py"),"exec")
assert (OLD/"asc-venv/bin/python").is_file() and json.loads((OLD/"SUPERVISOR-RESULT.json").read_bytes())["exit_code"]==0
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
peers=storage.leases();free=shutil.disk_usage(BASE).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
assert free>=required and not OUT.exists()
OUT.mkdir()
plan=storage.plan(types.SimpleNamespace(workspace=str(OUT),project="Maktabah / Otzaria",profile="otz-asc-readonly-baseline-e4c21e0a-05",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"running","started":now(),"estimate_incremental_bytes":64*1024**2,"source":source,"read_only_ASC":True,"dependency_reused_without_installation":str(OLD/"asc-venv"),"maximum_child_seconds":240}
save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"own_bytes":64*1024**2,"peers":peers})
storage.atomic(lease,record);child=None;code=1
try:
 (OUT/"run-original-asc-baseline.py").write_text(raw)
 save("SOURCE.json",{"application_head":source,"original_verifier_sha256":sha(ROOT/"Scripts/CI/wait-for-testflight-build.py"),"prior_observer_sha256":sha(OLD/"run-original-asc-baseline.py"),"observer_sha256":sha(OUT/"run-original-asc-baseline.py"),"only_observer_change":"Expected application commit04ec to current2bf; original authentication, GET recording and strict11301/group validation unchanged","prior_dependency_manifest_sha256":sha(OLD/"tooling-requirements.txt"),"ASC_write_requests":0})
 cmd="\n".join(["set +x","source /Users/m1/.config/apple-signing/env.sh","exec "+shlex.quote(str(OLD/"asc-venv/bin/python"))+" -B "+shlex.quote(str(OUT/"run-original-asc-baseline.py"))])
 with (OUT/"stdout.log").open("xb") as log:
  child=subprocess.Popen(["/bin/bash","--noprofile","--norc","-c",cmd],cwd=OUT,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"},stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  record["child_pid"]=child.pid;storage.atomic(lease,record)
  try:code=child.wait(timeout=240)
  except BaseException:
   if child.poll() is None:
    os.killpg(child.pid,signal.SIGTERM)
    try:child.wait(timeout=10)
    except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
   raise
 assert code==0,"Original GET-only verifier failed; preserve exact responses"
 record.update(status="ORIGINAL_GET_ONLY_CURRENT11301_GROUP_BASELINE_PASS",result_sha256=sha(OUT/"RESULT.json"),verifier_result_sha256=sha(OUT/"ORIGINAL-VERIFIER-RESULT.json"),response_index_sha256=sha(OUT/"GET-INDEX.json"))
except BaseException as e:record.update(status="FAILED",error=type(e).__name__+": "+str(e));traceback.print_exc()
finally:
 alive=child is not None and child.poll() is None
 record.update(state="running" if alive else "finished",finished=None if alive else now(),exit_code=code,child_still_alive=alive,estimate_incremental_bytes=64*1024**2 if alive else 0,child_pid=child.pid if alive else None)
 storage.atomic(lease,record);save("SUPERVISOR-RESULT.json",record);lock.close();print(json.dumps(record))
raise SystemExit(code)
