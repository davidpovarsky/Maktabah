import sys,os,pathlib,json,subprocess,importlib.util,types,fcntl,hashlib
sys.dont_write_bytecode=True
base=pathlib.Path("/Users/m1/builds/otz-reader-study-v40-e4c21e0a");source=base/"source"
assert subprocess.check_output(["git","branch","--show-current"],cwd=source,text=True).strip()=="otz/reader-study-capabilities-e4c21e0a"
fixture=source/"Tests/HQ/study-layout/StudyTextCapabilitiesChecks.swift"
assert hashlib.sha256(fixture.read_bytes()).hexdigest()=="cdb0d763707f92f1201cb519df0adf1ad51fa6f6d0a544f37b9a1a5b79be404f"
fixture.write_text(sys.argv[1])
out=base/"capabilities01";sup=base/"capabilities-preparation01"
assert not out.exists() and not sup.exists();sup.mkdir()
(sup/"supervisor.py").write_bytes(pathlib.Path(__file__).read_bytes())
guarddir=pathlib.Path("/Users/m1/.local/share/mac-storage");sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location("mac_storage",guarddir/"mac_storage.py")
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project="Maktabah / Otzaria",profile="study-capabilities-source01",dependency_file=[]))
lock=(m.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=64*1024**2;peers=[x for x in m.leases() if x.get("workspace")!=str(base)]
free=m.free();required=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)+own+4*1024**3
admission={"at":m.utc(),"free_bytes":free,"required_bytes":required,"own_incremental_disk_bytes":own,"peers":[{"workspace":x.get("workspace"),"job_key":x.get("job_key"),"estimate_incremental_bytes":x.get("estimate_incremental_bytes")} for x in peers],"nativeExecution":False}
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
assert free>=required,"Original source-preparation admission blocked"
lease={**plan,"state":"running","pid":os.getpid(),"child_pid":None,"started":m.utc(),"estimate_incremental_bytes":own,"before_bytes":free,"command_kind":"source-preparation-no-native"}
lp=m.STATE/"leases"/(plan["job_key"]+".json");m.atomic(lp,lease);m.log(lease);rc=2
try:
 argv=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(source/"Tests/HQ/study-layout/study_text_capabilities_checks.py"),"--prepare-only","--output",str(out),"--reused-native",str(base/"native01")]
 with (sup/"stdout.log").open("w") as so,(sup/"stderr.log").open("w") as se:
  child=subprocess.Popen(argv,cwd=source,stdout=so,stderr=se);lease["child_pid"]=child.pid;m.atomic(lp,lease);rc=child.wait(timeout=60)
 result={"exit_code":rc,"finished":m.utc(),"job_key":plan["job_key"],"command":argv,"stdout":(sup/"stdout.log").read_text(),"stderr":(sup/"stderr.log").read_text(),"nativeExecution":False}
 (sup/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
finally:
 lease.update(state="finished",exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None)
 m.atomic(lp,lease);m.log(lease);(sup/"LEASE-CLOSED.json").write_text(json.dumps(lease,indent=2)+"\n");fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
