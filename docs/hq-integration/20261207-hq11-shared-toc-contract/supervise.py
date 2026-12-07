import pathlib,json,datetime,subprocess,sys,fcntl,types,shutil,os,hashlib,signal,time
root=pathlib.Path(__file__).resolve().parents[2];out=pathlib.Path(__file__).resolve().parent
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(root),project="Maktabah / Otzaria",profile="hq11-shared-toc-contract03-9227dcfc",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lp=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lp.exists()
foreign=[v for v in storage.leases() if v.get("workspace")!=str(root)]
growth=sum(max(0,int(v.get("estimate_incremental_bytes",0))) for v in foreign)
own=536870912;margin=4294967296;free=shutil.disk_usage(root).free
rec={**plan,"owner":"/root/build_release","conversation_id":"conv-9227dcfc3ed74da0baa2c7a3511287d1","pid":os.getpid(),"started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"estimate_incremental_bytes":own,"margin_bytes":margin,"foreign_growth":growth,"initial_free_bytes":free,"state":"preparing","scope":"bounded original-model typing and contract check"}
if free<own+margin+growth:
 rec.update(state="held",reason="MEASURED_PHASE_CAPACITY");storage.atomic(out/"SUPERVISOR-RESULT.json",rec);raise SystemExit(75)
cmd=["/opt/homebrew/opt/python@3.12/bin/python3.12",str(out/"run.py")]
rec.update(state="running",argv=cmd);storage.atomic(lp,rec)
rc=125;child=None
try:
 with (out/"stdout.log").open("xb") as log:
  child=subprocess.Popen(cmd,cwd=root,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  rec.update(child_pid=child.pid);storage.atomic(lp,rec)
  try:rc=child.wait(timeout=240)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGTERM)
   try:child.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
   raise
finally:
 rec.update(state="finished",finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_bytes_after=shutil.disk_usage(root).free)
 storage.atomic(lp,rec);storage.atomic(out/"SUPERVISOR-RESULT.json",rec);lock.close()
print(json.dumps(rec),flush=True)
print((out/"stdout.log").read_text()[-10000:],flush=True)
raise SystemExit(rc)
