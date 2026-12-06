from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,signal,subprocess,sys,time
from argparse import Namespace
ROOT=Path("/Users/m1/builds/otz-integration-release-82e3b3e5");SOURCE=ROOT/"source"
HOST=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
PRODUCER=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer")
OUT=ROOT/"shared-settings-lock-03"
REL="Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved";WREL="Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def require(ok,msg):
 if not ok:raise RuntimeError(msg)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def pins(data):return {x["identity"]:x for x in data["pins"]}
def git(root,*args):return subprocess.check_output(["/usr/bin/git","-C",str(root),*args],text=True,timeout=30).strip()
actual=ROOT/"shared-settings-lock-02/actual-Package.resolved"
require(sha(actual)=="6cc2056bcdceeca5068ce966d505671f5b92bcc73cf74113657c9392a2592eb6","Actual graph generation receipt changed")
require(git(SOURCE,"rev-parse","HEAD")=="cc0ee73f6163735a2be2ccdb22c277a6ba80145f","Root source moved")
producer_lock=PRODUCER/"Anytype.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
sdk=pins(json.loads(producer_lock.read_text()));require(len(sdk)==79,"Producer exact79 missing")
require(git(PRODUCER,"rev-parse","HEAD")=="f34d0ffecf613c1219ac5bab00ae2bde2ca03507","Original active producer moved")
desired=json.loads(actual.read_text());app=pins(desired);require(len(app)==50,"App graph not50")
revisions={"eventsource":"e83f076811f32757305b8bf69ac92d05626ffdd7","swift-nio":"5e72fc102906ebe75a3487595a653e6f43725552","swift-system":"c8a44d836fe7913603e246acab7c528c2e780168"}
delta={}
for name,revision in revisions.items():
 require(sdk[name]["state"]["revision"]==revision and app[name]["location"]==sdk[name]["location"],"Producer runtime pin differs: "+name)
 delta[name]={"before":app[name],"after":sdk[name]}
desired["pins"]=[sdk[p["identity"]] if p["identity"] in revisions else p for p in desired["pins"]]
after=pins(desired);common=sorted(after.keys()&sdk.keys());different=[x for x in common if after[x]["state"]["revision"]!=sdk[x]["state"]["revision"]]
require(len(common)==43 and different==["swift-syntax"],"Shared runtime revisions are not coherent")
api=runpy.run_path(str(HOST/"Scripts/CI/hq-original-editor-distribution.py"))
policy=api["shared_package_policy"]({k:v["state"]["revision"] for k,v in after.items()},{k:v["state"]["revision"] for k,v in sdk.items()})
require(len(policy["identical_revisions"])==42 and policy["swift_syntax_requires_actual_runtime_absence"],"Original boundary policy not preserved")
payload=(json.dumps(desired,indent=2)+"\n").encode()
OUT.mkdir(exist_ok=False)
for label,p in [("source",SOURCE/REL),("consumer",HOST/REL),("workspace",HOST/WREL),("producer79",producer_lock)]:
 shutil.copyfile(p,OUT/(label+"-before-Package.resolved"))
(OUT/"reviewed-Package.resolved").write_bytes(payload)
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");storage=runpy.run_path("/Users/m1/.local/share/mac-storage/mac_storage.py")
plan=storage["plan"](Namespace(workspace=str(HOST),project="Maktabah / Otzaria",profile="otz-coherent-lock-strict-03-82e3b3e5",dependency_file=[]))
lock=(storage["STATE"]/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
foreign=storage["leases"]()
foreign=[{"job":p.get("job_key"),"workspace":p.get("workspace"),"bytes":max(0,int(p.get("estimate_incremental_bytes",0)))} for p in foreign if p.get("workspace")!=str(HOST)]
own=1024**3;extra=1024**3;free=shutil.disk_usage(HOST).free;required=own+4*1024**3+sum(x["bytes"] for x in foreign)+extra
require(free>=required,"Fresh coherent strict-resolver budget does not fit")
for p in [SOURCE/REL,HOST/REL,HOST/WREL]:p.write_bytes(payload)
cmd=["/Applications/Xcode_27.2.app/Contents/Developer/usr/bin/xcodebuild","-resolvePackageDependencies","-workspace","Maktabah.xcworkspace","-scheme","Maktabah-iOS","-clonedSourcePackagesDirPath","build/SourcePackages","-onlyUsePackageVersionsFromResolvedFile"]
record={**plan,"derived":str(HOST/"build/hq-stage2/DerivedData"),"sources":str(HOST/"build/SourcePackages"),"packages":str(HOST/"build/SourcePackages"),"state":"running","pid":os.getpid(),"started":now(),"command_kind":"strict-original-coherent-package-resolution-no-native-compiler","estimate_incremental_bytes":own,"before_bytes":free,"required_bytes":required,"foreign":foreign,"additionalDeclaredPeerAllowanceBytes":extra,"argv":cmd,"sourceBase":"cc0ee73f6163735a2be2ccdb22c277a6ba80145f","producerSource":git(PRODUCER,"rev-parse","HEAD"),"producerLockSHA256":sha(producer_lock),"reviewedLockSHA256":hashlib.sha256(payload).hexdigest(),"runtimePinDelta":delta,"originalSharedPackagePolicy":policy,"runtimeAbsenceProof":"REQUIRED_ON_ACTUAL_BINARIES_NOT_YET_RUN","noNativeAcceptance":True,"testflightUploaded":False}
lease=storage["STATE"]/"leases"/(plan["job_key"]+".json");storage["atomic"](lease,record);(OUT/"START.json").write_text(json.dumps(record,indent=2)+"\n")
env=dict(os.environ,PATH="/opt/homebrew/opt/ruby@3.3/bin:/opt/homebrew/opt/python@3.12/libexec/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",DEVELOPER_DIR="/Applications/Xcode_27.2.app/Contents/Developer",GIT_ATTR_NOSYSTEM="1")
child=None;rc=125;start=time.monotonic()
def stop(sig,frame):
 if child is not None and child.poll() is None:os.killpg(child.pid,sig)
for sig in (signal.SIGINT,signal.SIGTERM):signal.signal(sig,stop)
try:
 with (OUT/"strict-resolver.log").open("w") as log:
  child=subprocess.Popen(cmd,cwd=HOST,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True);record["child_pid"]=child.pid;storage["atomic"](lease,record)
  try:rc=child.wait(timeout=1800)
  except subprocess.TimeoutExpired:
   record["timeout"]="Owned strict resolver reached original ceiling";stop(signal.SIGTERM,None)
   try:rc=child.wait(timeout=45)
   except subprocess.TimeoutExpired:rc=124
 if rc==0:
  for p in [SOURCE/REL,HOST/REL,HOST/WREL]:require(pins(json.loads(p.read_text()))==after,"Strict resolver changed reviewed pins")
  require(sha(producer_lock)==record["producerLockSHA256"],"Active producer lock changed")
  observed={}
  folders={p.name.lower():p for p in (HOST/"build/SourcePackages/checkouts").iterdir() if p.is_dir()}
  for name in ["settings-ios",*revisions]:
   p=folders[name];head=git(p,"rev-parse","HEAD");require(head==after[name]["state"]["revision"],"Actual checkout differs: "+name)
   observed[name]={"head":head,"origin":git(p,"remote","get-url","origin"),"manifestSHA256":sha(p/"Package.swift")}
  record["actualCheckouts"]=observed;record["status"]="STRICT_ORIGINAL_COHERENT_RESOLVER_PASS"
 else:record["status"]="FAILED"
except Exception as error:record["status"]="FAILED";record["error"]=str(error);rc=1
finally:
 alive=child is not None and child.poll() is None
 record.update(state="running" if alive else "finished",finished=None if alive else now(),exit_code=rc,elapsed_seconds=round(time.monotonic()-start,3),after_bytes=shutil.disk_usage(HOST).free,childStillAlive=alive)
 storage["atomic"](lease,record);(OUT/"RESULT.json").write_text(json.dumps(record,indent=2)+"\n");lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
