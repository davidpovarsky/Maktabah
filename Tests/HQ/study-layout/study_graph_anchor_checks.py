#!/usr/bin/env python3
"""Native full-response Study graph observation; exact original production files, no source rewrites."""
from pathlib import Path
import argparse,datetime,gzip,hashlib,json,os,subprocess,time
ROOT=Path(__file__).resolve().parents[3]
HERE=Path(__file__).resolve().parent
FILES=["Source/LibraryBackend/LibraryBackendModels.swift","Source/LibraryBackend/LibraryBackendProtocols.swift","Source/Sefaria/Domain/SefariaModels.swift","Source/Sefaria/Network/SefariaDTOs.swift","Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift"]
DATA="Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/"
def sha(body):return hashlib.sha256(body).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument("--output",type=Path,required=True);p.add_argument("--compare",type=Path)
 args=p.parse_args();out=args.output.resolve()
 if out.exists():raise RuntimeError("Use fresh output; existing evidence is protected")
 out.mkdir(parents=True);inputs=out/"inputs";inputs.mkdir()
 rec={"schema":"otzaria.study-graph-anchors/1","started":now(),"head":subprocess.check_output(["git","-C",str(ROOT),"rev-parse","HEAD"],text=True).strip(),"production_inputs":{},"product_source_rewrites":0,"app_runtime_executed":False,"live_provider_executed":False,"physical_device_executed":False}
 src=[]
 for path in FILES:
  body=(ROOT/path).read_bytes();target=inputs/Path(path).name;target.write_bytes(body);src.append(str(target))
  rec["production_inputs"][path]={"sha256":sha(body),"bytes":len(body)}
 fixture=HERE/"StudyGraphAnchorChecks.swift";target=inputs/fixture.name;target.write_bytes(fixture.read_bytes())
 rec["fixture_sha256"]=sha(fixture.read_bytes());rec["driver_sha256"]=sha(Path(__file__).read_bytes())
 related=ROOT/(DATA+"sefaria-Genesis-1-related.json.gz");text=ROOT/(DATA+"sefaria-Genesis-1-v3.json")
 rec["corpus_inputs"]={str(x.relative_to(ROOT)):{"sha256":sha(x.read_bytes()),"bytes":x.stat().st_size} for x in [related,text]}
 raw=gzip.decompress(related.read_bytes());(inputs/"related.json").write_bytes(raw);(inputs/"text.json").write_bytes(text.read_bytes())
 rec["decompressed_related_sha256"]=sha(raw)
 rec["compiler"]=subprocess.check_output(["xcrun","--sdk","macosx","swiftc","--version"],text=True).strip()
 cmd=["xcrun","--sdk","macosx","swiftc","-swift-version","6","-parse-as-library","-O","-Xfrontend","-strict-concurrency=complete","-module-cache-path",str(out/"module-cache"),*src,str(target),"-o",str(out/"graph-checks")]
 start=time.monotonic()
 with (out/"compile.stdout").open("w") as so,(out/"compile.stderr").open("w") as se:r=subprocess.run(cmd,stdout=so,stderr=se,timeout=180)
 rec["compile"]={"argv":cmd,"exit":r.returncode,"seconds":time.monotonic()-start}
 if r.returncode==0:
  run=["/usr/bin/time","-l",str(out/"graph-checks"),str(inputs/"related.json"),str(inputs/"text.json"),str(out/"GRAPH.json")]
  start=time.monotonic();r=subprocess.run(run,capture_output=True,timeout=120)
  (out/"run.stdout.json").write_bytes(r.stdout);(out/"run.stderr.log").write_bytes(r.stderr)
  rec["run"]={"argv":run,"exit":r.returncode,"seconds":time.monotonic()-start}
  try:rec["observation"]=json.loads(r.stdout)
  except Exception as e:rec["observation"]={"status":"FIXTURE_ERROR","error":str(e)}
  graph=out/"GRAPH.json"
  if graph.exists():rec["graph_sha256"]=sha(graph.read_bytes())
  if args.compare:
   before=args.compare.resolve();old=json.loads((before/"RESULT.json").read_text())
   rec["comparison"]={"baseline":str(before),"complete_graph_bytes_equal":graph.read_bytes()==(before/"GRAPH.json").read_bytes(),"same_fixture":old["fixture_sha256"]==rec["fixture_sha256"],"same_corpus":old["corpus_inputs"]==rec["corpus_inputs"],"same_toolchain":old["compiler"]==rec["compiler"],"baseline_median_seconds":old["observation"]["median_seconds"],"candidate_median_seconds":rec["observation"]["median_seconds"],"speedup":old["observation"]["median_seconds"]/rec["observation"]["median_seconds"]}
  rec["status"]="PASS" if rec["run"]["exit"]==0 and rec["observation"].get("status")=="PASS" and (not args.compare or all(rec["comparison"][k] for k in ["complete_graph_bytes_equal","same_fixture","same_corpus","same_toolchain"])) else "FAIL"
 else:rec["status"]="COMPILE_FAILED"
 rec["inputs_unchanged_after"]=all(sha((ROOT/path).read_bytes())==v["sha256"] for path,v in rec["production_inputs"].items())
 rec["finished"]=now();(out/"RESULT.json").write_text(json.dumps(rec,ensure_ascii=False,indent=2)+"\n")
 print(json.dumps({k:rec.get(k) for k in ["status","compile","observation","comparison","inputs_unchanged_after"]},ensure_ascii=False))
 return 0 if rec["status"]=="PASS" else 1
if __name__=="__main__":raise SystemExit(main())
