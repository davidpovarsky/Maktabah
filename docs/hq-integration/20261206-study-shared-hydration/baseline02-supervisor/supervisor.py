import sys,os,pathlib,json,subprocess,importlib.util,types,fcntl
sys.dont_write_bytecode=True
os.environ["DEVELOPER_DIR"]="/Applications/Xcode.app/Contents/Developer"
base=pathlib.Path("/Users/m1/builds/otz-reader-study-e4c21e0a");source=base/"source"
stage=sys.argv[1];baseline=sys.argv[2]=="baseline"
sup=base/(stage+"-supervisor")
assert not sup.exists(),"preserve prior supervisor"
sup.mkdir(parents=True)
(sup/"supervisor.py").write_bytes(pathlib.Path(__file__).read_bytes())
guarddir=pathlib.Path("/Users/m1/.local/share/mac-storage");sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location("mac_storage",guarddir/"mac_storage.py")
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project="Maktabah / Otzaria",profile="study-shared-hydration-"+stage,dependency_file=[]))
lock=(m.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get("workspace")!=str(base)]
free=m.free();required=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)+own+4*1024**3
admission={"at":m.utc(),"free_bytes":free,"required_bytes":required,"own_bytes":own,"peers":[{"workspace":x.get("workspace"),"job_key":x.get("job_key"),"estimate_incremental_bytes":x.get("estimate_incremental_bytes")} for x in peers]}
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
if free<required:raise RuntimeError("original fresh capacity admission blocked")
argv=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(source/"Tests/HQ/study-layout/study_shared_hydration_checks.py"),"--output",str(base/stage)]
if baseline:argv+=["--source-ref","08452d5555c32108d2fe3a38910d0d52f61931d7"]
else:argv+=["--text-regressions"]
(sup/"COMMAND.json").write_text(json.dumps({"argv":argv,"cwd":str(source),"developer_dir":os.environ["DEVELOPER_DIR"]},indent=2)+"\n")
lease={**plan,"state":"running","pid":os.getpid(),"child_pid":None,"started":m.utc(),"estimate_incremental_bytes":own,"before_bytes":free,"command_kind":"focused-swift-regression"}
lp=m.STATE/"leases"/(plan["job_key"]+".json");m.atomic(lp,lease);m.log(lease)
rc=2
try:
 with (sup/"stdout.log").open("w") as so,(sup/"stderr.log").open("w") as se:
  child=subprocess.Popen(argv,cwd=source,env=os.environ,stdout=so,stderr=se)
  lease["child_pid"]=child.pid;m.atomic(lp,lease)
  rc=child.wait(timeout=560)
 result={"exit_code":rc,"finished":m.utc(),"job_key":plan["job_key"],"stdout":(sup/"stdout.log").read_text(),"stderr":(sup/"stderr.log").read_text(),"admission":admission}
 (sup/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
finally:
 lease.update(state="finished",exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None)
 m.atomic(lp,lease);m.log(lease);fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
