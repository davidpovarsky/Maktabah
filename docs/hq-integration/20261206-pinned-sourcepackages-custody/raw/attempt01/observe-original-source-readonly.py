from pathlib import Path
import ctypes,datetime,hashlib,json,os,stat,struct,subprocess
B=Path("/Users/m1/builds/otz-integration-release-82e3b3e5")
C=B/"resume-e4c21e0a-native-source-01"
R=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer")
ROOTS=[C/"failed-original-hq02/inputs",C/"canonical-native-route-01/failed-original-hq-e4-02/inputs",C/"original-package-recovery-01/failed-original-hq-e4-04/inputs"]
REF=C/"original-package-recovery-03/failed-original-hq-e4-07/inputs"
EXPECTED={"SourcePackages.tar":(229319680,"9326dcb5cd80169971c77abc6b063a3729927d235509bab47f4c22c5276bc8b4"),"12763481138.zip":(229319830,"9c0eb8afe950b93d40ed78507da45a7050babc39945f7fa3ae47d29db1686fdd")}
def run(a,t=20):
 r=subprocess.run(a,capture_output=True,text=True,timeout=t)
 return {"command":a,"exit_code":r.returncode,"stdout":r.stdout,"stderr":r.stderr}
def digest(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
class AttrList(ctypes.Structure):
 _fields_=[("bitmapcount",ctypes.c_ushort),("reserved",ctypes.c_uint16),("commonattr",ctypes.c_uint32),("volattr",ctypes.c_uint32),("dirattr",ctypes.c_uint32),("fileattr",ctypes.c_uint32),("forkattr",ctypes.c_uint32)]
libc=ctypes.CDLL("/usr/lib/libSystem.B.dylib",use_errno=True)
libc.getattrlist.argtypes=[ctypes.c_char_p,ctypes.POINTER(AttrList),ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong]
def meta(p):
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and p.resolve(strict=True)==p
 a=AttrList(5,0,0x200|0x400,0,0,0,0);buf=ctypes.create_string_buffer(36)
 if libc.getattrlist(os.fsencode(p),ctypes.byref(a),buf,36,0):raise OSError(ctypes.get_errno(),"getattrlist",str(p))
 assert struct.unpack_from("=I",buf.raw)[0]==36
 birth=struct.unpack_from("=qq",buf.raw,4);mtime=struct.unpack_from("=qq",buf.raw,20)
 x=run(["/usr/bin/xattr",str(p)]);acl=run(["/bin/ls","-lde",str(p)])
 assert x["exit_code"]==acl["exit_code"]==0
 return {"bytes":s.st_size,"uid":s.st_uid,"gid":s.st_gid,"mode":stat.S_IMODE(s.st_mode),"flags":s.st_flags,"xattr_names":x["stdout"].splitlines(),"acl_entries":acl["stdout"].splitlines()[1:],"birthtime_ns":birth[0]*10**9+birth[1],"mtime_ns":mtime[0]*10**9+mtime[1]}
def ident(p):
 s=p.lstat();return {"device":s.st_dev,"inode":s.st_ino,"bytes":s.st_size,"mtime_ns":s.st_mtime_ns,"ctime_ns":s.st_ctime_ns,"nlink":s.st_nlink}
def fence():
 ps=run(["/bin/ps","-axo","pid,ppid,command"]);assert ps["exit_code"]==0
 hits=[l for l in ps["stdout"].splitlines()[1:] if any(str(p) in l for p in ROOTS)]
 handles=run(["/usr/sbin/lsof","-nP"]+[str(p/n) for p in ROOTS for n in EXPECTED],25)
 assert not hits and handles["exit_code"]==1 and not handles["stdout"],"Closed-source observation has a live reference"
 return {"process_references":hits,"lsof":handles}
pin=B/".storage-pin";pinsha=digest(pin)
assert pinsha=="559a483c5fb733f0a6ce5c81d7f5ca796af7e0a16a9b896ffa99d14fb4399d0e"
before=fence()
assert subprocess.check_output(["git","rev-parse","HEAD"],cwd=R,text=True).strip()=="cfd745723ca6ed532b6c7b39e01c34c922bb42e1"
records=[];references=[];original=json.loads((C/"CUSTODY-PLAN.json").read_bytes())
for name,(size,sha) in EXPECTED.items():
 old=[x for x in original["failed_hq"] if x["path"]=="inputs/"+name]
 assert len(old)==1 and (old[0]["bytes"],old[0]["sha256"])==(size,sha)
 for root in ROOTS+[REF]:
  p=root/name;id0=ident(p);m=meta(p);h=digest(p)
  assert ident(p)==id0 and meta(p)==m and m["bytes"]==size and h==sha
  assert m["uid"]==501 and m["gid"]==20 and m["mode"]==0o644 and m["flags"]==0 and not m["xattr_names"] and not m["acl_entries"]
  row={"path":str(p),"identity":id0,"metadata":m,"sha256":h,"archive_member":"failed-original-hq02/inputs/"+name}
  (references if root==REF else records).append(row)
owners={}
for rel in ["RESULT.json","canonical-native-route-01/RESULT.json","original-package-recovery-01/RESULT.json","original-package-recovery-03/RESULT.json"]:
 p=C/rel;j=json.loads(p.read_bytes());assert j["state"]=="finished" and j["exit_code"]==0
 owners[rel]={"sha256":digest(p),"state":j["state"],"finished":j["finished"],"pid_at_original_run":j["pid"]}
q=run(["/usr/bin/git","-C",str(R),"grep","-n","-F","-e",str(ROOTS[0]),"-e",str(ROOTS[1]),"-e",str(ROOTS[2]),"HEAD","--","Scripts","Source",".github","tools"],30)
assert q["exit_code"]==1 and not q["stdout"]
after=fence()
assert digest(pin)==pinsha
for row in records+references:assert ident(Path(row["path"]))==row["identity"] and meta(Path(row["path"]))==row["metadata"]
out={"schema":"otzaria-pinned-package-containers-custody/1","at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"host":"Mac2","read_only_observation":True,"source_mutations":0,"retirement_authorized":False,"pin":{"path":str(pin),"sha256":pinsha,"text":pin.read_text(),"unchanged":True},"consumer_source":"cfd745723ca6ed532b6c7b39e01c34c922bb42e1","records":records,"retained_original_pair":references,"closed_owners":owners,"source_dependency":q,"before_fence":before,"after_fence":after,"archive":{"remote":"dev_archive_crypt:evidence/Otzaria/2026-12-06/e4c21e0a/hq02-original-68023/hq02-original-68023.tar.gz","bytes":392746519,"sha256":"b1e1da50101d880d08501e07c9591642a84affae1f7b7da93b71add1a86f1f93","original_custody_plan_sha256":digest(C/"CUSTODY-PLAN.json"),"original_verified_readback_sha256":digest(C/"archive-hq02-01/retry02/stdout.log")},"metadata_scope":"Complete bytes, mode/uid/gid, birthtime_ns,mtime_ns, flags, xattrs and ACL; inode/ctime/access-time are observation identities, not claimed restorable metadata"}
print(json.dumps(out,sort_keys=True))
