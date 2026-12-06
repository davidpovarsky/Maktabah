from pathlib import Path
import base64,datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys,traceback,types
ROOT=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
CI=Path("/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source/Scripts/CI")
OUT=Path("/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/expo-original-wrapper-reproduction02")
OUT.mkdir(exist_ok=False)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(n,x):(OUT/n).write_text(json.dumps(x,sort_keys=True,indent=2)+"\n")
def digest(raw):return hashlib.sha256(raw).hexdigest()
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(ROOT),project="Maktabah / Otzaria",profile="otz-expo-original-wrapper-reproduction02-e4c21e0a",dependency_file=[]))
lock=(storage.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=None;rc=1;record={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"native_acceptance":False,"source_preparation_acceptance":False}
try:
 peers=storage.leases();free=shutil.disk_usage(ROOT).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 rawps=subprocess.check_output(["/bin/ps","-axo","pid,ppid,comm"]).decode()
 native=[]
 for line in rawps.splitlines()[1:]:
  parts=line.split(None,2)
  if len(parts)==3 and Path(parts[2]).name in ["xcodebuild","swiftc","swift-frontend","clang"]:
   cwd=subprocess.run(["/usr/sbin/lsof","-a","-p",parts[0],"-d","cwd","-Fn"],capture_output=True,text=True,timeout=8)
   native.append({"process":line,"cwd":cwd.stdout})
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"peers":peers,"actual_native":native})
 assert free>=required and not any(x.get("workspace")==str(ROOT) for x in peers)
 assert not any(str(ROOT) in x["cwd"] for x in native)
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists()
 record["state"]="running";storage.atomic(lease,record)
 report_path=ROOT/"build/hq-stage2/result.json";old_report_raw=report_path.read_bytes();report=json.loads(old_report_raw)
 assert report["status"]=="FAILED" and digest(old_report_raw)=="1197b8259229c07739d05a2f9517840fd60f6a21e9147dd301164e594398e57f"
 assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT).decode().strip()=="04ec272b5d80e7edd294b232560a0532311feaaf"
 mref=report["native_context"]["expo_provider_membership"];mraw=Path(mref["path"]).read_bytes();assert digest(mraw)==mref["sha256"]
 members=json.loads(mraw)["targets"];source=report["application_source_sha"]
 graph=json.loads(subprocess.check_output(["plutil","-convert","json","-o","-",str(ROOT/"Maktabah.xcodeproj/project.pbxproj")]))
 helper=runpy.run_path(str(CI/"original_expo_provider_generation.py"))
 contracts=[helper["inputs"](ROOT,graph,m,source) for m in members]
 environment_inputs={name:{"bytes":(ROOT/name).stat().st_size,"sha256":digest((ROOT/name).read_bytes())} for name in [".xcode.env",".xcode.env.local"]}
 before={m["path"]:(ROOT/m["path"]).read_bytes() for m in members}
 historical={m["path"]:(ROOT/m["retained_path"]).read_bytes() for m in members}
 assert len({digest(x) for x in historical.values()})==1
 for m,c in zip(members,contracts):assert helper["registry_bytes"](before[m["path"]],c["prescribed_entitlements"])==historical[m["path"]]
 save("BEFORE.json",{"source":source,"checkout":report["checkout_sha"],"original_failed_result_sha256":digest(old_report_raw),"helper_sha256":digest((CI/"original_expo_provider_generation.py").read_bytes()),"contracts":contracts,"original_environment_inputs":environment_inputs,"current":{k:{"sha256":digest(v),"base64":base64.b64encode(v).decode()} for k,v in before.items()},"pod_bootstrap":{k:{"sha256":digest(v),"base64":base64.b64encode(v).decode()} for k,v in historical.items()}})
 commands=[]
 for m,c in zip(members,contracts):
  cmd=c["phase_invocation"]
  env={**os.environ,"PODS_ROOT":str(ROOT/"Pods"),"SRCROOT":str(ROOT)}
  label=m["target"];commands.append({"target":label,"argv":cmd,"cwd":str(ROOT),"environment":{"PODS_ROOT":env["PODS_ROOT"],"SRCROOT":env["SRCROOT"]}})
  save("COMMANDS.json",commands)
  with (OUT/(label+"-stdout.log")).open("wb") as out,(OUT/(label+"-stderr.log")).open("wb") as err:
   p=subprocess.Popen(cmd,cwd=ROOT,env=env,stdout=out,stderr=err);record["child_pid"]=p.pid;storage.atomic(lease,record);exit_code=p.wait(timeout=120)
  commands[-1].update(exit_code=exit_code,finished=now());save("COMMANDS.json",commands);assert exit_code==0
  assert helper["inputs"](ROOT,graph,m,source)==c
  for name,raw in before.items():assert (ROOT/name).read_bytes()==raw
  print(label,"EXACT_ORIGINAL_PRODUCER_REPRODUCED_UNCHANGED_BYTES",flush=True)
 assert report_path.read_bytes()==old_report_raw
 assert environment_inputs=={name:{"bytes":(ROOT/name).stat().st_size,"sha256":digest((ROOT/name).read_bytes())} for name in [".xcode.env",".xcode.env.local"]}
 after={m["path"]:{"sha256":digest((ROOT/m["path"]).read_bytes()),"base64":base64.b64encode((ROOT/m["path"]).read_bytes()).decode()} for m in members}
 save("AFTER.json",{"at":now(),"outputs":after,"contracts":[helper["inputs"](ROOT,graph,m,source) for m in members],"old_raw_source_gate_still_expected_to_reject":True,"full_native_or_fresh_preparation_acceptance":False,"scope":"Exact six original PBX shellPath/script login wrappers reproduce actual post-Xcode target bytes; historical Pod bootstrap and old failed receipts retained unchanged"})
 rc=0
except BaseException:
 traceback.print_exc()
finally:
 record.update(state="finished",finished=now(),exit_code=rc,estimate_incremental_bytes=0,child_pid=None,free_after=shutil.disk_usage(ROOT).free)
 if lease:storage.atomic(lease,record)
 save("RESULT.json",record);lock.close();print(json.dumps(record),flush=True)
raise SystemExit(rc)
