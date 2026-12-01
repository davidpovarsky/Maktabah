#!/usr/bin/env python3
"""Select the one affected original migration control; retain its exact body."""
import argparse,datetime,hashlib,importlib.util,json,os,pathlib,pwd,subprocess,sys
HERE=pathlib.Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("migration_driver",HERE/"run.py")
driver=importlib.util.module_from_spec(spec)
spec.loader.exec_module(driver)
ROOT=driver.ROOT
ORIGINAL="Tests/HQ/otz-pro02-library-20261201/ManifestControls.swift"
ORIGINAL_SHA="70f679e92cf8fd8c4db63da1fae42857b2ef00a8426708bfaaef6cd86633ef14"
ENTRY=r'''
    private static func runSelectedMigrationControl() throws {
        try require(CommandLine.arguments.count == 2, "Expected a new private fixture directory")
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try require(!fm.fileExists(atPath: root.path), "Selected fixture root already exists")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var failed = 0
        do {
            try migrationRecovery(at: root)
            emit(["case": "legacy_migration_recovers_valid_incoming_identity", "status": "PASS"])
        } catch {
            failed = 1
            emit(["case": "legacy_migration_recovers_valid_incoming_identity", "status": "FAIL",
                  "error": String(describing: error)])
        }
        emit(["passed": failed == 0 ? 1 : 0, "failed": failed, "skipped": 0,
              "selection": "one-original-affected-migration-control",
              "ui_acceptance": false, "production_corpus_acceptance": false,
              "fixtures_retained": root.path])
        exit(failed == 0 ? 0 : 1)
    }

'''
def function_region(s):
    return s[s.index("    private static func migrationRecovery(at root: URL) throws {"):s.index("\n    static func main()")]
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--expected-source-sha256",required=True)
    parser.add_argument("--output",type=pathlib.Path,required=True)
    args=parser.parse_args()
    out=args.output.absolute();out.mkdir(parents=True,exist_ok=False)
    record={"schema":"otz-pro02.selected-original-migration-control/1","status":"STARTED_NOT_ACCEPTED",
            "started_at":driver.now(),"effective_uid":os.geteuid(),"user":pwd.getpwuid(os.geteuid()).pw_name,
            "selected_cases":["legacy_migration_recovers_valid_incoming_identity"],
            "unselected_original_cases_executed":0,
            "selection_reason":"DB and canonical Zayit migration promotion paths changed; validation-only controls are unchanged.",
            "native_ui":False,"production_corpus_executed":False,"darwin_crossprocess_locking_executed":False}
    code=2
    try:
        assert sys.platform=="linux" and os.geteuid()!=0 and record["user"]=="ubuntu"
        original=(ROOT/ORIGINAL).read_text()
        record["original_control"]=driver.digest(ROOT/ORIGINAL)
        assert record["original_control"]["sha256"]==ORIGINAL_SHA
        assert original.count("do { try run() }")==1
        marker="    private static func run() throws {"
        assert original.count(marker)==1
        selected=original.replace("do { try run() }","do { try runSelectedMigrationControl() }",1)
        selected=selected.replace(marker,ENTRY+marker,1)
        assert function_region(selected)==function_region(original)
        region=function_region(original).encode()
        record["unchanged_original_migration_body"]={"bytes":len(region),"sha256":hashlib.sha256(region).hexdigest()}
        record["harness_only_adapter"]="Redirect main to one new selector; original control bodies remain byte-identical."
        sources=[];record["inputs"]={}
        for name in [driver.PRODUCT,*driver.SUPPORT]:
            source=ROOT/name;target=out/"inputs"/name
            target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(source.read_bytes())
            record["inputs"][name]=driver.digest(source);assert driver.digest(target)==record["inputs"][name]
            sources.append(str(target))
        assert record["inputs"][driver.PRODUCT]["sha256"]==args.expected_source_sha256
        target=out/"inputs"/ORIGINAL;target.parent.mkdir(parents=True,exist_ok=True);target.write_text(selected)
        record["adapted_harness"]=driver.digest(target);sources.append(str(target))
        (out/"original-ManifestControls.swift").write_text(original)
        module=out/"sqlite-module";module.mkdir()
        (module/"module.modulemap").write_text('module SQLite3 [system] {\n  header "/usr/include/sqlite3.h"\n  link "sqlite3"\n  export *\n}\n')
        binary=out/"selected-original-migration"
        command=[driver.SWIFTC,"-swift-version","6","-j","1","-parse-as-library","-I",str(module),
                 "-module-cache-path",str(out/"module-cache"),"-o",str(binary),*sources]
        record["compiler"]=subprocess.check_output([driver.SWIFTC,"--version"],text=True,timeout=30).strip()
        record["compile_command"]=command
        record["compile_exit"],record["compile_seconds"]=driver.execute(command,out,"compile",180)
        assert record["compile_exit"]==0,"Original control adapter/source compile failed"
        record["binary"]=driver.digest(binary)
        command=[str(binary),str(out/"fixtures/original-migration")]
        record["execution_command"]=command
        record["execution_exit"],record["execution_seconds"]=driver.execute(command,out,"control",30)
        rows=[json.loads(s) for s in (out/"control.stdout.log").read_text().splitlines() if s.strip()]
        cases=[x for x in rows if "case" in x]
        summary=[x for x in rows if "passed" in x and "failed" in x]
        assert len(cases)==1 and [x["case"] for x in cases]==record["selected_cases"] and len(summary)==1
        assert summary[0]["passed"]+summary[0]["failed"]==1 and summary[0]["skipped"]==0
        record["cases"]=cases;record["summary"]=summary[0]
        assert driver.digest(ROOT/ORIGINAL)==record["original_control"]
        for name,item in record["inputs"].items():assert driver.digest(ROOT/name)==item
        code=record["execution_exit"]
        record["status"]="PASS_ONE_AFFECTED_ORIGINAL_CONTROL" if code==0 and summary[0]["failed"]==0 else "FAIL_SELECTED_ORIGINAL_CONTROL"
    except Exception as error:
        record["status"]="NOT_ACCEPTED"
        record["error"]=type(error).__name__+": "+str(error)
    finally:
        record["finished_at"]=driver.now()
        record["selector"]=driver.digest(pathlib.Path(__file__))
        (out/"RESULT.json").write_text(json.dumps(record,indent=2,sort_keys=True)+"\n")
        print(json.dumps({k:record.get(k) for k in ["status","summary","error"]}),flush=True)
    return code
if __name__=="__main__":sys.exit(main())
