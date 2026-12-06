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
PREV=OUT.parent
plan=storage.plan(types.SimpleNamespace(workspace=str(OUT),project="Maktabah / Otzaria",profile="otz-pinned-sourcepackages-exact-metadata-e4c21e0a-02",dependency_file=[]))
rec={**plan,"owner":"/root/build_release","pid":os.getpid(),"child_pid":None,"state":"preparing","started":now(),"estimate_incremental_bytes":64*1024**2,"scope":"Correct exact-nanosecond receipt transport and restore metadata only; reuse genuine archive and complete payload/member evidence","retirement_authorized":False}
locks=[];lease=None;rc=1
try:
 for p in [storage.STATE/"maintenance.lock",storage.CACHE/".scaleway-cache-maintenance.lock",storage.STATE/"locks"/plan["workspace_lock_key"]]:
  f=p.open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
 peers=storage.leases();free=shutil.disk_usage(OUT).free
 required=64*1024**2+4*1024**3+sum(max(0,int(x.get("estimate_incremental_bytes",0))) for x in peers)
 save("ADMISSION.json",{"at":now(),"free_bytes":free,"required_bytes":required,"own_bytes":64*1024**2,"os_margin_bytes":4*1024**3,"peers":peers})
 assert free>=required
 data=json.loads(SOURCE.read_bytes());prior=json.loads((PREV/"SOURCE.json").read_bytes())
 final=json.loads((OUT/"MAC2-FINAL-SOURCE.json").read_bytes())
 assert digest(SOURCE)=="66d2fe915bb180d4c620990fe7792bb7f74532e0fc6ca71c1b856cef0679278f"
 assert final["raw_source_sha256"]==digest(SOURCE) and final["source_pin_unchanged"] and len(final["checks"])==8
 differences=[]
 def compare(a,b,path=""):
  assert type(a)==type(b),"Transport type mismatch: "+path
  if isinstance(a,dict):
   assert set(a)==set(b)
   for k in a:compare(a[k],b[k],path+"/"+k)
  elif isinstance(a,list):
   assert len(a)==len(b)
   for i,(av,bv) in enumerate(zip(a,b)):compare(av,bv,path+"/"+str(i))
  elif a!=b:
   assert path.split("/")[-1] in ("birthtime_ns","mtime_ns","ctime_ns") and isinstance(a,int),"Unexpected non-timestamp source difference: "+path
   differences.append({"path":path,"rounded_attempt01_integer":a,"original_exact_integer":b,"difference":b-a})
 compare(prior,data)
 assert differences
 prior_result=json.loads((PREV/"RESULT.json").read_bytes());closed=json.loads((PREV/"LEASE-CLOSED.json").read_bytes())
 assert closed["state"]=="finished" and closed["exit_code"]==0 and closed["estimate_incremental_bytes"]==0 and closed["child_pid"] is None
 assert prior_result["archive_sha256"]==data["archive"]["sha256"] and prior_result["archive_receipt"]["status"]=="VERIFIED_RESTORE_OK"
 assert digest(PREV/"ZIP-MEMBERSHIP.json")==prior_result["zip_membership_sha256"]
 assert digest(PREV/"TAR-MEMBERSHIP.json")==prior_result["tar_membership_sha256"]
 rec.update(state="running",raw_source_sha256=digest(SOURCE));lease=storage.STATE/"leases"/(plan["job_key"]+".json");assert not lease.exists();storage.atomic(lease,rec);save("START.json",rec)
 save("PRECISION-FAILURE-DIAGNOSIS.json",{"prior_source_sha256":digest(PREV/"SOURCE.json"),"exact_original_source_sha256":digest(SOURCE),"differences":differences,"cause":"Original Python stdout preserves integer nanoseconds; intermediary JavaScript JSON.parse/JSON.stringify rounded them. This continuation transports the original stdout bytes as an opaque string.","prior_metadata_complete_claim_superseded":True,"source_files_unchanged":True})
 payloads={}
 for row in data["retained_original_pair"]:
  p=PREV/"restored"/Path(row["path"]).name
  assert p.is_file() and not p.is_symlink() and p.resolve(strict=True)==p and p.stat().st_size==row["metadata"]["bytes"]
  assert digest(p)==row["sha256"]
  payloads[p.name]={"path":str(p),"sha256":row["sha256"],"bytes":p.stat().st_size,"inode":p.stat().st_ino}
 proofs=[]
 for row in data["records"]:
  p=Path(payloads[Path(row["path"]).name]["path"])
  apply_metadata(p,row["metadata"]);observed=metadata(p)
  assert observed==row["metadata"],"Exact Darwin metadata differs; no rounding or normalization allowed"
  proofs.append({"source":row["path"],"restored_payload":str(p),"expected_metadata":row["metadata"],"observed_metadata":observed,"metadata_equal":True,"sha256":row["sha256"],"at":now()})
 for item in payloads.values():
  p=Path(item["path"]);assert p.stat().st_ino==item["inode"] and p.stat().st_size==item["bytes"] and digest(p)==item["sha256"]
 save("EXACT-DARWIN-METADATA-RESTORE.json",{"proofs":proofs,"integer_precision":"Original exact Python JSON integers; never parsed through JavaScript Number","sequential_two_payload_restore_of_all_six_metadata_records":True,"source_mutations":0})
 save("RESULT.json",{"status":"SIX_PINNED_CONTAINERS_EXACT_BYTES_AND_DARWIN_METADATA_RESTORABLE","finished":now(),"raw_source_sha256":digest(SOURCE),"final_mac2_identity_receipt_sha256":digest(OUT/"MAC2-FINAL-SOURCE.json"),"metadata_receipt_sha256":digest(OUT/"EXACT-DARWIN-METADATA-RESTORE.json"),"prior_result_sha256":digest(PREV/"RESULT.json"),"prior_closed_lease_sha256":digest(PREV/"LEASE-CLOSED.json"),"prior_archive_receipt":prior_result["archive_receipt"],"zip_membership_sha256":prior_result["zip_membership_sha256"],"tar_membership_sha256":prior_result["tar_membership_sha256"],"files":6,"metadata_variants":len(proofs),"retirement_authorized":False,"source_pin_preserved_verbatim":True,"source_mutations":0,"native_credit":False,"attempt01_precision_failure_preserved":True,"current_exact_retirement_eligibility_not_granted":True})
 rc=0
except BaseException as e:
 traceback.print_exc();save("FAILURE.json",{"at":now(),"type":type(e).__name__,"error":str(e),"source_mutations":0,"retirement_authorized":False})
finally:
 rec.update(state="finished",finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,free_after=shutil.disk_usage(OUT).free)
 if lease:storage.atomic(lease,rec)
 save("LEASE-CLOSED.json",rec)
 for f in reversed(locks):f.close()
 print(json.dumps(rec),flush=True)
raise SystemExit(rc)
