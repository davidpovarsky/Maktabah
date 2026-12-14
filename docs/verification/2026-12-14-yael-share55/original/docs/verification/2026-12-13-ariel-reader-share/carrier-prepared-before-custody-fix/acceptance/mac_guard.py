import datetime, hashlib, json, os, pathlib, re, shutil, signal, subprocess, sys, time
from entry import capacity as joined_capacity, unknown_compilers

root = pathlib.Path(sys.argv[1]).resolve()
admission = json.loads((root / "ADMISSION.json").read_text())
assert admission["agent_id"] == "agent-990c0444b34b44ecadac47683823483d"
assert root.name == "otz-reut-view-d4f84aac-20261213-attempt01"
assert os.getuid() == 501
deadline = admission["deadline_epoch"]
budget_rss = 512 * 2**20
budget_new = 128 * 2**20
seen = {}
groups = set()
group_births = {}
probe_identities = {}
probe_rss = 0
active = None
result = {"owner": admission["agent_id"], "operator": admission["operator_agent_id"],
          "entry_utc": admission["entry_utc"],
          "controller_pid": os.getpid(), "status": "ENTERED", "observed_peak_rss_bytes": 0,
          "maximum_new_allocated_bytes": 0, "samples": 0}

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def rows():
    global probe_rss
    probe = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], text=True, stdout=subprocess.PIPE)
    try:
        output, _ = probe.communicate(timeout=3)
    except subprocess.TimeoutExpired:
        # This exact read-only helper is ours; never signal an unrelated PID.
        probe.kill()
        probe.communicate(timeout=2)
        raise RuntimeError("process observation deadline exceeded")
    if probe.returncode != 0:
        raise RuntimeError("process observation failed")
    found = []
    for line in output.splitlines():
        fields = line.strip().split(None, 9)
        if len(fields) == 10:
            try:
                found.append({"pid": int(fields[0]), "ppid": int(fields[1]), "pgid": int(fields[2]),
                              "rss": int(fields[3]) * 1024, "birth": " ".join(fields[4:9]), "comm": fields[9]})
            except ValueError:
                pass
    observed_probe = next((r for r in found if r["pid"] == probe.pid), None)
    probe_rss = observed_probe["rss"] if observed_probe else 0
    if observed_probe:
        probe_identities[(observed_probe["pid"], observed_probe["birth"])] = observed_probe
    # communicate() reaped this exact observation helper. Count its sampled RSS
    # in the budget, but do not misreport a dead ps helper as a live compiler.
    return [r for r in found if r["pid"] != probe.pid]

def owned(current, include_controller=True):
    # Recursively follow every controller descendant, including new sessions.
    # Add already-owned process groups to retain orphaned compiler children.
    selected = {os.getpid()}
    selected.update(r["pid"] for r in current if (r["pid"], r["birth"]) in seen)
    valid_groups = {g for g in groups if not any(r["pid"] == g and group_births.get(g, r["birth"]) != r["birth"] for r in current)}
    changed = True
    while changed:
        added = {r["pid"] for r in current if r["ppid"] in selected or r["pgid"] in valid_groups}
        changed = bool(added - selected)
        selected.update(added)
    matches = [r for r in current if r["pid"] in selected]
    for r in matches:
        seen.setdefault((r["pid"], r["birth"]), dict(r))
        if r["pid"] != os.getpid() and r["pgid"] == r["pid"]:
            groups.add(r["pgid"])
            group_births.setdefault(r["pgid"], r["birth"])
    return matches if include_controller else [r for r in matches if r["pid"] != os.getpid()]

def allocated():
    return sum(p.stat().st_blocks * 512 for p in root.rglob("*") if p.is_file())

def capacity():
    return joined_capacity(admission["resource_join"])

def stop_owned():
    # Signal only PID/birth identities witnessed as this controller's descendants.
    for sig in [signal.SIGTERM, signal.SIGKILL]:
        current = owned(rows(), include_controller=False)
        for row in current:
            fresh = next((r for r in rows() if r["pid"] == row["pid"] and r["birth"] == row["birth"]), None)
            if fresh:
                try:
                    os.kill(fresh["pid"], sig)
                except ProcessLookupError:
                    pass
        if active:
            try:
                active.wait(timeout=1)
            except subprocess.TimeoutExpired:
                pass

try:
    result["capacity"] = capacity()
    initial = rows()
    owned(initial)
    competing = unknown_compilers(initial, admission["resource_join"], {os.getpid()})
    if competing:
        raise RuntimeError("unknown_compiler_requires_join:" + json.dumps(competing))
    if time.time() >= deadline - 5:
        raise RuntimeError("whole_deadline_before_entry")
    for name, expected in admission["input_sha256"].items():
        if hashlib.sha256((root / name).read_bytes()).hexdigest() != expected:
            raise RuntimeError("source_mismatch:" + name)
    command = [sys.executable, str(root / "acceptance" / "run_checks.py"), "--swiftc", admission["swiftc"],
               "--sdk", admission["sdk"], "--out", str(root / "evidence")]
    with (root / "driver.log").open("w") as log:
        active = subprocess.Popen(command, cwd=root, stdout=log, stderr=subprocess.STDOUT,
                                  start_new_session=True, env={**os.environ, "TMPDIR": str(root / "tmp"),
                                  "CLANG_MODULE_CACHE_PATH": str(root / "evidence" / "module-cache")})
        groups.add(active.pid)
        result["driver_pid"] = active.pid
        print(json.dumps({"event": "ACTUAL_ENTRY", "controller_pid": os.getpid(), "driver_pid": active.pid,
                          "utc": now(), "deadline_epoch": deadline}), flush=True)
        while active.poll() is None:
            process_snapshot = rows()
            current = owned(process_snapshot)
            unjoined = unknown_compilers(process_snapshot, admission["resource_join"], {r["pid"] for r in current})
            if unjoined:
                raise RuntimeError("new_unknown_compiler:" + json.dumps(unjoined))
            rss = sum(r["rss"] for r in current) + probe_rss
            new = allocated()
            result["samples"] += 1
            result["observed_peak_rss_bytes"] = max(result["observed_peak_rss_bytes"], rss)
            result["maximum_new_allocated_bytes"] = max(result["maximum_new_allocated_bytes"], new)
            if rss > budget_rss or new > budget_new:
                raise RuntimeError("owned_resource_budget_exceeded")
            if time.time() >= deadline - 5:
                raise RuntimeError("whole_deadline_exceeded")
            time.sleep(0.1)
        result["driver_exit"] = active.returncode
    component_path = root / "evidence" / "result.json"
    component = json.loads(component_path.read_text()) if component_path.exists() else {}
    result["component"] = component
    result["status"] = "COMPONENT_PASS" if active.returncode == 0 and component.get("result") == "COMPONENT_PASS" else "COMPONENT_FAILED"
except BaseException as error:
    result["status"] = "REFUSED_OR_ABORTED"
    result["error"] = str(error)
finally:
    remaining = owned(rows(), include_controller=False)
    if remaining:
        stop_owned()
    result["closure1"] = {"utc": now(), "remaining": owned(rows(), include_controller=False)}
    result["closure2"] = {"utc": now(), "remaining": owned(rows(), include_controller=False)}
    result["seen_identities"] = list(seen.values())
    result["reaped_observation_identities"] = list(probe_identities.values())
    result["known_process_groups"] = sorted(groups)
    result["final_allocated_bytes"] = allocated()
    result["completed_utc"] = now()
    result["source_unchanged"] = all(hashlib.sha256((root / n).read_bytes()).hexdigest() == h for n, h in admission["input_sha256"].items())
    (root / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False), flush=True)
