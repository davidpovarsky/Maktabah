import pathlib,json,subprocess,datetime,time,hashlib,os,shutil
root=pathlib.Path(__file__).resolve().parent
assert root.name=="library-apple-typecheck-8d80-attempt1"
assert os.getuid()==501
assert not (root/"ROOT-RESULT.json").exists()
def capture(args):
 p=subprocess.run(args,capture_output=True,text=True,timeout=15)
 return {"argv":args,"exit":p.returncode,"stdout":p.stdout,"stderr":p.stderr}
pre={"disk":capture(["df","-k","/System/Volumes/Data"]),"memory":capture(["memory_pressure","-Q"]),"vm_stat":capture(["vm_stat"]),"process_names":capture(["ps","-axo","pid=,ppid=,pgid=,comm="])}
pre["process_names"]["stdout"]="\n".join(l for l in pre["process_names"]["stdout"].splitlines() if any(t in l.lower() for t in ["swift","xcodebuild","clang"]))
prior=root.parent/"library-apple-typecheck-a7c8-attempt1"
prior_bytes=sum(p.stat().st_size for p in prior.rglob("*") if p.is_file())
fit={"prior_completed_workspace_bytes":prior_bytes,"estimated_incremental_bytes":prior_bytes*2+16023,"estimated_concurrent_growth_bytes":2*1024**3,"situation_specific_os_margin_bytes":1024**3,"available_bytes":int(pre["disk"]["stdout"].splitlines()[-1].split()[3])*1024,"scope":"Two sequential original five-file SDK checks; no link, SDK expansion, app, or simulator. Estimate based on completed same-closure workspace; no fixed global free-space/load/concurrency gate."}
assert fit["available_bytes"]>fit["estimated_incremental_bytes"]+fit["estimated_concurrent_growth_bytes"]+fit["situation_specific_os_margin_bytes"]
argv=["python3",str(root/"run-typechecks.py")]
(root/"ROOT-COMMAND.json").write_text(json.dumps(argv,indent=2)+"\n")
result={"started_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"preflight":pre,"fit":fit,"argv":argv,"source_commit":"43cb5e458cd403dcf6e14b6159c28e7d52903248","outer_runner_sha256":hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest()}
started=time.monotonic()
with (root/"root-runner.stdout").open("xb") as out,(root/"root-runner.stderr").open("xb") as err:
 p=subprocess.Popen(argv,stdout=out,stderr=err,start_new_session=True)
 result["pid"]=p.pid;result["process_group"]=os.getpgid(p.pid)
 try: result["exit"]=p.wait(timeout=180)
 except subprocess.TimeoutExpired: result["exit"]=None;result["status"]="owned process timed out; no replacement dispatched; preserve identity for explicit owner recovery"
result["duration_s"]=time.monotonic()-started
result["finished_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
result["postflight"]={"disk":capture(["df","-k","/System/Volumes/Data"]),"memory":capture(["memory_pressure","-Q"])}
ps=capture(["ps","-axo","pid=,ppid=,pgid=,comm="])
result["remaining_owned_group"]=[l for l in ps["stdout"].splitlines() if len(l.split())>=3 and l.split()[2]==str(result["process_group"])]
post=[]
for f in json.loads((root/"INPUTS.json").read_text())["files"]:
 b=(root/"inputs"/f["path"]).read_bytes();actual={"path":f["path"],"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()};assert actual==f;post.append(actual)
(root/"SOURCE-POST-BINDING.json").write_text(json.dumps({"files":post,"all_match":True},indent=2)+"\n")
(root/"ROOT-RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
print(json.dumps({"exit":result["exit"],"duration_s":result["duration_s"],"remaining_owned_group":result["remaining_owned_group"],"root_result_sha256":hashlib.sha256((root/"ROOT-RESULT.json").read_bytes()).hexdigest()}))
raise SystemExit(0 if result["exit"]==0 and not result["remaining_owned_group"] else 1)
