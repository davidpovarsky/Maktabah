#!/usr/bin/env python3
"""Focused complete-source migration exception/retry evidence on real Linux SQLite/files."""
import argparse,datetime,hashlib,json,os,pathlib,platform,pwd,signal,subprocess,sys,time
ROOT=pathlib.Path(__file__).resolve().parents[4]
PRODUCT="Source/Otzaria/Storage/ITorahSharedContainer.swift"
SUPPORT=["Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
         "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
         "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift",
         "Vendor/OtzariaDataProfileTests/AppConfigShim.swift"]
CONTROL="Tests/HQ/otz-pro02-library-20261201/migration-publication/MigrationPublicationControls.swift"
SWIFTC="/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc"
SCENARIOS=["database-metadata-obstruction","zayit-metadata-obstruction","lexical-metadata-obstruction",
           "database-staged-loss","zayit-staged-loss","lexical-staged-loss","otzaria-staged-loss"]
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(path):
    data=path.read_bytes()
    return {"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
def execute(command,out,stem,timeout):
    started=time.monotonic()
    with (out/(stem+".stdout.log")).open("xb") as stdout,(out/(stem+".stderr.log")).open("xb") as stderr:
        process=subprocess.Popen(command,stdout=stdout,stderr=stderr,start_new_session=True)
        try:code=process.wait(timeout=timeout)
        finally:
            if process.poll() is None:
                os.killpg(process.pid,signal.SIGTERM)
                try:process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid,signal.SIGKILL)
                    process.wait(timeout=5)
    return code,time.monotonic()-started
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--source-file",type=pathlib.Path)
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute()
    out.mkdir(parents=True,exist_ok=False)
    record={"schema":"otz-pro02.library-migration-publication/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":now(),"host":platform.node(),"platform":platform.platform(),
            "effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "native_ui":False,"production_corpus":False,"darwin_crossprocess_locking_executed":False,
            "process_crash_executed":False,"lock_implementation_changed":False,
            "scope":"Whole production storage file; seven real filesystem exception/retry scenarios",
            "index_engine_acceptance":False}
    code=2
    try:
        assert sys.platform=="linux" and os.geteuid()!=0 and record["user"]=="ubuntu"
        selected=[(PRODUCT,args.source_file or ROOT/PRODUCT)]
        selected.extend((name,ROOT/name) for name in SUPPORT+[CONTROL])
        record["inputs"]={};copied=[]
        for name,source in selected:
            source=source.resolve(strict=True)
            record["inputs"][name]=digest(source)
            target=out/"inputs"/name
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(source.read_bytes())
            assert digest(target)==record["inputs"][name]
            copied.append(str(target))
        assert record["inputs"][PRODUCT]["sha256"]==args.expected_source_sha256
        record["runner"]=digest(pathlib.Path(__file__))
        record["compiler"]=subprocess.check_output([SWIFTC,"--version"],text=True,timeout=30).strip()
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n  header "/usr/include/sqlite3.h"\n  link "sqlite3"\n  export *\n}\n')
        record["sqlite_header"]=digest(pathlib.Path("/usr/include/sqlite3.h"))
        library=pathlib.Path("/usr/lib/x86_64-linux-gnu/libsqlite3.so").resolve(strict=True)
        record["sqlite_library"]={"path":str(library),**digest(library)}
        binary=out/"migration-publication-controls"
        command=[SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(out/"module-cache"),"-o",str(binary),*copied]
        record["compile_command"]=command
        record["compile_exit"],record["compile_seconds"]=execute(command,out,"compile",180)
        assert record["compile_exit"]==0,"Harness/source did not compile; no controls executed"
        record["binary"]=digest(binary)
        record["executions"]=[];cases=[]
        for scenario in SCENARIOS:
            fixture=out/"fixtures"/scenario
            command=[str(binary),scenario,str(fixture)]
            result,elapsed=execute(command,out,scenario,30)
            rows=[json.loads(s) for s in (out/(scenario+".stdout.log")).read_text().splitlines() if s.strip()]
            found=[s for s in rows if "case" in s]
            summaries=[s for s in rows if "passed" in s and "failed" in s]
            item={"scenario":scenario,"command":command,"exit":result,"seconds":elapsed,
                  "cases":found,"summaries":summaries}
            record["executions"].append(item)
            assert result in [0,1] and len(found)==3 and len(summaries)==1,"Fixture/driver error, not accepted product evidence"
            assert summaries[0]["passed"]+summaries[0]["failed"]==3 and summaries[0]["skipped"]==0
            cases.extend(found)
        assert len(cases)==21 and len({x["case"] for x in cases})==21
        record["summary"]={"passed":sum(x["status"]=="PASS" for x in cases),
                           "failed":sum(x["status"]!="PASS" for x in cases),"skipped":0,"scenarios":len(SCENARIOS)}
        for name,source in selected:assert digest(source.resolve(strict=True))==record["inputs"][name]
        assert digest(binary)==record["binary"]
        code=0 if record["summary"]["failed"]==0 else 1
        record["status"]="PASS_FOCUSED_EXCEPTION_RETRY_CONTROLS" if code==0 else "FAIL_EXECUTED_FOCUSED_CONTROLS"
    except Exception as error:
        record["status"]="NOT_ACCEPTED"
        record["error"]=type(error).__name__+": "+str(error)
    finally:
        record["finished_at"]=now()
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({k:record.get(k) for k in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
