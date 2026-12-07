from pathlib import Path
import os,sys,json,hashlib,runpy,subprocess,types,fcntl,shutil,datetime,signal,time,traceback
root=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer")
out=Path(__file__).parent
frozen=Path("/Users/m1/builds/otz-hq11-shared-contract-9227dcfc/build/hq12-supervisor-review02/supervise-original-hq-debug-app.py")
assert hashlib.sha256(frozen.read_bytes()).hexdigest()=="8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad"
original=runpy.run_path(str(frozen))
sys.path.insert(0,"/Users/m1/.local/share/mac-storage")
import mac_storage as storage
storage.init()
plan=storage.plan(types.SimpleNamespace(workspace=str(root),project="Maktabah / Otzaria",profile="original-sdk-release-source-admission-9227dcfc01",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/"leases"/(plan["job_key"]+".json")
assert not lease.exists()
peers=storage.leases();assert not any(x.get("workspace")==str(root) for x in peers)
own=128*1024**2;margin=4*1024**3;free=shutil.disk_usage(root).free
growth=sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
ps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,command"],text=True,timeout=15)
assert not any(str(root) in x and int(x.split(None,1)[0])!=os.getpid() for x in ps.splitlines()[1:])
if free<own+margin+growth:
 (out/"SUPERVISOR-RESULT.json").write_text(json.dumps({"status":"CAPACITY_HELD","free_bytes":free,"required_bytes":own+margin+growth,"child_started":False})+"\n")
 lock.close();raise SystemExit(75)
record={**plan,"state":"running","pid":os.getpid(),"owner":"/root/build_release","conversation_id":"conv-9227dcfc3ed74da0baa2c7a3511287d1","estimate_incremental_bytes":own,"started_at":original["now"](),"before_free_bytes":free,"known_peer_growth_bytes":growth,"peers":peers,"margin_bytes":margin,"native_compiler_executed":False,"primitive_sha256":"8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad"}
def publish():
 storage.atomic(lease,record)
 original["atomic"](out/"SUPERVISOR-RUNNING.json",record)
child=original["OwnedChild"](record,publish);signals=[]
def forward(n,frame):
 signals.append(n);child.forward(n)
previous={n:signal.signal(n,forward) for n in [signal.SIGINT,signal.SIGTERM]}
rc=1
publish()
try:
 assert not signals
 with (out/"source-admission.log").open("x") as log:
  child.launch([sys.executable,"-B",str(out/"run.py")],root,dict(os.environ,PYTHONDONTWRITEBYTECODE="1"),log)
  deadline=time.monotonic()+360
  while child.child.poll() is None:
   if signals:raise KeyboardInterrupt()
   if time.monotonic()>deadline:raise TimeoutError("Bounded original Release source admission deadline")
   time.sleep(.2)
  rc=child.child.returncode
except BaseException as e:
 record.update(error=type(e).__name__+": "+str(e),traceback=traceback.format_exc())
 rc=130 if isinstance(e,KeyboardInterrupt) else 1
finally:
 child.hold_until_closed()
 record.update(state="finished",exit_code=rc,child_pid=None,child_process_group=None,estimate_incremental_bytes=0,finished_at=original["now"](),after_free_bytes=shutil.disk_usage(root).free)
 publish();original["atomic"](out/"SUPERVISOR-RESULT.json",record)
 lock.close()
 for n,h in previous.items():signal.signal(n,h)
print(json.dumps(record),flush=True)
raise SystemExit(rc)
