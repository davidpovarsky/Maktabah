#!/usr/bin/env python3
"""Execute only the four previously unexecuted guards; source-bind and reuse the real14-case pair."""
from pathlib import Path
import argparse,datetime,hashlib,json,os,platform,subprocess,sys,time
ROOT=Path(__file__).resolve().parents[3];HERE=Path(__file__).resolve().parent
def sha(b):return hashlib.sha256(b).hexdigest()
def dump(p,x):p.write_text(json.dumps(x,indent=2,sort_keys=True)+"\n")
def main():
 ap=argparse.ArgumentParser();ap.add_argument("--output",type=Path,required=True)
 ap.add_argument("--reuse-pair-result",type=Path,required=True);ap.add_argument("--reuse-pair-result-sha256",required=True)
 a=ap.parse_args();out=a.output.resolve()
 assert sys.platform=="darwin"
 assert str(out).startswith("/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/")
 assert not out.exists(),"Preserve prior evidence"
 out.mkdir(parents=True)
 report={"status":"NOT_RUN","commands":[],"host":platform.node(),"pid":os.getpid(),
 "started":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "scope":"G5_FOUR_ORIGINAL_DIRECTORY_GUARDS_WITH_REUSED_EXACT14_PAIR",
 "native_sdk_invoked":False,"sqlite_executed":False,"swiftui_executed":False,
 "accepted_cases_replayed":0}
 captured={}
 def run(cmd,label,timeout=90):
  started=time.monotonic();row={"label":label,"command":cmd}
  report["commands"].append(row)
  p=subprocess.run(cmd,cwd=ROOT,text=True,capture_output=True,timeout=timeout)
  row.update(exit_code=p.returncode,elapsed_seconds=time.monotonic()-started)
  (out/(label+".stdout")).write_text(p.stdout);(out/(label+".stderr")).write_text(p.stderr)
  dump(out/"COMMANDS.json",report["commands"])
  assert p.returncode==0,label+" failed"
  return p.stdout
 try:
  report["source_commit"]=run(["git","rev-parse","HEAD"],"source").strip()
  assert not run(["git","status","--porcelain","--untracked-files=all"],"git-before")
  for p in list(HERE.iterdir())+[
    ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift",
    ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift"]:
   if p.is_file():captured[str(p.relative_to(ROOT))]=sha(p.read_bytes())
  report["source_before"]=captured
  prior_bytes=a.reuse_pair_result.read_bytes();assert sha(prior_bytes)==a.reuse_pair_result_sha256
  prior=json.loads(prior_bytes)
  assert prior["source_unchanged"] and prior["error"]=="RuntimeError('directory-guards-compile failed exit 1')"
  assert prior["candidate_result"]["case_count"]==14 and prior["candidate_result"]["failed"]==0
  assert prior["candidate_result"]["assertions"]==119
  assert prior["directory_only_result"]["passed"]==6 and prior["directory_only_result"]["failed"]==8
  prior_bindings=a.reuse_pair_result.parent/"generated/SOURCE-BINDINGS.json"
  assert sha(prior_bindings.read_bytes())==prior["generated_bindings_sha256"]
  previous=json.loads(prior_bindings.read_text())
  for p in ["Tests/HQ/annotation-revision-close-recovery/Boundary.swift",
            "Tests/HQ/annotation-revision-close-recovery/Shells.swift.in",
            "Tests/HQ/annotation-revision-close-recovery/RevisionCloseControls.swift",
            "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift",
            "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift"]:
   assert captured[p]==prior["source_before"][p],"Accepted source changed: "+p
  run([sys.executable,"-B",str(HERE/"generate.py"),"--output",str(out/"generated")],"generate")
  bindings=json.loads((out/"generated/SOURCE-BINDINGS.json").read_text())
  for variant in ["directory_only","candidate"]:
   assert bindings["variants"][variant]["sha256"]==previous["variants"][variant]["sha256"],"Exact accepted generated source changed"
  report["pair_reused"]={"freshPass":False,"source_commit":prior["source_commit"],
    "receipt_sha256":a.reuse_pair_result_sha256,"original_overall_status":prior["status"],
    "original_result":str(a.reuse_pair_result),"directory_only_passed":6,"directory_only_expected_failed":8,
    "candidate_passed":14,"candidate_failed":0,"candidate_assertions":119}
  report["generated_bindings_sha256"]=sha((out/"generated/SOURCE-BINDINGS.json").read_bytes())
  report["swift_version"]=run(["/usr/bin/xcrun","swiftc","--version"],"swift-version")
  sdk=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],"sdk-path").strip()
  report["sdk_version"]=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-version"],"sdk-version").strip()
  run(["/usr/bin/xcrun","swiftc","-swift-version","6","-strict-concurrency=complete",
       "-warnings-as-errors","-parse-as-library","-sdk",sdk,"-module-cache-path",str(out/"module-cache"),
       str(out/"generated/directory-guards.swift"),"-o",str(out/"directory-guards")],"compile",timeout=180)
  run([str(out/"directory-guards"),str(out/"owned-fixtures"),str(out/"GUARD-RESULT.json")],"runtime",timeout=45)
  result=json.loads((out/"GUARD-RESULT.json").read_text())
  assert result["case_count"]==4 and result["failed"]==0
  report["directory_guards"]=result
  report["binary_sha256"]=sha((out/"directory-guards").read_bytes())
  report["status"]="PASS"
  report["summary"]={"candidate_cases_reused":14,"candidate_assertions_reused":119,
    "new_directory_guards_passed":4,"new_guard_assertions":result["assertions"],
    "candidate_product_changed_since_pair":False}
 except Exception as e:report["status"]="FAIL";report["error"]=repr(e)
 finally:
  report["source_after"]={p:sha((ROOT/p).read_bytes()) for p in captured}
  report["source_unchanged"]=report["source_after"]==captured
  if not report["source_unchanged"]:report["status"]="FAIL"
  report["finished"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
  dump(out/"RESULT.json",report)
  print(json.dumps({k:report.get(k) for k in ["status","error","summary","source_unchanged","finished"]}))
 return 0 if report["status"]=="PASS" else 1
if __name__=="__main__":raise SystemExit(main())
