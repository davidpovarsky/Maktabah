#!/usr/bin/env python3
"""Focused original Study repository cancellation at its resource-clock await.
Compile exact production bytes; inject only original initializer clock/loader APIs.
This is a component regression, not app/provider/runtime performance acceptance.
"""
import argparse,datetime,hashlib,json,os,pathlib,subprocess,time
ROOT=pathlib.Path(__file__).resolve().parents[3]
HERE=pathlib.Path(__file__).resolve().parent
PRODUCTION=[
 "Source/LibraryBackend/LibraryBackendModels.swift",
 "Source/LibraryBackend/LibraryBackendProtocols.swift",
 "Source/Sefaria/Domain/SefariaModels.swift",
 "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
 "Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift",
]
CASES=[
 "graph_cold_cancel_validation","graph_cached_cancel_validation",
 "text_cold_cancel_validation","text_cached_cancel_validation",
 "graph_cold_valid_validation","graph_cached_valid_validation",
 "text_cold_valid_validation","text_cached_valid_validation",
 "graph_cold_resource_replaced","text_cold_resource_replaced",
 "graph_cached_invalidated","text_cached_invalidated",
 "graph_cancelled_before_entry","text_cancelled_before_entry",
]
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*a):return subprocess.check_output(["git","-C",str(ROOT),*a],env=dict(os.environ,GIT_OPTIONAL_LOCKS="0"))
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def main():
 ap=argparse.ArgumentParser(description=__doc__)
 ap.add_argument("--source-ref")
 ap.add_argument("--output",type=pathlib.Path,required=True)
 args=ap.parse_args()
 out=args.output.resolve()
 if out.exists():raise RuntimeError("preserve existing output; use a fresh exact path")
 out.mkdir(parents=True)
 inputs=out/"inputs";inputs.mkdir()
 sources={};copies=[]
 for p in PRODUCTION:
  b=git("show",args.source_ref+":"+p) if args.source_ref else (ROOT/p).read_bytes()
  dest=inputs/pathlib.Path(p).name;dest.write_bytes(b);copies.append(str(dest))
  sources[p]={"sha256":sha(b),"bytes":len(b),"compiled_copy":str(dest),"byte_identical":dest.read_bytes()==b}
 test=HERE/"StudyRepositoryCancellationChecks.swift"
 testbytes=test.read_bytes();testcopy=inputs/test.name;testcopy.write_bytes(testbytes)
 receipt={"schema":"otzaria.study-repository-validation-cancellation/1","started":now(),
  "head":git("rev-parse","HEAD").decode().strip(),"source_ref":args.source_ref,
  "production_inputs":sources,"test_sha256":sha(testbytes),"driver_sha256":sha(pathlib.Path(__file__).read_bytes()),
  "product_source_rewrites":0,"cases_expected":CASES,"app_runtime_executed":False,
  "provider_runtime_executed":False,"sqlite_executed":False,"performance_acceptance":False}
 exe=out/"study-repository-cancellation";cache=out/"module-cache"
 command=["xcrun","--sdk","macosx","swiftc","-swift-version","6","-parse-as-library",
  "-Xfrontend","-strict-concurrency=complete","-module-cache-path",str(cache),*copies,str(testcopy),"-o",str(exe)]
 receipt["compile_argv"]=command
 receipt["developer_dir"]=os.environ.get("DEVELOPER_DIR")
 receipt["compiler"]=subprocess.check_output(["xcrun","--sdk","macosx","swiftc","--version"],text=True).strip()
 t=time.monotonic()
 with (out/"compile.stdout.log").open("w") as so,(out/"compile.stderr.log").open("w") as se:
  build=subprocess.run(command,stdout=so,stderr=se,timeout=180)
 receipt["compile_exit"]=build.returncode;receipt["compile_seconds"]=round(time.monotonic()-t,6)
 rows=[]
 if build.returncode==0:
  for case in CASES:
   t=time.monotonic()
   run=subprocess.run([str(exe),case],capture_output=True,timeout=20)
   (out/(case+".stdout.json")).write_bytes(run.stdout)
   (out/(case+".stderr.log")).write_bytes(run.stderr)
   try:body=json.loads(run.stdout)
   except Exception as error:body={"status":"FIXTURE_ERROR","error":str(error)}
   rows.append({"case":case,"exit":run.returncode,"seconds":round(time.monotonic()-t,6),"body":body})
 receipt["results"]=rows
 receipt["passed"]=sum(x["body"].get("status")=="PASS" and x["exit"]==0 for x in rows)
 receipt["failed"]=sum(x["body"].get("status")=="FAIL" and x["exit"]==1 for x in rows)
 receipt["fixture_errors"]=sum(x["body"].get("status") not in ("PASS","FAIL") or x["exit"] not in (0,1) for x in rows)
 receipt["assertions"]=sum(x["body"].get("assertions",0) for x in rows)
 receipt["status"]="COMPILE_FAILED" if build.returncode else "PASS" if receipt["passed"]==len(CASES) else "FAIL"
 receipt["finished"]=now()
 receipt["inputs_unchanged_after"]=all(sha(pathlib.Path(v["compiled_copy"]).read_bytes())==v["sha256"] for v in sources.values()) and sha(testcopy.read_bytes())==sha(testbytes)
 (out/"RESULT.json").write_text(json.dumps(receipt,indent=2,ensure_ascii=False)+"\n")
 print(json.dumps({k:receipt[k] for k in ["status","passed","failed","fixture_errors","assertions","compile_exit","compile_seconds","inputs_unchanged_after"]},sort_keys=True))
 return 0 if receipt["status"]=="PASS" else 1
if __name__=="__main__":raise SystemExit(main())
