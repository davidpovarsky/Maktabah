from pathlib import Path
import datetime,fcntl,hashlib,json,os,shutil,subprocess,sys,types
ROOT=Path("/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source")
OUT=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/expo-target-controls02")
OUT.mkdir(exist_ok=False)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+"\n")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(ROOT),project="Maktabah / Otzaria",profile="otz-expo-target-controls02-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=None;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"native_acceptance":False};rc=1
try:
 peers=storage.leases();free=shutil.disk_usage(ROOT).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 save("ADMISSION.json",{"at":now(),"free":free,"required":required,"peers":peers,"source":subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT).decode().strip()})
 assert free>=required and not any(x.get("workspace")==str(ROOT) for x in peers)
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
 record["state"]="running";storage.atomic(lease,record)
 files=["Scripts/CI/original_expo_provider_generation.py","Scripts/CI/hq-stage2-focused-apple.py","Scripts/CI/prepared_native_host_source.py","Scripts/CI/test_original_expo_provider_generation.py","Scripts/CI/fixtures/original-expo-provider-generation.json","Scripts/CI/test-prepared-native-host-source.py"]
 save("INPUTS.json",{p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in files})
 results=[]
 for label,name in [("target-controls","Scripts/CI/test_original_expo_provider_generation.py"),("prepared-integration","Scripts/CI/test-prepared-native-host-source.py")]:
  cmd=["/opt/homebrew/opt/python@3.12/bin/python3.12","-B",name];save(label+"-COMMAND.json",{"argv":cmd,"cwd":str(ROOT),"scope":"source guards only"})
  with (OUT/(label+"-stdout.log")).open("wb") as out,(OUT/(label+"-stderr.log")).open("wb") as err:
   p=subprocess.Popen(cmd,cwd=ROOT,stdout=out,stderr=err);record["child_pid"]=p.pid;storage.atomic(lease,record);result=p.wait(timeout=150)
  results.append({"test":name,"exit_code":result});save("TEST-RESULTS.json",results);print(label,result,flush=True)
  if result:break
 rc=0 if len(results)==2 and all(x["exit_code"]==0 for x in results) else 1

finally:
 record.update(state="finished",finished=now(),exit_code=rc,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(ROOT).free)
 if lease:storage.atomic(lease,record)
 save("RESULT.json",record);lock.close();print(json.dumps({"out":str(OUT),"exit":rc,"lease":plan["job_key"]}),flush=True)
raise SystemExit(rc)
