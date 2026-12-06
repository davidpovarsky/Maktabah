import sys,os,pathlib,json,hashlib,tarfile,io,subprocess,socket,argparse,fcntl,datetime
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path
base=P("/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a")
root=base/"archive-01";root.mkdir(exist_ok=False)
(root/".storage-pin").write_text("Original SDK immutable encrypted custody and full readback, preserve until reviewed.\n")
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(8*1024*1024),b""):h.update(b)
 return h.hexdigest()
def write(n,v):(root/n).write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="original-sdk-encrypted-custody-readback",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(v.get("estimate_incremental_bytes",0)) for v in s.leases());growth=2*1024**3
assert free>=growth+peers+4*1024**3,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False};s.atomic(lease,rec)
result={"status":"RUNNING","phase":"SOURCE_BINDING","started":s.utc(),"host":socket.gethostname(),"free_before":free,"peer_bytes":peers,"growth_budget_bytes":growth,"lease":str(lease),"source_mutation":False,"local_retirement":False,"sdk_native_execution":False}
write("RESULT.json",result)
try:
 restore=json.loads((base/"RESULT.json").read_bytes())
 assert restore["status"]=="FULL_SDK_BYTES_AND_METADATA_RESTORE_PASS" and restore["files"]==9481 and restore["directories"]==2003
 assert restore["original_sdk_host_credit_transferred"] is False
 members={"sdk/framework.zip":base/"inputs/framework.zip",
 "source/SOURCE-METADATA.json":base/"inputs/SOURCE-METADATA.json",
 "source/FRAMEWORK-PAYLOAD.json":base/"inputs/FRAMEWORK-PAYLOAD.json",
 "source/METADATA-HELPER-ADAPTATION.json":base/"inputs/METADATA-HELPER-ADAPTATION.json",
 "source/metadata_observer_portable.py":base/"inputs/metadata_observer_portable.py",
 "source/metadata_observer_v2.original.py":base/"inputs/metadata_observer_v2.original.py",
 "source/RESULT.json":base/"inputs/RESULT.json",
 "restore/RESTORED-METADATA.json":base/"RESTORED-METADATA.json",
 "restore/RESULT.json":base/"RESULT.json"}
 inventory={}
 for name,p in members.items():
  assert p.is_file() and not p.is_symlink()
  z=p.stat()
  inventory[name]={"bytes":z.st_size,"sha256":sha(p),"mode":z.st_mode&0o7777,"identity":[z.st_dev,z.st_ino,z.st_size,z.st_mtime_ns,z.st_ctime_ns]}
 assert inventory["sdk/framework.zip"]["sha256"]=="2aa4fc08a95fe10522dd743b285566f6f647fb06884728d486d9175106069be0"
 assert inventory["source/SOURCE-METADATA.json"]["sha256"]=="e9694a82af35d3ebbd7106add4f0d365398675ebcb060b5ea3865519950eee47"
 write("MEMBER-MANIFEST.json",{"schema":1,"members":inventory,"full_metadata_restore_job":"job_03dae573980c","native_credit_transferred":False})
 archive=root/"Original-Application50b-Debug-SDK-custody-20261206.tar.gz"
 with tarfile.open(archive,"w:gz",compresslevel=1) as t:
  for name,p in members.items():t.add(p,arcname=name,recursive=False)
  t.add(root/"MEMBER-MANIFEST.json",arcname="MEMBER-MANIFEST.json",recursive=False)
 for name,p in members.items():
  z=p.stat();assert inventory[name]["identity"]==[z.st_dev,z.st_ino,z.st_size,z.st_mtime_ns,z.st_ctime_ns] and inventory[name]["sha256"]==sha(p)
 checksum=sha(archive);size=archive.stat().st_size
 helper=P("/Users/m1/.local/bin/archive-object.py")
 result.update(phase="ENCRYPTED_IMMUTABLE_PUT_AND_REMOTE_READBACK",archive=str(archive),archive_sha256=checksum,archive_bytes=size,archive_helper_sha256=sha(helper));write("RESULT.json",result)
 def command(label,args,timeout):
  with (root/(label+".stdout")).open("w") as out,(root/(label+".stderr")).open("w") as err:
   p=subprocess.Popen(args,stdout=out,stderr=err)
   rec.update(child_pid=p.pid);s.atomic(lease,rec)
   try:code=p.wait(timeout=timeout)
   except subprocess.TimeoutExpired:
    p.terminate()
    try:p.wait(timeout=30)
    except subprocess.TimeoutExpired:p.kill();p.wait()
    raise
   finally:rec.update(child_pid=None);s.atomic(lease,rec)
  assert code==0,(label,code)
  lines=(root/(label+".stdout")).read_text().splitlines()
  return json.loads(lines[-1])
 put=command("put",["/usr/bin/python3",str(helper),"put","--category","archives","--subpath","otzaria/e4c21e0a/original-application50b-debug03-custody","--source",str(archive)],900)
 assert put["status"]=="VERIFIED_OFFLOAD_OK" and put["sha256"]==checksum and put["bytes"]==size and put["local_deleted"] is False
 write("PUT-VERIFIED.json",put)
 result.update(phase="RESTORE_ENCRYPTED_REMOTE_OBJECT",remote=put["remote"]);write("RESULT.json",result)
 restored=root/"readback"/archive.name
 get=command("get",["/usr/bin/python3",str(helper),"get","--remote",put["remote"],"--sha256",checksum,"--dest",str(restored)],600)
 assert get["status"]=="VERIFIED_RESTORE_OK" and sha(restored)==checksum
 manifest_sha=sha(root/"MEMBER-MANIFEST.json")
 expected={**inventory,"MEMBER-MANIFEST.json":{"bytes":(root/"MEMBER-MANIFEST.json").stat().st_size,"sha256":manifest_sha}}
 observed={}
 with tarfile.open(restored,"r:gz") as t:
  infos=t.getmembers();assert len(infos)==len(expected) and len(set(v.name for v in infos))==len(infos)
  assert {v.name for v in infos}==set(expected)
  for info in infos:
   assert info.isfile()
   h=hashlib.sha256();count=0
   with t.extractfile(info) as f:
    for part in iter(lambda:f.read(8*1024*1024),b""):h.update(part);count+=len(part)
   assert count==expected[info.name]["bytes"] and h.hexdigest()==expected[info.name]["sha256"],info.name
   observed[info.name]={"bytes":count,"sha256":h.hexdigest()}
 write("READBACK-MEMBERS.json",observed);write("GET-VERIFIED.json",get)
 result.update(status="ENCRYPTED_ARCHIVE_READBACK_RESTORE_PASS",phase="COMPLETE",member_count=len(expected),full_source_files=restore["files"],full_source_directories=restore["directories"],source_framework_sha256=restore["archive_sha256"],source_metadata_sha256="e9694a82af35d3ebbd7106add4f0d365398675ebcb060b5ea3865519950eee47",full_metadata_restore_receipt_sha256=inventory["restore/RESULT.json"]["sha256"],readback_members_sha256=sha(root/"READBACK-MEMBERS.json"),full_metadata_restore_reused_by_exact_archived_input_identity=True)
except BaseException as e:
 result.update(status="FAILED_OR_HELD",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());write("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="ENCRYPTED_ARCHIVE_READBACK_RESTORE_PASS" else 1);s.atomic(lease,rec)
print(json.dumps(result),flush=True)
