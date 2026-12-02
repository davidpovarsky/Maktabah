#!/usr/bin/env python3
"""Additional concrete pending-transaction states; one compiled source closure."""
import argparse,base64,hashlib,importlib.util,json,os,pathlib,pwd,signal,stat,subprocess,sys,time
sys.dont_write_bytecode=True
HERE=pathlib.Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("interruption_driver",HERE/"run.py")
base=importlib.util.module_from_spec(spec);spec.loader.exec_module(base)
ROOT=base.ROOT
CONTROL="Tests/HQ/otz-pro02-library-20261201/migration-interruption/MigrationRecoveryBoundaryControls.swift"
SHIM="Tests/HQ/otz-pro02-library-20261201/migration-interruption/boundary-checkpoint.c"
SCENARIOS=["database-already-published","database-legacy-metadata-absent","cross-index-database-cleanup",
           "record-malformed","record-version","record-kind","record-profile","record-unsafe-name",
           "record-payload-conflict","record-metadata-conflict","published-incomplete-prior"]
REPAIRS=set(SCENARIOS[3:])
def snapshot(root):
    result={}
    def visit(path,key):
        if path.is_dir():
            result[key+"/"]=b""
            for child in sorted(path.iterdir()):visit(child,key+"/"+child.name)
        else:result[key]=path.read_bytes()
    visit(root,"");return result
def decode(value):return {k:base64.b64decode(v,validate=True) for k,v in value.items()}
def identity(path):
    info=path.lstat()
    kind="NSFileTypeDirectory" if stat.S_ISDIR(info.st_mode) else ("NSFileTypeSymbolicLink" if stat.S_ISLNK(info.st_mode) else "NSFileTypeRegular")
    return {"device":info.st_dev,"inode":info.st_ino,"type":kind,"size":info.st_size}
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute();out.mkdir(parents=True,exist_ok=False)
    record={"schema":"otz-pro02.pending-migration-boundaries/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":base.now(),"effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "native_ui":False,"native_index_engine":False,"power_loss":False,"concurrent_installer_race":False,
            "production_corpus":False,"previous_full_suites_executed":False,"scenarios":SCENARIOS}
    processes=[];handles=[];code=2
    def launch(command,folder,stem,env=None):
        stdout=(folder/(stem+".stdout.log")).open("xb");stderr=(folder/(stem+".stderr.log")).open("xb")
        handles.extend([stdout,stderr])
        process=subprocess.Popen(command,stdout=stdout,stderr=stderr,start_new_session=True,env=env)
        processes.append(process);return process
    def bounded(command,folder,stem,timeout):
        started=time.monotonic();p=launch(command,folder,stem)
        return p.wait(timeout=timeout),time.monotonic()-started
    try:
        assert sys.platform=="linux" and os.geteuid()==1000 and record["user"]=="ubuntu"
        assert "LD_PRELOAD" not in os.environ
        record["inputs"]={};sources=[]
        for name in [base.PRODUCT,*base.SUPPORT,base.FIXTURE,CONTROL]:
            source=ROOT/name;target=out/"inputs"/name;target.parent.mkdir(parents=True,exist_ok=True)
            data=source.read_bytes();record["inputs"][name]=base.digest(source)
            if name==base.FIXTURE:
                assert record["inputs"][name]["sha256"]==base.FIXTURE_SHA
                text=data.decode();assert text.count("@main\n")==1
                target.write_text(text.replace("@main\n","",1))
                record["fixture_adapter"]={"action":"Remove only @main; do not execute original scenarios","sha256":base.digest(target)["sha256"]}
            else:target.write_bytes(data)
            sources.append(str(target))
        assert record["inputs"][base.PRODUCT]["sha256"]==args.expected_source_sha256
        record["compiler"]=subprocess.check_output([base.SWIFTC,"--version"],text=True,timeout=30).strip()
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n header "/usr/include/sqlite3.h"\n link "sqlite3"\n export *\n}\n')
        binary=out/"migration-recovery-boundaries"
        command=[base.SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(out/"module-cache"),"-o",str(binary),*sources]
        record["compile_command"]=command
        record["compile_exit"],record["compile_seconds"]=bounded(command,out,"compile",180)
        assert record["compile_exit"]==0,"Boundary harness/source did not compile"
        record["binary"]=base.digest(binary)
        shim_source=ROOT/SHIM;record["checkpoint_source"]=base.digest(shim_source)
        staged_shim=out/"boundary-checkpoint.c";staged_shim.write_bytes(shim_source.read_bytes())
        shim_binary=out/"boundary-checkpoint.so"
        command=["/usr/bin/cc","-std=c11","-Wall","-Wextra","-Werror","-O2","-fPIC","-shared",
                 "-o",str(shim_binary),str(staged_shim),"-ldl"]
        record["checkpoint_compile_command"]=command
        record["checkpoint_compile_exit"],record["checkpoint_compile_seconds"]=bounded(command,out,"checkpoint-compile",30)
        assert record["checkpoint_compile_exit"]==0,"Boundary shim compile failed"
        record["checkpoint_binary"]=base.digest(shim_binary)
        record["executions"]=[];all_cases=[]
        for scenario in SCENARIOS:
            folder=out/"runs"/scenario;folder.mkdir(parents=True)
            fixture=folder/"fixture"
            item={"scenario":scenario,"fixture":str(fixture),"started_at":base.now()}
            record["executions"].append(item)
            item["prepare_exit"],item["prepare_seconds"]=bounded([str(binary),"prepare",scenario,str(fixture)],folder,"prepare",10)
            assert item["prepare_exit"]==0,"Owned fixture preparation failed"
            expected=json.loads((fixture/"WITNESSES.json").read_text())
            is_index=scenario=="cross-index-database-cleanup"
            destination=fixture/("shared/Otzaria/TantivySearchIndex" if is_index else "shared/Otzaria/seforim.db")
            pending=destination.with_name(destination.name+".migration-pending.json")
            phase="after" if scenario in ("database-already-published","published-incomplete-prior") else "before"
            env=os.environ.copy()
            env.update({"LD_PRELOAD":str(shim_binary),"OTZ_INTERRUPT_DESTINATION":str(destination),
                        "OTZ_INTERRUPT_CHECKPOINT":str(fixture/"PUBLISH-CHECKPOINT.json"),"OTZ_INTERRUPT_PHASE":phase})
            item["publisher_environment"]={k:env[k] for k in ["LD_PRELOAD","OTZ_INTERRUPT_DESTINATION","OTZ_INTERRUPT_CHECKPOINT","OTZ_INTERRUPT_PHASE"]}
            command=[str(binary),"publish",scenario,str(fixture)]
            publisher=launch(command,folder,"publish",env)
            item["publisher"]={"command":command,"pid":publisher.pid}
            checkpoint=fixture/"PUBLISH-CHECKPOINT.json"
            base.wait_file(checkpoint,publisher,10)
            observed=json.loads(checkpoint.read_text())
            assert observed["pid"]==publisher.pid and observed["effective_uid"]==1000
            assert observed["boundary"]==phase+"-final-payload-move-after-metadata-publication"
            deadline=time.monotonic()+3
            while True:
                proof=base.proc_identity(publisher)
                state=next(v for v in proof["status"].splitlines() if v.startswith("State:"))
                if "T" in state:break
                assert time.monotonic()<deadline,"Checkpoint child did not stop"
                time.sleep(.01)
            assert proof["exe"]==str(binary)
            assert next(v for v in proof["status"].splitlines() if v.startswith("Uid:")).split()[1:]==["1000"]*4
            staged=pathlib.Path(observed["source"])
            assert observed["destination"]==str(destination) and staged.is_relative_to(fixture)
            pending_bytes=pending.read_bytes();transaction=json.loads(pending_bytes)
            assert transaction["version"]==1 and transaction["profileID"]=="production"
            assert transaction["kind"]==("otzariaSearch" if is_index else "database")
            assert transaction["stagedPayloadName"]==staged.name and transaction["destinationPayloadName"]==destination.name
            actual_candidate=staged if phase=="before" else destination
            assert actual_candidate.exists() and (not destination.exists() if phase=="before" else not staged.exists())
            assert identity(actual_candidate)==transaction["incomingPayload"]
            assert snapshot(actual_candidate)==decode(expected["incoming"])
            previous=destination.parent/transaction["payloadBackupName"]
            assert identity(previous)==transaction["previousPayload"] and snapshot(previous)==decode(expected["previous"])
            metadata=None if is_index else destination.parent/"seforim-installation.json"
            metadata_bytes=base64.b64decode(expected["incomingMetadata"]) if "incomingMetadata" in expected else None
            if metadata is not None:
                staged_metadata=destination.parent/transaction["stagedMetadataName"]
                if metadata_bytes is None:
                    assert not metadata.exists() and not staged_metadata.exists() and transaction.get("incomingMetadata") is None
                else:
                    assert metadata.read_bytes()==metadata_bytes and staged_metadata.read_bytes()==metadata_bytes
                    assert identity(staged_metadata)==transaction["incomingMetadata"]
                previous_metadata=destination.parent/transaction["metadataBackupName"]
                assert identity(previous_metadata)==transaction["previousMetadata"]
                assert previous_metadata.read_bytes()==base64.b64decode(expected["previousMetadata"])
            item["checkpoint"]={"observed":observed,"process_identity":proof,"record":transaction,
                                "record_digest":base.digest(pending),"candidate_identity":identity(actual_candidate),
                                "previous_identity":identity(previous),"all_pair_witnesses_exact":True}
            item["before_kill_tree"]=base.fingerprint_tree(fixture)
            publisher.kill();item["publisher"]["exit"]=publisher.wait(timeout=5)
            assert item["publisher"]["exit"]==-signal.SIGKILL
            item["publisher"]["signal"]={"name":"SIGKILL","pid":publisher.pid,"only_owned_child":True,"at":base.now()}
            legacy=fixture/"legacy";retained=fixture/"retained-unavailable-legacy"
            legacy.rename(retained)
            assert snapshot(retained)==decode(expected["legacy"])
            # Preserve every artificial fault member outside product's configured roots.
            (fixture/"ORIGINAL-PENDING.json").write_bytes(pending_bytes)
            if scenario.startswith("record-"):
                changed=dict(transaction)
                if scenario=="record-malformed":pending.write_bytes(b"{malformed owned pending record")
                elif scenario=="record-version":changed["version"]=999;pending.write_text(json.dumps(changed))
                elif scenario=="record-kind":changed["kind"]="unknown";pending.write_text(json.dumps(changed))
                elif scenario=="record-profile":changed["profileID"]="mini-test-10";pending.write_text(json.dumps(changed))
                elif scenario=="record-unsafe-name":changed["stagedPayloadName"]="../../outside-sentinel";pending.write_text(json.dumps(changed))
                elif scenario=="record-payload-conflict":
                    staged.rename(fixture/"retained-exact-staged-payload")
                    staged.write_bytes(decode(expected["previous"])[""])
                    assert staged.stat().st_size==transaction["incomingPayload"]["size"]
                    assert identity(staged)!=transaction["incomingPayload"]
                    item["fault_identity"]=identity(staged)
                elif scenario=="record-metadata-conflict":
                    (fixture/"retained-exact-canonical-metadata").write_bytes(metadata.read_bytes())
                    metadata.write_bytes(b"{unknown canonical identity")
            elif scenario=="published-incomplete-prior":
                previous_metadata=destination.parent/transaction["metadataBackupName"]
                previous_metadata.rename(fixture/"retained-exact-previous-metadata")
                data=bytearray(destination.read_bytes());data[:16]=b"X"*16;destination.write_bytes(data)
                assert identity(destination)==transaction["incomingPayload"]
                item["fault"]="Prior metadata retained out of transaction; canonical payload corrupted in place at same size/inode"
            item["before_recovery_tree"]=base.fingerprint_tree(fixture)
            recovery=launch([str(binary),"recover",scenario,str(fixture)],folder,"recover")
            item["recovery"]={"pid":recovery.pid,"preload":False}
            if scenario in REPAIRS:
                base.wait_file(fixture/"READY-FOR-REPAIR",recovery,10)
                item["before_repair_tree"]=base.fingerprint_tree(fixture)
                if scenario=="record-payload-conflict":
                    staged.rename(fixture/"retained-colliding-payload")
                    (fixture/"retained-exact-staged-payload").rename(staged)
                    assert identity(staged)==transaction["incomingPayload"]
                elif scenario=="record-metadata-conflict":
                    (fixture/"retained-conflicting-canonical-metadata").write_bytes(metadata.read_bytes())
                    metadata.write_bytes((fixture/"retained-exact-canonical-metadata").read_bytes())
                elif scenario=="published-incomplete-prior":
                    (fixture/"retained-exact-previous-metadata").rename(previous_metadata)
                    destination.write_bytes(decode(expected["incoming"])[""])
                    assert identity(destination)==transaction["incomingPayload"]
                else:pending.write_bytes(pending_bytes)
                (fixture/"REPAIRED").write_text("Exact owned authority/object restored; source still unavailable")
                item["recovery"]["repair_at"]=base.now()
            item["recovery"]["exit"]=recovery.wait(timeout=15)
            values=base.rows(folder/"recover.stdout.log")
            cases=[v for v in values if "case" in v];summary=[v for v in values if "passed" in v and "failed" in v]
            assert len(cases)==2 and len(summary)==1 and summary[0]["passed"]+summary[0]["failed"]==2 and summary[0]["skipped"]==0
            assert item["recovery"]["exit"] in (0,1)
            assert all(v["pid"]==recovery.pid and v["effective_uid"]==1000 for v in cases)
            assert snapshot(retained)==decode(expected["legacy"])
            item["cases"]=cases;item["summary"]=summary[0];all_cases.extend(cases)
            item["after_recovery_tree"]=base.fingerprint_tree(fixture)
            item["finished_at"]=base.now()
            (folder/"RESULT.json").write_text(json.dumps(item,indent=2,sort_keys=True)+"\n")
        assert len(all_cases)==2*len(SCENARIOS) and len({v["case"] for v in all_cases})==len(all_cases)
        record["summary"]={"passed":sum(v["status"]=="PASS" for v in all_cases),"failed":sum(v["status"]!="PASS" for v in all_cases),"skipped":0,"scenarios":len(SCENARIOS)}
        for name,value in record["inputs"].items():assert base.digest(ROOT/name)==value
        assert base.digest(shim_source)==record["checkpoint_source"] and base.digest(binary)==record["binary"]
        code=0 if record["summary"]["failed"]==0 else 1
        record["status"]="PASS_EXECUTED_PENDING_BOUNDARIES" if code==0 else "FAIL_EXECUTED_PENDING_BOUNDARIES"
    except Exception as error:
        record["status"]="NOT_ACCEPTED"
        record["error"]=type(error).__name__+": "+str(error)
    finally:
        cleanup=[]
        for process in processes:
            if process.poll() is None:
                item={"pid":process.pid,"only_owned_child":True}
                try:
                    item["identity"]=base.proc_identity(process);process.kill();item["exit"]=process.wait(timeout=5)
                except Exception as error:item["error"]=str(error)
                cleanup.append(item)
        for handle in handles:handle.close()
        record["owned_child_cleanup"]=cleanup
        record["runner"]=base.digest(pathlib.Path(__file__))
        record["support_driver"]=base.digest(HERE/"run.py")
        record["finished_at"]=base.now()
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({k:record.get(k) for k in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
