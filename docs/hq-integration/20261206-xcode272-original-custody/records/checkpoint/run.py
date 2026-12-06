import os,sys,pathlib,json,hashlib,base64,gzip,subprocess,argparse,fcntl,stat
sys.dont_write_bytecode=True;os.nice(15)
P=pathlib.Path;ev=P("/Users/m1/builds/otz-xcode272-git-checkpoint-e4c21e0a-01");root=P("/Users/m1/builds/otz-resume-integration-e4c21e0a")
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project="otzaria",profile="xcode272-custody-evidence-git-checkpoint01",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get("estimate_incremental_bytes",0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,("CAPACITY_HOLD",free,peers,growth)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"ephemeral":False};s.atomic(lease,rec)
base="ef56aa2107fa8c240929a89f9aa036d3f4750b14";branch="otz/xcode272-custody-e4c21e0a";prefix="docs/hq-integration/20261206-xcode272-original-custody"
artifact=ev/"artifact";artifact.mkdir(exist_ok=False);index=[];events=[];tempindex=ev/"evidence.index"
result={"status":"RUNNING","started":s.utc(),"base":base,"branch":branch,"lease":str(lease),"native_tests_replayed":False,"source_files_changed":False,"full_app_accepted":False}
def digest(b):return hashlib.sha256(b).hexdigest()
def wr(p,v):p.write_text(json.dumps(v,indent=2,sort_keys=True)+"\n")
def git(args,temporary=False,input_bytes=None):
 n=len(events)+1;env={**os.environ,"GIT_TERMINAL_PROMPT":"0"}
 if temporary:env["GIT_INDEX_FILE"]=str(tempindex)
 r=subprocess.run(["git","-C",str(root),*args],input=input_bytes,capture_output=True,timeout=180,env=env)
 (ev/(str(n).zfill(3)+".stdout")).write_bytes(r.stdout);(ev/(str(n).zfill(3)+".stderr")).write_bytes(r.stderr)
 events.append({"args":args,"returncode":r.returncode,"temporary_index":temporary});wr(ev/"COMMANDS.json",events)
 assert r.returncode==0,(args,r.stderr.decode(errors="replace")[:1500])
 return r.stdout.decode().strip()
def add_record(host,path,label,raw):
 h=digest(raw);large=len(raw)>262144;relative=("blobs/"+h+".gz") if large else "records/"+label
 p=artifact/relative;p.parent.mkdir(parents=True,exist_ok=True)
 payload=gzip.compress(raw,compresslevel=6,mtime=0) if large else raw
 if p.exists():assert p.read_bytes()==payload
 else:p.write_bytes(payload)
 if large:assert gzip.decompress(p.read_bytes())==raw
 else:assert p.read_bytes()==raw
 index.append({"host":host,"source":path,"label":label,"bytes":len(raw),"sha256":h,"stored":relative,"stored_bytes":len(payload),"stored_sha256":digest(payload),"encoding":"gzip" if large else "identity"})
try:
 assert git(["status","--porcelain=v1"])=="" and git(["rev-parse","HEAD"])==base
 assert git(["branch","--show-current"])=="otz/continuation-next-e4c21e0a"
 assert git(["ls-remote","--heads","origin","refs/heads/"+branch])==""
 assert git(["branch","--list",branch])==""
 transport=json.loads((ev/"incoming.json").read_text())
 for row in transport:
  raw=base64.b64decode(row["base64"],validate=True);assert digest(raw)==row["sha256"] and len(raw)==row["bytes"]
  add_record(row["host"],row["path"],row["label"],raw)
 for label,name in [("install01","otz-xcode272-install-e4c21e0a-01"),("install02","otz-xcode272-install-e4c21e0a-02"),("finalize03","otz-xcode272-finalize-e4c21e0a-03")]:
  directory=P("/Users/m1/builds")/name
  for p in sorted(directory.iterdir()):
   if p.is_symlink() or not p.is_file():continue
   raw=p.read_bytes()
   if p.name=="SOURCE-MANIFEST.jsonl":assert digest(raw)=="f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17"
   add_record("scaleway-mac",str(p),"mac1/"+label+"/"+p.name,raw)
 final=json.loads((P("/Users/m1/builds/otz-xcode272-finalize-e4c21e0a-03")/"RESULT.json").read_text())
 assert final["status"]=="GENUINE_XCODE272_INSTALLED_FULL_BYTES_AND_SIGNATURE_VERIFIED" and final["verified_nodes"]==167192 and final["quarantined_nodes"]==9415
 source_records=[r for r in index if r["sha256"]=="f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17"];assert len(source_records)==2
 add_record("scaleway-mac",str(ev/"run.py"),"checkpoint/run.py",(ev/"run.py").read_bytes())
 wr(artifact/"INDEX.json",{"schema":1,"records":index,"source_manifest_sha256":"f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17","native_credit_transferred":False})
 (artifact/"README.md").write_text("# Genuine Xcode27.2 original bundle custody and Mac1 installation\n\nThe actual original Mac2 Xcode27.2/27B52 bundle was fully inventoried before/after a native ditto CPIO stream, with both original deep strict codesign checks passing. The source contains167192nodes:126027 regular files (10348704014 logical bytes),11204 symlinks and29960 directories plus root. The full source manifest SHA256 is f2da69f071c49c52f6c8a9887ae5185c7287aa473391fa1b0caf7a364b201f17. It is preserved without filtering in the content-addressed gzip blobs referenced by INDEX.json.\n\nThe complete original CPIO archive is retained at GCP /mnt/development/otzaria/e4c21e0a/xcode272-custody-01/Xcode_27.2-original.cpgz,3254883418 bytes,SHA2561771deb085dcb886093cc7c3d86efb9767816321bb72d303b3f653c3af03f797. Full stream hashes agreed at source and transport. Corrected strict path audit accounted for all167192 original nodes and one CPIO root wrapper; the first audit's prefix mistake and failure are retained.\n\nMac1 extraction attempt01 stopped its own ditto when an actual new8Gi peer reservation removed its capacity margin. Attempt02 retained that closed partial stage, completed the entire stream/hash and exited ditto0, then failed strict path equality because native copy backups remained. All9414 extra .BC.D_ symlinks were individually matched to an original sibling's exact target/mode/owner; the only other node was one zero-byte .BC.T_ temporary file. All9415 nodes were moved intact, on the same filesystem with inode/metadata checks, to /Users/m1/builds/otz-xcode272-finalize-e4c21e0a-03/preserved-native-copy-backups. No extra payload was deleted and no unexpected path was ignored.\n\nThe unchanged full destination validation then passed every original path, regular-file SHA256/size, mode/uid/gid and symlink target. Deep strict codesign passed at the staged and final bundle. Atomic exclusive publication used the actual Darwin RENAME_EXCL header constant and did not overwrite any installation. Final /Applications/Xcode_27.2.app reports Xcode27.2/27B52, both iOS SDKs27.2 and Swift6.4.2.1.9. Source/destination semantic manifest SHA256748b6a5b50f00750ba0aa9edcb4c8c8f319365c15c29cab65cdfd54b9be85734. Installation finished2026-12-06T19:46:54.683052+00:00; lease784786f1655fc459c3cb5c30 closed. Job2c5c11bb57c3.\n\nExisting /Applications/Xcode.app and global xcode-select were unchanged. Use the new explicit DEVELOPER_DIR when a new owned run requires it; remove unrelated inherited SDKROOT and bind the real phase SDK. This is toolchain installation evidence only: original SDK producer host qualification is not transferred, no native application acceptance is claimed, and no prior product test suite was replayed. A cold Mac1 full-app route still requires its separately measured12Gi preparation plus16Gi native growth and4Gi OS/actual peer budgets. Warm Mac2 stays primary.\n\nINDEX.json maps every archived byte/log/procedure to its exact original host/path and digest. Large repeated JSON evidence is stored losslessly once by content hash. The actual application candidate remains ef56aa2107fa8c240929a89f9aa036d3f4750b14; this separate evidence branch does not move the selected application branch or modify Source/Scripts/Vendor/PBX/entitlements.\n")
 git(["read-tree",base],temporary=True)
 for p in sorted(artifact.rglob("*")):
  if not p.is_file():continue
  rel=prefix+"/"+p.relative_to(artifact).as_posix();blob=git(["hash-object","-w","--stdin"],input_bytes=p.read_bytes())
  git(["update-index","--add","--cacheinfo","100644",blob,rel],temporary=True)
 tree=git(["write-tree"],temporary=True)
 message=ev/"COMMIT-MESSAGE.txt";message.write_text("Preserve genuine Xcode27.2 full custody, failed copy attempts and strict installation proof\n")
 commit=git(["commit-tree",tree,"-p",base,"-F",str(message)])
 changes=git(["diff","--name-only",base,commit]).splitlines();assert changes and all(p.startswith(prefix+"/") for p in changes)
 git(["diff","--exit-code",base,commit,"--","Source","Scripts","Vendor","project.pbxproj"])
 assert git(["status","--porcelain=v1"])=="" and git(["rev-parse","HEAD"])==base
 git(["update-ref","refs/heads/"+branch,commit,"0"*40])
 git(["push","origin","refs/heads/"+branch+":refs/heads/"+branch])
 assert git(["ls-remote","--heads","origin","refs/heads/"+branch]).split()[0]==commit
 result.update(status="EVIDENCE_PUBLISHED",commit=commit,remote_verified=True,records=len(index),files=len(changes),artifact_bytes=sum(p.stat().st_size for p in artifact.rglob("*") if p.is_file()),application_source_unchanged=base,index_sha256=digest((artifact/"INDEX.json").read_bytes()))
except BaseException as e:result.update(status="FAILED_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr(ev/"RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),estimate_incremental_bytes=0,exit_code=0 if result["status"]=="EVIDENCE_PUBLISHED" else 1,child_pid=None);s.atomic(lease,rec)
 print(json.dumps(result),flush=True)
