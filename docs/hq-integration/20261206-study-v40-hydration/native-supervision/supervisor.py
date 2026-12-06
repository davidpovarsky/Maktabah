import sys,os,pathlib,json,subprocess,importlib.util,types,fcntl
sys.dont_write_bytecode=True
os.environ["DEVELOPER_DIR"]="/Applications/Xcode.app/Contents/Developer"
base=pathlib.Path("/Users/m1/builds/otz-reader-study-v40-e4c21e0a");source=base/"source"
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=source,text=True).strip()=="8d91c5d2b845edac803b47b07ef71467532d6338"
assert not subprocess.check_output(["git","status","--porcelain"],cwd=source,text=True).strip()
assert (base/"native01/PREPARATION.json").is_file() and not (base/"native01/RESULT.json").exists()
sup=base/"native01-authorized-supervisor";assert not sup.exists();sup.mkdir()
(sup/"supervisor.py").write_bytes(pathlib.Path(__file__).read_bytes())
guarddir=pathlib.Path("/Users/m1/.local/share/mac-storage");sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location("mac_storage",guarddir/"mac_storage.py")
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project="Maktabah / Otzaria",profile="study-v40-native01-authorized",dependency_file=[]))
lock=(m.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get("workspace")!=str(base)]
free=m.free();required=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)+own+4*1024**3
processes=subprocess.check_output(["ps","-axo","pid,ppid,comm"],text=True)
compiler_processes=[x for x in processes.splitlines() if any(n in x.split()[-1].lower() for n in ["swift-frontend","swiftc","clang"]) and "SourceKit" not in x]
admission={"at":m.utc(),"free_bytes":free,"required_bytes":required,"own_incremental_disk_bytes":own,"peers":[{"workspace":x.get("workspace"),"job_key":x.get("job_key"),"estimate_incremental_bytes":x.get("estimate_incremental_bytes")} for x in peers],"ram_bytes":int(subprocess.check_output(["sysctl","-n","hw.memsize"],text=True)),"vm_stat":subprocess.check_output(["vm_stat"],text=True),"native_compiler_processes_before":compiler_processes}
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
if free<required:raise RuntimeError("Original fresh capacity admission blocked")
app_builds=[]
for line in processes.splitlines():
 if line.split()[-1].endswith("/xcodebuild"):
  pid=line.split()[0]
  command=subprocess.check_output(["ps","-p",pid,"-o","command="],text=True).lower()
  if any(marker in command for marker in ["maktabah","otzaria","/otz-"]):
   app_builds.append({"pid":int(pid),"actual_app_xcodebuild":True})
admission["actual_app_builds_before"]=app_builds
if app_builds:raise RuntimeError("Actual app xcodebuild phase has started; preserve admission")
import re
vm=admission["vm_stat"];page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
ram_reclaimable=sum(int(re.search(r"^Pages "+name+r":\s+(\d+)\.",vm,re.M).group(1)) for name in ["free","inactive","speculative"])*page
admission["estimated_reclaimable_ram_bytes"]=ram_reclaimable
admission["required_reclaimable_ram_bytes"]=1024**3
admission["foreign_xcodebuild_hosts"]=[x for x in processes.splitlines() if x.split()[-1].endswith("/xcodebuild")]
admission["owner_window"]="build_release reconfirmed no app compiler; foreign Notebook UI test and original peer lease retained"
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
if ram_reclaimable<1024**3:raise RuntimeError("Fresh bounded component RAM headroom unavailable")
argv=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(source/"Tests/HQ/study-layout/study_v40_hydration_checks.py"),"--output",str(base/"native01"),"--database","/Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db"]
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
 m.atomic(lp,lease);m.log(lease);fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
