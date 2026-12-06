import os,sys,pathlib,json,hashlib,subprocess,shutil,time,selectors
from datetime import datetime,timezone
P=pathlib.Path
source="import os,sys,pathlib,json,hashlib,subprocess,stat,time,argparse,fcntl,socket\nsys.dont_write_bytecode=True\nos.nice(15)\nP=pathlib.Path\nev=P(\"/Users/m1/builds/otz-xcode272-custody-e4c21e0a-01\")\nroot=P(\"/Applications/Xcode_27.2.app\")\nassert socket.gethostname()==\"b9c3396a-d75c-4700-870e-9cb7387c97ae\"\nassert root.is_dir() and not root.is_symlink() and root.stat().st_uid==os.getuid()==501\nsys.path.insert(0,\"/Users/m1/.local/share/mac-storage\")\nimport mac_storage as s\ns.init()\nplan=s.plan(argparse.Namespace(workspace=str(ev),project=\"Otzaria\",profile=\"xcode272-original-custody-readonly01\",dependency_file=[]))\nlock=(s.STATE/\"locks\"/plan[\"workspace_lock_key\"]).open(\"a\")\nfcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)\ngrowth=128*1024**2\npeers=sum(int(x.get(\"estimate_incremental_bytes\",0)) for x in s.leases())\nfree=s.free()\nassert free>=4*1024**3+growth+peers,(\"CAPACITY_HOLD\",free,growth,peers)\nlease=s.STATE/\"leases\"/(plan[\"job_key\"]+\".json\")\nrec={**plan,\"state\":\"running\",\"pid\":os.getpid(),\"started\":s.utc(),\"estimate_incremental_bytes\":growth,\"ephemeral\":False}\ns.atomic(lease,rec)\nresult={\"status\":\"RUNNING\",\"started\":s.utc(),\"source\":str(root),\"source_host\":socket.gethostname(),\"source_modified\":False,\"native_build\":False,\"lease\":str(lease),\"free_before\":free,\"growth_budget_bytes\":growth,\"peer_bytes\":peers}\nchild=None\ndef wr(name,value):\n (ev/name).write_text(json.dumps(value,indent=2,sort_keys=True)+\"\\n\")\ndef sha(path):\n h=hashlib.sha256()\n with path.open(\"rb\") as f:\n  for data in iter(lambda:f.read(4*1024*1024),b\"\"):h.update(data)\n return h.hexdigest()\ndef manifest(destination=None):\n h=hashlib.sha256();count=0;files=0;total=0;allocated=0\n out=destination.open(\"wb\") if destination else None\n try:\n  for directory,dirs,names in os.walk(root,followlinks=False):\n   dirs.sort();names.sort()\n   entries=[P(directory)] if P(directory)==root else []\n   entries.extend(P(directory)/n for n in sorted(dirs+names))\n   for path in entries:\n    st=path.lstat()\n    row={\"path\":path.relative_to(root).as_posix(),\"mode\":stat.S_IMODE(st.st_mode),\"uid\":st.st_uid,\"gid\":st.st_gid,\"inode\":st.st_ino,\"device\":st.st_dev,\"mtime_ns\":st.st_mtime_ns,\"ctime_ns\":st.st_ctime_ns,\"flags\":st.st_flags,\"nlink\":st.st_nlink}\n    if stat.S_ISLNK(st.st_mode):\n     row.update(kind=\"symlink\",target=os.readlink(path))\n     assert os.path.commonpath([str(root),str(path.resolve())])==str(root),str(path)\n    elif stat.S_ISDIR(st.st_mode):row[\"kind\"]=\"directory\"\n    elif stat.S_ISREG(st.st_mode):\n     row.update(kind=\"file\",bytes=st.st_size,sha256=sha(path))\n     files+=1;total+=st.st_size;allocated+=st.st_blocks*512\n    else:raise RuntimeError(\"Unsupported bundle node: \"+str(path))\n    line=(json.dumps(row,sort_keys=True,separators=(\",\",\":\"))+\"\\n\").encode()\n    h.update(line)\n    if out:out.write(line)\n    count+=1\n    if count%10000==0:wr(\"PROGRESS.json\",{\"phase\":\"source-before\" if out else \"source-after\",\"nodes\":count,\"files\":files,\"at\":s.utc()})\n finally:\n  if out:out.close()\n return {\"sha256\":h.hexdigest(),\"nodes\":count,\"files\":files,\"logical_bytes\":total,\"allocated_file_bytes\":allocated}\ntry:\n env={**os.environ,\"DEVELOPER_DIR\":str(root/\"Contents/Developer\")}\n env.pop(\"SDKROOT\",None)\n version=subprocess.run([str(root/\"Contents/Developer/usr/bin/xcodebuild\"),\"-version\"],text=True,capture_output=True,env=env,timeout=30,check=True)\n assert version.stdout.strip()==\"Xcode 27.2\\nBuild version 27B52\",version.stdout\n result[\"xcode_version\"]=version.stdout.strip()\n for label in (\"before\",\"after\"):\n  if label==\"before\":\n   before=manifest(ev/\"SOURCE-MANIFEST.jsonl\")\n   assert before[\"files\"]==126027 and before[\"logical_bytes\"]==10348704014,before\n   result[\"source_before\"]=before\n  else:\n   after=manifest()\n   assert after==before,(\"SOURCE_CHANGED\",before,after)\n   result[\"source_after\"]=after\n  p=subprocess.run([\"/usr/bin/codesign\",\"--verify\",\"--deep\",\"--strict\",str(root)],text=True,capture_output=True,timeout=180)\n  (ev/(\"codesign-\"+label+\".stdout\")).write_text(p.stdout)\n  (ev/(\"codesign-\"+label+\".stderr\")).write_text(p.stderr)\n  assert p.returncode==0,(\"SIGNATURE_FAILED\",label,p.stderr[:1000])\n  if label==\"after\":break\n  wr(\"PROGRESS.json\",{\"phase\":\"streaming-original-bundle\",\"at\":s.utc(),\"source_before\":before})\n  digest=hashlib.sha256();size=0\n  with (ev/\"ditto.stderr\").open(\"wb\") as err:\n   child=subprocess.Popen([\"/usr/bin/ditto\",\"-c\",\"-z\",\"--keepParent\",\"--rsrc\",\"--extattr\",\"--acl\",str(root),\"-\"],stdout=subprocess.PIPE,stderr=err,env=env)\n   rec.update(child_pid=child.pid);s.atomic(lease,rec)\n   for data in iter(lambda:child.stdout.read(1024*1024),b\"\"):\n    digest.update(data);size+=len(data)\n    sys.stdout.buffer.write(data);sys.stdout.buffer.flush()\n    if size>12*1024**3:raise RuntimeError(\"Archive exceeds admitted transfer bound\")\n   code=child.wait(timeout=60)\n   assert code==0,(\"DITTO_FAILED\",code)\n   child=None\n  rec.update(child_pid=None);s.atomic(lease,rec)\n  result.update(archive_sha256=digest.hexdigest(),archive_bytes=size,archive_format=\"original ditto gzip CPIO\",copied_complete_bundle=True)\n  wr(\"ARCHIVE.json\",{k:result[k] for k in (\"archive_sha256\",\"archive_bytes\",\"archive_format\")})\n result.update(status=\"ORIGINAL_BUNDLE_ARCHIVE_STREAMED_AND_SOURCE_UNCHANGED\",destination_restored=False)\nexcept BaseException as e:\n result.update(status=\"FAILED_OR_HELD_PRESERVED\",error=repr(e))\n raise\nfinally:\n if child is not None and child.poll() is None:\n  child.terminate()\n  try:child.wait(timeout=20)\n  except subprocess.TimeoutExpired:child.kill();child.wait()\n result.update(finished=s.utc(),free_after=s.free())\n wr(\"RESULT.json\",result)\n rec.update(state=\"finished\",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result[\"status\"]==\"ORIGINAL_BUNDLE_ARCHIVE_STREAMED_AND_SOURCE_UNCHANGED\" else 1)\n s.atomic(lease,rec)\n print(json.dumps(result),file=sys.stderr,flush=True)\n"
compile(source,"source-mac2.py","exec")
ev=P("/mnt/development/otzaria/e4c21e0a/xcode272-custody-01")
ev.mkdir(parents=True,exist_ok=False)
(ev/"source-mac2.py").write_text(source)
assert shutil.disk_usage(ev).free>24*1024**3
source_ev="/Users/m1/builds/otz-xcode272-custody-e4c21e0a-01"
bootstrap="import pathlib\nc="+repr(source)+"\ncompile(c,'source.py','exec')\np=pathlib.Path("+repr(source_ev)+");p.mkdir(exist_ok=False)\n(p/'run.py').write_text(c)\nexec(compile(c,str(p/'run.py'),'exec'))\n"
cmd=["sudo","-n","-u","ubuntu","-H","ssh","-T","-oBatchMode=yes","-oConnectTimeout=8","scaleway-mac-2","exec /usr/bin/python3 -"]
archive=ev/"Xcode_27.2-original.cpgz.partial"
result={"status":"RUNNING","started":datetime.now(timezone.utc).isoformat(),"source_evidence":source_ev,"transfer_host_only":True,"native_build":False,"archive":str(archive)}
(ev/"RESULT.json").write_text(json.dumps(result,indent=2))
child=None
try:
 with (ev/"source.stderr").open("wb") as err,archive.open("xb") as out:
  child=subprocess.Popen(cmd,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=err)
  result["ssh_pid"]=child.pid
  child.stdin.write(bootstrap.encode());child.stdin.close()
  sel=selectors.DefaultSelector();sel.register(child.stdout,selectors.EVENT_READ)
  digest=hashlib.sha256();size=0;started=time.monotonic();progress=started
  while True:
   ready=sel.select(timeout=5)
   if not ready:
    if child.poll() is not None:break
    if time.monotonic()-started>1000:raise TimeoutError("Bounded Xcode custody transport deadline")
    continue
   data=os.read(child.stdout.fileno(),1024*1024)
   if not data:break
   out.write(data);digest.update(data);size+=len(data)
   if size>12*1024**3 or shutil.disk_usage(ev).free<8*1024**3:raise RuntimeError("Transport capacity guard")
   if time.monotonic()-progress>15:
    (ev/"PROGRESS.json").write_text(json.dumps({"bytes":size,"at":datetime.now(timezone.utc).isoformat(),"free":shutil.disk_usage(ev).free,"ssh_pid":child.pid}))
    progress=time.monotonic()
  code=child.wait(timeout=60);assert code==0,("SOURCE_FAILED",code)
  out.flush();os.fsync(out.fileno())
 result.update(archive_sha256=digest.hexdigest(),archive_bytes=size)
 remote=json.loads((ev/"source.stderr").read_text().splitlines()[-1])
 assert remote["status"]=="ORIGINAL_BUNDLE_ARCHIVE_STREAMED_AND_SOURCE_UNCHANGED",remote
 assert remote["archive_sha256"]==result["archive_sha256"] and remote["archive_bytes"]==size
 cp=subprocess.run(["sudo","-n","-u","ubuntu","-H","ssh","-T","-oBatchMode=yes","-oConnectTimeout=8","scaleway-mac-2","exec /bin/cat "+source_ev+"/SOURCE-MANIFEST.jsonl"],stdout=(ev/"SOURCE-MANIFEST.jsonl").open("wb"),stderr=subprocess.PIPE,timeout=120)
 assert cp.returncode==0,cp.stderr.decode()[:500]
 mh=hashlib.sha256((ev/"SOURCE-MANIFEST.jsonl").read_bytes()).hexdigest()
 assert mh==remote["source_before"]["sha256"],("MANIFEST_TRANSPORT_HASH",mh)
 final=ev/"Xcode_27.2-original.cpgz";archive.rename(final)
 result.update(status="COMPLETE_ORIGINAL_XCODE_ARCHIVE_TRANSPORT_VERIFIED",archive=str(final),source=remote,source_manifest_sha256=mh,mac1_installed=False)
except BaseException as e:
 result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e))
 if child is not None and child.poll() is None:
  child.terminate()
  try:child.wait(timeout=20)
  except subprocess.TimeoutExpired:child.kill();child.wait()
 raise
finally:
 result["finished"]=datetime.now(timezone.utc).isoformat()
 (ev/"RESULT.json").write_text(json.dumps(result,indent=2))
print(json.dumps({k:v for k,v in result.items() if k!="source"}))
