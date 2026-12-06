#!/usr/bin/env python3
"""New retained-editor unavailable-owner controls; no accepted suite is replayed."""
from pathlib import Path
import argparse,datetime,hashlib,json,os,platform,subprocess,sys,time

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
    ap=argparse.ArgumentParser();ap.add_argument("--inputs",type=Path,required=True);ap.add_argument("--output",type=Path,required=True)
    args=ap.parse_args();root=args.inputs.resolve();out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
    packet=json.loads((root/"INPUTS.json").read_text());cases=json.loads((root/"CASES.json").read_text())
    def verify():
        for f in packet["files"]:
            p=root/f["path"];assert p.stat().st_size==f["bytes"] and sha(p)==f["sha256"],f["path"]
    verify()
    assert platform.system()=="Darwin"
    dev="/Applications/Xcode_27.2.app/Contents/Developer"
    assert os.environ.get("DEVELOPER_DIR")==dev
    compiler=subprocess.check_output(["/usr/bin/xcrun","--find","swiftc"],text=True).strip()
    macsdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],text=True).strip()
    iossdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","iphonesimulator","--show-sdk-path"],text=True).strip()
    xcode=subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True)
    version=subprocess.check_output([compiler,"--version"],text=True)
    assert compiler.startswith(dev+"/") and "Xcode 27.2" in xcode
    witness={"compiler":compiler,"version":version,"macOSSDK":macsdk,"iOSSimulatorSDK":iossdk,"Xcode":xcode,"DEVELOPER_DIR":dev}
    (out/"TOOLCHAIN.json").write_text(json.dumps(witness,indent=2)+"\n")
    cache=out/"module-cache";cache.mkdir()
    report={"schema":"otzaria-retained-editor-unavailable-close/v1","status":"STARTED","startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "toolchain":witness,"scope":packet["scope"],"inputManifestSHA256":sha(root/"INPUTS.json"),
            "commands":[],"cases":[],"SKIP":0,"NOT_RUN":len(cases)}
    start=time.monotonic()
    def save(): (out/"RESULT.json").write_text(json.dumps(report,indent=2)+"\n")
    save()
    flags=["-swift-version","6","-strict-concurrency=complete","-warnings-as-errors","-module-cache-path",str(cache)]
    plans=[
        ("ios-host-typecheck",[compiler,"-typecheck","-target","arm64-apple-ios27.0-simulator","-sdk",iossdk,*flags,
                              *[str(root/p) for p in packet["iosSources"]]]),
        ("macos-runtime-compile",[compiler,"-target","arm64-apple-macosx14.0","-sdk",macsdk,*flags,
                                 *[str(root/p) for p in packet["runtimeSources"]],"-o",str(out/"UnavailableOwnerControls")])
    ]
    for name,cmd in plans:
        began=time.monotonic()
        r=subprocess.run(cmd,capture_output=True,timeout=180)
        (out/(name+".stdout")).write_bytes(r.stdout);(out/(name+".stderr")).write_bytes(r.stderr)
        report["commands"].append({"phase":name,"argv":cmd,"exit":r.returncode,"elapsedSeconds":time.monotonic()-began});save()
        if r.returncode:
            report["status"]="COMPILE_FAILED";break
    else:
        profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/Library/Group Containers")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-resume-integration-e4c21e0a"))'
        binary=out/"UnavailableOwnerControls";report["binarySHA256"]=sha(binary)
        for index,name in enumerate(cases):
            cmd=["/usr/bin/sandbox-exec","-p",profile,str(binary),name]
            r=subprocess.run(cmd,capture_output=True,timeout=15)
            label=f"{index+1:02d}"
            (out/(label+".stdout")).write_bytes(r.stdout);(out/(label+".stderr")).write_bytes(r.stderr)
            rows=[json.loads(line) for line in r.stdout.decode().splitlines() if line.startswith("{")]
            if len(rows)==1 and rows[0].get("case")==name:
                row=rows[0];row["exit"]=r.returncode
                if (row.get("status")=="PASS")!=(r.returncode==0):row["status"]="INVALID_EXIT"
            else:row={"case":name,"status":"INVALID_RESULT","exit":r.returncode}
            report["cases"].append(row);report["NOT_RUN"]=len(cases)-len(report["cases"])
            report["commands"].append({"phase":"new-component-case","case":name,"argv":cmd,"exit":r.returncode});save()
        report["PASS"]=sum(r["status"]=="PASS" for r in report["cases"])
        report["FAIL"]=sum(r["status"]!="PASS" for r in report["cases"])
        report["assertions"]=sum(r.get("assertions",0) for r in report["cases"])
        report["status"]="PASS" if report["PASS"]==len(cases) else "RUNTIME_FAILED"
    verify();report["inputFilesUnchanged"]=True
    report["endedAt"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
    report["elapsedSeconds"]=time.monotonic()-start;save()
    print(json.dumps({k:v for k,v in report.items() if k not in ["commands","cases"]}))
    return 0 if report["status"]=="PASS" else 1
if __name__=="__main__":sys.exit(main())
