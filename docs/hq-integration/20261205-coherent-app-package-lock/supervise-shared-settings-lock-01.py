from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,signal,subprocess,sys,time
from argparse import Namespace
ROOT=Path("/Users/m1/builds/otz-integration-release-82e3b3e5")
SOURCE=ROOT/"source"
HOST=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
HEAD="cc0ee73f6163735a2be2ccdb22c277a6ba80145f"
REL="Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
WREL="Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved"
OUT=ROOT/"shared-settings-lock-01"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(ok,message):
 if not ok:raise RuntimeError(message)
def git(root,*args):return subprocess.check_output(["/usr/bin/git","-C",str(root),*args],text=True,timeout=30).strip()
def sh(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def pins(data):return {p["identity"]:p for p in data["pins"]}
OUT.mkdir(exist_ok=False)
require(git(SOURCE,"rev-parse","HEAD")==HEAD and git(HOST,"rev-parse","HEAD")==HEAD,"Source/consumer HEAD moved")
require(git(SOURCE,"status","--porcelain","--untracked-files=normal")=="","Root source is not clean")
require((SOURCE/REL).read_bytes()==(HOST/REL).read_bytes()==(HOST/WREL).read_bytes(),"Original locks differ")
original=(SOURCE/REL).read_bytes()
(OUT/"original-Package.resolved").write_bytes(original)
cfg=json.loads((SOURCE/"Source/ChavrusaText/SystemIntegration/Targets/targets.json").read_text())
settings=[p for p in cfg["hostRemotePackages"] if p["repositoryURL"]=="https://github.com/davidpovarsky/Settings-iOS.git"]
require(len(settings)==1 and settings[0]["revision"]=="43824c32b71f11fa0f4052f57c745a78d3030baa","Original SharedSettings pin moved")
desired=json.loads(original);before=pins(desired)
require("settings-ios" not in before,"Pin already present")
desired["pins"].append({"identity":"settings-ios","kind":"remoteSourceControl","location":settings[0]["repositoryURL"],"state":{"revision":settings[0]["revision"]}})
desired["pins"].sort(key=lambda p:p["identity"])
desired_bytes=(json.dumps(desired,indent=2)+"\n").encode()
require({k:v for k,v in pins(desired).items() if k!="settings-ios"}==before,"Existing pins changed")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage")
storage=runpy.run_path("/Users/m1/.local/share/mac-storage/mac_storage.py")
plan=storage["plan"](Namespace(workspace=str(HOST),project="Maktabah / Otzaria",profile="otz-shared-settings-lock-01-82e3b3e5",dependency_file=[]))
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
own=2*1024**3;extra=8*1024**3;free=shutil.disk_usage(HOST).free
required=own+4*1024**3+sum(x["bytes"] for x in foreign)+extra
require(free>=required,"Fresh strict-resolver budget does not fit")
subprocess.run(["/usr/bin/git","switch","-c","otz/integration-sharedsettings-lock-82e3b3e5"],cwd=SOURCE,check=True)
for p in [SOURCE/REL,HOST/REL,HOST/WREL]:p.write_bytes(desired_bytes)
(OUT/"reviewed-Package.resolved").write_bytes(desired_bytes)
shutil.copyfile(HOST/"build/initial-original-input-preparation-02/resolve-packages.log",OUT/"original-FAILED-resolve-packages.log")
cmd=["/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild","-resolvePackageDependencies","-workspace","Maktabah.xcworkspace","-scheme","Maktabah-iOS","-clonedSourcePackagesDirPath","build/SourcePackages","-onlyUsePackageVersionsFromResolvedFile"]
record={**plan,"state":"running","pid":os.getpid(),"started":now(),"command_kind":"strict-original-package-resolution-no-native-compiler","estimate_incremental_bytes":own,"before_bytes":free,"required_bytes":required,"foreign":foreign,"additionalDeclaredPeerAllowanceBytes":extra,"baseSHA":HEAD,"branch":"otz/integration-sharedsettings-lock-82e3b3e5","argv":cmd,"oldPins":len(before),"newPins":len(desired["pins"]),"onlyAddedIdentity":"settings-ios","exactOriginalRevision":settings[0]["revision"],"originalLockSHA256":hashlib.sha256(original).hexdigest(),"reviewedLockSHA256":hashlib.sha256(desired_bytes).hexdigest(),"noNativeAcceptance":True,"testflightUploaded":False}
lease=storage["STATE"]/"leases"/(plan["job_key"]+".json");storage["atomic"](lease,record);(OUT/"START.json").write_text(json.dumps(record,indent=2)+"\n")
env=dict(os.environ,PATH="/opt/homebrew/opt/ruby@3.3/bin:/opt/homebrew/opt/python@3.12/libexec/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",GIT_ATTR_NOSYSTEM="1")
child=None;rc=125;start=time.monotonic()
def stop(signum,frame):
 if child is not None and child.poll() is None:os.killpg(child.pid,signum)
for sig in (signal.SIGINT,signal.SIGTERM):signal.signal(sig,stop)
try:
 with (OUT/"strict-resolver.log").open("w") as log:
  child=subprocess.Popen(cmd,cwd=HOST,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  record["child_pid"]=child.pid;storage["atomic"](lease,record)
  try:rc=child.wait(timeout=1800)
  except subprocess.TimeoutExpired:
   record["timeout"]="Owned strict resolver reached 1800 seconds";stop(signal.SIGTERM,None)
   try:rc=child.wait(timeout=45)
   except subprocess.TimeoutExpired:rc=124
 if rc==0:
  for p in [SOURCE/REL,HOST/REL,HOST/WREL]:require(pins(json.loads(p.read_text()))==pins(desired),"Strict resolver changed reviewed revisions")
  settings_checkout=HOST/"build/SourcePackages/checkouts/Settings-iOS"
  require(settings_checkout.is_dir(),"Original SharedSettings checkout missing")
  actual=git(settings_checkout,"rev-parse","HEAD");require(actual==settings[0]["revision"],"Resolved SharedSettings revision mismatch")
  record["resolvedSettingsRevision"]=actual
  record["resolvedSettingsOrigin"]=git(settings_checkout,"remote","get-url","origin")
  record["packageSwiftSHA256"]=sh(settings_checkout/"Package.swift")
  record["status"]="STRICT_ORIGINAL_RESOLVER_PASS_REVIEWED_PIN_ONLY"
 else:record["status"]="FAILED"
except Exception as error:
 record["error"]=str(error);record["status"]="FAILED";rc=1
finally:
 alive=child is not None and child.poll() is None
 record.update(state="running" if alive else "finished",finished=None if alive else now(),exit_code=rc,elapsed_seconds=round(time.monotonic()-start,3),after_bytes=shutil.disk_usage(HOST).free,childStillAlive=alive)
 storage["atomic"](lease,record);(OUT/"RESULT.json").write_text(json.dumps(record,indent=2)+"\n");lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
