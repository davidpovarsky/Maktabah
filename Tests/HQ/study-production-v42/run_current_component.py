#!/usr/bin/env python3
"""Execute current, byte-exact original Reader/Study services against full v42.
No Apple UI, release, performance SLA or iOS singleton acceptance is inferred.
"""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, signal, subprocess, sys, time
sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[3]
CORE_REPO = Path("/mnt/development/projects/git-mirrors/TorahInspectorKit.git")
CORE_REV = "fc4b0aca347e6ad9f9172231b3f06d0fba184fea"
DB_SHA = "a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9"
SWIFT = Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc")
ZSTD = Path("/usr/lib/x86_64-linux-gnu/libzstd.so.1")
HEADER = Path("/usr/include/sqlite3.h")
HERE = Path(__file__).resolve().parent
def require(value, message):
    if not value: raise ValueError(message)
def digest(data): return hashlib.sha256(data).hexdigest()
def witness(path):
    data=path.read_bytes()
    return {"path":str(path),"bytes":len(data),"sha256":digest(data)}
def identity(path):
    s=path.stat()
    require(path.is_file() and not path.is_symlink(),"Require actual regular corpus")
    return {"bytes":s.st_size,"inode":s.st_ino,"device":s.st_dev,"mtimeNs":s.st_mtime_ns,"ctimeNs":s.st_ctime_ns}
def git(*args, cwd=ROOT):
    return subprocess.check_output(["git","-c","gc.auto=0","-c","maintenance.auto=false",*args],cwd=cwd,timeout=20)
def write(path, data):
    with path.open("xb") as f:f.write(data)
def write_json(path, value):
    write(path,(json.dumps(value,ensure_ascii=False,indent=2)+"\n").encode())
def now(): return datetime.datetime.now(datetime.timezone.utc).isoformat()
def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--database",type=Path,required=True)
    ap.add_argument("--catalog",type=Path,required=True)
    ap.add_argument("--output",type=Path,required=True)
    ap.add_argument("--reuse-core-from",type=Path)
    a=ap.parse_args()
    db=a.database.resolve(strict=True);catalog=a.catalog.resolve(strict=True);out=a.output.resolve()
    require(not out.exists(),"Preserve every previous attempt")
    out.mkdir(parents=True)
    record={"schema":"otzaria.current-v42-study/1","status":"PREPARING","started":now(),
            "appleUI":False,"iOSBridge":False,"physicalDevice":False,"performanceAcceptance":False,"commands":[]}
    try:
        before=identity(db)
        require(before["bytes"]==4623663104,"Require full current production database")
        discovery=json.loads(catalog.read_bytes())
        require(discovery["status"]=="PASS_INDEPENDENT_CURRENT_V42_SQL_NATURAL_UNITS"
                and discovery["databaseSHA256"]==DB_SHA and discovery["after"]==before,
                "Require original complete independent SQL admission on unchanged corpus")
        require([x["completeRelationshipCount"] for x in discovery["targets"]]==[100,503,2039],
                "Complete actual natural workloads changed")
        record["database"]={"path":str(db),"sha256FromVerifiedAcquisition":DB_SHA,"before":before,
                            "fullHashRepeated":False}
        record["head"]=git("rev-parse","HEAD").decode().strip()
        pins=json.loads(git("show","HEAD:Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))
        require(next(x for x in pins["pins"] if x["identity"]=="torahinspectorkit")["state"]["revision"]==CORE_REV,
                "Use current app declared Core revision, not retained older acceptance")
        helperPath=ROOT/"Scripts/CI/reader-v40-natural-inspector-catalog.py"
        spec=importlib.util.spec_from_file_location("original_sources_only",helperPath)
        helper=importlib.util.module_from_spec(spec);spec.loader.exec_module(helper)
        paths=list(helper.SOURCE_PATHS)+["Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift"]
        require(len(paths)==len(set(paths)),"Duplicate original source path")
        inputs=out/"inputs";inputs.mkdir()
        core=inputs/"TorahInspectorCore";core.mkdir()
        core_names=git("--git-dir="+str(CORE_REPO),"ls-tree","-r","--name-only",CORE_REV,
                       "--","Sources/TorahInspectorCore").decode().splitlines()
        require(len(core_names)==14 and all(x.endswith(".swift") for x in core_names),"Current complete Core source inventory changed")
        record["core"]={"revision":CORE_REV,"sources":{}}
        corefiles=[]
        for p in core_names:
            data=git("--git-dir="+str(CORE_REPO),"show",CORE_REV+":"+p)
            dest=core/Path(p).name;write(dest,data);corefiles.append(dest)
            record["core"]["sources"][p]={"bytes":len(data),"sha256":digest(data)}
        production=[]
        record["production"]={}
        for p in paths:
            data=git("show","HEAD:"+p)
            existing=ROOT/p
            require(not existing.exists() or existing.read_bytes()==data,"Uncommitted original product input")
            dest=inputs/Path(p).name;require(not dest.exists(),"Flat staging filename collision")
            write(dest,data);production.append(dest)
            record["production"][p]={"bytes":len(data),"sha256":digest(data)}
        fixture=HERE/"StudyV42CurrentChecks.swift"
        require(git("show","HEAD:"+str(fixture.relative_to(ROOT)))==fixture.read_bytes(),"Freeze fixture in Git first")
        fixture_stage=inputs/fixture.name;write(fixture_stage,fixture.read_bytes())
        catalog_stage=inputs/"independent-sql.json";write(catalog_stage,catalog.read_bytes())
        record["fixture"]=witness(fixture_stage);record["catalog"]=witness(catalog_stage)
        record["driver"]=witness(Path(__file__))
        record["swiftVersion"]=subprocess.check_output([str(SWIFT),"--version"],text=True,timeout=10).strip()
        record["swiftCompiler"]=witness(SWIFT.resolve());record["zstd"]=witness(ZSTD.resolve());record["sqliteHeader"]=witness(HEADER)
        sqlmodule=inputs/"SQLite3";sqlmodule.mkdir()
        write(sqlmodule/"module.modulemap",('module SQLite3 [system] { header "'+str(HEADER)+'" link "sqlite3" export * }\n').encode())
        flags=[str(SWIFT),"-j","1","-num-threads","1","-parse-as-library","-swift-version","6",
               "-Xfrontend","-strict-concurrency=complete","-O","-module-cache-path",str(out/"module-cache")]
        def run(label,argv,bound):
            require(os.statvfs(out).f_bavail*os.statvfs(out).f_frsize>4*1024**3+512*1024**2,"Keep shared work and 4GiB reserve")
            entry={"label":label,"argv":argv,"started":now()}
            record["commands"].append(entry)
            start=time.monotonic()
            with (out/(label+".stdout")).open("xb") as so,(out/(label+".stderr")).open("xb") as se:
                process=subprocess.Popen(argv,cwd=ROOT,stdout=so,stderr=se,start_new_session=True)
                entry["pid"]=process.pid
                try:code=process.wait(timeout=bound)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid,signal.SIGTERM)
                    try:process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        os.killpg(process.pid,signal.SIGKILL);process.wait()
                    entry["timedOut"]=True;code=process.returncode
            entry.update({"exit":code,"seconds":time.monotonic()-start,"finished":now()})
            group=subprocess.run(["pgrep","-g",str(process.pid)],text=True,capture_output=True)
            entry["remainingOwnProcessGroup"]=group.stdout.splitlines()
            require(not entry["remainingOwnProcessGroup"],"Own process group did not terminate")
            require(code==0 and not entry.get("timedOut"),label+" failed; original logs retained")
        library=out/"libTorahInspectorCore.so"
        if a.reuse_core_from:
            prior=a.reuse_core_from.resolve(strict=True)
            receipt=json.loads((prior/"RESULT.json").read_text())
            require(receipt["core"]==record["core"] and receipt["swiftCompiler"]["sha256"]==record["swiftCompiler"]["sha256"],
                    "Reuse only exact current Core source and actual compiler")
            require(any(c["label"]=="compile-core" and c["exit"]==0 and not c["remainingOwnProcessGroup"] for c in receipt["commands"]),
                    "Prior Core compilation must have actually succeeded and terminated")
            record["reusedCore"]={"priorReceipt":witness(prior/"RESULT.json"),"files":{}}
            for name in ["libTorahInspectorCore.so","TorahInspectorCore.swiftmodule","TorahInspectorCore.swiftdoc","TorahInspectorCore.swiftsourceinfo"]:
                file=prior/name
                if not file.exists():
                    require(name.endswith("swiftsourceinfo"),"Missing actual Core compile output")
                    continue
                data=file.read_bytes();write(out/name,data)
                record["reusedCore"]["files"][name]={"bytes":len(data),"sha256":digest(data)}
        else:
            run("compile-core",flags+["-emit-module","-emit-library","-module-name","TorahInspectorCore",
                *map(str,corefiles),"-emit-module-path",str(out/"TorahInspectorCore.swiftmodule"),"-o",str(library)],150)
        binary=out/"study-v42-current"
        run("compile-component",flags+["-I",str(inputs),"-I",str(out),"-L",str(out),"-lTorahInspectorCore",
            "-Xlinker",str(ZSTD),"-Xlinker","-rpath","-Xlinker",str(out),
            *map(str,production),str(fixture_stage),"-o",str(binary)],180)
        record["binary"]=witness(binary);record["coreBinary"]=witness(library)
        run("component",[str(binary),db.as_uri()+"?mode=ro&immutable=1",str(catalog_stage),str(out)],300)
        observation=json.loads((out/"OBSERVATION.json").read_text())
        require(observation["status"]=="PASS_CURRENT_ORIGINAL_COMPONENT_V42","Actual original component failed")
        record["observation"]=observation;record["database"]["after"]=identity(db)
        require(record["database"]["after"]==before,"Read-only corpus identity changed")
        require(all(witness(inputs/Path(p).name)["sha256"]==v["sha256"] for p,v in record["production"].items()),"Compiled source changed")
        record["status"]="PASS_CURRENT_ORIGINAL_COMPONENT_V42"
    except Exception as error:
        record["status"]="FAIL";record["error"]={"type":type(error).__name__,"message":str(error)}
    finally:
        record["finished"]=now();write_json(out/"RESULT.json",record)
    print(json.dumps({k:record.get(k) for k in ["status","head","error","observation"]},ensure_ascii=False))
    return 0 if record["status"].startswith("PASS") else 1
if __name__=="__main__":raise SystemExit(main())
