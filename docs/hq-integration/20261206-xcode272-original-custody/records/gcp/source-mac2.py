import os,sys,pathlib,json,hashlib,subprocess,stat,time,argparse,fcntl,socket
sys.dont_write_bytecode=True
os.nice(15)
P=pathlib.Path
ev=P("/Users/m1/builds/otz-xcode272-custody-e4c21e0a-01")
root=P("/Applications/Xcode_27.2.app")
assert socket.gethostname()=="b9c3396a-d75c-4700-870e-9cb7387c97ae"
assert root.is_dir() and not root.is_symlink() and root.stat().st_uid==os.getuid()==501
sys.path.insert(0,"/Users/m1/.local/share/mac-storage")
import mac_storage as s
s.init()
plan=s.plan(argparse.Namespace(workspace=str(ev),project="Otzaria",profile="xcode272-original-custody-readonly01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a")
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
growth=128*1024**2
peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases())
free=s.free()
assert free>=4*1024**3+growth+peers,("CAPACITY_HOLD",free,growth,peers)
lease=s.STATE/"leases"/(plan["job_key"]+".json")
rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False}
s.atomic(lease,rec)
result={"status":"RUNNING","started":s.utc(),"source":str(root),"source_host":socket.gethostname(),"source_modified":False,"native_build":False,"lease":str(lease),"free_before":free,"growth_budget_bytes":growth,"peer_bytes":peers}
child=None
def wr(name,value):
 (ev/name).write_text(json.dumps(value,indent=2,sort_keys=True)+"\n")
def sha(path):
 h=hashlib.sha256()
 with path.open("rb") as f:
  for data in iter(lambda:f.read(4*1024*1024),b""):h.update(data)
 return h.hexdigest()
def manifest(destination=None):
 h=hashlib.sha256();count=0;files=0;total=0;allocated=0
 out=destination.open("wb") if destination else None
 try:
  for directory,dirs,names in os.walk(root,followlinks=False):
   dirs.sort();names.sort()
   entries=[P(directory)] if P(directory)==root else []
   entries.extend(P(directory)/n for n in sorted(dirs+names))
   for path in entries:
    st=path.lstat()
    row={"path":path.relative_to(root).as_posix(),"mode":stat.S_IMODE(st.st_mode),"uid":st.st_uid,"gid":st.st_gid,"inode":st.st_ino,"device":st.st_dev,"mtime_ns":st.st_mtime_ns,"ctime_ns":st.st_ctime_ns,"flags":st.st_flags,"nlink":st.st_nlink}
    if stat.S_ISLNK(st.st_mode):
     row.update(kind="symlink",target=os.readlink(path))
     assert os.path.commonpath([str(root),str(path.resolve())])==str(root),str(path)
    elif stat.S_ISDIR(st.st_mode):row["kind"]="directory"
    elif stat.S_ISREG(st.st_mode):
     row.update(kind="file",bytes=st.st_size,sha256=sha(path))
     files+=1;total+=st.st_size;allocated+=st.st_blocks*512
    else:raise RuntimeError("Unsupported bundle node: "+str(path))
    line=(json.dumps(row,sort_keys=True,separators=(",",":"))+"\n").encode()
    h.update(line)
    if out:out.write(line)
    count+=1
    if count%10000==0:wr("PROGRESS.json",{"phase":"source-before" if out else "source-after","nodes":count,"files":files,"at":s.utc()})
 finally:
  if out:out.close()
 return {"sha256":h.hexdigest(),"nodes":count,"files":files,"logical_bytes":total,"allocated_file_bytes":allocated}
try:
 env={**os.environ,"DEVELOPER_DIR":str(root/"Contents/Developer")}
 env.pop("SDKROOT",None)
 version=subprocess.run([str(root/"Contents/Developer/usr/bin/xcodebuild"),"-version"],text=True,capture_output=True,env=env,timeout=30,check=True)
 assert version.stdout.strip()=="Xcode 27.2\nBuild version 27B52",version.stdout
 result["xcode_version"]=version.stdout.strip()
 for label in ("before","after"):
  if label=="before":
   before=manifest(ev/"SOURCE-MANIFEST.jsonl")
   assert before["files"]==126027 and before["logical_bytes"]==10348704014,before
   result["source_before"]=before
  else:
   after=manifest()
   assert after==before,("SOURCE_CHANGED",before,after)
   result["source_after"]=after
  p=subprocess.run(["/usr/bin/codesign","--verify","--deep","--strict",str(root)],text=True,capture_output=True,timeout=180)
  (ev/("codesign-"+label+".stdout")).write_text(p.stdout)
  (ev/("codesign-"+label+".stderr")).write_text(p.stderr)
  assert p.returncode==0,("SIGNATURE_FAILED",label,p.stderr[:1000])
  if label=="after":break
  wr("PROGRESS.json",{"phase":"streaming-original-bundle","at":s.utc(),"source_before":before})
  digest=hashlib.sha256();size=0
  with (ev/"ditto.stderr").open("wb") as err:
   child=subprocess.Popen(["/usr/bin/ditto","-c","-z","--keepParent","--rsrc","--extattr","--acl",str(root),"-"],stdout=subprocess.PIPE,stderr=err,env=env)
   rec.update(child_pid=child.pid);s.atomic(lease,rec)
   for data in iter(lambda:child.stdout.read(1024*1024),b""):
    digest.update(data);size+=len(data)
    sys.stdout.buffer.write(data);sys.stdout.buffer.flush()
    if size>12*1024**3:raise RuntimeError("Archive exceeds admitted transfer bound")
   code=child.wait(timeout=60)
   assert code==0,("DITTO_FAILED",code)
   child=None
  rec.update(child_pid=None);s.atomic(lease,rec)
  result.update(archive_sha256=digest.hexdigest(),archive_bytes=size,archive_format="original ditto gzip CPIO",copied_complete_bundle=True)
  wr("ARCHIVE.json",{k:result[k] for k in ("archive_sha256","archive_bytes","archive_format")})
 result.update(status="ORIGINAL_BUNDLE_ARCHIVE_STREAMED_AND_SOURCE_UNCHANGED",destination_restored=False)
except BaseException as e:
 result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e))
 raise
finally:
 if child is not None and child.poll() is None:
  child.terminate()
  try:child.wait(timeout=20)
  except subprocess.TimeoutExpired:child.kill();child.wait()
 result.update(finished=s.utc(),free_after=s.free())
 wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="ORIGINAL_BUNDLE_ARCHIVE_STREAMED_AND_SOURCE_UNCHANGED" else 1)
 s.atomic(lease,rec)
 print(json.dumps(result),file=sys.stderr,flush=True)
