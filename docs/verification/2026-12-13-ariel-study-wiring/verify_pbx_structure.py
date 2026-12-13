import sys,base64,zlib,subprocess,json,hashlib,re,datetime
b=zlib.decompress(base64.b64decode(sys.argv[1])); plans=json.loads(sys.argv[2])
p=subprocess.run(["/usr/bin/plutil","-convert","json","-o","-","--","-"],input=b,capture_output=True,timeout=15)
assert p.returncode==0,p.stderr.decode()
d=json.loads(p.stdout);o=d["objects"];checks=[]
for item in plans:
 ref=item["ref"]; f=o[ref]
 assert f["path"]=="Source/Otzaria/Reading/"+item["file"] and f["name"]==item["file"] and f["sourceTree"]=="SOURCE_ROOT" and f["isa"]=="PBXFileReference",f
 phases=[]
 for new,old in zip(item["builds"],item["mirrorsAnchorBuilds"]):
  assert o[new]["fileRef"]==ref and o[old]["fileRef"]=="6973DAE441A7FD98FCB582FA"
  oldph=[k for k,v in o.items() if v.get("isa")=="PBXSourcesBuildPhase" and old in v.get("files",[])]
  newph=[k for k,v in o.items() if v.get("isa")=="PBXSourcesBuildPhase" and new in v.get("files",[])]
  assert len(oldph)==1 and newph==oldph
  targets=[v.get("name") for v in o.values() if v.get("isa")=="PBXNativeTarget" and oldph[0] in v.get("buildPhases",[])]
  assert targets
  phases.append({"phase":oldph[0],"targets":targets,"old_build":old,"new_build":new})
 groups=[k for k,v in o.items() if ref in v.get("children",[])]
 oldg=[k for k,v in o.items() if "6973DAE441A7FD98FCB582FA" in v.get("children",[])]
 assert groups==oldg and len(groups)==1
 checks.append({"file":item["file"],"file_ref":ref,"groups":groups,"phases":phases})
ids=re.findall(rb"(?m)^\s*([A-Fa-f0-9]{24}) /\*[^\n]*?\*/ = \{",b)
from collections import Counter
counts=Counter(x.decode() for x in ids)
existing={k:v for k,v in counts.items() if v>1}
base=b"\n".join(line for line in b.split(b"\n") if b"OtzariaReaderStudySnapshot.swift" not in line and b"OtzariaReaderStudyCapture.swift" not in line)
assert hashlib.sha1(("blob "+str(len(base))+"\0").encode()+base).hexdigest()=="7d409fe67f0691a3d2cf835448dbe2054b795dba"
basecounts=Counter(x.decode() for x in re.findall(rb"(?m)^\s*([A-Fa-f0-9]{24}) /\*[^\n]*?\*/ = \{",base))
assert existing=={k:v for k,v in basecounts.items() if v>1}
for item in plans:
 for key in [item["ref"]]+item["builds"]:
  assert counts[key]==1 and key not in basecounts
for key in existing:
 lines=[line for line in b.splitlines() if re.match(rb"\s*"+key.encode()+rb" /\*[^\n]*?\*/ = \{",line)]
 assert len(set(lines))==1

print(json.dumps({"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"kind":"Apple plutil source structure only; no build","bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"blob":hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest(),"plutil_rc":p.returncode,"new_duplicate_object_ids":False,"preexisting_identical_duplicate_ids":existing,"original_bytes_restored_after_removing_only_new_file_lines":True,"files":checks,"app_build":"NOT_RUN","native":"NOT_RUN"},ensure_ascii=False))