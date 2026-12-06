#!/usr/bin/env python3
"""Execute only the new original local→Notebook handoff controls on Darwin."""
from pathlib import Path
import argparse,datetime,gzip,hashlib,json,os,platform,subprocess,sys,time

def sha(data):return hashlib.sha256(data).hexdigest()
def main():
    ap=argparse.ArgumentParser();ap.add_argument("--inputs",type=Path,required=True);ap.add_argument("--output",type=Path,required=True)
    a=ap.parse_args();packetRoot=a.inputs.resolve();out=a.output.resolve();out.mkdir(parents=True,exist_ok=False)
    assert platform.system()=="Darwin"
    packet=json.loads((packetRoot/"INPUTS.json").read_text())
    materialized=out/"inputs";materialized.mkdir()
    def verify(materialize=False):
        for f in packet["files"]:
            p=Path(f["path"]);stored=Path(f["storedPath"])
            assert not p.is_absolute() and ".." not in p.parts and not stored.is_absolute() and ".." not in stored.parts
            compressed=(packetRoot/stored).read_bytes()
            assert len(compressed)==f["storedBytes"] and sha(compressed)==f["storedSHA256"],str(stored)
            raw=gzip.decompress(compressed)
            assert len(raw)==f["bytes"] and sha(raw)==f["sha256"],str(p)
            if materialize:
                target=materialized/p;target.parent.mkdir(parents=True,exist_ok=True)
                with target.open("xb") as stream:stream.write(raw)
            else:assert (materialized/p).read_bytes()==raw,str(p)
    verify(True)
    cases=json.loads((materialized/"CASES.json").read_text())
    dev="/Applications/Xcode_27.2.app/Contents/Developer";assert os.environ.get("DEVELOPER_DIR")==dev
    compiler=subprocess.check_output(["/usr/bin/xcrun","--find","swiftc"],text=True).strip()
    macsdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],text=True).strip()
    iossdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","iphonesimulator","--show-sdk-path"],text=True).strip()
    xcode=subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True)
    version=subprocess.check_output([compiler,"--version"],text=True)
    assert compiler.startswith(dev+"/") and "Xcode 27.2" in xcode
    cache=out/"module-cache";cache.mkdir();sdkout=out/"fixture-sdk";sdkout.mkdir()
    toolchain={"compiler":compiler,"version":version,"macOSSDK":macsdk,"iOSSimulatorSDK":iossdk,"Xcode":xcode,"DEVELOPER_DIR":dev}
    report={"schema":"otzaria-original-plain-draft-handoff/v1","status":"STARTED",
            "startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"scope":packet["scope"],
            "inputManifestSHA256":sha((packetRoot/"INPUTS.json").read_bytes()),"toolchain":toolchain,
            "commands":[],"variants":{},"NOT_RUN":len(cases["matched"])*2+len(cases["candidateOnly"]),
            "excludedNativeAcceptance":["UIKit appearance","original text renderer/parser/undo","SQLite transaction","full app","device","SDK release"]}
    start=time.monotonic()
    def save(): (out/"RESULT.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n")
    def command(name,args,timeout=180):
        began=time.monotonic();r=subprocess.run(args,capture_output=True,timeout=timeout)
        (out/(name+".stdout")).write_bytes(r.stdout);(out/(name+".stderr")).write_bytes(r.stderr)
        report["commands"].append({"phase":name,"argv":args,"exit":r.returncode,"elapsedSeconds":time.monotonic()-began})
        save();return r
    flags=["-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-module-cache-path",str(cache)]
    def paths(values):return [str(materialized/p) for p in values]
    save()
    sdkcmd=[compiler,"-parse-as-library","-emit-library","-emit-module","-module-name","NotebookKit",
            "-emit-module-path",str(sdkout/"NotebookKit.swiftmodule"),"-o",str(sdkout/"libNotebookKit.dylib"),
            "-target","arm64-apple-macosx14.0","-sdk",macsdk,*flags,*paths(packet["sdkSources"])]
    if command("original-notebook-session-module",sdkcmd).returncode:
        report["status"]="SDK_COMPONENT_COMPILE_FAILED"
    elif command("ios-original-quick-control-typecheck",[compiler,"-typecheck","-target","arm64-apple-ios27.0-simulator",
                "-sdk",iossdk,*flags,*paths(packet["iosSources"])]).returncode:
        report["status"]="IOS_CONTROL_TYPECHECK_FAILED"
    else:
        report["status"]="RUNNING_MATCHED_PAIR"
        sandbox='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/Library/Group Containers")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-resume-integration-e4c21e0a"))'
        for variant in ["baseline","candidate"]:
            binary=out/("PlainDraft-"+variant)
            cmd=[compiler,"-parse-as-library","-target","arm64-apple-macosx14.0","-sdk",macsdk,*flags,
                 "-I",str(sdkout),"-L",str(sdkout),"-lNotebookKit","-Xlinker","-rpath","-Xlinker",str(sdkout)]
            if variant=="candidate":cmd+=["-D","CANDIDATE"]
            cmd+=paths(packet["commonSources"]+packet["variantSources"][variant])+["-o",str(binary)]
            result=command(variant+"-compile",cmd)
            entry={"compileExit":result.returncode,"cases":[]};report["variants"][variant]=entry;save()
            if result.returncode:report["status"]="HOST_COMPONENT_COMPILE_FAILED";break
            entry["binarySHA256"]=sha(binary.read_bytes())
            selected=cases["matched"]+(cases["candidateOnly"] if variant=="candidate" else [])
            for index,spec in enumerate(selected):
                name=spec["name"];r=command(variant+"-"+str(index+1).zfill(2),["/usr/bin/sandbox-exec","-p",sandbox,str(binary),name],timeout=20)
                rows=[json.loads(l) for l in r.stdout.decode().splitlines() if l.startswith("{")]
                if len(rows)==1 and rows[0].get("case")==name:
                    row=rows[0];row["exit"]=r.returncode
                    valid=row.get("completed") is True and row.get("status")==spec[variant]
                    valid=valid and ((r.returncode==0)==(row.get("status")=="PASS"))
                    if variant=="baseline":valid=valid and row.get("failures")==spec["expectedBaselineFailures"]
                    row["matchedExpectedOutcome"]=valid
                else:row={"case":name,"status":"INVALID_RESULT","exit":r.returncode,"matchedExpectedOutcome":False}
                entry["cases"].append(row);report["NOT_RUN"]-=1;save()
            entry.update(PASS=sum(x.get("status")=="PASS" for x in entry["cases"]),
                         FAIL=sum(x.get("status")!="PASS" for x in entry["cases"]),
                         assertions=sum(x.get("assertions",0) for x in entry["cases"]),
                         matchesExpected=all(x["matchedExpectedOutcome"] for x in entry["cases"]))
            save()
            if not entry["matchesExpected"]:
                report["status"]="UNEXPECTED_"+variant.upper()+"_RESULT";break
        else:report["status"]="PASS"
    verify(False);report["inputFilesUnchanged"]=True
    report["endedAt"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
    report["elapsedSeconds"]=time.monotonic()-start
    report["PASS"]=report.get("variants",{}).get("candidate",{}).get("PASS",0)
    report["FAIL"]=report.get("variants",{}).get("candidate",{}).get("FAIL",0)
    report["assertions"]=report.get("variants",{}).get("candidate",{}).get("assertions",0)
    report["SKIP"]=0;save()
    print(json.dumps({k:v for k,v in report.items() if k not in ["commands","variants"]}))
    return 0 if report["status"]=="PASS" else 1
if __name__=="__main__":sys.exit(main())
