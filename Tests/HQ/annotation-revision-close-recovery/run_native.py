#!/usr/bin/env python3
"""Execute only the new exact RevisionHistory/Receive retry component controls."""
from pathlib import Path
import argparse,datetime,hashlib,json,os,platform,subprocess,sys,time
ROOT=Path(__file__).resolve().parents[3]
HERE=Path(__file__).resolve().parent
EXPECTED_BASE_FAILURES={
 "filesystem_failure_explicit_close_retry_recovers_same_result",
 "linked_completion_failure_reuses_immutable_result",
 "uncertain_linked_completion_joins_same_identity",
 "late_native_callback_failure_remains_joined_until_retry",
 "duplicate_callback_cannot_replace_retained_history",
 "unverified_native_result_retry_remains_unverified",
 "native_conflict_retry_retains_original_conflict",
 "concurrent_explicit_retries_share_one_successor",
}
def sha(b):return hashlib.sha256(b).hexdigest()
def dump(p,value):p.write_text(json.dumps(value,indent=2,sort_keys=True)+"\n")
def main():
 ap=argparse.ArgumentParser();ap.add_argument("--output",type=Path,required=True)
 ap.add_argument("--reuse-original-result",type=Path,required=True)
 ap.add_argument("--reuse-original-result-sha256",required=True)
 a=ap.parse_args()
 out=a.output.resolve()
 assert sys.platform=="darwin","Installed Apple SDK required"
 assert str(out).startswith("/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/")
 assert not out.exists(),"Preserve every previous attempt"
 out.mkdir(parents=True)
 report={"status":"NOT_RUN","commands":[],"started":datetime.datetime.now(datetime.timezone.utc).isoformat(),
  "host":platform.node(),"pid":os.getpid(),"scope":"G5_EXACT_HISTORY_FILE_CLOSE_WITH_DECLARED_SDK_COMPLETION_BOUNDARIES",
  "native_sdk_invoked":False,"sqlite_executed":False,"swiftui_executed":False,
  "original_accepted_suites_replayed":0,"mac_toolchain_is_full_app_gate":False}
 captured={}
 def run(cmd,label,timeout=90,allowed=(0,)):
  row={"command":cmd,"started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"label":label}
  report["commands"].append(row);started=time.monotonic()
  try:
   p=subprocess.run(cmd,cwd=ROOT,text=True,capture_output=True,timeout=timeout)
   row["exit_code"]=p.returncode
   (out/(label+".stdout")).write_text(p.stdout);(out/(label+".stderr")).write_text(p.stderr)
   if p.returncode not in allowed:raise RuntimeError(label+" failed exit "+str(p.returncode))
   return p.stdout
  except subprocess.TimeoutExpired as e:
   row["timeout"]=True
   (out/(label+".timeout.txt")).write_text(str(e))
   raise
  finally:
   row["elapsed_seconds"]=time.monotonic()-started
   dump(out/"COMMANDS.json",report["commands"])
 try:
  report["source_commit"]=run(["git","rev-parse","HEAD"],"source").strip()
  status=run(["git","status","--porcelain","--untracked-files=all"],"git-before")
  assert not status,"Immutable committed input required"
  for p in [HERE/"Boundary.swift",HERE/"Shells.swift.in",HERE/"RevisionCloseControls.swift",
            HERE/"generate.py",HERE/"run_native.py",HERE/"DirectoryGuardControls.swift",
            ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift",
            ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift"]:
   captured[str(p.relative_to(ROOT))]=sha(p.read_bytes())
  report["source_before"]=captured
  old_bytes=a.reuse_original_result.read_bytes()
  assert sha(old_bytes)==a.reuse_original_result_sha256,"Original receipt custody mismatch"
  prior=json.loads(old_bytes)
  assert prior["source_unchanged"] and prior["status"]=="FAIL","Original failed receipt must remain explicit"
  old_bindings_path=a.reuse_original_result.parent/"generated/SOURCE-BINDINGS.json"
  assert sha(old_bindings_path.read_bytes())==prior["generated_bindings_sha256"],"Original input bindings changed"
  old_bindings=json.loads(old_bindings_path.read_text())
  for name in ["Boundary.swift","Shells.swift.in","RevisionCloseControls.swift"]:
   p="Tests/HQ/annotation-revision-close-recovery/"+name
   assert captured[p]==prior["source_before"][p],"Original14 case predicates/boundaries changed"
  prior_cases=prior["baseline_result"]
  assert prior_cases["case_count"]==14
  old_failures={x["name"] for x in prior_cases["cases"] if x["status"]=="FAIL"}
  assert old_failures==EXPECTED_BASE_FAILURES|{"ordinary_close_never_retries_failed_history","successful_result_retry_never_rewrites","captured_completion_lifetime_rejection_is_preserved"}
  report["original_baseline_reused"]={"freshPass":False,"original_status":prior["status"],"source":old_bindings["base"],
      "receipt_sha256":a.reuse_original_result_sha256,"result_path":str(a.reuse_original_result),
      "passed":prior_cases["passed"],"failed":prior_cases["failed"],"qualification":"Original file-directory EEXIST refusal separately diagnosed; no original suite rerun"}
  report["swift_version"]=run(["/usr/bin/xcrun","swiftc","--version"],"swift-version")
  sdk=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],"sdk-path").strip()
  report["sdk_version"]=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-version"],"sdk-version").strip()
  run([sys.executable,"-B",str(HERE/"generate.py"),"--output",str(out/"generated")],"generate")
  bindings=json.loads((out/"generated/SOURCE-BINDINGS.json").read_text())
  report["generated_bindings_sha256"]=sha((out/"generated/SOURCE-BINDINGS.json").read_bytes())
  for path,digest in bindings["original_base_inputs"].items():
   assert old_bindings["inputs"]["baseline"][path]["sha256"]==digest,"Original baseline source changed"
  (out/"bin").mkdir()
  for variant in ["directory_only","candidate"]:
   command=["/usr/bin/xcrun","swiftc","-swift-version","6","-strict-concurrency=complete",
    "-warnings-as-errors","-parse-as-library","-sdk",sdk,
    "-module-cache-path",str(out/"module-cache"),str(out/"generated"/(variant+".swift")),
    "-o",str(out/"bin"/variant)]
   run(command,variant+"-compile",timeout=180)
   report[variant+"_binary_sha256"]=sha((out/"bin"/variant).read_bytes())
  for variant in ["directory_only","candidate"]:
   run([str(out/"bin"/variant),str(out/(variant+"-owned-fixtures")),str(out/(variant+"-result.json"))],
       variant+"-runtime",timeout=45,allowed=(0,1))
   result=json.loads((out/(variant+"-result.json")).read_text())
   report[variant+"_result"]=result
   assert result["case_count"]==14,"Changed original focused inventory"
   failures={x["name"] for x in result["cases"] if x["status"]=="FAIL"}
   if variant=="directory_only":
    assert failures==EXPECTED_BASE_FAILURES,("Baseline did not reproduce exact missing retries",failures)
   else:assert not failures,("Candidate failures",failures)
  run(["/usr/bin/xcrun","swiftc","-swift-version","6","-strict-concurrency=complete",
       "-warnings-as-errors","-parse-as-library","-sdk",sdk,"-module-cache-path",str(out/"module-cache"),
       str(out/"generated/directory-guards.swift"),"-o",str(out/"bin/directory-guards")],"directory-guards-compile",timeout=180)
  run([str(out/"bin/directory-guards"),str(out/"directory-guard-owned-fixtures"),str(out/"directory-guards-result.json")],
      "directory-guards-runtime",timeout=45)
  guards=json.loads((out/"directory-guards-result.json").read_text())
  assert guards["case_count"]==4 and guards["failed"]==0,"Original directory safety guards failed"
  report["directory_guards"]=guards
  report["directory_guards_binary_sha256"]=sha((out/"bin/directory-guards").read_bytes())
  report["status"]="PASS"
  report["summary"]={"candidate_cases":14,"candidate_passed":14,"candidate_failed":0,
                     "candidate_assertions":report["candidate_result"]["assertions"],
                     "directory_only_expected_failures":len(EXPECTED_BASE_FAILURES),"directory_guards_passed":4,
                     "directory_guard_assertions":guards["assertions"]}
 except Exception as error:
  report["status"]="FAIL";report["error"]=repr(error)
 finally:
  report["source_after"]={p:sha((ROOT/p).read_bytes()) for p in captured}
  report["source_unchanged"]=report["source_after"]==captured
  report["finished"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
  if not report["source_unchanged"]:report["status"]="FAIL"
  dump(out/"RESULT.json",report)
  print(json.dumps({k:report.get(k) for k in ["status","error","summary","source_unchanged","finished"]}))
 return 0 if report["status"]=="PASS" else 1
if __name__=="__main__":raise SystemExit(main())
