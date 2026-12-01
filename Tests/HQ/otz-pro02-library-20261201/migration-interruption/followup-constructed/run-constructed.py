#!/usr/bin/env python3
"""Explicit constructed migration phases; no process interruption or interposition."""
import argparse,base64,datetime,hashlib,json,os,pathlib,pwd,shutil,stat,subprocess,sys,time,uuid
ROOT=pathlib.Path(__file__).resolve().parents[5]
PRODUCT="Source/Otzaria/Storage/ITorahSharedContainer.swift"
SUPPORT=["Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
         "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
         "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift",
         "Vendor/OtzariaDataProfileTests/AppConfigShim.swift"]
PREFIX="Tests/HQ/otz-pro02-library-20261201/migration-interruption/"
FIXTURE="Tests/HQ/otz-pro02-library-20261201/migration-publication/MigrationPublicationControls.swift"
BOUNDARY=PREFIX+"MigrationRecoveryBoundaryControls.swift"
CONTROL=PREFIX+"followup-constructed/MigrationRecoveryConstructedControls.swift"
HELPERS={FIXTURE:"6fd3ad61ee784e0d1182c495890740b860aab0fc7ab59bb6a6da14475ccb62ad",
         BOUNDARY:"637f1bfaf2c927c2802e22d5ad5348cf81c88d5701ae77683f0030e0907791d1"}
SWIFTC="/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"
SCENARIOS=["directory-retirement","same-root-only","same-root-mixed"]
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(path):
    data=path.read_bytes();return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def tree(root):return {str(path.relative_to(root)):digest(path) for path in sorted(root.rglob("*")) if path.is_file()}
def decode(value):return {key:base64.b64decode(data,validate=True) for key,data in value.items()}
def snapshot(root):
    value={}
    def visit(path,key):
        if path.is_dir():
            value[key+"/"]=b""
            for child in sorted(path.iterdir()):visit(child,key+"/"+child.name)
        else:value[key]=path.read_bytes()
    visit(root,"");return value
def identity(path):
    value=path.lstat()
    kind="NSFileTypeDirectory" if stat.S_ISDIR(value.st_mode) else ("NSFileTypeSymbolicLink" if stat.S_ISLNK(value.st_mode) else "NSFileTypeRegular")
    return {"device":value.st_dev,"inode":value.st_ino,"type":kind,"size":value.st_size}
def space(path):
    value=os.statvfs(path)
    return {"path":str(path),"available_bytes":value.f_bavail*value.f_frsize,
            "filesystem":subprocess.check_output(["/usr/bin/stat","-f","-c","%T",str(path)],text=True).strip()}
def rows(path):return [json.loads(line) for line in path.read_text().splitlines() if line.startswith("{")]

def construct_phase(fixture,is_index):
    """Test-owned record and filesystem objects, using the exact private v1 schema."""
    expected=json.loads((fixture/"WITNESSES.json").read_text())
    suffix=f"{os.getpid()}-{str(uuid.uuid4()).upper()}";transaction=str(uuid.uuid4()).upper()
    relative="Otzaria/TantivySearchIndex" if is_index else "Otzaria/seforim.db"
    incoming=fixture/"legacy"/relative;destination=fixture/"shared"/relative
    staged=destination.with_name(destination.name+".migrating."+suffix)
    backup=destination.with_name(destination.name+".migration-backup."+transaction)
    if is_index:shutil.copytree(incoming,staged)
    else:shutil.copy2(incoming,staged)
    assert snapshot(staged)==decode(expected["incoming"])
    record={"version":1,"kind":"otzariaSearch" if is_index else "database","profileID":"production",
            "transactionID":transaction,"destinationPayloadName":destination.name,
            "stagedPayloadName":staged.name,"payloadBackupName":backup.name,
            "incomingPayload":identity(staged),"previousPayload":identity(destination)}
    if not is_index:
        metadata=destination.parent/"seforim-installation.json"
        retained=metadata.with_name(metadata.name+".migrating."+suffix)
        previous_metadata=metadata.with_name(metadata.name+".migration-backup."+transaction)
        shutil.copy2(incoming.parent/metadata.name,retained)
        record.update({"destinationMetadataName":metadata.name,"stagedMetadataName":retained.name,
                       "metadataBackupName":previous_metadata.name,"incomingMetadata":identity(retained),
                       "previousMetadata":identity(metadata)})
    pending=destination.with_name(destination.name+".migration-pending.json")
    pending.write_text(json.dumps(record,sort_keys=True,separators=(",",":"))+"\n")
    destination.rename(backup)
    result={"record_author":"test harness; not emitted by an interrupted product publisher",
            "pending_record":record,"pending_receipt":digest(pending),"destination":str(destination),
            "staged":str(staged),"backup":str(backup),"constructed_state":True,
            "actual_process_interruption":False,"preload_or_interposition":False,"signal_dispatch":False}
    if is_index:
        staged.rename(destination)
        before=identity(backup);children=[path.name for path in sorted(backup.iterdir())]
        assert before==record["previousPayload"] and children
        assert snapshot(backup)==decode(expected["previous"])
        # Normal deletion of this small test-owned backup's real children.
        # Its root object remains; no filesystem identity is synthesized.
        for child in list(backup.iterdir()):
            if child.is_dir():shutil.rmtree(child)
            else:child.unlink()
        after=identity(backup)
        assert list(backup.iterdir())==[]
        assert all(before[key]==after[key] for key in ("device","inode","type"))
        result["directory_retirement_witness"]={"before":before,"after":after,"removed_child_names":children,
            "same_device_inode_type":True,"empty_after_normal_removal":True,
            "size_changed_on_actual_tmpfs":before["size"]!=after["size"]}
        assert before["size"]!=after["size"],"NOT_REPRODUCED_ON_PLATFORM: actual directory size unchanged"
        assert identity(destination)==record["incomingPayload"] and not staged.exists()
        assert snapshot(destination)==decode(expected["incoming"])
        result["canonical_payload_exact"]=True
        result["canonical_incoming_identity"]=identity(destination)
    else:
        metadata.rename(previous_metadata)
        metadata.write_bytes(retained.read_bytes())
        assert not destination.exists() and identity(staged)==record["incomingPayload"]
        assert identity(backup)==record["previousPayload"] and snapshot(backup)==decode(expected["previous"])
        assert metadata.read_bytes()==base64.b64decode(expected["incomingMetadata"],validate=True)
        assert identity(previous_metadata)==record["previousMetadata"]
        assert previous_metadata.read_bytes()==base64.b64decode(expected["previousMetadata"],validate=True)
        assert identity(retained)==record["incomingMetadata"]
        result["publication_witness"]={"incoming_staged_exact":True,"canonical_payload_absent":True,
            "canonical_metadata_exact":True,"retained_sidecar_exact":True,"complete_previous_pair_exact":True}
    assert snapshot(fixture/"retained-prepublication-previous")==decode(expected["previous"])
    legacy=fixture/"legacy";retained_legacy=fixture/"retained-unavailable-legacy"
    legacy.rename(retained_legacy)
    assert not legacy.exists() and snapshot(retained_legacy)==decode(expected["legacy"])
    result["legacy_unavailable"]={"configured_path":str(legacy),"retained_path_not_passed_to_product":str(retained_legacy),
        "exact_original_bytes_retained":True}
    return result

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    parser.add_argument("--tmpfs-root",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute();out.mkdir(parents=True,exist_ok=False)
    temporary=args.tmpfs_root.absolute()
    record={"schema":"otz-pro02.constructed-migration-phase/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":now(),"effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "host":os.uname().nodename,"platform":sys.platform,"native_ui":False,"native_index_engine":False,
            "darwin_execution":False,"power_loss":False,"concurrent_installer_race":False,
            "production_corpus":False,"previous_full_suites_executed":False,"product_instrumentation":False,
            "constructed_state":True,"actual_process_interruption":False,"preload_or_interposition":False,
            "signal_dispatch":False,"scenarios":SCENARIOS,
            "scope":"Whole production source and public recovery entrypoint; test-authored pending phase"}
    code=2
    def run(command,folder,stem):
        started=time.monotonic()
        with (folder/(stem+".stdout.log")).open("xb") as stdout,(folder/(stem+".stderr.log")).open("xb") as stderr:
            process=subprocess.Popen(command,stdout=stdout,stderr=stderr)
            status=process.wait()
        return {"command":command,"pid":process.pid,"exit":status,"seconds":time.monotonic()-started}
    try:
        assert sys.platform=="linux" and os.geteuid()==1000 and record["user"]=="ubuntu"
        assert "LD_PRELOAD" not in os.environ
        assert temporary.parent==pathlib.Path("/dev/shm") and temporary.name.startswith("otz-pro02-library-constructed-")
        record["capacity_before"]={"project":space(out),"tmpfs":space(temporary.parent)}
        assert record["capacity_before"]["project"]["available_bytes"]>50_000_000
        assert record["capacity_before"]["tmpfs"]["filesystem"]=="tmpfs"
        assert record["capacity_before"]["tmpfs"]["available_bytes"]>1_000_000_000
        temporary.mkdir(exist_ok=False)
        record["tmpfs_root"]=str(temporary);record["inputs"]={};sources=[]
        for name in [PRODUCT,*SUPPORT,FIXTURE,BOUNDARY,CONTROL]:
            source=ROOT/name;target=out/"inputs"/name;target.parent.mkdir(parents=True,exist_ok=True)
            data=source.read_bytes();record["inputs"][name]=digest(source)
            if name in HELPERS:
                assert record["inputs"][name]["sha256"]==HELPERS[name]
                text=data.decode();assert text.count("@main\n")==1
                target.write_text(text.replace("@main\n","",1))
                record.setdefault("helpers",{})[name]={"action":"Remove only @main; no original scenario run",
                    "original":record["inputs"][name],"adapted":digest(target)}
            else:target.write_bytes(data);assert digest(target)==record["inputs"][name]
            sources.append(str(target))
        assert record["inputs"][PRODUCT]["sha256"]==args.expected_source_sha256
        record["compiler"]=subprocess.check_output([SWIFTC,"--version"],text=True).strip()
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n header "/usr/include/sqlite3.h"\n link "sqlite3"\n export *\n}\n')
        record["sqlite_header"]=digest(pathlib.Path("/usr/include/sqlite3.h"))
        library=pathlib.Path("/usr/lib/x86_64-linux-gnu/libsqlite3.so").resolve(strict=True)
        record["sqlite_library"]={"path":str(library),**digest(library)}
        binary=out/"migration-recovery-constructed"
        command=[SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(temporary/"module-cache"),"-o",str(binary),*sources]
        record["compile"]=run(command,out,"compile")
        assert record["compile"]["exit"]==0,"Constructed harness/source did not compile; no product case executed"
        record["binary"]=digest(binary);record["executions"]=[];all_cases=[]
        for scenario in SCENARIOS:
            folder=out/"runs"/scenario;folder.mkdir(parents=True);fixture=temporary/scenario
            item={"scenario":scenario,"fixture":str(fixture),"started_at":now()};record["executions"].append(item)
            item["prepare"]=run([str(binary),"prepare",scenario,str(fixture)],folder,"prepare")
            assert item["prepare"]["exit"]==0,"Owned fixture preparation failed"
            item["constructed_phase"]=construct_phase(fixture,scenario=="directory-retirement")
            item["before_recovery_tree"]=tree(fixture)
            item["recovery"]=run([str(binary),"recover",scenario,str(fixture)],folder,"recover")
            parsed=rows(folder/"recover.stdout.log");cases=[value for value in parsed if "case" in value]
            summaries=[value for value in parsed if "passed" in value and "failed" in value]
            assert len(cases)==1 and cases[0]["case"]==scenario+"_constructed_state_recovers"
            assert cases[0]["pid"]==item["recovery"]["pid"] and cases[0]["effective_uid"]==1000
            assert len(summaries)==1 and summaries[0]["passed"]+summaries[0]["failed"]==1 and summaries[0]["skipped"]==0
            assert item["recovery"]["exit"] in (0,1)
            item["cases"]=cases;item["summary"]=summaries[0];all_cases.extend(cases)
            item["after_recovery_tree"]=tree(fixture)
            destination=pathlib.Path(item["constructed_phase"]["destination"])
            pending=destination.with_name(destination.name+".migration-pending.json")
            backup=pathlib.Path(item["constructed_phase"]["backup"])
            if pending.exists():item["pending_after_recovery"]=digest(pending)
            if backup.exists():item["backup_identity_after_recovery"]=identity(backup)
            copied=folder/"fixture-bytes-custody-copy";shutil.copytree(fixture,copied,symlinks=True)
            assert tree(copied)==tree(fixture)
            item["durable_custody"]={"path":str(copied),"exact_file_bytes":True,"original_tmpfs_objects_retained":True,
                "cross_volume_inode_identity_preserved":False,"restorable_pending_transaction_image":False}
            item["finished_at"]=now()
        record["cases"]=all_cases
        record["summary"]={"passed":sum(value["status"]=="PASS" for value in all_cases),
                           "failed":sum(value["status"]=="FAIL" for value in all_cases),"skipped":0}
        for name,value in record["inputs"].items():assert digest(ROOT/name)==value
        assert digest(binary)==record["binary"]
        record["capacity_after"]={"project":space(out),"tmpfs":space(temporary)}
        code=0 if record["summary"]["failed"]==0 else 1
        record["status"]="PASS_EXECUTED_CONSTRUCTED_STATES" if code==0 else "FAIL_EXECUTED_CONSTRUCTED_STATES"
    except Exception as error:
        record["status"]="NOT_ACCEPTED";record["error"]=type(error).__name__+": "+str(error)
    finally:
        record["runner"]=digest(pathlib.Path(__file__));record["finished_at"]=now()
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({key:record.get(key) for key in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
