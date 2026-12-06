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
 ap=argparse.ArgumentParser();ap.add_argument("--output",type=Path,required=True);a=ap.parse_args()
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
            HERE/"generate.py",HERE/"run_native.py",
            ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift",
            ROOT/"Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift"]:
   captured[str(p.relative_to(ROOT))]=sha(p.read_bytes())
  report["source_before"]=captured
  report["swift_version"]=run(["/usr/bin/xcrun","swiftc","--version"],"swift-version")
  sdk=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-path"],"sdk-path").strip()
  report["sdk_version"]=run(["/usr/bin/xcrun","--sdk","macosx","--show-sdk-version"],"sdk-version").strip()
  run([sys.executable,"-B",str(HERE/"generate.py"),"--output",str(out/"generated")],"generate")
  bindings=json.loads((out/"generated/SOURCE-BINDINGS.json").read_text())
  report["generated_bindings_sha256"]=sha((out/"generated/SOURCE-BINDINGS.json").read_bytes())
  (out/"bin").mkdir()
  for variant in ["baseline","candidate"]:
   command=["/usr/bin/xcrun","swiftc","-swift-version","6","-strict-concurrency=complete",
    "-warnings-as-errors","-parse-as-library","-sdk",sdk,
    "-module-cache-path",str(out/"module-cache"),str(out/"generated"/(variant+".swift")),
    "-o",str(out/"bin"/variant)]
   run(command,variant+"-compile",timeout=180)
   report[variant+"_binary_sha256"]=sha((out/"bin"/variant).read_bytes())
  for variant in ["baseline","candidate"]:
   run([str(out/"bin"/variant),str(out/(variant+"-owned-fixtures")),str(out/(variant+"-result.json"))],
       variant+"-runtime",timeout=45,allowed=(0,1))
   result=json.loads((out/(variant+"-result.json")).read_text())
   report[variant+"_result"]=result
   assert result["case_count"]==14,"Changed original focused inventory"
   failures={x["name"] for x in result["cases"] if x["status"]=="FAIL"}
   if variant=="baseline":
    assert failures==EXPECTED_BASE_FAILURES,("Baseline did not reproduce exact missing retries",failures)
   else:assert not failures,("Candidate failures",failures)
  report["status"]="PASS"
  report["summary"]={"candidate_cases":14,"candidate_passed":14,"candidate_failed":0,
                     "candidate_assertions":report["candidate_result"]["assertions"],
                     "baseline_expected_failures":len(EXPECTED_BASE_FAILURES)}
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
