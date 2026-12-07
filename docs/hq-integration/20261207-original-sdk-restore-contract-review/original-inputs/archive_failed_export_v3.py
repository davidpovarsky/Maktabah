import os,sys
sys.dont_write_bytecode=True
import json,pathlib,subprocess,argparse,fcntl
from metadata_observer_v2 import sha,snapshot
B=pathlib.Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5");P=B/"original-editor-producer";W=P/"build/application50b-debug02-work";O=B/"failed-export-sharing-20261206";C=B/"original-editor-application-device-control/Tools/OriginalEditor/ApplicationRelease"
choice=sys.argv[1];assert choice in ("E3","E4")
folder,pin,count={"E3":("distribution-postbuild01-partial-preserved","postbuild01-closed-inputs.json",9475),"E4":("distribution-postbuild02-partial-preserved","postbuild02-closed-inputs.json",9477)}[choice]
source=W/folder;T=O/(choice+"-archive02")
assert not T.exists() and source.is_dir() and source.resolve()==source and not source.is_symlink()
sys.path.insert(0,"/Users/m1/.local/share/mac-storage");import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(O),project="otzaria",profile="failed-export-encrypted-"+choice.lower()+"-02",dependency_file=[]))
lock=(s.STATE/"locks"/plan["workspace_lock_key"]).open("a");fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=s.leases();peer=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers);seen=sum(int(x.get("estimate_incremental_bytes",0)) for x in peers if x.get("workspace")==str(B/"sdk15-published-consumer"))
reserved=0;growth=int(2.25*1024**3);free=s.free() # Root HQ preparation ended; account live peer leases only.
assert free>=peer+reserved+growth+4*1024**3,("CAPACITY_HOLD",free,peer,reserved,growth)
T.mkdir()
def write(name,value):(T/name).write_text(json.dumps(value,indent=2,sort_keys=True)+"\n")
lease=s.STATE/"leases"/(plan["job_key"]+".json")
record={**plan,"state":"running","pid":os.getpid(),"started":s.utc(),"estimate_incremental_bytes":growth,"before_bytes":free,"ephemeral":False,"operation":"closed-failed-export-encrypted-archive-only"};s.atomic(lease,record)
result={"schema":"otzaria.failed-export-preservation/1","status":"RUNNING","phase":"PHYSICAL_INVENTORY","started":s.utc(),"source":str(source),"source_changed":False,"source_removed":False,"growth_budget_bytes":growth,"peer_budget_bytes":peer,"coordinated_root_reserve_bytes":reserved,"free_before":free,"lease":str(lease),"pin_sha256":sha(C/pin)}
write("RESULT.json",result)
try:
 assert s.pinned(source) and (B/".fleet-preserve").is_file()
 expected=json.loads((C/pin).read_bytes())["partial_export_files"];assert len(expected)==count
 before=snapshot(source);actual={k:{"bytes":v["bytes"],"sha256":v["sha256"]} for k,v in before.items() if v["kind"]=="file"}
 assert actual==expected,"ORIGINAL_IMMUTABLE_PARTIAL_EXPORT_DIFFERS"
 manifest={"schema":"otzaria.failed-export-physical-metadata/1","source":str(source),"observed":s.utc(),"original_controller":"5c72c9f0a829b5df3f375a1791cfd6eb9b9f544c","pin":str(C/pin),"pin_sha256":result["pin_sha256"],"files":before,"restore_equivalence_excludes":["inode","allocated_bytes"],"raw_evidence_paths_included":False}
 write("physical-before.json",manifest)
 result.update(phase="METADATA_PRESERVING_CONTAINER",file_count=count,logical_bytes=sum(v["bytes"] for v in actual.values()),physical_manifest_sha256=sha(T/"physical-before.json"));write("RESULT.json",result)
 def run(label,argv):
  start=s.utc()
  with (T/(label+".stdout.log")).open("wb") as out,(T/(label+".stderr.log")).open("wb") as err:
   child=subprocess.Popen(argv,stdout=out,stderr=err,start_new_session=True)
   record["child_pid"]=child.pid;s.atomic(lease,record);result["child_pid"]=child.pid;write("RESULT.json",result);rc=child.wait()
  write(label+".command.json",{"argv":argv,"started":start,"finished":s.utc(),"returncode":rc})
  record.pop("child_pid",None);s.atomic(lease,record)
  assert rc==0,("COMMAND_FAILED",label,rc)
  return (T/(label+".stdout.log")).read_text()
 archive=T/("otz-debug02-"+choice.lower()+"-failed-export.tar.gz")
 run("create-container",["/usr/bin/tar","-c","--format=pax","--acls","--xattrs","--fflags","-z","-f",str(archive),"-C",str(W),folder,"-C",str(T),"physical-before.json"])
 assert archive.stat().st_size<=growth,"CONTAINER_EXCEEDS_ADMITTED_BUDGET"
 result.update(phase="VERIFY_ORIGINAL_UNCHANGED",archive=str(archive),archive_bytes=archive.stat().st_size,archive_sha256=sha(archive));write("RESULT.json",result)
 after=snapshot(source);assert after==before,"SOURCE_CHANGED_DURING_CONTAINER"
 write("physical-after.json",{"schema":"otzaria.failed-export-physical-metadata/1","source":str(source),"files":after,"identical_to_before":True})
 result["phase"]="ENCRYPTED_ORIGINAL_PUT";write("RESULT.json",result)
 record["estimate_incremental_bytes"]=64*1024**2;record["remaining_estimate_updated"]={"phase":"ENCRYPTED_ORIGINAL_PUT","completed_owned_container_bytes":result["archive_bytes"],"reason":"Original immutable uploader only rereads closed container; reserve64MiB for actual logs"};s.atomic(lease,record)
 raw=run("original-archive-put",["/opt/homebrew/opt/python@3.12/libexec/bin/python3","-B","/Users/m1/.local/bin/archive-object.py","put","--category","archives","--subpath","otzaria/82e3b3e5/debug02-failed-exports/"+choice,"--source",str(archive)])
 put=json.loads(raw);assert put.get("status")=="VERIFIED_OFFLOAD_OK" and put["sha256"]==result["archive_sha256"] and put["bytes"]==result["archive_bytes"],"ORIGINAL_PUT_NOT_VERIFIED"
 write("put.json",put)
 result.update(status="ENCRYPTED_ARCHIVE_PUT_VERIFIED_RESTORE_REQUIRED",phase="TERMINAL",remote=put["remote"],restore_complete=False,replacement_permitted=False)
except BaseException as e:result.update(status="FAIL",phase_at_failure=result.get("phase"),phase="TERMINAL",error_type=type(e).__name__,error=str(e),replacement_permitted=False)
finally:
 result.update(finished=s.utc(),free_after=s.free());write("RESULT.json",result)
 record.update(state="finished",finished=s.utc(),exit_code=0 if result["status"]=="ENCRYPTED_ARCHIVE_PUT_VERIFIED_RESTORE_REQUIRED" else 1);record.pop("child_pid",None);s.atomic(lease,record)
print(json.dumps(result),flush=True)
raise SystemExit(0 if result["status"]=="ENCRYPTED_ARCHIVE_PUT_VERIFIED_RESTORE_REQUIRED" else 1)
