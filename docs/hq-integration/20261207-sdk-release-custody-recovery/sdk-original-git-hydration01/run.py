from pathlib import Path
import os,sys,subprocess,json,hashlib,datetime
root=Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer")
out=Path(__file__).parent
env=dict(os.environ,GIT_NO_LAZY_FETCH="1",GIT_OPTIONAL_LOCKS="0",GIT_TERMINAL_PROMPT="0",GIT_ATTR_NOSYSTEM="1")
def cmd(args, input=None, current=env, timeout=30):
 r=subprocess.run(["git","-c","gc.auto=0",*args],cwd=root,env=current,input=input,capture_output=True,text=True,timeout=timeout)
 assert r.returncode==0,(args,r.returncode,r.stderr)
 return r
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def identity(p):
 s=p.lstat();return {"device":s.st_dev,"inode":s.st_ino,"mode":s.st_mode,"bytes":s.st_size,"mtime_ns":s.st_mtime_ns,"sha256":sha(p)}
head=cmd(["rev-parse","HEAD"]).stdout.strip()
assert head=="f34d0ffecf613c1219ac5bab00ae2bde2ca03507"
assert cmd(["config","--get","remote.origin.url"]).stdout.strip()=="https://github.com/davidpovarsky/anytype-swift.git"
assert cmd(["config","--get","remote.origin.promisor"]).stdout.strip()=="true"
assert cmd(["config","--get","remote.origin.partialclonefilter"]).stdout.strip()=="blob:none"
tree=cmd(["ls-tree","-r","--full-tree","HEAD","--","Tools/OriginalEditor","Scripts/CI"])
rows=[]
for line in tree.stdout.splitlines():
 meta,path=line.split("\t",1);mode,kind,oid=meta.split()
 if kind=="blob":rows.append((mode,oid,path))
oids=sorted(set(x[1] for x in rows))
before=cmd(["cat-file","--batch-check=%(objectname) %(objecttype) %(objectsize)"],"\n".join(oids)+"\n")
missing=[line.split()[0] for line in before.stdout.splitlines() if line.endswith(" missing")]
assert len(missing)==11,missing
physical={}
for mode,oid,name in rows:
 if oid not in missing:continue
 p=root/name;assert p.is_file() and not p.is_symlink()
 data=p.read_bytes()
 assert hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()==oid
 physical[name]=identity(p)
assert sum(p["bytes"] for p in physical.values())<16*1024**2
metadata={name:identity(root/name) for name in [".git/HEAD",".git/config",".git/index",".git/objects/info/alternates"]}
initial={"scope":"ORIGINAL_RELEASE_SOURCE_GIT_HYDRATION_ONLY","source":head,"tree_entries":len(rows),"unique_tree_blobs":len(oids),"missing_original_blobs":missing,"physical_originals":physical,"metadata":metadata,"diagnostic_stderr":before.stderr,"source_reconstructed":False}
(out/"BEFORE.json").write_text(json.dumps(initial,indent=2)+"\n")
normal=dict(env);normal.pop("GIT_NO_LAZY_FETCH",None)
hydrated=cmd(["cat-file","--batch-check=%(objectname) %(objecttype) %(objectsize)"],"\n".join(missing)+"\n",normal,300)
(out/"hydration.stdout.log").write_text(hydrated.stdout)
(out/"hydration.stderr.log").write_text(hydrated.stderr)
after=cmd(["cat-file","--batch-check=%(objectname) %(objecttype) %(objectsize)"],"\n".join(oids)+"\n")
assert not any(line.endswith(" missing") for line in after.stdout.splitlines()),after.stdout
assert cmd(["rev-parse","HEAD"]).stdout.strip()==head
assert {name:identity(root/name) for name in metadata}==metadata
assert {name:identity(root/name) for name in physical}==physical
value={**initial,"status":"PASS_ORIGINAL_PROMISOR_BLOBS_HYDRATED","finished_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"hydrated_unique_blobs":len(missing),"missing_after":0,"hydrated_metadata_rows":hydrated.stdout.splitlines(),"source_files_and_metadata_unchanged":True,"alternate_configuration_unchanged":True,"working_source_reconstructed":False,"original_Git_promisor_protocol":True,"HQ_consumer_touched":False,"native_compiler_executed":False,"runtime":"NOT_RUN"}
(out/"RESULT.json").write_text(json.dumps(value,indent=2)+"\n")
print(json.dumps({k:v for k,v in value.items() if k not in ["physical_originals","metadata"]}),flush=True)
