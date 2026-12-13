import os, sys, json, time, subprocess, pathlib, hashlib, shutil, signal, re, datetime
root = pathlib.Path(sys.argv[1]).resolve()
admission = json.loads((root / "ADMISSION.json").read_text())
assert admission["agent_id"] == "agent-51c41cf4128643779f6475bb5c7feb83"
assert root.name == "otz-avner-registry-e10c5af8-20261213"
deadline = admission["deadline_epoch"]
budget_new = 128 * 2**20
budget_rss = 512 * 2**20
swiftc = admission["swiftc"]
sdk = admission["sdk"]
result = {"owner": admission["agent_id"], "entry_utc": admission["entry_utc"], "runner_pid": os.getpid(), "phases": [], "observed_peak_aggregate_rss_bytes": 0, "maximum_new_allocated_bytes": 0, "status": "ENTERED"}
owned_groups = []
active = None
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
def process_rows():
    text = subprocess.check_output(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,comm="], text=True)
    rows=[]
    for line in text.splitlines():
        fields=line.strip().split(None,4)
        if len(fields)==5:
            try: rows.append({"pid":int(fields[0]),"ppid":int(fields[1]),"pgid":int(fields[2]),"rss":int(fields[3])*1024,"comm":fields[4]})
            except ValueError: pass
    return rows
def allocated():
    total=0
    for path in root.rglob("*"):
        if path.is_file():
            total+=path.stat().st_blocks*512
    return total
def capacity():
    pressure=int(subprocess.check_output(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],text=True))
    mem=subprocess.check_output(["/usr/bin/memory_pressure"],text=True)
    percent=int(re.search(r"System-wide memory free percentage:\s*(\d+)%",mem).group(1))
    total=int(subprocess.check_output(["/usr/sbin/sysctl","-n","hw.memsize"],text=True))
    disk=shutil.disk_usage("/System/Volumes/Data").free
    # Joined unconsumed forecasts: both Cherri3GiB, active Cherri0.5GiB,
    # OS2.5GiB and this job0.5GiB. Disk includes all root-declared reserves.
    required_ram=int(9.5*2**30)
    required_disk=7*2**30+6*2**30+2*858993459+512*2**20+budget_new
    snap={"utc":now(),"pressure":pressure,"memory_free_percent":percent,"available_memory_estimate_bytes":total*percent//100,"required_memory_bytes":required_ram,"disk_free_bytes":disk,"required_disk_bytes":required_disk}
    if pressure!=1 or snap["available_memory_estimate_bytes"]<required_ram or disk<required_disk:
        raise RuntimeError("capacity_gate_failed:"+json.dumps(snap))
    return snap
def stop_owned(proc):
    if proc is None: return
    if proc.poll() is None and os.getpgid(proc.pid)==proc.pid:
        os.killpg(proc.pid,signal.SIGTERM)
        try: proc.wait(timeout=1)
        except subprocess.TimeoutExpired:
            if os.getpgid(proc.pid)==proc.pid: os.killpg(proc.pid,signal.SIGKILL)
            proc.wait(timeout=2)
    # A compiler driver can exit while an owned frontend remains.
    remaining=[r for r in process_rows() if r["pgid"]==proc.pid]
    if remaining:
        try: os.killpg(proc.pid,signal.SIGTERM)
        except ProcessLookupError: pass
def run_phase(name,command,max_seconds):
    global active
    if time.time()>=deadline-3: raise RuntimeError("whole_deadline_before_"+name)
    cap=capacity()
    out=root/(name+".stdout.log");err=root/(name+".stderr.log")
    begin=time.monotonic()
    rec={"name":name,"command":command,"started_utc":now(),"capacity":cap,"max_seconds":max_seconds}
    result["phases"].append(rec)
    with out.open("wb") as stdout,err.open("wb") as stderr:
        active=subprocess.Popen(command,cwd=root,stdout=stdout,stderr=stderr,start_new_session=True,
                                env={**os.environ,"TMPDIR":str(root/"tmp"),"CLANG_MODULE_CACHE_PATH":str(root/"cache")})
        owned_groups.append(active.pid);rec.update(pid=active.pid,pgid=active.pid)
        while active.poll() is None:
            rows=process_rows()
            rss=sum(r["rss"] for r in rows if r["pgid"]==active.pid or r["pid"]==os.getpid())
            disk=allocated()
            result["observed_peak_aggregate_rss_bytes"]=max(result["observed_peak_aggregate_rss_bytes"],rss)
            result["maximum_new_allocated_bytes"]=max(result["maximum_new_allocated_bytes"],disk)
            if rss>budget_rss or disk>budget_new:
                stop_owned(active);raise RuntimeError("owned_resource_budget_exceeded:"+name)
            if time.monotonic()-begin>max_seconds or time.time()>deadline-3:
                stop_owned(active);raise RuntimeError("owned_deadline_exceeded:"+name)
            time.sleep(0.1)
        rec["returncode"]=active.returncode
    rec["elapsed_seconds"]=time.monotonic()-begin
    rec["completed_utc"]=now()
    rec["stdout_sha256"]=hashlib.sha256(out.read_bytes()).hexdigest()
    rec["stderr_sha256"]=hashlib.sha256(err.read_bytes()).hexdigest()
    if name.endswith("run"):
        try:rec["case_result"]=json.loads(out.read_text())
        except json.JSONDecodeError:rec["case_result"]=None
    active=None
    (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    return rec
try:
    result["runner_capacity"]=capacity()
    if time.time()>=deadline-3:raise RuntimeError("whole_deadline_expired")
    compilers=[r for r in process_rows() if pathlib.Path(r["comm"]).name in {"swiftc","swift-frontend","swift-driver","xcodebuild","clang","clang++"}]
    if compilers:raise RuntimeError("foreign_compiler_requires_join:"+json.dumps(compilers))
    for label in ["baseline","candidate"]:
        command=[swiftc,"-parse-as-library","-swift-version","6","-strict-concurrency=complete","-j","1","-sdk",sdk,"-module-cache-path",str(root/"cache"),"LibraryBackendModels.swift","CompileOnlyPorts.swift","RegistryCombined_"+label+".swift","-o",str(root/(label+"-registry"))]
        compile_result=run_phase(label+"-compile",command,45)
        if compile_result["returncode"]!=0:
            result["status"]="COMPILE_FAILED";break
        run_result=run_phase(label+"-run",[str(root/(label+"-registry"))],5)
        if not run_result.get("case_result"):
            result["status"]="RUNTIME_RESULT_MISSING";break
    else:
        b=result["phases"][1]["case_result"];c=result["phases"][3]["case_result"]
        result["status"]="RED_GREEN" if b["fail"]>0 and c["fail"]==0 else "RESULT_REQUIRES_REVIEW"
except BaseException as exc:
    result["status"]="REFUSED_OR_ABORTED"
    result["error"]=str(exc)
finally:
    if active is not None:stop_owned(active)
    result["closure_observation_1"]={"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups]}
    result["final_allocated_bytes"]=allocated()
    result["disk_free_after_bytes"]=shutil.disk_usage("/System/Volumes/Data").free
    result["completed_utc"]=now()
    result["source_input_sha256"]={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in root.glob("*.swift")}
    result["closure_observation_2"]={"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups]}
    (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result,indent=2),flush=True)
    for phase in result["phases"]:
        if phase["name"].endswith("compile") and phase.get("returncode")!=0:
            print("COMPILER_DIAGNOSTIC",phase["name"],(root/(phase["name"]+".stderr.log")).read_text()[:8000],flush=True)

