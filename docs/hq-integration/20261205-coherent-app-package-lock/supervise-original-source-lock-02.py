from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,signal,subprocess,sys,time
from argparse import Namespace
ROOT=Path("/Users/m1/builds/otz-integration-release-82e3b3e5")
HOST=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
OUT=ROOT/"shared-settings-lock-02"
REL="Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
WREL="Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(ok,msg):
 if not ok:raise RuntimeError(msg)
def pins(p):return {x["identity"]:x for x in json.loads(p.read_text())["pins"]}
OUT.mkdir(exist_ok=False)
before=pins(HOST/WREL);require(len(before)==27 and before["settings-ios"]["state"]["revision"]=="43824c32b71f11fa0f4052f57c745a78d3030baa","Reviewed starting lock differs")
shutil.copyfile(HOST/WREL,OUT/"before-Package.resolved")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");storage=runpy.run_path("/Users/m1/.local/share/mac-storage/mac_storage.py")
plan=storage["plan"](Namespace(workspace=str(HOST),project="Maktabah / Otzaria",profile="otz-original-dependency-graph-generation-02-82e3b3e5",dependency_file=[]))
lock=(storage["STATE"]/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
foreign=[]
for p in (storage["STATE"]/"leases").glob("*.json"):
 try:
  d=json.loads(p.read_text())
  if d.get("state")!="running":continue
  pid=d.get("child_pid") or d.get("pid")
  if not isinstance(pid,int) or pid<=1:continue
  try:os.kill(pid,0)
  except ProcessLookupError:continue
  foreign.append({"job":p.stem,"workspace":d.get("workspace"),"bytes":int(d.get("estimate_incremental_bytes",0))})
 except (OSError,ValueError):continue
own=2*1024**3;extra=8*1024**3;free=shutil.disk_usage(HOST).free;required=own+4*1024**3+sum(x["bytes"] for x in foreign)+extra
require(free>=required,"Dependency source-generation budget does not fit")
cmd=["/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild","-resolvePackageDependencies","-workspace","Maktabah.xcworkspace","-scheme","Maktabah-iOS","-clonedSourcePackagesDirPath","build/SourcePackages"]
record={**plan,"derived":str(HOST/"build/hq-stage2/DerivedData"),"sources":str(HOST/"build/SourcePackages"),"packages":str(HOST/"build/SourcePackages"),"state":"running","pid":os.getpid(),"started":now(),"command_kind":"original-source-lock-generation-no-native-compiler","estimate_incremental_bytes":own,"before_bytes":free,"required_bytes":required,"foreign":foreign,"additionalDeclaredPeerAllowanceBytes":extra,"argv":cmd,"oldPins":len(before),"strictRuntimeGuardUnchanged":True,"strictVerificationStillRequired":True,"noNativeAcceptance":True,"testflightUploaded":False}
lease=storage["STATE"]/"leases"/(plan["job_key"]+".json");storage["atomic"](lease,record);(OUT/"START.json").write_text(json.dumps(record,indent=2)+"\n")
env=dict(os.environ,PATH="/opt/homebrew/opt/ruby@3.3/bin:/opt/homebrew/opt/python@3.12/libexec/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",GIT_ATTR_NOSYSTEM="1")
child=None;rc=125;start=time.monotonic()
def stop(sig,frame):
 if child is not None and child.poll() is None:os.killpg(child.pid,sig)
for sig in (signal.SIGINT,signal.SIGTERM):signal.signal(sig,stop)
try:
 with (OUT/"source-lock-generation.log").open("w") as log:
  child=subprocess.Popen(cmd,cwd=HOST,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True);record["child_pid"]=child.pid;storage["atomic"](lease,record)
  try:rc=child.wait(timeout=1800)
  except subprocess.TimeoutExpired:
   record["timeout"]="Owned dependency-source resolver reached ceiling";stop(signal.SIGTERM,None)
   try:rc=child.wait(timeout=45)
   except subprocess.TimeoutExpired:rc=124
 if rc==0:
  shutil.copyfile(HOST/WREL,OUT/"actual-Package.resolved")
  after=pins(HOST/WREL)
  record["actualPins"]=len(after)
  record["added"]={k:v for k,v in after.items() if k not in before}
  record["removed"]={k:v for k,v in before.items() if k not in after}
  record["changed"]={k:{"before":before[k],"after":after[k]} for k in before.keys()&after.keys() if before[k]!=after[k]}
  record["actualLockSHA256"]=hashlib.sha256((HOST/WREL).read_bytes()).hexdigest()
  record["status"]="ACTUAL_SOURCE_LOCK_GENERATED_REVIEW_REQUIRED"
 else:record["status"]="FAILED"
except Exception as error:record["status"]="FAILED";record["error"]=str(error);rc=1
finally:
 alive=child is not None and child.poll() is None
 record.update(state="running" if alive else "finished",finished=None if alive else now(),exit_code=rc,elapsed_seconds=round(time.monotonic()-start,3),after_bytes=shutil.disk_usage(HOST).free,childStillAlive=alive)
 storage["atomic"](lease,record);(OUT/"RESULT.json").write_text(json.dumps(record,indent=2)+"\n");lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
