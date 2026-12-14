import os, sys, json, time, subprocess, pathlib, hashlib, shutil, signal, re, datetime, itertools, stat
root = pathlib.Path(sys.argv[1]).resolve()
admission = json.loads((root / "ADMISSION.json").read_text())
assert admission["agent_id"] == "agent-cfb3fbf4cb3d4e55a600079c057abe9e"
assert root.name == "otz-yael-history-v4-d6a5d86b-20261214-mac1-candidate-cont02"
deadline = admission["deadline_epoch"]
terminal_reserve_seconds = 15
work_deadline = deadline - terminal_reserve_seconds
budget_new = 128 * 2**20
budget_rss = 512 * 2**20
swiftc = admission["swiftc"]
sdk = admission["sdk"]
result = {"owner": admission["agent_id"], "operator_agent_id": admission["operator_agent_id"], "operator_run_id": admission["operator_run_id"], "terminal_reserve_seconds": terminal_reserve_seconds, "entry_utc": admission["entry_utc"], "runner_pid": os.getpid(), "phases": [], "observed_peak_aggregate_rss_bytes": 0, "maximum_budgeted_new_bytes": 0, "status": "ENTERED"}
owned_groups = []
known_owned = {}
phase_groups = set()
controller_group = os.getpgrp()
active = None
preferences_root = pathlib.Path("/Users/m1/Library/Preferences")
preferences_prefix = "org.otzaria.avner.history-migration."
preferences_safety_allowance = 1024 * 1024
terminal_result_reserve = 1024 * 1024
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
def process_rows():
    observer = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try:
        text, stderr = observer.communicate(timeout=2)
    except BaseException:
        # Only this Popen probe is ours. A timed-out observation is not evidence
        # that children are absent, and must not leave a probe running behind us.
        try: observer.kill()
        except ProcessLookupError: pass
        try: observer.communicate(timeout=1)
        except subprocess.TimeoutExpired as exc:
            raise RuntimeError("owned_ps_probe_could_not_be_reaped:"+str(observer.pid)) from exc
        raise
    if observer.returncode != 0:
        raise RuntimeError("owned_ps_probe_failed:"+json.dumps({"pid":observer.pid,"returncode":observer.returncode,"stderr":stderr[:500]}))
    rows=[];seen=set()
    for line in text.splitlines():
        if not line.strip(): continue
        fields=line.strip().split(None,9)
        if len(fields)!=10: raise RuntimeError("ps_snapshot_malformed_field_count")
        try: pid,ppid,pgid,rss=map(int,fields[:4])
        except ValueError as exc: raise RuntimeError("ps_snapshot_malformed_numeric_field") from exc
        if min(pid,ppid,pgid,rss)<0 or pid in seen: raise RuntimeError("ps_snapshot_invalid_or_duplicate_identity")
        seen.add(pid)
        rows.append({"pid":pid,"ppid":ppid,"pgid":pgid,"rss":rss*1024,"started":" ".join(fields[4:9]),"comm":fields[9],"observer":pid==observer.pid})
    if os.getpid() not in seen: raise RuntimeError("ps_snapshot_missing_controller")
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
def assert_no_ambiguous_phase_groups(rows):
    # A recorded group can outlive its last observed PID/birth anchor. Do not
    # silently advance, adopt its remaining members, or signal a reused group.
    # Keep the attempt open for independent closure and explicit owner review.
    authenticated={row['pid'] for row in owned_rows(rows)}
    ambiguous=[row for row in rows if row['pgid'] in phase_groups and row['pid'] not in authenticated]
    if ambiguous:
        result.setdefault('ownership_ambiguous_phase_groups',[]).append({'utc':now(),'members':ambiguous})
        raise RuntimeError('ownership_ambiguous_recorded_phase_group; no adoption or signal by PG alone')
def private_preferences():
    rows=[]
    for directory in [preferences_root, preferences_root / "ByHost"]:
        if not directory.is_dir(): continue
        for path in directory.glob(preferences_prefix + "*"):
            try: info=path.lstat()
            except FileNotFoundError: continue
            if not stat.S_ISREG(info.st_mode): raise RuntimeError("unexpected_private_preferences_file_type")
            rows.append({"path":str(path),"bytes":info.st_size,"allocated_bytes":info.st_blocks*512,"device":info.st_dev,"inode":info.st_ino})
    return rows

def allocation_snapshot():
    total=0;seen=set()
    # Include the root and every directory/symlink inode without following links.
    # Hard links are charged once by (device,inode), across both private scopes.
    for path in itertools.chain([root],root.rglob("*")):
        try:
            info=path.lstat();identity=(info.st_dev,info.st_ino)
            if identity not in seen: total+=info.st_blocks*512;seen.add(identity)
        except FileNotFoundError: pass
    preference_rows=private_preferences()
    preference_bytes=0
    for row in preference_rows:
        identity=(row["device"],row["inode"])
        if identity not in seen: preference_bytes+=row["allocated_bytes"];seen.add(identity)
    result["maximum_observed_workspace_allocated_bytes"]=max(result.get("maximum_observed_workspace_allocated_bytes",0),total)
    result["maximum_observed_private_preferences_bytes"]=max(result.get("maximum_observed_private_preferences_bytes",0),preference_bytes)
    actual=total+preference_bytes
    return {"workspace_allocated_bytes":total,"private_preferences_allocated_bytes":preference_bytes,"actual_allocated_bytes":actual,"budgeted_bytes":actual+preferences_safety_allowance+terminal_result_reserve}

def allocated():
    return allocation_snapshot()["budgeted_bytes"]

def write_result():
    # Keep both allowances inside the original128MiB. Do not rely on a terminal
    # write succeeding merely because an earlier sample was below the cap.
    snap=allocation_snapshot()
    unit=max(4096,os.statvfs(root).f_frsize)
    result["result_write_preflight"]={"utc":now(),"scope":snap,"reserved_payload_bytes":terminal_result_reserve,"filesystem_unit_bytes":unit,"directory_growth_allowance_bytes":unit}
    encoded=b""
    for _ in range(3):
        encoded=(json.dumps(result,indent=2)+"\n").encode()
        payload_blocks=((len(encoded)+unit-1)//unit)*unit+unit
        previous=result["result_write_preflight"].get("required_payload_allocation_bytes")
        result["result_write_preflight"]["required_payload_allocation_bytes"]=payload_blocks
        if previous==payload_blocks: break
    encoded=(json.dumps(result,indent=2)+"\n").encode()
    needed=((len(encoded)+unit-1)//unit)*unit+unit
    if needed>terminal_result_reserve or snap["budgeted_bytes"]>budget_new or shutil.disk_usage(root).free<needed:
        raise RuntimeError("result_write_reserved_headroom_unavailable")
    (root/"RESULT.json").write_bytes(encoded)

def capacity():
    pressure=int(subprocess.check_output(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"],text=True,timeout=3))
    mem=subprocess.check_output(["/usr/bin/memory_pressure","-Q"],text=True,timeout=3)
    percent=int(re.search(r"System-wide memory free percentage:\s*(\d+)%",mem).group(1))
    total=int(subprocess.check_output(["/usr/sbin/sysctl","-n","hw.memsize"],text=True,timeout=3))
    disk=shutil.disk_usage("/System/Volumes/Data").free
    # Exact named forecasts are frozen in this attempt's new admission. Older
    # peer windows do not become permanent resource floors or implicit returns.
    full_required_ram=admission["gate"]["required_ram"]
    full_required_disk=admission["gate"]["required_disk"]
    forecasts=admission["joined_forecasts"]["owners"]
    assert full_required_ram == sum(f["ram_bytes"] for f in forecasts)
    assert full_required_disk == sum(f["disk_bytes"] for f in forecasts)
    assert full_required_ram >= int(3*2**30)
    assert full_required_disk >= int(7.125*2**30)
    own=next(f for f in forecasts if f["owner"]==admission["agent_id"])
    observed_own_rss=sum(r["rss"] for r in owned_rows(process_rows()))
    observed_own_disk=allocation_snapshot()["actual_allocated_bytes"]
    charged_ram=min(own["ram_bytes"],observed_own_rss)
    charged_disk=min(own["disk_bytes"],observed_own_disk)
    required_ram=full_required_ram-charged_ram
    required_disk=full_required_disk-charged_disk
    # Already allocated private bytes are absent from free RAM/disk. Subtract
    # only those observations from our own future remainder; OS/peers unchanged.
    snap={"utc":now(),"pressure":pressure,"memory_free_percent":percent,"available_memory_estimate_bytes":total*percent//100,"full_forecast_memory_bytes":full_required_ram,"required_memory_bytes":required_ram,"disk_free_bytes":disk,"full_forecast_disk_bytes":full_required_disk,"required_disk_bytes":required_disk,"own_observed_rss_bytes":observed_own_rss,"own_observed_allocated_disk_bytes":observed_own_disk,"own_remaining_ram_bytes":own["ram_bytes"]-charged_ram,"own_remaining_disk_bytes":own["disk_bytes"]-charged_disk,"foreign_forecasts_unchanged":True}
    if pressure!=1 or snap["available_memory_estimate_bytes"]<required_ram or disk<required_disk:
        raise RuntimeError("capacity_gate_failed:"+json.dumps(snap))
    return snap
def assert_foreign_compiler_join(rows):
    ours={r["pid"] for r in owned_rows(rows)}
    exact={(int(r["pid"]),r["started"],r["comm"]) for r in admission.get("joined_compilers",[])}
    roots={int(r["pid"]):r["started"] for r in admission.get("joined_foreign_ancestors",[])}
    descendants={r["pid"] for r in rows if roots.get(r["pid"])==r["started"]}
    changed=True
    while changed:
        before=len(descendants)
        descendants.update(r["pid"] for r in rows if r["ppid"] in descendants)
        changed=len(descendants)!=before
    unknown=[r for r in rows if pathlib.Path(r["comm"]).name in {"swiftc","swift-frontend","swift-driver","xcodebuild","clang","clang++"} and r["pid"] not in ours and r["pid"] not in descendants and (r["pid"],r["started"],r["comm"]) not in exact]
    if unknown: raise RuntimeError("new_unjoined_foreign_compiler:"+json.dumps(unknown))

def stop_owned(proc):
    if proc is None: return
    def live_groups():
        current=owned_rows(process_rows(),proc.pid)
        return {row["pgid"] for row in current if row["pid"]!=os.getpid() and not row["observer"] and row["pgid"] in phase_groups and row["pgid"]!=controller_group and row["pgid"]>1}
    # At most two identity-bound process snapshots, one1s TERM grace and one2s
    # reap. The separate15s reserve is within, not after, the whole120s budget.
    try: groups=live_groups()
    except BaseException as exc:
        # A failed snapshot cannot authenticate reparented descendants. We can
        # still stop our unreaped direct child and its own new-session group.
        if proc.poll() is None:
            try:
                if os.getpgid(proc.pid)==proc.pid:os.killpg(proc.pid,signal.SIGKILL)
                else:proc.kill()
            except ProcessLookupError:pass
        proc.wait(timeout=2)
        raise RuntimeError("owned_cleanup_process_snapshot_failed; descendant closure unknown") from exc
    for group in groups:
        try: os.killpg(group,signal.SIGTERM)
        except ProcessLookupError: pass
    try: proc.wait(timeout=1)
    except subprocess.TimeoutExpired: pass
    for group in live_groups():
        try: os.killpg(group,signal.SIGKILL)
        except ProcessLookupError: pass
    proc.wait(timeout=2)

def run_phase(name,command,max_seconds,group_deadline=None):
    global active
    if time.time()>=work_deadline: raise RuntimeError("whole_deadline_before_"+name)
    cap=capacity()
    before_rows=process_rows()
    assert_no_ambiguous_phase_groups(before_rows)
    assert_foreign_compiler_join(before_rows)
    if time.time()>=work_deadline: raise RuntimeError("terminal_reserve_reached_before_"+name)
    if group_deadline is not None:
        max_seconds=min(max_seconds,group_deadline-time.monotonic())
        if max_seconds<=0:raise RuntimeError("combined_producer_restart_5s_budget_before_"+name)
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
            assert_no_ambiguous_phase_groups(rows)
            assert_foreign_compiler_join(rows)
            rss=sum(r["rss"] for r in sample)
            rec["maximum_observed_owned_process_count"]=max(rec.get("maximum_observed_owned_process_count",0),len(sample))
            disk=allocated()
            result["observed_peak_aggregate_rss_bytes"]=max(result["observed_peak_aggregate_rss_bytes"],rss)
            result["maximum_budgeted_new_bytes"]=max(result["maximum_budgeted_new_bytes"],disk)
            if rss>budget_rss or disk>budget_new:
                stop_owned(active);active=None;raise RuntimeError("owned_resource_budget_exceeded:"+name)
            if time.monotonic()-begin>max_seconds or time.time()>work_deadline:
                stop_owned(active);active=None;raise RuntimeError("owned_deadline_exceeded:"+name)
            time.sleep(0.1)
        rec["returncode"]=active.returncode
    rec["elapsed_seconds"]=time.monotonic()-begin
    rec["completed_utc"]=now()
    rec["new_bytes_scope"]="Workspace root/directories/files and private Foundation suite files, inode deduplicated; plus1MiB preference temporary-file allowance and1MiB reserved RESULT write inside original128MiB"
    rec["stdout_sha256"]=hashlib.sha256(out.read_bytes()).hexdigest()
    rec["stderr_sha256"]=hashlib.sha256(err.read_bytes()).hexdigest()
    if name.endswith("run"):
        try:rec["case_result"]=json.loads(out.read_text())
        except json.JSONDecodeError:rec["case_result"]=None
    after_rows=process_rows()
    assert_no_ambiguous_phase_groups(after_rows)
    remaining=[r for r in owned_rows(after_rows,active.pid) if r["pid"]!=os.getpid() and not r["observer"]]
    if remaining:
        stop_owned(active)
        active=None
        raise RuntimeError("owned_descendant_remaining_after_"+name)
    active=None
    write_result()
    return rec
try:
    reviewed_preferences = admission['reviewed_prior_preferences']
    assert len(reviewed_preferences) == 15
    assert len(admission['private_preferences_before']) == 15
    assert set(admission['private_preferences_before']) == {row['path'] for row in reviewed_preferences}
    assert admission['prior_preferences_ownership_review']['closure_sha256'] == 'cd9d9dbd7b713a3b26021b2dfacc0d761b284e82f8ee0fae4adba7dfaa5e2fc1'
    assert admission['prior_preferences_ownership_review']['result_sha256'] == 'aa1bb2538f879520253e4dd236f8cd23e9f05dda211105a60a25ab4ce560ea19'
    for row in reviewed_preferences:
        path = pathlib.Path(row['path'])
        info = path.lstat()
        assert path.is_file() and not path.is_symlink() and info.st_uid == row['uid'] == 501
        assert info.st_dev == row['device'] and info.st_ino == row['inode']
        raw = path.read_bytes()
        assert len(raw) == row['bytes'] == 42
        assert hashlib.sha256(raw).hexdigest() == row['sha256'] == '9261ecceda608ef174256e5fdc774c1e6e3dcf533409c1bc393d490d01c713f1'
    assert {row["path"] for row in private_preferences()} == {row["path"] for row in reviewed_preferences}, "Unknown namespace entry before candidate execution"
    result["runner_capacity"]=capacity()
    if time.time()>=work_deadline:raise RuntimeError("whole_deadline_expired")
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
    continuation_provenance=admission["continuation_provenance"]
    assert hashlib.sha256((root/"candidate-migration").read_bytes()).hexdigest()==continuation_provenance["files"]["candidate-migration"]["sha256"]
    result["retained_candidate_binary_sha256"]=continuation_provenance["files"]["candidate-migration"]["sha256"]
    result["prior_result_sha256"]=continuation_provenance["files"]["RESULT.json"]["sha256"]
    result["prior_baseline"]=continuation_provenance["baseline"]
    result["continuation_scope"]="Only missing original candidate producer and actual post-exit restart; prior baseline and compiles are referenced, never rerun or reclassified."
    for label in ["candidate"]:
        group_start=time.monotonic()
        state_root=root/("migration-fixture-"+label)
        producer=run_phase(label+"-producer-run",[str(root/(label+"-migration")),str(state_root)],5,group_start+5)
        value=producer.get("case_result")
        if not value or value.get("setupError") or value.get("caseCount")!=16 or value.get("assertions")!=108:
            result["status"]="PRODUCER_SETUP_OR_COUNT_FAILED";break
        if producer["returncode"] not in (0,1) or (producer["returncode"]==0)!=(value.get("failed")==0):
            result["status"]="PRODUCER_EXIT_RESULT_MISMATCH";break
        plan=value.get("restart")
        expected_folder=state_root/"success_delete_wins_and_process_restart"
        if not plan or pathlib.Path(plan["root"])!=state_root or pathlib.Path(plan["folder"])!=expected_folder or pathlib.Path(plan["expected"])!=expected_folder/"restart-expected.json" or not re.fullmatch(re.escape(preferences_prefix)+r"[0-9A-Fa-f-]{36}",plan["suite"]):
            result["status"]="RESTART_PLAN_IDENTITY_FAILED";break
        # run_phase already reaped the original producer and observed no known
        # descendants. Verify its group is absent again before new-process open.
        prior=process_rows()
        if any(v["pid"]==producer["pid"] or v["pgid"]==producer["pgid"] for v in prior):
            raise RuntimeError("producer_not_physically_closed_before_restart")
        result.setdefault("restart_boundaries",[]).append({"variant":label,"producer_pid":producer["pid"],"producer_completed_utc":producer["completed_utc"],"observed_absent_utc":now(),"original_database_handles_retired_by_producer_exit":True})
        remaining=5-(time.monotonic()-group_start)
        if remaining<=0: raise RuntimeError("combined_producer_restart_5s_budget_expired")
        restart=run_phase(label+"-restart-run",[str(root/(label+"-migration")),"--verify-restart",plan["root"],plan["folder"],plan["suite"],plan["expected"]],remaining,group_start+5)
        reopened=restart.get("case_result")
        if not reopened or reopened.get("setupError") or reopened.get("caseCount")!=1 or reopened.get("assertions")!=4 or restart["returncode"]!=0 or reopened.get("failed")!=0:
            result["status"]="RESTART_VERIFICATION_FAILED";break
        if restart["pid"]==producer["pid"]: raise RuntimeError("restart_reused_live_producer_identity")
        if time.monotonic()-group_start>5: raise RuntimeError("combined_producer_restart_5s_budget_exceeded")
        result.setdefault("variants",{})[label]={"cases":value["caseCount"]+reopened["caseCount"],"assertions":value["assertions"]+reopened["assertions"],"passed":value["passed"]+reopened["passed"],"failed":value["failed"]+reopened["failed"],"producer_pid":producer["pid"],"restart_pid":restart["pid"],"combined_run_elapsed_seconds":time.monotonic()-group_start}
    else:
        b=continuation_provenance["baseline"];c=result["variants"]["candidate"]
        result["status"]="CANDIDATE17_PASS_PRIOR_BASELINE_RED" if b["failed"]>0 and c["failed"]==0 and b["cases"]==c["cases"]==17 and b["assertions"]==c["assertions"]==112 else "RESULT_REQUIRES_REVIEW"

except BaseException as exc:
    result["status"]="REFUSED_OR_ABORTED"
    result["error"]=str(exc)
finally:
    terminal_errors=[]
    if active is not None:
        try:stop_owned(active)
        except BaseException as exc:terminal_errors.append("owned_stop_failed:"+str(exc))
    def closure_observation():
        try:return {"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups or known_owned.get(r["pid"])==r["started"]]}
        except BaseException as exc:
            terminal_errors.append("closure_snapshot_failed:"+str(exc))
            return {"utc":now(),"remaining":None,"error":str(exc),"absence_proven":False}
    result["closure_observation_1"]=closure_observation()
    try:
        result["final_budgeted_new_bytes"]=allocated()
        result["private_preferences_retained"]=private_preferences()
    except BaseException as exc:terminal_errors.append("allocation_or_preferences_observation_failed:"+str(exc))
    result["preferences_safety_allowance_bytes"]=preferences_safety_allowance
    result["terminal_result_reserve_bytes"]=terminal_result_reserve
    result["disk_free_after_bytes"]=shutil.disk_usage("/System/Volumes/Data").free
    result["rss_monitor_scope"]="100ms samples of controller, transitive descendants and known phase groups with PID/start identity; sampled peak is not continuous hardware maximum"
    result["known_owned_pid_start"]=known_owned
    result["owned_phase_groups"]=owned_groups
    try:result["source_input_sha256"]={name:hashlib.sha256((root/name).read_bytes()).hexdigest() for name in admission["source_files"]}
    except BaseException as exc:terminal_errors.append("input_hash_readback_failed:"+str(exc))
    result["closure_observation_2"]=closure_observation()
    result["completed_utc"]=now()
    result["whole_budget_seconds"]=120
    result["completed_within_whole_budget"]=time.time()<=deadline
    result["component_execution_status"]=result["status"]
    result["terminal_errors"]=terminal_errors
    if terminal_errors or not result["completed_within_whole_budget"] or result["closure_observation_1"]["remaining"] or result["closure_observation_2"]["remaining"] or result.get("final_budgeted_new_bytes",budget_new+1)>budget_new:
        result["status"]="RESOURCE_OR_CLOSURE_REQUIRES_REVIEW"
    try:write_result()
    except BaseException as exc:
        result["terminal_result_write_refused"]=str(exc)
        result["status"]="RESOURCE_OR_CLOSURE_REQUIRES_REVIEW"
    print(json.dumps(result,indent=2),flush=True)
    for phase in result["phases"]:
        if phase["name"].endswith("compile") and phase.get("returncode")!=0:
            print("COMPILER_DIAGNOSTIC",phase["name"],(root/(phase["name"]+".stderr.log")).read_text()[:8000],flush=True)

