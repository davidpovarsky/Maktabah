import pathlib,json,gzip,hashlib,stat,time
from datetime import datetime,timezone
p=pathlib.Path("/mnt/development/otzaria/e4c21e0a/xcode272-custody-01")
r=json.loads((p/"RESULT.json").read_text());assert r["status"]=="COMPLETE_ORIGINAL_XCODE_ARCHIVE_TRANSPORT_VERIFIED"
expected={}
for line in (p/"SOURCE-MANIFEST.jsonl").open():
 v=json.loads(line);expected[v["path"]]=v
archive=pathlib.Path(r["archive"])
seen=set();source_seen=set();extras=[];wrappers=[];count=0;files=0;links=0;payload=0
def read_exact(f,n):
 data=f.read(n)
 if len(data)!=n:raise RuntimeError("Truncated CPIO member")
 return data
with gzip.open(archive,"rb") as f:
 while True:
  header=read_exact(f,76)
  assert header[:6]==b"070707",header[:6]
  n=int(header[59:65],8);size=int(header[65:76],8);mode=int(header[18:24],8)
  raw=read_exact(f,n);assert raw[-1:]==b"\x00"
  name=raw[:-1].decode("utf-8")
  if name=="TRAILER!!!":
   assert size==0
   while f.read(1024*1024):pass
   break
  rel=pathlib.PurePosixPath(name)
  assert not rel.is_absolute() and ".." not in rel.parts and name not in seen,name
  archive_key=rel.as_posix();seen.add(archive_key);count+=1
  if archive_key==".":
   assert stat.S_ISDIR(mode) and size==0
   wrappers.append(archive_key);continue
  if archive_key=="Xcode_27.2.app":key="."
  elif archive_key.startswith("Xcode_27.2.app/"):key=archive_key[len("Xcode_27.2.app/"):]
  elif archive_key=="._Xcode_27.2.app":key=archive_key
  else:raise RuntimeError("Unexpected archive wrapper path: "+archive_key)
  if key not in expected:extras.append(key)
  else:source_seen.add(key)
  if stat.S_ISLNK(mode):
   data=read_exact(f,size).decode("utf-8");links+=1
   assert key in expected and expected[key]["kind"]=="symlink" and expected[key]["target"]==data,key
  else:
   remaining=size
   while remaining:
    n=min(1024*1024,remaining);read_exact(f,n);remaining-=n
   if stat.S_ISREG(mode):files+=1
  payload+=size
missing=sorted(set(expected)-source_seen)
assert not missing,missing[:10]
assert all(pathlib.PurePosixPath(x).name.startswith("._") for x in extras),extras[:10]
result={"status":"CPIO_COMPLETE_SAFE_PATHS_AND_SOURCE_MEMBERS_VERIFIED","at":datetime.now(timezone.utc).isoformat(),"archive_sha256":r["archive_sha256"],"archive_bytes":r["archive_bytes"],"source_manifest_sha256":r["source_manifest_sha256"],"entries":count,"files":files,"symlinks":links,"payload_bytes":payload,"source_nodes":len(expected),"extra_appledouble_members":len(extras),"missing_source_nodes":0,"first_root":".","bundle_prefix":"Xcode_27.2.app","wrapper_directories":wrappers,"prior_attempt":"01 compared wrapper-prefixed names without stripping the observed --keepParent bundle prefix; failed before extraction","destination_restored":False}
(p/"ARCHIVE-PATH-AUDIT-02.json").write_text(json.dumps(result,indent=2))
print(json.dumps(result))
