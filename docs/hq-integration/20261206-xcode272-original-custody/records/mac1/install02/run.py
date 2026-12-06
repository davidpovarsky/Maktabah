import sys,os,pathlib,json,hashlib,subprocess,argparse,fcntl,stat,time,threading,struct,ctypes
sys.dont_write_bytecode=True;os.nice(15)
P=pathlib.Path;ev=P("/Users/m1/builds/otz-xcode272-install-e4c21e0a-02")
stage=P("/Applications/.otz-xcode272-stage-e4c21e0a-01");target=P("/Applications/Xcode_27.2.app")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();lease=None;rec=None;child=None;stop=threading.Event();issues=[]
result={"status":"RUNNING","started":s.utc(),"target":str(target),"staging_parent":str(stage),"global_xcode_select_changed":False,"native_build":False,"cold_native_forecast_bytes":16*1024**3,"copy_future_reservation_floor_bytes":0,"routing":"Actual full app moved to warm Mac2; no idle Mac1 app reservation. Cold Mac1 still requires separate12Gi preparation plus16Gi native plus4GiOS admission."}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(4*1024*1024),b""):h.update(b)
 return h.hexdigest()
def exact_read(n):
 b=sys.stdin.buffer.read(n)
 if len(b)!=n:raise RuntimeError("Truncated framed source manifest")
 return b
def process_observation():
 raw=subprocess.run(["ps","-axo","pid=,ppid=,command="],text=True,capture_output=True,timeout=15).stdout
 rows=[]
 for line in raw.splitlines():
  if "/swift-frontend " in line or ("/clang " in line and " -c " in line):rows.append(line[:2000])
 return rows
try:
 assert not target.exists() and stage.is_dir() and not stage.is_symlink()
 prior_ev=P("/Users/m1/builds/otz-xcode272-install-e4c21e0a-01")
 prior=json.loads((prior_ev/"RESULT.json").read_text())
 assert prior["status"]=="FAILED_OR_HELD_PRESERVED" and prior["staging_parent"]==str(stage)
 prior_lease=json.loads(P(prior["lease"]).read_text());assert prior_lease["state"]=="finished"
 prior_lock=(s.STATE/"locks"/prior_lease["workspace_lock_key"]).open("a");fcntl.flock(prior_lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 assert stage.stat().st_uid==501 and stage.resolve(strict=True)==stage
 snap=s.snapshot();assert not s.busy(stage,snap),("STAGE_IN_USE",str(stage))
 result.update(prior_attempt_sha256=sha(prior_ev/"RESULT.json"),original_partial_stage_reused=True)
 assert os.access("/Applications",os.W_OK) and os.getuid()==501
 plan=s.plan(argparse.Namespace(workspace=str(ev),project="Otzaria",profile="original-xcode272-serial-install-resume02",dependency_file=[]))
 lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 peers=s.leases();peer_bytes=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)
 growth=6*1024**3;future=0;unleased_ui_allowance=4*1024**3;os_margin=4*1024**3
 du=subprocess.run(["du","-sk",str(stage)],text=True,capture_output=True,timeout=25,check=True)
 allocated_before=int(du.stdout.split()[0])*1024;assert 0<allocated_before<growth
 remaining_growth=growth-allocated_before
 result.update(staging_allocated_before=allocated_before,remaining_growth_budget_bytes=remaining_growth)
 free=s.free();required=remaining_growth+future+unleased_ui_allowance+os_margin+peer_bytes
 frontends=process_observation()
 admission={"at":s.utc(),"free":free,"required":required,"copy_growth":growth,"remaining_copy_growth":remaining_growth,"previous_stage_allocation":allocated_before,"future_native_floor":future,"foreign_ui_test_planning_allowance":unleased_ui_allowance,"os_margin":os_margin,"peers":peers,"compiler_frontends":frontends,"cold_native_requires_later_16Gi_forecast":True,"preparation_requires_separate_full_12Gi_plus_cold_native_and_OS":True}
 wr("ADMISSION.json",admission)
 assert free>=required,("CAPACITY_HOLD",free,required)
 assert not frontends,("ACTIVE_COMPILER_HOLD",frontends)
 lease=s.STATE/"leases"/(plan["job_key"]+".json")
 rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":remaining_growth+future+unleased_ui_allowance,"ephemeral":False}
 s.atomic(lease,rec);result.update(lease=str(lease),free_before=free,admission=admission)
 length=struct.unpack(">Q",exact_read(8))[0];assert 0<length<128*1024**2
 manifest=exact_read(length);assert hashlib.sha256(manifest).hexdigest()=="f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17"
 (ev/"SOURCE-MANIFEST.jsonl").write_bytes(manifest)
 expected=[json.loads(line) for line in manifest.splitlines()];del manifest
 assert stage.is_dir() and not target.exists()
 progress={"phase":"extracting","received_bytes":0}
 def monitor():
  last_du=0
  while not stop.wait(2):
   try:
    other=[x for x in s.leases() if x.get("pid")!=os.getpid()]
    floor=os_margin+future+unleased_ui_allowance+sum(int(x.get("estimate_incremental_bytes",0)) for x in other)
    available=s.free()
    if available<floor:issues.append("Free space fell below preserved OS/future/peer floor")
    if time.monotonic()-last_du>25:
     p=subprocess.run(["du","-sk",str(stage)],text=True,capture_output=True,timeout=20)
     if p.returncode==0:
      allocated=int(p.stdout.split()[0])*1024;progress["staging_allocated_bytes"]=allocated
      if allocated>growth:issues.append("Measured copy exceeded original6Gi phase forecast")
     last_du=time.monotonic()
    wr("PROGRESS.json",{**progress,"at":s.utc(),"free":available,"preserved_floor":floor,"issues":issues})
    if issues:
     if child is not None and child.poll() is None:child.terminate()
     return
   except subprocess.TimeoutExpired:pass
   except Exception as e:issues.append("Monitor observation failed: "+repr(e))
 monitor_thread=threading.Thread(target=monitor,daemon=True)
 with (ev/"ditto.stdout").open("wb") as out,(ev/"ditto.stderr").open("wb") as err:
  child=subprocess.Popen(["/usr/bin/ditto","-x","-z","--rsrc","--extattr","--acl","--hfsCompression","-",str(stage)],stdin=subprocess.PIPE,stdout=out,stderr=err)
  rec.update(child_pid=child.pid);s.atomic(lease,rec);monitor_thread.start()
  digest=hashlib.sha256();size=0
  for b in iter(lambda:sys.stdin.buffer.read(1024*1024),b""):
   if issues:raise RuntimeError(issues)
   digest.update(b);size+=len(b);child.stdin.write(b);progress["received_bytes"]=size
  child.stdin.close();code=child.wait(timeout=120)
  assert code==0 and not issues,("EXTRACTION_FAILED",code,issues)
  child=None
 assert size==3254883418 and digest.hexdigest()=="1771deb085dcb886093cc7c3d86efb9767816321bb72d303b3f653c3af03f797"
 result.update(archive_bytes=size,archive_sha256=digest.hexdigest())
 root=stage/"Xcode_27.2.app";assert root.is_dir() and not root.is_symlink()
 progress["phase"]="full-destination-byte-and-mode-verification"
 actual=set()
 for directory,dirs,files in os.walk(root,followlinks=False):
  if P(directory)==root:actual.add(".")
  for n in dirs+files:actual.add((P(directory)/n).relative_to(root).as_posix())
 assert actual=={x["path"] for x in expected},("DESTINATION_PATH_SET_MISMATCH",len(actual),len(expected))
 semantic=hashlib.sha256();count=0
 for row in expected:
  p=root/row["path"];st=p.lstat()
  assert stat.S_IMODE(st.st_mode)==row["mode"] and st.st_uid==row["uid"] and st.st_gid==row["gid"],("MODE_OWNER",row["path"])
  if row["kind"]=="file":
   assert stat.S_ISREG(st.st_mode) and st.st_size==row["bytes"] and sha(p)==row["sha256"],("FILE_BYTES",row["path"])
  elif row["kind"]=="directory":assert stat.S_ISDIR(st.st_mode),row["path"]
  elif row["kind"]=="symlink":assert stat.S_ISLNK(st.st_mode) and os.readlink(p)==row["target"],row["path"]
  else:raise RuntimeError("Unknown source kind")
  semantic.update((json.dumps({k:row[k] for k in ["path","kind","mode","uid","gid","bytes","sha256","target"] if k in row},sort_keys=True)+"\n").encode())
  count+=1
  if count%10000==0:progress["verified_nodes"]=count
 assert count==167192
 result.update(verified_nodes=count,verified_regular_files=126027,verified_symlinks=11204,semantic_manifest_sha256=semantic.hexdigest(),content_bytes_identical=True,filesystem_compression_only=True)
 progress["phase"]="signature-and-toolchain-verification"
 def check(args,name,env=None):
  p=subprocess.run(args,text=True,capture_output=True,env=env,timeout=180)
  (ev/(name+".stdout")).write_text(p.stdout);(ev/(name+".stderr")).write_text(p.stderr)
  assert p.returncode==0,(name,p.returncode,p.stderr[:1000])
  return p.stdout.strip()
 check(["/usr/bin/codesign","--verify","--deep","--strict",str(root)],"codesign-staged")
 env={**os.environ,"DEVELOPER_DIR":str(root/"Contents/Developer")};env.pop("SDKROOT",None)
 assert check([str(root/"Contents/Developer/usr/bin/xcodebuild"),"-version"],"xcode-staged",env)=="Xcode 27.2\nBuild version 27B52"
 assert not target.exists() and not issues
 libc=ctypes.CDLL(None,use_errno=True);rename=libc.renamex_np;rename.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_uint];rename.restype=ctypes.c_int
 if rename(os.fsencode(root),os.fsencode(target),4)!=0:raise OSError(ctypes.get_errno(),"Exclusive toolchain publication failed")
 result["target_published"]=True
 env={**os.environ,"DEVELOPER_DIR":str(target/"Contents/Developer")};env.pop("SDKROOT",None)
 assert check([str(target/"Contents/Developer/usr/bin/xcodebuild"),"-version"],"xcode-final",env)=="Xcode 27.2\nBuild version 27B52"
 for sdk in ["iphonesimulator","iphoneos"]:
  assert check(["/usr/bin/xcrun","--sdk",sdk,"--show-sdk-version"],"sdk-"+sdk,env)=="27.2"
 swift=check([str(target/"Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),"--version"],"swift-final",env)
 assert "6.4.2" in swift,swift
 check(["/usr/bin/codesign","--verify","--deep","--strict",str(target)],"codesign-final")
 result.update(status="GENUINE_XCODE272_INSTALLED_FULL_BYTES_AND_SIGNATURE_VERIFIED",developer_dir=str(target/"Contents/Developer"),swift_version=swift,source_host_native_credit_transferred=False,full_app_accepted=False)
except BaseException as e:result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e));raise
finally:
 stop.set()
 if child is not None and child.poll() is None:
  child.terminate()
  try:child.wait(timeout=20)
  except subprocess.TimeoutExpired:child.kill();child.wait()
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 if rec is not None:
  rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="GENUINE_XCODE272_INSTALLED_FULL_BYTES_AND_SIGNATURE_VERIFIED" else 1);s.atomic(lease,rec)
 print(json.dumps({k:v for k,v in result.items() if k!="admission"}),flush=True)
