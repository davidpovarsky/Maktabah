#!/usr/bin/env python3
"""Only the three approved negative boundaries of constructed journal recovery."""
import argparse,base64,importlib.util,json,os,pathlib,pwd,shutil,subprocess,sys,time,uuid
sys.dont_write_bytecode=True
HERE=pathlib.Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("constructed_helpers",HERE/"run-constructed.py")
base=importlib.util.module_from_spec(spec);spec.loader.exec_module(base)
ROOT=base.ROOT
CONTROL=base.PREFIX+"followup-constructed/MigrationRecoveryNegativeControls.swift"
SCENARIOS=["directory-unknown-backup","directory-invalid-canonical","same-root-no-journal"]
def all_identities(root):return {str(path.relative_to(root)):base.identity(path) for path in [root,*sorted(root.rglob("*"))]}
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    parser.add_argument("--tmpfs-root",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute();out.mkdir(parents=True,exist_ok=False);temporary=args.tmpfs_root.absolute()
    record={"schema":"otz-pro02.constructed-migration-negatives/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":base.now(),"effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "host":os.uname().nodename,"constructed_state":True,"actual_process_interruption":False,
            "preload_or_interposition":False,"signal_dispatch":False,"native_ui":False,"darwin_execution":False,
            "native_index_engine":False,"production_corpus":False,"previous_full_suites_executed":False,
            "scope":"Only three approved negative constructed phases through the complete public recovery entrypoint"}
    code=2
    def run(command,folder,stem):
        started=time.monotonic()
        with (folder/(stem+".stdout.log")).open("xb") as stdout,(folder/(stem+".stderr.log")).open("xb") as stderr:
            process=subprocess.Popen(command,stdout=stdout,stderr=stderr);status=process.wait()
        return {"command":command,"pid":process.pid,"exit":status,"seconds":time.monotonic()-started}
    try:
        assert sys.platform=="linux" and os.geteuid()==1000 and record["user"]=="ubuntu" and "LD_PRELOAD" not in os.environ
        assert temporary.parent==pathlib.Path("/dev/shm") and temporary.name.startswith("otz-pro02-library-constructed-")
        record["capacity_before"]={"project":base.space(out),"tmpfs":base.space(temporary.parent)}
        assert record["capacity_before"]["tmpfs"]["filesystem"]=="tmpfs"
        assert record["capacity_before"]["project"]["available_bytes"]>50_000_000
        assert record["capacity_before"]["tmpfs"]["available_bytes"]>1_000_000_000
        temporary.mkdir(exist_ok=False);record["tmpfs_root"]=str(temporary)
        record["inputs"]={};sources=[]
        for name in [base.PRODUCT,*base.SUPPORT,base.FIXTURE,base.BOUNDARY,CONTROL]:
            source=ROOT/name;target=out/"inputs"/name;target.parent.mkdir(parents=True,exist_ok=True)
            data=source.read_bytes();record["inputs"][name]=base.digest(source)
            if name in base.HELPERS:
                assert record["inputs"][name]["sha256"]==base.HELPERS[name]
                text=data.decode();assert text.count("@main\n")==1
                target.write_text(text.replace("@main\n","",1))
                record.setdefault("helpers",{})[name]={"action":"Remove only @main; no original scenarios invoked",
                    "original":record["inputs"][name],"adapted":base.digest(target)}
            else:target.write_bytes(data);assert base.digest(target)==record["inputs"][name]
            sources.append(str(target))
        assert record["inputs"][base.PRODUCT]["sha256"]==args.expected_source_sha256
        record["constructed_driver_dependency"]=base.digest(HERE/"run-constructed.py")
        record["compiler"]=subprocess.check_output([base.SWIFTC,"--version"],text=True).strip()
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n header "/usr/include/sqlite3.h"\n link "sqlite3"\n export *\n}\n')
        record["sqlite_header"]=base.digest(pathlib.Path("/usr/include/sqlite3.h"))
        library=pathlib.Path("/usr/lib/x86_64-linux-gnu/libsqlite3.so").resolve(strict=True)
        record["sqlite_library"]={"path":str(library),**base.digest(library)}
        binary=out/"migration-recovery-negatives"
        command=[base.SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(temporary/"module-cache"),"-o",str(binary),*sources]
        record["compile"]=run(command,out,"compile")
        assert record["compile"]["exit"]==0,"Negative control/source compile failed; no cases executed"
        record["binary"]=base.digest(binary);record["executions"]=[];all_cases=[]
        for scenario in SCENARIOS:
            folder=out/"runs"/scenario;folder.mkdir(parents=True);fixture=temporary/scenario
            item={"scenario":scenario,"fixture":str(fixture),"started_at":base.now()};record["executions"].append(item)
            item["prepare"]=run([str(binary),"prepare",scenario,str(fixture)],folder,"prepare")
            assert item["prepare"]["exit"]==0,"Negative fixture preparation failed"
            if scenario=="same-root-no-journal":
                marker=fixture/"shared/Otzaria"/("seforim.db.migrating.123-"+str(uuid.uuid4()).upper())
                marker.write_bytes(b"Owned staging marker: same-root no-record path must not clean it")
                legacy=fixture/"legacy";legacy.rename(fixture/"retained-unavailable-legacy")
                item["constructed_phase"]={"pending_record_absent":True,"owned_staging_marker":str(marker),
                    "marker":base.digest(marker),"roots":"shared root only","record_author":"none"}
            else:
                item["constructed_phase"]=base.construct_phase(fixture,True)
                phase=item["constructed_phase"];backup=pathlib.Path(phase["backup"]);destination=pathlib.Path(phase["destination"])
                if scenario=="directory-unknown-backup":
                    original=base.identity(backup);retained=fixture/"retained-original-backup-root"
                    backup.rename(retained);backup.mkdir()
                    for number in range(1,4):(backup/("unknown-"+str(number))).write_bytes(("Unknown replacement member "+str(number)).encode())
                    replacement=base.identity(backup)
                    assert replacement["inode"]!=original["inode"] and replacement["device"]==original["device"]
                    assert replacement["type"]==original["type"] and base.identity(retained)==original
                    assert replacement["size"]==phase["pending_record"]["previousPayload"]["size"]
                    item["negative_witness"]={"original_backup_identity":original,"retained_original_backup":str(retained),
                        "replacement_backup_identity":replacement,"different_inode":True,"same_recorded_size":True,
                        "unknown_member_bytes":base.tree(backup)}
                else:
                    metadata=destination/"meta.json";good=metadata.read_bytes()
                    preserved=fixture/"retained-original-incoming-meta.json";preserved.write_bytes(good)
                    before=base.identity(destination);metadata_identity=base.identity(metadata)
                    with metadata.open("r+b") as handle:handle.write(b"!"*len(good))
                    assert base.identity(destination)==before==phase["pending_record"]["incomingPayload"]
                    assert base.identity(metadata)==metadata_identity and metadata.read_bytes()!=good
                    item["negative_witness"]={"incoming_directory_identity_unchanged":before,
                        "corrupted_internal_meta_identity_unchanged":metadata_identity,"retained_original_metadata":base.digest(preserved),
                        "invalid_metadata":base.digest(metadata),"partial_previous_backup_identity":base.identity(backup)}
            shared=fixture/"shared"
            item["before_recovery_tree"]=base.tree(fixture);item["before_shared_identities"]=all_identities(shared)
            item["recovery"]=run([str(binary),"recover",scenario,str(fixture)],folder,"recover")
            parsed=base.rows(folder/"recover.stdout.log");cases=[value for value in parsed if "case" in value]
            summaries=[value for value in parsed if "passed" in value and "failed" in value]
            assert len(cases)==1 and cases[0]["case"]==scenario+"_constructed_negative_preserves_state"
            assert cases[0]["pid"]==item["recovery"]["pid"] and cases[0]["effective_uid"]==1000
            assert len(summaries)==1 and summaries[0]["passed"]+summaries[0]["failed"]==1 and summaries[0]["skipped"]==0
            assert item["recovery"]["exit"] in (0,1)
            item["cases"]=cases;item["summary"]=summaries[0];all_cases.extend(cases)
            item["after_recovery_tree"]=base.tree(fixture);item["after_shared_identities"]=all_identities(shared)
            assert item["after_shared_identities"]==item["before_shared_identities"],"Recovery changed an object in negative state"
            assert item["after_recovery_tree"]==item["before_recovery_tree"],"Recovery changed retained bytes in negative state"
            copied=folder/"fixture-bytes-custody-copy";shutil.copytree(fixture,copied,symlinks=True)
            assert base.tree(copied)==base.tree(fixture)
            item["durable_custody"]={"path":str(copied),"exact_file_bytes":True,"original_tmpfs_objects_retained":True,
                "cross_volume_inode_identity_preserved":False,"restorable_pending_transaction_image":False}
            item["finished_at"]=base.now()
        record["cases"]=all_cases
        record["summary"]={"passed":sum(value["status"]=="PASS" for value in all_cases),
                           "failed":sum(value["status"]=="FAIL" for value in all_cases),"skipped":0}
        for name,value in record["inputs"].items():assert base.digest(ROOT/name)==value
        assert base.digest(binary)==record["binary"]
        assert base.digest(HERE/"run-constructed.py")==record["constructed_driver_dependency"]
        record["capacity_after"]={"project":base.space(out),"tmpfs":base.space(temporary)}
        code=0 if record["summary"]["failed"]==0 else 1
        record["status"]="PASS_EXECUTED_CONSTRUCTED_NEGATIVES" if code==0 else "FAIL_EXECUTED_CONSTRUCTED_NEGATIVES"
    except Exception as error:
        record["status"]="NOT_ACCEPTED";record["error"]=type(error).__name__+": "+str(error)
    finally:
        record["runner"]=base.digest(pathlib.Path(__file__));record["finished_at"]=base.now()
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({key:record.get(key) for key in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
