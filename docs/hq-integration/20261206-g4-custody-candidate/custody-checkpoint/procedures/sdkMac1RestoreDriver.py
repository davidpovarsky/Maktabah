import os,sys,pathlib,json,time,hashlib,zipfile,ctypes,struct,stat,argparse,fcntl,importlib.util,socket
os.nice(10);sys.dont_write_bytecode=True
root=pathlib.Path("/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a")
root.mkdir(exist_ok=False);(root/"inputs").mkdir();(root/".storage-pin").write_text("Otzaria original SDK immutable archive and metadata restore custody; no native SDK acceptance.\n")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="original-sdk-archive-metadata-restore",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peer=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=4*1024**3
assert free>=growth+peer+4*1024**3,("CAPACITY_HOLD",free,peer,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False};s.atomic(lease,rec)
value={"status":"RUNNING","phase":"WAIT_AUTHORIZED_TRANSFER","host":socket.gethostname(),"started":s.utc(),"lease":str(lease),"growth_budget_bytes":growth,"peer_bytes":peer,"free_before":free,"sdk_build_or_test_run":False,"original_source_mutation":False}
def write(name,v):(root/name).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for c in iter(lambda:f.read(8*1024*1024),b""):h.update(c)
 return h.hexdigest()
write("RESULT.json",value);print(json.dumps({"phase":value["phase"],"pid":os.getpid(),"root":str(root),"lease":str(lease)}),flush=True)
try:
 deadline=time.time()+600
 while not (root/"UPLOAD-COMPLETE.json").is_file():
  assert time.time()<deadline,"Authorized transfer did not finish within finite window"
  time.sleep(2)
 inp=root/"inputs";archive=inp/"framework.zip.partial"
 assert sha(archive)=="2aa4fc08a95fe10522dd743b285566f6f647fb06884728d486d9175106069be0"
 assert sha(inp/"SOURCE-METADATA.json")=="e9694a82af35d3ebbd7106add4f0d365398675ebcb060b5ea3865519950eee47"
 adaptation=json.loads((inp/"METADATA-HELPER-ADAPTATION.json").read_bytes())
 assert sha(inp/"metadata_observer_portable.py")==adaptation["portable_helper_sha256"]
 assert adaptation["all_original_metadata_function_and_class_asts_unchanged"] is True
 archive.rename(inp/"framework.zip");archive=inp/"framework.zip"
 spec=importlib.util.spec_from_file_location("metadata_observer_portable",inp/"metadata_observer_portable.py");obs=importlib.util.module_from_spec(spec);spec.loader.exec_module(obs)
 rows=json.loads((inp/"SOURCE-METADATA.json").read_bytes())["files"]
 assert len(rows)==11484
 files={k:v for k,v in rows.items() if v["kind"]=="file"};dirs={k:v for k,v in rows.items() if v["kind"]=="directory"}
 assert len(files)==9481 and sum(v["bytes"] for v in files.values())==2139397840
 assert all(v["uid"]==os.getuid()==501 and v["gid"]==os.getgid()==20 and v["flags"]==0 and not v["xattrs"] and v["acl"]["present"] is False for v in rows.values())
 assert all(v["nlink"]==1 for v in files.values())
 target=root/"restored-distribution";target.mkdir()
 for name in sorted(dirs,key=lambda x:(len(pathlib.PurePosixPath(x).parts),x)):
  path=pathlib.PurePosixPath(name)
  assert not path.is_absolute() and ".." not in path.parts
  if name!=".":(target/name).mkdir()
 value.update(phase="RESTORE_ALL_ORIGINAL_SDK_BYTES");write("RESULT.json",value)
 with zipfile.ZipFile(archive) as z:
  names=z.namelist();assert len(names)==len(set(names)) and set(names)==set(files)
  for number,(name,row) in enumerate(files.items()):
   path=pathlib.PurePosixPath(name);assert not path.is_absolute() and ".." not in path.parts
   dest=target/name;h=hashlib.sha256();count=0
   with z.open(name) as src,dest.open("xb") as out:
    for part in iter(lambda:src.read(4*1024*1024),b""):out.write(part);h.update(part);count+=len(part)
   assert count==row["bytes"] and h.hexdigest()==row["sha256"],name
   if number%1000==0:
    value.update(restored_files=number+1);write("RESULT.json",value)
 lib=obs.lib;lib.setattrlist.argtypes=[ctypes.c_char_p,ctypes.POINTER(obs.AttrList),ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong];lib.setattrlist.restype=ctypes.c_int
 def metadata(p,row):
  assert p.lstat().st_uid==row["uid"] and p.lstat().st_gid==row["gid"]
  os.chmod(p,row["mode"],follow_symlinks=False)
  os.utime(p,ns=(p.stat().st_atime_ns,row["mtime_ns"]),follow_symlinks=False)
  if obs.birthtime_ns(p,row["mtime_ns"])!=row["birthtime_ns"]:
   v=row["birthtime_ns"];raw=struct.pack("=qq",v//1000000000,v%1000000000);buf=ctypes.create_string_buffer(raw);attrs=obs.AttrList(5,0,0x200,0,0,0,0)
   assert lib.setattrlist(os.fsencode(p),ctypes.byref(attrs),buf,len(raw),0x801)==0,("BIRTHTIME_RESTORE_FAILED",name,ctypes.get_errno())
 value.update(phase="RESTORE_AND_COMPARE_FULL_ORIGINAL_METADATA");write("RESULT.json",value)
 for name,row in files.items():metadata(target/name,row)
 for name in sorted(dirs,key=lambda x:(len(pathlib.PurePosixPath(x).parts),x),reverse=True):metadata(target/name,dirs[name])
 actual=obs.snapshot(target)
 differences=[name for name in set(rows)|set(actual) if name not in rows or name not in actual or obs.equivalence({name:rows[name]})!=obs.equivalence({name:actual[name]})]
 if differences:write("METADATA-DIFFERENCES.json",{name:{"source":rows.get(name),"restored":actual.get(name)} for name in differences})
 assert not differences,("Full metadata restore differs",differences[:10])
 write("RESTORED-METADATA.json",{"files":actual,"host":socket.gethostname(),"source_metadata_sha256":sha(inp/"SOURCE-METADATA.json")})
 value.update(status="FULL_SDK_BYTES_AND_METADATA_RESTORE_PASS",phase="COMPLETE",files=len(files),directories=len(dirs),logical_bytes=sum(v["bytes"] for v in files.values()),archive_sha256=sha(archive),restored_metadata_sha256=sha(root/"RESTORED-METADATA.json"),metadata_helper_sha256=sha(inp/"metadata_observer_portable.py"),original_qualification_sha256=sha(target/"QUALIFICATION.json"),original_sdk_host_credit_transferred=False,retirement_performed=False)
except BaseException as e:
 value.update(status="FAIL",error=repr(e));raise
finally:
 value.update(finished=s.utc(),free_after=s.free());write("RESULT.json",value)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if value["status"]=="FULL_SDK_BYTES_AND_METADATA_RESTORE_PASS" else 1);s.atomic(lease,rec)
print(json.dumps(value),flush=True)
