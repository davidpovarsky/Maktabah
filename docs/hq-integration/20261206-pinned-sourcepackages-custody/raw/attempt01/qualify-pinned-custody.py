from pathlib import Path
import ctypes,datetime,fcntl,hashlib,json,os,shutil,signal,stat,struct,subprocess,sys,tarfile,time,traceback,types,zipfile
OUT=Path(__file__).resolve().parent
SOURCE=OUT/"SOURCE.json"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(n,v):
 p=OUT/n;q=p.with_name(p.name+".tmp-"+str(os.getpid()));q.write_text(json.dumps(v,sort_keys=True,indent=2)+"\n");q.replace(p)
def digest(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
def run(a,t=20):
 r=subprocess.run(a,capture_output=True,text=True,timeout=t)
 return {"command":a,"exit_code":r.returncode,"stdout":r.stdout,"stderr":r.stderr}
class AttrList(ctypes.Structure):
 _fields_=[("bitmapcount",ctypes.c_ushort),("reserved",ctypes.c_uint16),("commonattr",ctypes.c_uint32),("volattr",ctypes.c_uint32),("dirattr",ctypes.c_uint32),("fileattr",ctypes.c_uint32),("forkattr",ctypes.c_uint32)]
libc=ctypes.CDLL("/usr/lib/libSystem.B.dylib",use_errno=True)
libc.getattrlist.argtypes=[ctypes.c_char_p,ctypes.POINTER(AttrList),ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong]
libc.setattrlist.argtypes=libc.getattrlist.argtypes
def metadata(p):
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and p.resolve(strict=True)==p
 a=AttrList(5,0,0x200|0x400,0,0,0,0);buf=ctypes.create_string_buffer(36)
 if libc.getattrlist(os.fsencode(p),ctypes.byref(a),buf,36,0):raise OSError(ctypes.get_errno(),"getattrlist",str(p))
 assert struct.unpack_from("=I",buf.raw)[0]==36
 birth=struct.unpack_from("=qq",buf.raw,4);mtime=struct.unpack_from("=qq",buf.raw,20)
 x=run(["/usr/bin/xattr",str(p)]);acl=run(["/bin/ls","-lde",str(p)])
 assert x["exit_code"]==acl["exit_code"]==0
 return {"bytes":s.st_size,"uid":s.st_uid,"gid":s.st_gid,"mode":stat.S_IMODE(s.st_mode),"flags":s.st_flags,"xattr_names":x["stdout"].splitlines(),"acl_entries":acl["stdout"].splitlines()[1:],"birthtime_ns":birth[0]*10**9+birth[1],"mtime_ns":mtime[0]*10**9+mtime[1]}
def apply_metadata(p,m):
 assert m["xattr_names"]==m["acl_entries"]==[] and m["flags"]==0
 assert (m["uid"],m["gid"])==(os.getuid(),os.getgid())
 os.chmod(p,m["mode"])
 a=AttrList(5,0,0x200|0x400,0,0,0,0)
 raw=struct.pack("=qqqq",*divmod(m["birthtime_ns"],10**9),*divmod(m["mtime_ns"],10**9));buf=ctypes.create_string_buffer(raw)
 if libc.setattrlist(os.fsencode(p),ctypes.byref(a),buf,len(raw),0):raise OSError(ctypes.get_errno(),"setattrlist",str(p))
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(OUT),project="Maktabah / Otzaria",profile="otz-pinned-sourcepackages-custody-readback-e4c21e0a-01",dependency_file=[]))
rec={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":1024**3,"scope":"Read-only six pinned source containers on Mac2; new Mac1 restoration only; no retirement, native build/test or source mutation","retirement_authorized":False}
locks=[];lease=None;child=None;rc=1
try:
 for p in [storage.STATE/"maintenance.lock",storage.CACHE/".scaleway-cache-maintenance.lock",storage.STATE/"locks"/plan["workspace_lock_key"]]:
  f=p.open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 peers=storage.leases();free=shutil.disk_usage(OUT).free
 required=rec["estimate_incremental_bytes"]+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"own_bytes":1024**3,"os_margin_bytes":4*1024**3,"peers":peers,"locks":[f.name for f in locks]})
 assert free>=required,"Original 1Gi readback forecast plus 4Gi OS and actual peers does not fit"
 data=json.loads(SOURCE.read_bytes());assert len(data["records"])==6 and len(data["retained_original_pair"])==2 and data["retirement_authorized"] is False
 assert data["pin"]["sha256"]=="559a483c5fb733f0a6ce5c81d7f5ca796af7e0a16a9b896ffa99d14fb4399d0e" and data["pin"]["unchanged"] is True
 helper=Path("/Users/m1/.local/bin/archive-object.py");assert helper.is_file() and helper.resolve(strict=True)==helper and helper.stat().st_uid==501
 rec.update(state="running",source_sha256=digest(SOURCE),archive_helper_sha256=digest(helper))
 lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists();storage.atomic(lease,rec);save("START.json",rec)
 archive=data["archive"];dest=OUT/"readback-hq02.tar.gz"
 command=["/opt/homebrew/opt/python@3.12/bin/python3.12","-B",str(helper),"get","--remote",archive["remote"],"--sha256",archive["sha256"],"--dest",str(dest)]
 save("ARCHIVE-GET-COMMAND.json",{"argv":command,"helper_sha256":rec["archive_helper_sha256"],"timeout_seconds":300,"known_archive_bytes":archive["bytes"]})
 with (OUT/"archive-get.stdout").open("xb") as so,(OUT/"archive-get.stderr").open("xb") as se:
  child=subprocess.Popen(command,stdout=so,stderr=se,stdin=subprocess.DEVNULL,start_new_session=True)
  rec["child_pid"]=child.pid;storage.atomic(lease,rec);print(json.dumps({"at":now(),"phase":"ORIGINAL_ENCRYPTED_ARCHIVE_READBACK","pid":child.pid}),flush=True)
  deadline=time.monotonic()+300
  while child.poll() is None:
   if time.monotonic()>deadline:raise TimeoutError("Original immutable archive helper exceeded bounded 300 seconds")
   peers_now=[x for x in storage.leases() if x.get("job_key")!=plan["job_key"]]
   floor=4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers_now)
   assert shutil.disk_usage(OUT).free>=floor,"Original OS and peer floors reached during own readback"
   time.sleep(2)
  get_rc=child.returncode
 child=None;rec["child_pid"]=None;storage.atomic(lease,rec)
 assert get_rc==0,"Original encrypted archive helper rejected or failed; exact logs retained"
 replies=[]
 for line in (OUT/"archive-get.stdout").read_text().splitlines():
  try:replies.append(json.loads(line))
  except json.JSONDecodeError:pass
 assert replies,"Original archive helper returned no JSON receipt"
 reply=replies[-1]
 assert reply["status"]=="VERIFIED_RESTORE_OK" and reply["sha256"]==archive["sha256"] and reply["bytes"]==archive["bytes"]
 assert dest.stat().st_size==archive["bytes"] and digest(dest)==archive["sha256"]
 restored=OUT/"restored";restored.mkdir()
 expected={Path(x["path"]).name:x for x in data["retained_original_pair"]}
 outer_members={}
 with tarfile.open(dest,"r:gz") as tf:
  all_members=tf.getmembers()
  for name,row in expected.items():
   selected=[m for m in all_members if m.name==row["archive_member"]]
   assert len(selected)==1 and selected[0].isreg() and selected[0].size==row["metadata"]["bytes"]
   m=selected[0];p=restored/name
   with tf.extractfile(m) as f,p.open("xb") as g:shutil.copyfileobj(f,g,1024*1024)
   assert digest(p)==row["sha256"]
   outer_members[name]={"member":m.name,"size":m.size,"mode":m.mode,"uid":m.uid,"gid":m.gid,"mtime":m.mtime,"pax_headers":m.pax_headers,"sha256":row["sha256"]}
 save("OUTER-ARCHIVE-MEMBERS.json",{"archive_sha256":archive["sha256"],"total_members":len(all_members),"selected":outer_members})
 # Verify the complete original ZIP relationship without extracting a second TAR.
 zp=restored/"12763481138.zip";tp=restored/"SourcePackages.tar"
 with zipfile.ZipFile(zp) as z:
  info=z.infolist();assert len(info)==1 and info[0].filename=="SourcePackages.tar" and info[0].file_size==tp.stat().st_size
  h=hashlib.sha256();count=0
  with z.open(info[0]) as f:
   for b in iter(lambda:f.read(1024*1024),b""):h.update(b);count+=len(b)
  assert count==tp.stat().st_size and h.hexdigest()==expected["SourcePackages.tar"]["sha256"]
  zip_receipt={"members":[{"name":x.filename,"file_size":x.file_size,"compress_size":x.compress_size,"CRC":x.CRC,"external_attr":x.external_attr,"date_time":x.date_time} for x in info],"complete_member_read":True,"payload_sha256":h.hexdigest()}
 save("ZIP-MEMBERSHIP.json",zip_receipt)
 # Read every original TAR payload; no inner package extraction or cache mutation.
 member_manifest=[];payload_bytes=0
 with tarfile.open(tp,"r:") as tf:
  for m in tf:
   row={"name":m.name,"type":m.type.decode("ascii"),"size":m.size,"mode":m.mode,"uid":m.uid,"gid":m.gid,"mtime":m.mtime,"linkname":m.linkname,"pax_headers":m.pax_headers}
   if m.isreg():
    h=hashlib.sha256();n=0
    with tf.extractfile(m) as f:
     for b in iter(lambda:f.read(1024*1024),b""):h.update(b);n+=len(b)
    assert n==m.size;row["sha256"]=h.hexdigest();payload_bytes+=n
   member_manifest.append(row)
 save("TAR-MEMBERSHIP.json",{"source_sha256":expected["SourcePackages.tar"]["sha256"],"member_count":len(member_manifest),"regular_payload_bytes":payload_bytes,"all_regular_member_bytes_read":True,"members":member_manifest})
 proofs=[]
 for row in data["records"]:
  p=restored/Path(row["path"]).name
  apply_metadata(p,row["metadata"]);observed=metadata(p);sha=digest(p)
  assert observed==row["metadata"] and sha==row["sha256"]
  proofs.append({"original_path":row["path"],"restored_payload":str(p),"metadata_equal":True,"expected_metadata":row["metadata"],"actual_metadata":observed,"sha256":sha,"full_bytes_verified":p.stat().st_size,"at":now()})
 save("DARWIN-METADATA-RESTORE.json",{"proofs":proofs,"sequential_two_payload_restore_of_all_six_metadata_records":True,"source_files_modified":False})
 assert digest(SOURCE)==rec["source_sha256"]
 save("RESULT.json",{"status":"SIX_PINNED_CONTAINERS_FULL_BYTES_AND_DARWIN_METADATA_RESTORABLE","finished":now(),"source_receipt_sha256":rec["source_sha256"],"archive_receipt":reply,"archive_sha256":digest(dest),"files":6,"logical_bytes":sum(x["metadata"]["bytes"] for x in data["records"]),"tar_member_count":len(member_manifest),"tar_regular_payload_bytes":payload_bytes,"zip_membership_sha256":digest(OUT/"ZIP-MEMBERSHIP.json"),"tar_membership_sha256":digest(OUT/"TAR-MEMBERSHIP.json"),"darwin_metadata_restore_sha256":digest(OUT/"DARWIN-METADATA-RESTORE.json"),"retirement_authorized":False,"source_pin_preserved_verbatim":True,"source_mutations":0,"native_credit":False,"actual_fresh_mac2_final_identity_check_required_before_any_later_decision":True})
 rc=0
except BaseException as e:
 traceback.print_exc();save("FAILURE.json",{"at":now(),"type":type(e).__name__,"error":str(e),"source_mutations":0,"retirement_authorized":False})
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGTERM)
  try:child.wait(timeout=8)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait(timeout=8)
finally:
 rec.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_after=shutil.disk_usage(OUT).free)
 if lease:storage.atomic(lease,rec)
 save("LEASE-CLOSED.json",rec)
 for f in reversed(locks):f.close()
 print(json.dumps(rec),flush=True)
raise SystemExit(rc)
