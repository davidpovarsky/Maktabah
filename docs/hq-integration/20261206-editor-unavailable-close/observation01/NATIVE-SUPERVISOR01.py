import pathlib,json,subprocess,os,hashlib,datetime,importlib.util,fcntl,signal,types,sys,re
root=pathlib.Path("/Users/m1/builds/otz-editor-unavailable-observation01-e4c21e0a")
repo=root/"source";ev=root/"evidence";out=ev/"native-attempt01"
assert not out.exists(),"Preserve previous native result"
source="e3376a4ebd1b7bcf5136145ff2307e6727d5a40b"
tool=pathlib.Path("/Users/m1/.local/share/mac-storage/mac_storage.py")
expectedTool="612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9"
assert hashlib.sha256(tool.read_bytes()).hexdigest()==expectedTool
sys.dont_write_bytecode=True
sys.path.insert(0,str(tool.parent))
spec=importlib.util.spec_from_file_location("otz_existing_mac_storage",tool)
storage=importlib.util.module_from_spec(spec);sys.modules[spec.name]=storage;spec.loader.exec_module(storage)
storage.init()
driver=repo/"Tests/HQ/unified-editors/unavailable-close/observation-inputs-01/run.py"
args=types.SimpleNamespace(workspace=str(repo),project="Maktabah / Otzaria",
 profile="original-editor-unavailable-observation-e4c21e0a-01",dependency_file=[str(driver)])
plan=storage.plan(args)
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a")
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
before=storage.free()
peers=[x for x in storage.leases() if x.get("workspace")!=str(repo)]
need=536870912;margin=4294967296
required=need+margin+sum(max(0,int(x.get("estimate_incremental_bytes") or 0)) for x in peers)
admission={"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"before_bytes":before,
 "incremental_bytes":need,"os_margin_bytes":margin,"required_with_live_peers":required,
 "peers":[{k:x.get(k) for k in ["workspace","project","pid","child_pid","profile","estimate_incremental_bytes"]} for x in peers],
 "load":os.getloadavg(),"source":source,"actual_host":os.uname().nodename,
 "original_storage_module_sha256":expectedTool,
 "route":"Original plan/lock/lease/audit functions for Swift component; unchanged module"}
vm=subprocess.check_output(["/usr/bin/vm_stat"],text=True,timeout=10)
pressure=subprocess.check_output(["/usr/bin/memory_pressure","-Q"],text=True,timeout=10)
admission["vm_stat"]=vm;admission["memory_pressure"]=pressure
page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
fields={k:int(v) for k,v in re.findall(r"^(Pages [^:]+):\s+(\d+)\.",vm,re.M)}
reclaimable=page*sum(fields.get(k,0) for k in ["Pages free","Pages inactive","Pages speculative"])
admission["observed_free_inactive_speculative_bytes"]=reclaimable
admission["component_ram_forecast_bytes"]=1073741824
ps=subprocess.run(["/bin/ps","-axo","pid=,ppid=,pcpu=,rss=,comm="],capture_output=True,text=True,timeout=10)
admission["process_inventory_exit"]=ps.returncode
admission["process_inventory_stderr"]=ps.stderr
assert ps.returncode==0,"Cannot establish actual compiler ownership from ps"
rows=[]
for line in ps.stdout.splitlines():
 parts=line.split(None,4)
 assert len(parts)==5 and parts[0].isdigit() and parts[1].isdigit(),line
 rows.append({"pid":int(parts[0]),"ppid":int(parts[1]),"pcpu":parts[2],"rssKiB":int(parts[3]),"comm":parts[4]})
compilers={"swift-frontend","swiftc","clang","clang++","ld","ld-classic"}
admission["actual_native_processes"]=[r for r in rows if pathlib.Path(r["comm"]).name in compilers|{"xcodebuild"}]
admission["active_compilers"]=[r for r in rows if pathlib.Path(r["comm"]).name in compilers]
(ev/"ADMISSION01.json").write_text(json.dumps(admission,indent=2)+"\n")
reasons=[]
if admission["active_compilers"]:reasons.append("Observed active native compiler; preserve foreign process")
if reclaimable<1073741824:reasons.append("RAM forecast does not fit")
if before<required:reasons.append("Disk/OS/live-peer forecast does not fit")
if reasons:
 result={"status":"HELD","source":source,"reasons":reasons,"admission":str(ev/"ADMISSION01.json"),"nativeExecuted":False}
 (ev/"NATIVE-CONTROLLER01.json").write_text(json.dumps(result,indent=2)+"\n")
 print(json.dumps(result));lock.close();raise SystemExit(75)
inputs=driver.parent
assert hashlib.sha256((inputs/"INPUTS.json").read_bytes()).hexdigest()=="068f1ac69417969883e5b89268170df9d1130fd2ee0ae750b972fc093a967e6b"
head=subprocess.check_output(["git","-C",str(repo),"rev-parse","HEAD"],text=True,timeout=20).strip()
assert head==source
assert not subprocess.check_output(["git","-C",str(repo),"status","--porcelain","--untracked-files=all"],text=True,timeout=20)
packet=json.loads((inputs/"INPUTS.json").read_text())
for f in packet["sourceBindings"]:
 if f.get("variant")=="candidate":
  assert hashlib.sha256((repo/f["path"]).read_bytes()).hexdigest()==f["originalSHA256"]
rec={**plan,"state":"running","pid":os.getpid(),"started":storage.utc(),"estimate_incremental_bytes":need,
 "before_bytes":before,"ephemeral":False,"owner":"/root/core_search","source":source,
 "kind":"original-retained-editor-observation-only-component","component_scratch":str(out/"module-cache")}
lease=storage.STATE/"leases"/(plan["job_key"]+".json");storage.atomic(lease,rec)
command=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(driver),"--inputs",str(inputs),"--output",str(out)]
(ev/"NATIVE-COMMAND01.json").write_text(json.dumps(command,indent=2)+"\n")
child=None;rc=125
try:
 with (ev/"native-controller01.stdout").open("w") as so,(ev/"native-controller01.stderr").open("w") as se:
  child=subprocess.Popen(command,cwd=repo,stdout=so,stderr=se,start_new_session=True,
    env={**os.environ,"DEVELOPER_DIR":"/Applications/Xcode_27.2.app/Contents/Developer"})
  rec["child_pid"]=child.pid;storage.atomic(lease,rec)
  (ev/"ADMITTED01.json").write_text(json.dumps({"source":source,"ownerPID":os.getpid(),"childPID":child.pid,"lease":str(lease),"started":rec["started"],"admission":str(ev/"ADMISSION01.json")},indent=2)+"\n")
  def forward(sig,frame):
   if child.poll() is None:os.killpg(child.pid,sig)
  for sig in [signal.SIGTERM,signal.SIGINT,signal.SIGHUP]:signal.signal(sig,forward)
  try:rc=child.wait(timeout=900)
  except subprocess.TimeoutExpired:
   os.killpg(child.pid,signal.SIGTERM)
   try:child.wait(timeout=15)
   except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
   rc=124
finally:
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGTERM)
  try:child.wait(timeout=15)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=10)
 rec.update(state="finished",finished=storage.utc(),exit_code=rc,after_bytes=storage.free(),estimate_incremental_bytes=0,child_pid=None)
 storage.atomic(lease,rec);storage.log({"action":"original-swift-component-finished",**rec});lock.close()
 result={"source":source,"returncode":rc,"lease":str(lease),"actual_host":os.uname().nodename,
 "owner_pid":os.getpid(),"result_path":str(out/"RESULT.json"),"finished":storage.utc()}
 if (out/"RESULT.json").exists():
  j=json.loads((out/"RESULT.json").read_text())
  result.update({k:j.get(k) for k in ["status","PASS","FAIL","assertions","SKIP","NOT_RUN","elapsedSeconds","inputFilesUnchanged"]})
  result["variants"]={k:{a:b for a,b in v.items() if a!="cases"} for k,v in j.get("variants",{}).items()}
  result["result_sha256"]=hashlib.sha256((out/"RESULT.json").read_bytes()).hexdigest()
 (ev/"NATIVE-CONTROLLER01.json").write_text(json.dumps(result,indent=2)+"\n")
 print(json.dumps(result))
raise SystemExit(rc)
