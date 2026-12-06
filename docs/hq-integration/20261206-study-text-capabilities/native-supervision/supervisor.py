import sys,os,pathlib,json,subprocess,importlib.util,types,fcntl,hashlib,re
sys.dont_write_bytecode=True
os.environ["DEVELOPER_DIR"]="/Applications/Xcode.app/Contents/Developer"
base=pathlib.Path("/Users/m1/builds/otz-reader-study-v40-e4c21e0a");source=base/"source";out=base/"capabilities01"
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,text=True).strip()=="e8d2d2e4e9f34ba407125e6626b6d7ed7ef643e0"
assert not subprocess.check_output(["git","status","--porcelain"],cwd=source,text=True).strip()
assert hashlib.sha256((out/"PREPARATION.json").read_bytes()).hexdigest()=="73ce42e9deafd2b66c6c7dfdb760d4d00ac50fd32e2fef5fb5e28787724bc8f1"
assert not (out/"RESULT.json").exists()
sup=base/"capabilities-native-supervisor01";assert not sup.exists();sup.mkdir()
(sup/"supervisor.py").write_bytes(pathlib.Path(__file__).read_bytes())
guarddir=pathlib.Path("/Users/m1/.local/share/mac-storage");sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location("mac_storage",guarddir/"mac_storage.py")
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project="Maktabah / Otzaria",profile="study-capabilities-native01",dependency_file=[]))
lock=(m.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get("workspace")!=str(base)]
free=m.free();required=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)+own+4*1024**3
processes=subprocess.check_output(["ps","-axo","pid,ppid,comm"],text=True)
vm=subprocess.check_output(["vm_stat"],text=True);page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
reclaimable=sum(int(re.search(r"^Pages "+n+r":\s+(\d+)\.",vm,re.M).group(1)) for n in ["free","inactive","speculative"])*page
app_builds=[]
for line in processes.splitlines():
 if line.split()[-1].endswith("/xcodebuild"):
  pid=line.split()[0]
  command=subprocess.check_output(["ps","-p",pid,"-o","command="],text=True).lower()
  if any(marker in command for marker in ["maktabah","otzaria","/otz-"]):app_builds.append({"pid":int(pid),"actual_app_xcodebuild":True})
admission={"at":m.utc(),"free_bytes":free,"required_bytes":required,"own_incremental_disk_bytes":own,
 "peer_incremental_bytes":sum(int(x.get("estimate_incremental_bytes",0)) for x in peers),
 "peers":[{"workspace":x.get("workspace"),"job_key":x.get("job_key"),"estimate_incremental_bytes":x.get("estimate_incremental_bytes")} for x in peers],
 "vm_stat":vm,"reclaimable_ram_bytes":reclaimable,"required_reclaimable_ram_bytes":1024**3,
 "swap":subprocess.check_output(["sysctl","vm.swapusage"],text=True).strip(),
 "actual_app_builds":app_builds,
 "native_compilers_before":[x for x in processes.splitlines() if any(n in x.split()[-1].lower() for n in ["swift-frontend","swiftc","clang"])],
 "owner_window":"build_release confirmed actual HQ phase CLOSED16:54:39UTC; root confirms no Mac2 native/metadata lease; future app restart requires owner coordination and fresh original10Gi+4Gi admission"}
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
if free<required:raise RuntimeError("Original fresh peer/disk/margin admission blocked")
if reclaimable<1024**3:raise RuntimeError("Actual bounded component RAM headroom unavailable")
if app_builds:raise RuntimeError("App has restarted since owner window; coordinate before taking its native window")
argv=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(source/"Tests/HQ/study-layout/study_text_capabilities_checks.py"),
 "--output",str(out),"--database","/Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db"]
(sup/"COMMAND.json").write_text(json.dumps({"argv":argv,"cwd":str(source),"developer_dir":os.environ["DEVELOPER_DIR"]},indent=2)+"\n")
lease={**plan,"state":"running","pid":os.getpid(),"child_pid":None,"started":m.utc(),"estimate_incremental_bytes":own,"before_bytes":free,"command_kind":"focused-swift-regression"}
lp=m.STATE/"leases"/(plan["job_key"]+".json");m.atomic(lp,lease);m.log(lease)
rc=2;child=None
try:
 with (sup/"stdout.log").open("w") as so,(sup/"stderr.log").open("w") as se:
  child=subprocess.Popen(argv,cwd=source,env=os.environ,stdout=so,stderr=se)
  lease["child_pid"]=child.pid;m.atomic(lp,lease)
  try:rc=child.wait(timeout=720)
  except subprocess.TimeoutExpired:
   child.terminate()
   try:child.wait(timeout=10)
   except subprocess.TimeoutExpired:child.kill();child.wait(timeout=10)
   raise
 result={"exit_code":rc,"finished":m.utc(),"job_key":plan["job_key"],"stdout":(sup/"stdout.log").read_text(),"stderr":(sup/"stderr.log").read_text(),"admission":admission}
 (sup/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
finally:
 lease.update(state="finished",exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None)
 m.atomic(lp,lease);m.log(lease);(sup/"LEASE-CLOSED.json").write_text(json.dumps(lease,indent=2)+"\n")
 fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
