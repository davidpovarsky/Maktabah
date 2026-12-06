from pathlib import Path
import datetime,hashlib,json,os,shutil,signal,subprocess,sys,time,traceback
OUT=Path(__file__).resolve().parent
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
SOURCE_SUPERVISOR=OUT.parent/"warm-source-preparation09.py"
OWNER=1032
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(name,value):
 p=OUT/name;q=p.with_name(p.name+".tmp-"+str(os.getpid()));q.write_text(json.dumps(value,sort_keys=True,indent=2)+"\n");q.replace(p)
def rows():
 raw=subprocess.check_output(["/bin/ps","-axo","pid,ppid,pgid,stat"],text=True,timeout=15)
 out={}
 for line in raw.splitlines()[1:]:
  f=line.split()
  if len(f)==4:out[int(f[0])]={"pid":int(f[0]),"ppid":int(f[1]),"pgid":int(f[2]),"stat":f[3]}
 return out
start={"at":now(),"guard_pid":os.getpid(),"source_supervisor_pid":OWNER,"source_supervisor_path":str(SOURCE_SUPERVISOR),"source_supervisor_sha256":hashlib.sha256(SOURCE_SUPERVISOR.read_bytes()).hexdigest(),"original_os_floor_bytes":4*1024**3,"source_phase_estimate_bytes":256*1024**2,"scope":"Read-only live original floor observation; pause only the verified owned process group if breached, preserving lease, source, partial logs and custody","maximum_observation_seconds":1800}
write("RESOURCE-GUARD-START.json",start)
try:
 deadline=time.monotonic()+1800
 while time.monotonic()<deadline:
  leases=storage.leases();own=[x for x in leases if x.get("pid")==OWNER]
  if not own or (OUT/"RESULT.json").exists():
   write("RESOURCE-GUARD-RESULT.json",{**start,"finished":now(),"status":"ORIGINAL_SOURCE_PHASE_CLOSED_NO_PAUSE"});break
  assert len(own)==1 and own[0]["workspace"]==str(ROOT) and own[0]["estimate_incremental_bytes"]==256*1024**2
  free=shutil.disk_usage(ROOT).free
  required=4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in leases)
  observation={"at":now(),"free_bytes":free,"required_original_floor_bytes":required,"own_pid":OWNER,"own_child_pid":own[0].get("child_pid"),"own_phase":own[0].get("phase"),"peer_estimates":[{k:x.get(k) for k in ["job_key","pid","child_pid","workspace","estimate_incremental_bytes"]} for x in leases],"status":"ORIGINAL_FLOOR_AVAILABLE" if free>=required else "ORIGINAL_FLOOR_BREACHED"}
  write("RESOURCE-GUARD-OBSERVATION.json",observation)
  with (OUT/"RESOURCE-GUARD-OBSERVATIONS.jsonl").open("a") as f:f.write(json.dumps(observation,sort_keys=True)+"\n")
  if free<required:
   actual=rows();assert OWNER in actual and actual[OWNER]["pgid"]==OWNER and os.getpgrp()!=OWNER
   cmd=subprocess.check_output(["/bin/ps","-p",str(OWNER),"-o","command="],text=True,timeout=10)
   assert str(SOURCE_SUPERVISOR) in cmd
   descendants={OWNER}
   for _ in range(20):
    new={p for p,v in actual.items() if v["ppid"] in descendants}
    if new.issubset(descendants):break
    descendants|=new
   group=[v for v in actual.values() if v["pgid"]==OWNER]
   assert group and all(x["pid"] in descendants for x in group),"Unrelated process in owned group; no signal"
   os.killpg(OWNER,signal.SIGSTOP)
   pause={**start,**observation,"paused_at":now(),"status":"OWNED_SOURCE09_GROUP_SUSPENDED_FOR_ORIGINAL_FLOOR","paused_pgid":OWNER,"paused_processes":group,"owner_command":cmd.strip(),"lease_kept_running":True,"child_identity_preserved":True,"files_or_gates_changed":False}
   write("RESOURCE-PAUSE01.json",pause)
   lp=storage.STATE/"leases"/(own[0]["job_key"]+".json")
   current=json.loads(lp.read_bytes());assert current["pid"]==OWNER
   current["resource_pause"]={"at":pause["paused_at"],"free_bytes":free,"required_bytes":required,"paused_pgid":OWNER,"receipt":str(OUT/"RESOURCE-PAUSE01.json")}
   storage.atomic(lp,current)
   write("RESOURCE-GUARD-RESULT.json",pause);break
  time.sleep(5)
 else:write("RESOURCE-GUARD-RESULT.json",{**start,"finished":now(),"status":"FINITE_GUARD_DEADLINE_NO_NEW_PHASE_ADMITTED"})
except BaseException as e:
 write("RESOURCE-GUARD-RESULT.json",{**start,"finished":now(),"status":"OBSERVATION_ERROR_NO_FOREIGN_ACTION","error":type(e).__name__+": "+str(e)});traceback.print_exc();raise
