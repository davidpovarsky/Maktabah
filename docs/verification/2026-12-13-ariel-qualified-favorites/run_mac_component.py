import os, sys, json, time, subprocess, pathlib, hashlib, shutil, signal, re, datetime
root = pathlib.Path(sys.argv[1]).resolve()
admission = json.loads((root / "ADMISSION.json").read_text())
assert admission["agent_id"] == "agent-51c41cf4128643779f6475bb5c7feb83"
assert root.name == "otz-avner-favorites-1a65c408-20261213"
deadline = admission["deadline_epoch"]
budget_new = 128 * 2**20
budget_rss = 512 * 2**20
swiftc = admission["swiftc"]
sdk = admission["sdk"]
result = {"owner": admission["agent_id"], "entry_utc": admission["entry_utc"], "runner_pid": os.getpid(), "phases": [], "observed_peak_aggregate_rss_bytes": 0, "maximum_new_allocated_bytes": 0, "status": "ENTERED"}
owned_groups = []
known_owned = {}
phase_groups = set()
controller_group = os.getpgrp()
active = None
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
def process_rows():
    observer = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], stdout=subprocess.PIPE, text=True)
    text = observer.communicate(timeout=2)[0]
    rows=[]
    for line in text.splitlines():
        fields=line.strip().split(None,9)
        if len(fields)==10:
            try: rows.append({"pid":int(fields[0]),"ppid":int(fields[1]),"pgid":int(fields[2]),"rss":int(fields[3])*1024,"started":" ".join(fields[4:9]),"comm":fields[9],"observer":int(fields[0])==observer.pid})
            except ValueError: pass
    return rows
def owned_rows(rows, phase_pid=None):
    # The controller itself plus all current transitive descendants, including
    # Swift frontends that create a separate process group. Remember observed
    # PID/start pairs and safely owned groups through short reparenting gaps.
    ids={os.getpid()}
    for row in rows:
        if known_owned.get(row["pid"])==row["started"]:
            ids.add(row["pid"])
        elif row["pid"]==phase_pid and row["ppid"]==os.getpid():
            ids.add(row["pid"])
    # A remembered group ID alone cannot authenticate a later reused PID/PG.
    active_groups={row["pgid"] for row in rows if row["pid"] in ids and row["pgid"] in phase_groups}
    changed=True
    while changed:
        changed=False
        for row in rows:
            if (row["ppid"] in ids or row["pgid"] in active_groups) and row["pid"] not in ids:
                ids.add(row["pid"]);changed=True
            if row["pid"] in ids and row["pgid"]>1 and row["pgid"]!=controller_group:
                if row["pgid"] in ids and row["pgid"] not in active_groups:
                    active_groups.add(row["pgid"]);changed=True
    selected=[row for row in rows if row["pid"] in ids]
    for row in selected:
        if row["pid"]!=os.getpid() and not row["observer"]: known_owned[row["pid"]]=row["started"]
    # Never adopt a shared controller/Sentinel or unowned group.
    for row in selected:
        if row["pid"]!=os.getpid() and row["pgid"]>1 and row["pgid"]!=controller_group:
            if row["pgid"] in ids or row["pgid"] in phase_groups:
                phase_groups.add(row["pgid"])
                if row["pgid"] not in owned_groups: owned_groups.append(row["pgid"])
    return selected
def allocated():
    total=0
    for path in root.rglob("*"):
        try:
            if path.is_file(): total+=path.stat().st_blocks*512
        except FileNotFoundError: pass
    return total
def capacity():
    pressure=int(subprocess.check_output(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],text=True,timeout=3))
    mem=subprocess.check_output(["/usr/bin/memory_pressure","-Q"],text=True,timeout=3)
    percent=int(re.search(r"System-wide memory free percentage:\s*(\d+)%",mem).group(1))
    total=int(subprocess.check_output(["/usr/sbin/sysctl","-n","hw.memsize"],text=True,timeout=3))
    disk=shutil.disk_usage("/System/Volumes/Data").free
    # Exact named forecasts are frozen in this attempt's new admission. Older
    # peer windows do not become permanent resource floors or implicit returns.
    required_ram=admission["gate"]["required_ram"]
    required_disk=admission["gate"]["required_disk"]
    forecasts=admission["joined_forecasts"]["owners"]
    assert required_ram == sum(f["ram_bytes"] for f in forecasts)
    assert required_disk == sum(f["disk_bytes"] for f in forecasts)
    assert required_ram >= int(3*2**30)
    assert required_disk >= int(7.125*2**30)
    snap={"utc":now(),"pressure":pressure,"memory_free_percent":percent,"available_memory_estimate_bytes":total*percent//100,"required_memory_bytes":required_ram,"disk_free_bytes":disk,"required_disk_bytes":required_disk}
    if pressure!=1 or snap["available_memory_estimate_bytes"]<required_ram or disk<required_disk:
        raise RuntimeError("capacity_gate_failed:"+json.dumps(snap))
    return snap
def stop_owned(proc):
    if proc is None: return
    def live_groups():
        current=owned_rows(process_rows(),proc.pid)
        return {row["pgid"] for row in current if row["pid"]!=os.getpid() and not row["observer"] and row["pgid"] in phase_groups and row["pgid"]!=controller_group and row["pgid"]>1}
    for group in live_groups():
        try: os.killpg(group,signal.SIGTERM)
        except ProcessLookupError: pass
    grace=time.monotonic()+1
    while time.monotonic()<grace and live_groups(): time.sleep(0.05)
    for group in live_groups():
        try:os.killpg(group,signal.SIGKILL)
        except ProcessLookupError:pass
    proc.wait(timeout=2)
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
        phase_groups.add(active.pid)
        if active.pid not in owned_groups: owned_groups.append(active.pid)
        rec.update(pid=active.pid,pgid=active.pid)
        while active.poll() is None:
            rows=process_rows()
            sample=owned_rows(rows,active.pid)
            rss=sum(r["rss"] for r in sample)
            rec["maximum_observed_owned_process_count"]=max(rec.get("maximum_observed_owned_process_count",0),len(sample))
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
    remaining=[r for r in owned_rows(process_rows(),active.pid) if r["pid"]!=os.getpid() and not r["observer"]]
    if remaining:
        stop_owned(active)
        raise RuntimeError("owned_descendant_remaining_after_"+name)
    active=None
    (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    return rec
try:
    result["runner_capacity"]=capacity()
    if time.time()>=deadline-3:raise RuntimeError("whole_deadline_expired")
    compilers=[r for r in process_rows() if pathlib.Path(r["comm"]).name in {"swiftc","swift-frontend","swift-driver","xcodebuild","clang","clang++"}]
    joined={(int(r["pid"]),r["started"],r["comm"]) for r in admission.get("joined_compilers",[])}
    joined_roots={int(r["pid"]):r["started"] for r in admission.get("joined_foreign_ancestors",[])}
    current_rows=process_rows()
    descendants={r["pid"] for r in current_rows if joined_roots.get(r["pid"])==r["started"]}
    changed=True
    while changed:
        before=len(descendants)
        descendants.update(r["pid"] for r in current_rows if r["ppid"] in descendants)
        changed=len(descendants)!=before
    unjoined=[r for r in compilers if (r["pid"],r["started"],r["comm"]) not in joined and r["pid"] not in descendants]
    if unjoined:raise RuntimeError("unidentified_foreign_compiler_requires_join:"+json.dumps(unjoined))
    result["foreign_compiler_join_at_start"]=compilers
    for label in ["baseline","candidate"]:
        command=[swiftc,"-parse-as-library","-swift-version","6","-strict-concurrency=complete","-j","1","-sdk",sdk,"-module-cache-path",str(root/"cache"),"LibraryBackendModels.swift","MaktabahUserDataFileLease.swift","BooksData.swift","ReadingEntry.swift","String+Arabic.swift","String+ArabicDigits.swift","StringInterner.swift","QualifiedLocatorStore_"+label+".swift","OriginalHistoryMembers_"+label+".swift","FixturePorts.swift","Driver.swift","-o",str(root/(label+"-favorites"))]
        compile_result=run_phase(label+"-compile",command,45)
        if compile_result["returncode"]!=0:
            result["status"]="COMPILE_FAILED";break
        run_result=run_phase(label+"-run",[str(root/(label+"-favorites")),str(root/(label+"-state"))],5)
        if not run_result.get("case_result"):
            result["status"]="RUNTIME_RESULT_MISSING";break
        if run_result["case_result"].get("setupError") or len(run_result["case_result"].get("cases",[]))!=6 or run_result["case_result"].get("assertions")!=27:
            result["status"]="FIXTURE_SETUP_OR_COUNT_FAILED";break
    else:
        b=result["phases"][1]["case_result"];c=result["phases"][3]["case_result"]
        result["status"]="RED_GREEN" if b["fail"]>0 and c["fail"]==0 else "RESULT_REQUIRES_REVIEW"
except BaseException as exc:
    result["status"]="REFUSED_OR_ABORTED"
    result["error"]=str(exc)
finally:
    if active is not None:stop_owned(active)
    result["closure_observation_1"]={"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups or known_owned.get(r["pid"])==r["started"]]}
    result["final_allocated_bytes"]=allocated()
    result["disk_free_after_bytes"]=shutil.disk_usage("/System/Volumes/Data").free
    result["completed_utc"]=now()
    result["rss_monitor_scope"]="100ms samples of controller, transitive descendants and known phase groups with PID/start identity; sampled peak is not continuous hardware maximum"
    result["known_owned_pid_start"]=known_owned
    result["owned_phase_groups"]=owned_groups
    result["source_input_sha256"]={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in root.glob("*.swift")}
    result["closure_observation_2"]={"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups or known_owned.get(r["pid"])==r["started"]]}
    (root/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result,indent=2),flush=True)
    for phase in result["phases"]:
        if phase["name"].endswith("compile") and phase.get("returncode")!=0:
            print("COMPILER_DIAGNOSTIC",phase["name"],(root/(phase["name"]+".stderr.log")).read_text()[:8000],flush=True)

