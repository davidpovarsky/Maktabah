import sys,os,pathlib,json,subprocess,importlib.util,types,fcntl,hashlib
sys.dont_write_bytecode=True
base=pathlib.Path("/Users/m1/builds/otz-reader-study-v40-e4c21e0a")
old=pathlib.Path("/Users/m1/builds/otz-reader-study-graph-e4c21e0a/source")
assert not base.exists(),"Protect any prior owner/workspace"
base.mkdir()
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=old,text=True).strip()=="540c3fa4cf52f0a4b0964032f8f1c0a3dce618b8"
assert not subprocess.check_output(["git","status","--porcelain"],cwd=old,text=True).strip(),"Protect prior source edits"
guarddir=pathlib.Path("/Users/m1/.local/share/mac-storage");sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location("mac_storage",guarddir/"mac_storage.py")
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project="Maktabah / Otzaria",profile="study-v40-source-preparation",dependency_file=[]))
lock=(m.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
own=64*1024**2;peers=[x for x in m.leases() if x.get("workspace")!=str(base)]
free=m.free();required=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)+own+4*1024**3
assert free>=required, "Original capacity admission blocked even source preparation"
sup=base/"prepare-supervisor";sup.mkdir()
admission={"at":m.utc(),"free_bytes":free,"required_bytes":required,"own_bytes":own,"peers":[{"workspace":x.get("workspace"),"job_key":x.get("job_key"),"estimate_incremental_bytes":x.get("estimate_incremental_bytes")} for x in peers]}
(sup/"ADMISSION.json").write_text(json.dumps(admission,indent=2)+"\n")
(sup/"supervisor.py").write_bytes(pathlib.Path(__file__).read_bytes())
lease={**plan,"state":"running","pid":os.getpid(),"child_pid":None,"started":m.utc(),"estimate_incremental_bytes":own,"before_bytes":free,"command_kind":"source-preparation-no-native"}
lp=m.STATE/"leases"/(plan["job_key"]+".json");m.atomic(lp,lease);m.log(lease)
rc=2
try:
 source=base/"source"
 def run(a,cwd=None):
  r=subprocess.run(a,cwd=cwd,capture_output=True,text=True,timeout=40)
  assert r.returncode==0,repr(a)+r.stderr
  return r.stdout
 run(["git","clone","--shared","--no-checkout",str(old),str(source)])
 run(["git","remote","set-url","origin","https://github.com/davidpovarsky/Maktabah"],source)
 run(["git","config","remote.origin.promisor","true"],source)
 run(["git","config","remote.origin.partialclonefilter","blob:none"],source)
 run(["git","sparse-checkout","init","--cone"],source)
 run(["git","sparse-checkout","set","Source/LibraryBackend","Source/Sefaria/Domain","Tests/HQ/study-layout"],source)
 run(["git","switch","-c","otz/reader-study-v40-e4c21e0a","540c3fa4cf52f0a4b0964032f8f1c0a3dce618b8"],source)
 payload=json.loads(sys.argv[1])
 for name,content in payload.items():
  target=source/"Tests/HQ/study-layout"/name
  assert not target.exists(),"Do not replace existing fixtures"
  target.write_text(content)
 driver=source/"Tests/HQ/study-layout/study_v40_hydration_checks.py"
 import ast
 ast.parse(driver.read_text())
 command=["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B",str(driver),"--prepare-only","--output",str(base/"native01"),"--core-repository","/Users/m1/caches/managed/sources/e3550f5715301b02eaed04de/checkouts/TorahInspectorKit"]
 child=subprocess.Popen(command,cwd=source,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
 lease["child_pid"]=child.pid;m.atomic(lp,lease)
 stdout,stderr=child.communicate(timeout=90);rc=child.returncode
 (sup/"stdout.log").write_text(stdout);(sup/"stderr.log").write_text(stderr)
 result={"exit_code":rc,"finished":m.utc(),"job_key":plan["job_key"],"command":command,"stdout":stdout,"stderr":stderr,"source":str(source),"head":run(["git","rev-parse","HEAD"],source).strip(),"status":run(["git","status","--short"],source)}
 (sup/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n");print(json.dumps(result))
finally:
 lease.update(state="finished",exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0,child_pid=None)
 m.atomic(lp,lease);m.log(lease);fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
