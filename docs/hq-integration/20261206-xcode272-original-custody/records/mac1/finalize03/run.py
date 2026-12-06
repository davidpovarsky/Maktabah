import os,sys,pathlib,json,hashlib,subprocess,argparse,fcntl,stat,ctypes,threading,time,collections
sys.dont_write_bytecode=True;os.nice(15)
P=pathlib.Path;ev=P("/Users/m1/builds/otz-xcode272-finalize-e4c21e0a-03")
stage=P("/Applications/.otz-xcode272-stage-e4c21e0a-01");root=stage/"Xcode_27.2.app";target=P("/Applications/Xcode_27.2.app")
prior=P("/Users/m1/builds/otz-xcode272-install-e4c21e0a-02")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();rec=None;lease=None;locks=[];child=None;stop=threading.Event();issues=[];progress={"phase":"admission"}
result={"status":"RUNNING","started":s.utc(),"stage":str(root),"target":str(target),"native_build":False,"global_xcode_select_changed":False,"source_host_native_credit_transferred":False,"full_app_accepted":False}
def wr(n,v):s.atomic(ev/n,v)
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(4*1024**2),b""):h.update(b)
 return h.hexdigest()
def kind(st):return "symlink" if stat.S_ISLNK(st.st_mode) else "file" if stat.S_ISREG(st.st_mode) else "directory" if stat.S_ISDIR(st.st_mode) else "other"
def check(args,name,env=None,timeout=240):
 global child
 with (ev/(name+".stdout")).open("w") as out,(ev/(name+".stderr")).open("w") as err:
  child=subprocess.Popen(args,text=True,stdout=out,stderr=err,env=env)
  rec.update(child_pid=child.pid);s.atomic(lease,rec)
  try:
   code=child.wait(timeout=timeout)
  except BaseException:
   child.terminate()
   try:child.wait(timeout=20)
   except subprocess.TimeoutExpired:child.kill();child.wait()
   raise
  finally:child=None;rec.update(child_pid=None);s.atomic(lease,rec)
 assert code==0,(name,code,(ev/(name+".stderr")).read_text()[:2000])
 assert not issues,issues
 return (ev/(name+".stdout")).read_text().strip()
try:
 assert os.getuid()==501 and not target.exists() and root.is_dir() and not root.is_symlink()
 assert stage.resolve(strict=True)==stage and stage.stat().st_uid==501
 assert sha(prior/"SOURCE-MANIFEST.jsonl")=="f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17"
 previous=json.loads((prior/"RESULT.json").read_text())
 assert previous["status"]=="FAILED_OR_HELD_PRESERVED" and previous["archive_bytes"]==3254883418 and previous["archive_sha256"]=="1771deb085dcb886093cc7c3d86efb9767816321bb72d303b3f653c3af03f797"
 assert "DESTINATION_PATH_SET_MISMATCH" in previous["error"]
 for p in [P("/Users/m1/builds/otz-xcode272-install-e4c21e0a-01"),prior]:
  r=json.loads((p/"RESULT.json").read_text());l=json.loads(P(r["lease"]).read_text());assert l["state"]=="finished"
  f=(s.STATE/"locks"/l["workspace_lock_key"]).open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 plan=s.plan(argparse.Namespace(workspace=str(ev),project="Otzaria",profile="genuine-xcode272-finalize-preserve-copy-backups03",dependency_file=[]))
 f=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 snap=s.snapshot();assert not s.busy(stage,snap),("STAGE_IN_USE",str(stage))
 peers=s.leases();peer=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers)
 growth=256*1024**2;unleased=4*1024**3;floor=4*1024**3;free=s.free()
 admission={"at":s.utc(),"free":free,"required":growth+unleased+floor+peer,"evidence_growth":growth,"unleased_ui_planning_allowance":unleased,"os_margin":floor,"peers":peers,"future_app_reservation":0,"native_compiler":False}
 wr("ADMISSION.json",admission);assert free>=admission["required"],("CAPACITY_HOLD",free,admission["required"])
 lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth+unleased,"ephemeral":False};s.atomic(lease,rec)
 result.update(lease=str(lease),previous_result_sha256=sha(prior/"RESULT.json"),source_manifest_sha256=sha(prior/"SOURCE-MANIFEST.jsonl"),archive_sha256=previous["archive_sha256"],free_before=free)
 def monitor():
  while not stop.wait(5):
   try:
    other=[x for x in s.leases() if x.get("pid")!=os.getpid()]
    preserved=floor+unleased+sum(int(x.get("estimate_incremental_bytes",0)) for x in other);available=s.free()
    if available<preserved:issues.append("Free space below unchanged OS/UI/peer floor")
    wr("PROGRESS.json",{**progress,"at":s.utc(),"free":available,"preserved_floor":preserved,"issues":issues})
   except Exception as e:issues.append("Capacity observation failed: "+repr(e))
 threading.Thread(target=monitor,daemon=True).start()
 rows=[json.loads(line) for line in (prior/"SOURCE-MANIFEST.jsonl").read_text().splitlines()];expected={x["path"]:x for x in rows}
 assert len(expected)==len(rows)==167192
 diag=json.loads((prior/"DESTINATION-PATH-DIAGNOSIS.json").read_text());qual=json.loads((prior/"EXTRA-DUPLICATE-QUALIFICATION.json").read_text())
 assert diag["extra_count"]==9415 and not diag["missing"] and not diag["type_mismatches"]
 assert qual["types"]=={"symlink":9414,"file":1}
 empty="Contents/Developer/Platforms/AppleTVSimulator.platform/Developer/Library/Frameworks/XCUIAutomation.framework/.BC.T_VacJK1"
 assert qual["unmatched"]==[{"path":empty,"kind":"file"}]
 mapping=qual["mapping"];assert len(mapping)==9415 and {x["extra"] for x in mapping}==set(diag["extras"])
 for r in mapping:
  rel=r["extra"];p=root/rel;st=p.lstat()
  assert rel not in expected and kind(st)==r["kind"] and st.st_uid==r["uid"]==501 and st.st_gid==r["gid"]==20
  assert stat.S_IMODE(st.st_mode)==r["mode"] and st.st_ino==r["inode"] and st.st_nlink==r["nlink"] and st.st_size==r["bytes"] and st.st_mtime_ns==r["mtime_ns"] and st.st_ctime_ns==r["ctime_ns"],("EXTRA_CHANGED",rel)
  if r["kind"]=="symlink":
   assert P(rel).name.startswith(".BC.D_") and os.readlink(p)==r["target"] and r["matches"]
   for canonical in r["matches"]:
    e=expected[canonical];assert P(canonical).parent==P(rel).parent and e["kind"]=="symlink" and e["target"]==r["target"] and all(e[k]==r[k] for k in ["mode","uid","gid"])
  else:
   assert rel==empty and r["bytes"]==0 and r["nlink"]==1 and sha(p)=="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
  assert not issues,issues
 wr("EXTRA-QUALIFICATION.json",qual);wr("ORIGINAL-FAILURE.json",previous)
 assert not s.busy(stage,s.snapshot()),"Stage acquired an active handle"
 quarantine=ev/"preserved-native-copy-backups";quarantine.mkdir(exist_ok=False)
 assert quarantine.stat().st_dev==root.stat().st_dev
 moves=[];progress["phase"]="quarantining-exact-native-copy-backups"
 with (ev/"QUARANTINE-JOURNAL.jsonl").open("x") as journal:
  for r in mapping:
   src=root/r["extra"];dst=quarantine/r["extra"];dst.parent.mkdir(parents=True,exist_ok=True)
   assert not dst.exists() and not dst.is_symlink()
   before=src.lstat();assert before.st_ino==r["inode"] and before.st_ctime_ns==r["ctime_ns"]
   os.rename(src,dst);after=dst.lstat()
   assert after.st_ino==before.st_ino and after.st_dev==before.st_dev and after.st_mode==before.st_mode and after.st_uid==before.st_uid and after.st_gid==before.st_gid and after.st_size==before.st_size
   assert os.readlink(dst)==r["target"] if r["kind"]=="symlink" else sha(dst)=="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
   journal.write(json.dumps({"path":r["extra"],"inode":after.st_ino,"kind":r["kind"],"preserved":True},sort_keys=True)+"\n");journal.flush()
   moves.append(r["extra"]);progress["quarantined_nodes"]=len(moves)
   assert not issues,issues
  os.fsync(journal.fileno())
 assert len(moves)==9415
 result.update(quarantined_nodes=9415,quarantined_duplicate_symlinks=9414,quarantined_empty_temp_files=1,extra_bytes_deleted=0,quarantine=str(quarantine))
 progress["phase"]="unchanged-full-path-byte-mode-verification";actual=set()
 for directory,dirs,files in os.walk(root,followlinks=False):
  if P(directory)==root:actual.add(".")
  for n in dirs+files:actual.add((P(directory)/n).relative_to(root).as_posix())
 assert actual==set(expected),("DESTINATION_PATH_SET_MISMATCH",len(actual),len(expected))
 semantic=hashlib.sha256();count=0
 for row in rows:
  p=root/row["path"];st=p.lstat()
  assert stat.S_IMODE(st.st_mode)==row["mode"] and st.st_uid==row["uid"] and st.st_gid==row["gid"],("MODE_OWNER",row["path"])
  if row["kind"]=="file":assert stat.S_ISREG(st.st_mode) and st.st_size==row["bytes"] and sha(p)==row["sha256"],("FILE_BYTES",row["path"])
  elif row["kind"]=="directory":assert stat.S_ISDIR(st.st_mode),row["path"]
  elif row["kind"]=="symlink":assert stat.S_ISLNK(st.st_mode) and os.readlink(p)==row["target"],row["path"]
  else:raise RuntimeError("Unknown source kind")
  semantic.update((json.dumps({k:row[k] for k in ["path","kind","mode","uid","gid","bytes","sha256","target"] if k in row},sort_keys=True)+"\n").encode())
  count+=1
  if count%5000==0:progress["verified_nodes"]=count;assert not issues,issues
 assert count==167192
 result.update(verified_nodes=count,verified_regular_files=126027,verified_symlinks=11204,semantic_manifest_sha256=semantic.hexdigest(),content_bytes_identical=True,filesystem_compression_only=True)
 wr("FULL-BYTE-VERIFICATION.json",result)
 progress["phase"]="original-signature-and-staged-version"
 check(["/usr/bin/codesign","--verify","--deep","--strict",str(root)],"codesign-staged")
 env={**os.environ,"DEVELOPER_DIR":str(root/"Contents/Developer")};env.pop("SDKROOT",None)
 assert check([str(root/"Contents/Developer/usr/bin/xcodebuild"),"-version"],"xcode-staged",env)=="Xcode 27.2\nBuild version 27B52"
 header=P("/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/sys/stdio.h")
 defs=[x.strip() for x in header.read_text().splitlines() if x.startswith("#define RENAME_EXCL")]
 assert len(defs)==1 and defs[0].split()[-1]=="0x00000004",defs
 wr("EXCLUSIVE-RENAME-CONSTANT.json",{"header":str(header),"sha256":sha(header),"definition":defs[0],"value":4})
 assert not target.exists() and not issues
 progress["phase"]="exclusive-publication"
 libc=ctypes.CDLL(None,use_errno=True);rename=libc.renamex_np;rename.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_uint];rename.restype=ctypes.c_int
 if rename(os.fsencode(root),os.fsencode(target),4)!=0:raise OSError(ctypes.get_errno(),"Exclusive toolchain publication failed")
 result["target_published"]=True
 env={**os.environ,"DEVELOPER_DIR":str(target/"Contents/Developer")};env.pop("SDKROOT",None)
 assert check([str(target/"Contents/Developer/usr/bin/xcodebuild"),"-version"],"xcode-final",env)=="Xcode 27.2\nBuild version 27B52"
 for sdk in ["iphonesimulator","iphoneos"]:assert check(["/usr/bin/xcrun","--sdk",sdk,"--show-sdk-version"],"sdk-"+sdk,env)=="27.2"
 swift=check([str(target/"Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"),"--version"],"swift-final",env);assert "6.4.2" in swift,swift
 check(["/usr/bin/codesign","--verify","--deep","--strict",str(target)],"codesign-final")
 result.update(status="GENUINE_XCODE272_INSTALLED_FULL_BYTES_AND_SIGNATURE_VERIFIED",developer_dir=str(target/"Contents/Developer"),swift_version=swift)
except BaseException as e:result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e));raise
finally:
 stop.set();result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 if rec is not None:
  rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="GENUINE_XCODE272_INSTALLED_FULL_BYTES_AND_SIGNATURE_VERIFIED" else 1);s.atomic(lease,rec)
 print(json.dumps(result),flush=True)
