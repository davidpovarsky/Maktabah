#!/usr/bin/env python3
"""Run only the new source-bound caller/adapter cancellation ownership cases."""
from pathlib import Path
import argparse, datetime, hashlib, json, os, platform, subprocess, sys, time
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser()
 parser.add_argument("--inputs",required=True,type=Path)
 parser.add_argument("--output",required=True,type=Path)
 args=parser.parse_args()
 root=args.inputs.resolve(); out=args.output.resolve(); out.mkdir(parents=True,exist_ok=False)
 packet=json.loads((root/"INPUTS.json").read_text())
 cases=json.loads((root/"CASES.json").read_text())
 def verify():
  for f in packet["files"]:
   p=root/f["path"]
   assert p.stat().st_size==f["bytes"] and sha(p)==f["sha256"], f["path"]
 verify()
 assert platform.system()=="Darwin"
 expectedDeveloper="/Applications/Xcode_27.2.app/Contents/Developer"
 assert os.environ.get("DEVELOPER_DIR")==expectedDeveloper
 compiler=subprocess.check_output(["/usr/bin/xcrun","--find","swiftc"],text=True).strip()
 sdk=subprocess.check_output(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],text=True).strip()
 version=subprocess.check_output([compiler,"--version"],text=True)
 xcode=subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True)
 assert "Xcode 27.2" in xcode and compiler.startswith(expectedDeveloper+"/")
 witness={"compiler":compiler,"version":version,"sdk":sdk,"xcode":xcode,"DEVELOPER_DIR":expectedDeveloper}
 (out/"TOOLCHAIN.json").write_text(json.dumps(witness,indent=2)+"\n")
 cache=out/"module-cache";cache.mkdir()
 report={"schema":"otzaria-cancellation-owner-result/v1","status":"STARTED","startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),
         "inputManifestSHA256":sha(root/"INPUTS.json"),"toolchain":witness,"variants":{},"commands":[],"scope":packet["scope"]}
 start=time.monotonic()
 def save(): (out/"RESULT.json").write_text(json.dumps(report,indent=2)+"\n")
 save()
 for variant in ["baseline","candidate"]:
  d=out/variant;d.mkdir()
  binary=d/"CancellationOwnerControls"
  command=[compiler,"-target","arm64-apple-macosx14.0","-sdk",sdk,"-swift-version","6",
           "-strict-concurrency=complete","-warnings-as-errors","-module-cache-path",str(cache),
           *[str(root/p) for p in packet["sources"][variant]],"-o",str(binary)]
  compileStart=time.monotonic()
  result=subprocess.run(command,capture_output=True,timeout=180)
  (d/"compile.stdout").write_bytes(result.stdout);(d/"compile.stderr").write_bytes(result.stderr)
  report["commands"].append({"argv":command,"exit":result.returncode,"elapsedSeconds":time.monotonic()-compileStart})
  vr={"compileExit":result.returncode,"cases":[],"binarySHA256":sha(binary) if binary.exists() else None}
  report["variants"][variant]=vr;save()
  if result.returncode:
   report["status"]="COMPILE_FAILED";break
  caseRoot=d/"cases";caseRoot.mkdir()
  profile='(version 1) (allow default) (deny network*) (deny file-write* (subpath "/Users/m1/validation")) (deny file-write* (subpath "/Users/m1/Library/Group Containers")) (deny file-write* (subpath "/Users/m1/builds/otz-integration-sdk-82e3b3e5")) (deny file-write* (subpath "/Users/m1/builds/otz-resume-integration-e4c21e0a"))'
  for case in cases:
   name=case["name"]
   argv=["/usr/bin/sandbox-exec","-p",profile,str(binary),name,str(caseRoot/name)]
   executed=subprocess.run(argv,capture_output=True,timeout=15)
   (d/(name+".stdout")).write_bytes(executed.stdout)
   (d/(name+".stderr")).write_bytes(executed.stderr)
   parsed=[json.loads(line) for line in executed.stdout.decode().splitlines() if line.startswith("{")]
   if len(parsed)!=1 or parsed[0].get("case")!=name:
    row={"case":name,"status":"INVALID_RESULT","exit":executed.returncode}
   else:
    row=parsed[0];row["exit"]=executed.returncode
    if (row.get("status")=="PASS")!=(executed.returncode==0):
     row["status"]="INVALID_EXIT"
   row["expectedStatus"]="FAIL" if variant=="baseline" and case["baselineExpectedFailure"] else "PASS"
   row["matchesExpectation"]=row["status"]==row["expectedStatus"]
   vr["cases"].append(row)
   report["commands"].append({"argv":argv,"exit":executed.returncode})
   save()
  vr["PASS"]=sum(r["status"]=="PASS" for r in vr["cases"])
  vr["FAIL"]=sum(r["status"]!="PASS" for r in vr["cases"])
  vr["assertions"]=sum(r.get("assertions",0) for r in vr["cases"])
  vr["expectationsMatch"]=all(r["matchesExpectation"] for r in vr["cases"])
  save()
  if not vr["expectationsMatch"]:
   report["status"]="UNEXPECTED_BASELINE" if variant=="baseline" else "CANDIDATE_FAILED"
   break
 else:
  report["status"]="PASS"
 verify()
 report["endedAt"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
 report["elapsedSeconds"]=time.monotonic()-start
 report["inputFilesUnchanged"]=True
 report["NOT_RUN"]=sum(25-len(report["variants"].get(v,{}).get("cases",[])) for v in ["baseline","candidate"])
 report["SKIP"]=0
 save()
 print(json.dumps({"status":report["status"],"variants":{k:{a:b for a,b in v.items() if a!="cases"} for k,v in report["variants"].items()},
                   "elapsedSeconds":report["elapsedSeconds"],"RESULT_SHA256":sha(out/"RESULT.json"),"NOT_RUN":report["NOT_RUN"]}))
 return 0 if report["status"]=="PASS" else 1
if __name__=="__main__":sys.exit(main())
