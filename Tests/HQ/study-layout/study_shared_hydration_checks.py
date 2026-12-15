#!/usr/bin/env python3
"""Compile exact original Study sources; exercise concurrent hydration through original injected loaders."""
import argparse,datetime,hashlib,json,os,pathlib,subprocess,time
ROOT=pathlib.Path(__file__).resolve().parents[3]
HERE=pathlib.Path(__file__).resolve().parent
PRODUCTION=["Source/LibraryBackend/LibraryBackendModels.swift","Source/LibraryBackend/LibraryBackendProtocols.swift","Source/Sefaria/Domain/SefariaModels.swift","Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift","Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift"]
CASES=["exact_work_identity","same_target_coalesces","different_links_share_target","version_backend_isolation","cancel_one_waiter","cancel_all_retry","resource_change_rejects","explicit_invalidation_rejects","shared_failure_retry","bounded_distinct_targets","queued_cancel_never_loads","noncooperative_cancel_keeps_slots","cancelled_before_entry"]
TEXT_REGRESSIONS=["text_cold_cancel_validation","text_cached_cancel_validation","text_cold_valid_validation","text_cached_valid_validation","text_cold_resource_replaced","text_cached_invalidated","text_cancelled_before_entry"]
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):return subprocess.check_output(["git","-C",str(ROOT),*args],env=dict(os.environ,GIT_OPTIONAL_LOCKS="0"))
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def main():
 ap=argparse.ArgumentParser(description=__doc__)
 ap.add_argument("--source-ref")
 ap.add_argument("--output",type=pathlib.Path,required=True)
 ap.add_argument("--text-regressions",action="store_true")
 args=ap.parse_args()
 out=args.output.resolve()
 if out.exists():raise RuntimeError("Use fresh output; existing evidence is protected")
 out.mkdir(parents=True);inputs=out/"inputs";inputs.mkdir()
 sources={};copies=[]
 for path in PRODUCTION:
  body=git("show",args.source_ref+":"+path) if args.source_ref else (ROOT/path).read_bytes()
  target=inputs/pathlib.Path(path).name;target.write_bytes(body);copies.append(str(target))
  sources[path]={"sha256":sha(body),"bytes":len(body),"compiled_copy":str(target)}
 rec={"schema":"otzaria.study-shared-hydration/1","started":now(),"head":git("rev-parse","HEAD").decode().strip(),"source_ref":args.source_ref,"production_inputs":sources,"driver_sha256":sha(pathlib.Path(__file__).read_bytes()),"product_source_rewrites":0,"app_runtime_executed":False,"provider_runtime_executed":False,"physical_device_executed":False}
 rec["compiler"]=subprocess.check_output(["xcrun","--sdk","macosx","swiftc","--version"],text=True).strip()
 rec["developer_dir"]=os.environ.get("DEVELOPER_DIR")
 rows=[];compiles=[]
 suites=[("hydration","StudySharedHydrationChecks.swift",CASES)]
 if args.text_regressions:suites.append(("retained-text-cancellation","StudyRepositoryCancellationChecks.swift",TEXT_REGRESSIONS))
 for label,test,cases in suites:
  original=(HERE/test).read_bytes();testcopy=inputs/test;testcopy.write_bytes(original)
  exe=out/label
  command=["xcrun","--sdk","macosx","swiftc","-swift-version","6","-parse-as-library","-Xfrontend","-strict-concurrency=complete","-module-cache-path",str(out/"module-cache"),*copies,str(testcopy),"-o",str(exe)]
  started=time.monotonic()
  with (out/(label+".compile.stdout")).open("w") as so,(out/(label+".compile.stderr")).open("w") as se:
   build=subprocess.run(command,stdout=so,stderr=se,timeout=180)
  compiles.append({"label":label,"argv":command,"exit":build.returncode,"seconds":round(time.monotonic()-started,6),"fixture_sha256":sha(original),"fixture":test,"cases":cases})
  if build.returncode:continue
  for case in cases:
   started=time.monotonic()
   try:
    result=subprocess.run([str(exe),case],capture_output=True,timeout=20)
    stdout=result.stdout;stderr=result.stderr;code=result.returncode
    try:body=json.loads(stdout)
    except Exception as e:body={"status":"FIXTURE_ERROR","error":str(e)}
   except subprocess.TimeoutExpired as e:
    stdout=e.stdout or b"";stderr=e.stderr or b"";code=124;body={"status":"TIMEOUT"}
   (out/(case+".stdout.json")).write_bytes(stdout);(out/(case+".stderr.log")).write_bytes(stderr)
   rows.append({"case":case,"exit":code,"seconds":round(time.monotonic()-started,6),"body":body})
 rec.update(compiles=compiles,results=rows,finished=now())
 rec["passed"]=sum(x["exit"]==0 and x["body"].get("status")=="PASS" for x in rows)
 rec["failed"]=sum(x["exit"]==1 and x["body"].get("status")=="FAIL" for x in rows)
 rec["errors"]=sum(x["exit"] not in (0,1) or x["body"].get("status") not in ("PASS","FAIL") for x in rows)
 expected=sum(len(cases) for _,_,cases in suites)
 rec["status"]="PASS" if rec["passed"]==expected and all(x["exit"]==0 for x in compiles) else "FAIL"
 rec["inputs_unchanged_after"]=all(sha(pathlib.Path(v["compiled_copy"]).read_bytes())==v["sha256"] for v in sources.values())
 (out/"RESULT.json").write_text(json.dumps(rec,ensure_ascii=False,indent=2)+"\n")
 print(json.dumps({k:rec[k] for k in ["status","passed","failed","errors","inputs_unchanged_after"]}))
 return 0 if rec["status"]=="PASS" else 1
if __name__=="__main__":raise SystemExit(main())
