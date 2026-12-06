import os,sys,pathlib,json,hashlib,subprocess,socket,fcntl,argparse,importlib.util,stat
sys.dont_write_bytecode=True;os.nice(10)
P=pathlib.Path
base=P("/Users/m1/builds/otz-integration-sdk-82e3b3e5")
root=base/"original-editor-cohort-review/debug-distribution-retirement-e4c21e0a-01"
source=base/"original-editor-producer/build/application50b-debug02-work/distribution"
consumer=base/"sdk15-published-consumer/build/original-editor-application50b-debug03/distribution"
metadata=base/"original-editor-cohort-review/debug-distribution-metadata-e4c21e0a-01"
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(8*1024*1024),b""):h.update(b)
 return h.hexdigest()
def wr(name,obj):
 p=root/name
 with p.open("w") as f:json.dump(obj,f,indent=2,sort_keys=True);f.write("\n");f.flush();os.fsync(f.fileno())
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();locks=[]
for path in [s.STATE/"maintenance.lock",s.CACHE/".scaleway-cache-maintenance.lock"]:
 f=path.open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
plan=s.plan(argparse.Namespace(workspace=str(base/"original-editor-producer"),project="otzaria",profile="verified-sdk-payload-retirement-e4c21e0a-01",dependency_file=[]))
f=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(f)
free=s.free();growth=32*1024**2
assert free>=growth+32*1024**2,("RETIREMENT_RECEIPT_HEADROOM_HOLD",free)
lease=s.STATE/"leases"/(plan["job_key"]+".json");rec={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False};s.atomic(lease,rec)
result={"status":"RUNNING","phase":"VERIFY_ARCHIVE_AND_CURRENT_SOURCE","started":s.utc(),"host":socket.gethostname(),"source":str(source),"lease":str(lease),"free_before":free,"growth_budget_bytes":growth,"mode":"TARGET_SPECIFIC_ARCHIVED_DUPLICATE_RETIREMENT","native_build_or_test":False,"native_admission_margin_changed":False,"source_checkout_mutated":False,"qualification_retained":True}
wr("RESULT.json",result)
try:
 archive=json.loads((root/"archiveproof/RESULT.json").read_bytes())
 restore=json.loads((root/"restoreproof/RESULT.json").read_bytes())
 put=json.loads((root/"archiveproof/PUT-VERIFIED.json").read_bytes());get=json.loads((root/"archiveproof/GET-VERIFIED.json").read_bytes())
 assert archive["status"]=="ENCRYPTED_ARCHIVE_READBACK_RESTORE_PASS"
 assert restore["status"]=="FULL_SDK_BYTES_AND_METADATA_RESTORE_PASS" and restore["files"]==9481 and restore["directories"]==2003
 assert archive["archive_sha256"]==put["sha256"]==get["sha256"]=="21a5642e069d0ed4f06bdafdd62ebf51340b3c7e4528b57d20a311648310b542"
 assert put["bytes"]==get["bytes"]==archive["archive_bytes"]==633565791
 assert put["remote"]==get["remote"]==archive["remote"]
 assert sha(root/"restoreproof/RESULT.json")==archive["full_metadata_restore_receipt_sha256"]
 assert sha(metadata/"SOURCE-METADATA.json")==archive["source_metadata_sha256"]=="e9694a82af35d3ebbd7106add4f0d365398675ebcb060b5ea3865519950eee47"
 assert source.resolve(strict=True)==source and consumer.resolve(strict=True)==consumer
 assert source.stat().st_ino==20545324 and consumer.stat().st_ino==20922914 and source.stat().st_uid==consumer.stat().st_uid==501==os.getuid()
 expected=json.loads((metadata/"SOURCE-METADATA.json").read_bytes())["files"]
 spec=importlib.util.spec_from_file_location("sdk_original_metadata",metadata/"metadata_observer_portable.py");obs=importlib.util.module_from_spec(spec);spec.loader.exec_module(obs)
 actual=obs.snapshot(source)
 assert obs.equivalence(actual)==obs.equivalence(expected),"Full source bytes or metadata changed since qualification"
 qualification=source/"QUALIFICATION.json";qsha=sha(qualification)
 assert qsha==restore["original_qualification_sha256"]=="dd0a210540d3056170c30f07aa524012e5e906cad64ed98f1bc580ef9fd4198c"
 files={name:row for name,row in actual.items() if row["kind"]=="file" and name!="QUALIFICATION.json"}
 assert len(files)==9480 and sum(row["bytes"] for row in files.values())==2126028970
 assert all(row["uid"]==501 and row["nlink"]==1 and row["flags"]==0 and not row["xattrs"] and not row["acl"]["present"] for row in files.values())
 snap=s.snapshot();filtered=(snap[0],snap[1],[x for x in snap[2] if x.get("pid")!=os.getpid()])
 assert not s.busy(source,filtered),"Live owner or FD references producer distribution"
 matches=[l for l in snap[1].splitlines() if l=="n"+str(source) or l.startswith("n"+str(source)+"/")]
 args=[l for l in snap[0].splitlines() if str(source) in l]
 assert not matches and not args
 witnesses={}
 for name,row in files.items():
  p=source/name;v=p.lstat()
  assert stat.S_ISREG(v.st_mode) and not p.is_symlink() and p.resolve(strict=True)==p
  assert v.st_ino==row["inode"] and v.st_size==row["bytes"]
  witnesses[name]=[v.st_dev,v.st_ino,v.st_size,v.st_mtime_ns,v.st_ctime_ns,v.st_mode,v.st_uid,v.st_gid,v.st_flags]
 wr("PRE-RETIREMENT.json",{"files":files,"witnesses":witnesses,"archive":archive,"restore_receipt_sha256":sha(root/"restoreproof/RESULT.json"),"source_metadata_sha256":sha(metadata/"SOURCE-METADATA.json"),"process_reference_count":len(args),"open_file_reference_count":len(matches),"original_qualification_sha256":qsha,"consumer_distinct_inode":consumer.stat().st_ino,"observed":s.utc()})
 before=s.free()
 result.update(phase="RETIRE_EXACT_ARCHIVED_PAYLOAD_FILES",unlink_started=s.utc(),free_before_unlink=before);wr("RESULT.json",result)
 deleted=0;logical=0
 for name,row in files.items():
  p=source/name;v=p.lstat()
  assert witnesses[name]==[v.st_dev,v.st_ino,v.st_size,v.st_mtime_ns,v.st_ctime_ns,v.st_mode,v.st_uid,v.st_gid,v.st_flags],name
  p.unlink();deleted+=1;logical+=row["bytes"]
  if deleted%1000==0:wr("PROGRESS.json",{"deleted_files":deleted,"logical_bytes":logical,"at":s.utc()})
 assert sha(qualification)==qsha and qualification.stat().st_ino==actual["QUALIFICATION.json"]["inode"]
 remaining=[p.relative_to(source).as_posix() for p in source.rglob("*") if p.is_file()]
 assert remaining==["QUALIFICATION.json"],remaining
 after=s.free()
 result.update(status="EXACT_ARCHIVED_DUPLICATE_PAYLOAD_RETIRED",phase="COMPLETE",retired_files=deleted,retired_logical_bytes=logical,free_after_unlink=after,observed_action_free_delta_bytes=after-before,all_directories_retained=True,original_qualification_sha256=qsha,source_metadata_sha256=archive["source_metadata_sha256"],encrypted_archive_remote=archive["remote"],encrypted_archive_sha256=archive["archive_sha256"],archive_recovery_workspace="/Users/m1/builds/otz-sdk-debug-custody-e4c21e0a",full_restore_source_host="scaleway-mac",original_qualification_host_preserved=socket.gethostname(),native_host_credit_transferred=False)
 s.log({"action":"verified-original-sdk-duplicate-payload-retirement","source":str(source),"files":deleted,"logical_bytes":logical,"observed_free_delta_bytes":after-before,"evidence":str(root),"archive_sha256":archive["archive_sha256"]})
except BaseException as e:
 result.update(status="FAILED_OR_HELD_PRESERVED",error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr("RESULT.json",result)
 rec.update(state="finished",finished=s.utc(),child_pid=None,estimate_incremental_bytes=0,exit_code=0 if result["status"]=="EXACT_ARCHIVED_DUPLICATE_PAYLOAD_RETIRED" else 1);s.atomic(lease,rec)
print(json.dumps(result),flush=True)
