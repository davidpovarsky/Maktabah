#!/usr/bin/env python3
"""Owned-child SIGKILL at a proven FileManager move boundary; whole production source."""
import argparse,base64,datetime,hashlib,json,os,pathlib,platform,pwd,signal,subprocess,sys,time
ROOT=pathlib.Path(__file__).resolve().parents[4]
PRODUCT="Source/Otzaria/Storage/ITorahSharedContainer.swift"
SUPPORT=["Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
         "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
         "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift",
         "Vendor/OtzariaDataProfileTests/AppConfigShim.swift"]
FIXTURE="Tests/HQ/otz-pro02-library-20261201/migration-publication/MigrationPublicationControls.swift"
FIXTURE_SHA="6fd3ad61ee784e0d1182c495890740b860aab0fc7ab59bb6a6da14475ccb62ad"
CONTROL="Tests/HQ/otz-pro02-library-20261201/migration-interruption/MigrationInterruptionControls.swift"
SWIFTC="/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(path):
    data=path.read_bytes()
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def fingerprint_tree(root):
    return {str(p.relative_to(root)):digest(p) for p in sorted(root.rglob("*")) if p.is_file()}
def rows(path):
    return [json.loads(line) for line in path.read_text().splitlines() if line.startswith("{")]
def wait_file(path,process,seconds):
    deadline=time.monotonic()+seconds
    while not path.exists():
        assert process.poll() is None,"Owned child exited before checkpoint"
        assert time.monotonic()<deadline,"Owned child checkpoint timed out"
        time.sleep(.01)
def proc_identity(process):
    status=pathlib.Path("/proc")/str(process.pid)/"status"
    result={"pid":process.pid,"status":status.read_text(),
            "cmdline":(status.parent/"cmdline").read_bytes().replace(b"\0",b" ").decode(),
            "exe":os.readlink(status.parent/"exe")}
    assert process.poll() is None
    return result
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute();out.mkdir(parents=True,exist_ok=False)
    record={"schema":"otz-pro02.library-process-interruption/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":now(),"host":platform.node(),"platform":platform.platform(),
            "effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "native_ui":False,"production_corpus":False,"power_loss_executed":False,
            "darwin_crossprocess_locking_executed":False,"interprocess_installer_race_executed":False,
            "product_instrumentation":False,"previous_21_or_84_controls_executed":False,
            "scope":"Complete production source; own child killed only after proven actual libc rename boundary"}
    processes=[];handles=[];code=2
    def launch(command,stem,environment=None):
        stdout=(out/(stem+".stdout.log")).open("xb");stderr=(out/(stem+".stderr.log")).open("xb")
        handles.extend([stdout,stderr])
        p=subprocess.Popen(command,stdout=stdout,stderr=stderr,start_new_session=True,env=environment)
        processes.append(p)
        return p
    def bounded(command,stem,seconds):
        start=time.monotonic();p=launch(command,stem)
        return p.wait(timeout=seconds),time.monotonic()-start
    try:
        assert sys.platform=="linux" and record["effective_uid"]==1000 and record["user"]=="ubuntu"
        source_names=[PRODUCT,*SUPPORT,FIXTURE,CONTROL]
        record["inputs"]={};sources=[]
        for name in source_names:
            source=ROOT/name
            target=out/"inputs"/name;target.parent.mkdir(parents=True,exist_ok=True)
            value=source.read_bytes();record["inputs"][name]=digest(source)
            if name==FIXTURE:
                assert record["inputs"][name]["sha256"]==FIXTURE_SHA
                text=value.decode();assert text.count("@main\n")==1
                target.write_text(text.replace("@main\n","",1))
                record["fixture_adapter"]={"action":"Remove only original @main annotation; no old scenarios invoked",
                                            "original":record["inputs"][name],"adapted":digest(target)}
            else:
                target.write_bytes(value);assert digest(target)==record["inputs"][name]
            sources.append(str(target))
        assert record["inputs"][PRODUCT]["sha256"]==args.expected_source_sha256
        record["compiler"]=subprocess.check_output([SWIFTC,"--version"],text=True,timeout=30).strip()
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n  header "/usr/include/sqlite3.h"\n  link "sqlite3"\n  export *\n}\n')
        record["sqlite_header"]=digest(pathlib.Path("/usr/include/sqlite3.h"))
        library=pathlib.Path("/usr/lib/x86_64-linux-gnu/libsqlite3.so").resolve(strict=True)
        record["sqlite_library"]={"path":str(library),**digest(library)}
        binary=out/"migration-interruption-controls"
        command=[SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(out/"module-cache"),"-o",str(binary),*sources]
        record["compile_command"]=command
        record["compile_exit"],record["compile_seconds"]=bounded(command,"compile",180)
        assert record["compile_exit"]==0,"Control/source compile failed; no product cases executed"
        record["binary"]=digest(binary)
        shim_source=ROOT/"Tests/HQ/otz-pro02-library-20261201/migration-interruption/rename-checkpoint.c"
        record["checkpoint_source"]=digest(shim_source)
        staged_shim=out/"rename-checkpoint.c";staged_shim.write_bytes(shim_source.read_bytes())
        shim_binary=out/"rename-checkpoint.so"
        shim_command=["/usr/bin/cc","-std=c11","-Wall","-Wextra","-Werror","-O2","-fPIC","-shared",
                      "-o",str(shim_binary),str(staged_shim),"-ldl"]
        record["checkpoint_compile_command"]=shim_command
        record["checkpoint_compile_exit"],record["checkpoint_compile_seconds"]=bounded(shim_command,"checkpoint-compile",30)
        assert record["checkpoint_compile_exit"]==0,"Checkpoint shim did not compile"
        record["checkpoint_binary"]=digest(shim_binary)
        fixture=out/"fixtures"/"metadata-published-before-payload"
        command=[str(binary),"prepare",str(fixture)]
        record["prepare_command"]=command
        record["prepare_exit"],record["prepare_seconds"]=bounded(command,"prepare",10)
        assert record["prepare_exit"]==0,"Fixture preparation failed"
        record["prepare_rows"]=rows(out/"prepare.stdout.log")
        expected={k:base64.b64decode(v,validate=True) for k,v in json.loads((fixture/"PAIR-WITNESSES.json").read_text()).items()}
        assert len(expected["incomingPayload"])==len(expected["previousPayload"])
        assert expected["incomingPayload"]!=expected["previousPayload"]
        record["fixture_witnesses"]={k:{"bytes":len(v),"sha256":hashlib.sha256(v).hexdigest()} for k,v in expected.items()}
        command=[str(binary),"publish-preload",str(fixture)]
        assert "LD_PRELOAD" not in os.environ,"Do not inherit unrelated instrumentation"
        environment=os.environ.copy()
        environment.update({"LD_PRELOAD":str(shim_binary),
                            "OTZ_INTERRUPT_DESTINATION":str(fixture/"shared/Otzaria/seforim.db"),
                            "OTZ_INTERRUPT_CHECKPOINT":str(fixture/"PUBLISH-CHECKPOINT.json")})
        record["checkpoint_environment"]={k:environment[k] for k in ["LD_PRELOAD","OTZ_INTERRUPT_DESTINATION","OTZ_INTERRUPT_CHECKPOINT"]}
        publisher=launch(command,"publish",environment)
        record["publisher"]={"command":command,"pid":publisher.pid}
        checkpoint=fixture/"PUBLISH-CHECKPOINT.json"
        wait_file(checkpoint,publisher,10)
        observed=json.loads(checkpoint.read_text())
        assert observed["pid"]==publisher.pid and observed["effective_uid"]==1000
        assert observed["boundary"]=="before-final-payload-move-after-metadata-publication"
        deadline=time.monotonic()+3
        while True:
            identity=proc_identity(publisher)
            state=next(x for x in identity["status"].splitlines() if x.startswith("State:"))
            if "T" in state:break
            assert time.monotonic()<deadline,"Owned checkpoint child did not become stopped"
            time.sleep(.01)
        assert pathlib.Path(identity["exe"])==binary
        uid_line=next(x for x in identity["status"].splitlines() if x.startswith("Uid:"))
        assert uid_line.split()[1:]==["1000"]*4
        staged=pathlib.Path(observed["source"]);destination=pathlib.Path(observed["destination"])
        assert staged.is_relative_to(fixture) and destination.is_relative_to(fixture)
        metadata=destination.parent/"seforim-installation.json"
        assert observed["mechanism"]=="test-child-libc-rename-interposition" and observed["api"] in ("rename","renameat")
        assert staged.read_bytes()==expected["incomingPayload"] and not destination.exists()
        assert metadata.read_bytes()==expected["incomingMetadata"]
        backups=sorted(destination.parent.glob("*.migration-backup.*"))
        assert len(backups)==2
        actual_backups={p.name:p.read_bytes() for p in backups}
        assert sorted(actual_backups.values())==sorted([expected["previousPayload"],expected["previousMetadata"]])
        record["publisher"]["proven_stopped_identity"]=identity
        record["checkpoint"]=observed
        record["checkpoint_filesystem_verification"]={"staged_matches_incoming":True,"destination_absent":True,
             "metadata_matches_incoming":True,"backups_match_exact_previous_pair":True,
             "backups":[str(p) for p in backups]}
        record["checkpoint_receipt"]=digest(checkpoint)
        record["before_kill_tree"]=fingerprint_tree(fixture)
        record["publisher"]["signal"]={"signal":"SIGKILL","pid":publisher.pid,"at":now(),"only_owned_child":True}
        publisher.kill()
        record["publisher"]["exit"]=publisher.wait(timeout=5)
        assert record["publisher"]["exit"]==-signal.SIGKILL
        record["process_crash_executed"]=True
        legacy=fixture/"legacy";retained=fixture/"retained-unavailable-legacy"
        legacy_before=fingerprint_tree(legacy);legacy.rename(retained)
        assert fingerprint_tree(retained)==legacy_before and not legacy.exists()
        record["legacy_unavailable"]={"configured_path":str(legacy),"retained_path_not_passed_to_product":str(retained),
                                      "original_bytes_retained":True,"tree":legacy_before}
        command=[str(binary),"recover",str(fixture)]
        recovery=launch(command,"recover");record["recovery"]={"command":command,"pid":recovery.pid,"preload":False}
        wait_file(fixture/"READY-FOR-LEGACY-RETURN",recovery,10)
        record["recovery"]["phase1"]=json.loads((fixture/"RECOVERY-PHASE1.json").read_text())
        record["after_fresh_startup_tree"]=fingerprint_tree(fixture)
        assert fingerprint_tree(retained)==legacy_before
        retained.rename(legacy)
        (fixture/"LEGACY-RETURNED").write_text("Owned original legacy source restored")
        record["recovery"]["legacy_restored_at"]=now()
        record["recovery"]["exit"]=recovery.wait(timeout=15)
        parsed=rows(out/"recover.stdout.log")
        cases=[x for x in parsed if "case" in x];summaries=[x for x in parsed if "passed" in x and "failed" in x]
        assert [x["case"] for x in cases]==["fresh_process_recovers_validated_pair_without_legacy_root",
                                           "same_recovery_process_retries_after_legacy_root_returns"]
        assert all(x["recovery_pid"]==recovery.pid and x["effective_uid"]==1000 for x in cases)
        assert len(summaries)==1 and summaries[0]["passed"]+summaries[0]["failed"]==2 and summaries[0]["skipped"]==0
        assert record["recovery"]["exit"] in (0,1)
        assert fingerprint_tree(legacy)==legacy_before
        assert (fixture/"shared/notes-bookmarks-settings").read_bytes()==expected["settings"]
        record["cases"]=cases;record["summary"]=summaries[0]
        record["after_same_process_retry_tree"]=fingerprint_tree(fixture)
        for name,value in record["inputs"].items():assert digest(ROOT/name)==value
        assert digest(binary)==record["binary"]
        assert digest(shim_source)==record["checkpoint_source"] and digest(shim_binary)==record["checkpoint_binary"]
        code=0 if record["summary"]["failed"]==0 else 1
        record["status"]="PASS_EXECUTED_PROCESS_INTERRUPTION_CONTROLS" if code==0 else "FAIL_EXECUTED_PROCESS_INTERRUPTION_CONTROLS"
    except Exception as error:
        record["status"]="NOT_ACCEPTED"
        record["error"]=type(error).__name__+": "+str(error)
    finally:
        cleanup=[]
        for process in processes:
            if process.poll() is None:
                identity={"pid":process.pid,"owned_child_cleanup":True}
                try:
                    identity["process_identity"]=proc_identity(process)
                    process.kill();identity["exit"]=process.wait(timeout=5)
                except Exception as error:identity["error"]=str(error)
                cleanup.append(identity)
        for handle in handles:handle.close()
        record["owned_child_cleanup"]=cleanup
        record["runner"]=digest(pathlib.Path(__file__))
        record["finished_at"]=now()
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({k:record.get(k) for k in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
