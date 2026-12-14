import os, sys, json, time, subprocess, pathlib, hashlib, shutil, signal, re, datetime
root = pathlib.Path(sys.argv[1]).resolve()
admission = json.loads((root / "ADMISSION.json").read_text())
assert admission["agent_id"] == "agent-ade3b7aacce14f4e92ed832ec572302e"
assert root.name == "otz-shahar-zayit-metadata-32d247ef-20261213"
deadline = admission["deadline_epoch"]
budget_new = 128 * 2**20
budget_rss = 512 * 2**20
swiftc = admission["swiftc"]
sdk = admission["sdk"]
maximum_metadata_bytes = 16 * 2**20
inputs = json.loads((root / "INPUTS.json").read_text())
result = {"owner": admission["agent_id"], "entry_utc": admission["entry_utc"],
    "runner_pid": os.getpid(), "phases": [], "observed_peak_aggregate_rss_bytes": 0,
    "maximum_new_allocated_bytes": 0, "status": "ENTERED",
    "scope": "Whole original Swift validator/models/harness; original manifest declaration. Metadata/file-admission only. Empty DB presence fixtures, not SQLite/index or engine execution.",
    "race_runtime_executed": False, "native_ui_executed": 0, "engine_queries_executed": 0}
seen = {}
groups = set()
group_births = {}
probe_identities = {}
probe_rss = 0
active = None
unreadable_metadata = None
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()
def write(name, value):
    (root / name).write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")
def rows():
    global probe_rss
    probe = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], text=True, stdout=subprocess.PIPE)
    output, _ = probe.communicate(timeout=5)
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
    total = 0
    for path in root.rglob("*"):
        if path.is_file() and not path.is_symlink():
            total += path.stat().st_blocks * 512
    return total
def capacity():
    observation_timeout = max(0.1, min(5, deadline - time.time() - 3))
    pressure = int(subprocess.check_output(["/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level"], text=True, timeout=observation_timeout))
    memory = subprocess.check_output(["/usr/bin/memory_pressure"], text=True, timeout=max(0.1, min(5, deadline - time.time() - 3)))
    percent = int(re.search(r"System-wide memory free percentage:\s*(\d+)%", memory).group(1))
    total = int(subprocess.check_output(["/usr/sbin/sysctl", "-n", "hw.memsize"], text=True, timeout=max(0.1, min(5, deadline - time.time() - 3))))
    disk = shutil.disk_usage("/System/Volumes/Data").free
    # Root verified Main55 actual return886ff67a at04:24:59UTC and
    # Cherri current0 in1221443459477354. Retain twoUNKNOWN0.5GiB/8MiB,
    # proposed Cherri dependencies1.5GiB/1GiB, OS2.5GiB/7GiB,
    # oldOTZ6GiB disk, and this finite test0.5GiB/0.125GiB.
    required_ram = 5 * 2**30
    required_disk = 14 * 2**30 + 136 * 2**20
    snap = {"utc": now(), "pressure": pressure, "memory_free_percent": percent,
        "available_memory_estimate_bytes": total * percent // 100, "required_memory_bytes": required_ram,
        "disk_free_bytes": disk, "required_disk_bytes": required_disk}
    if pressure != 1 or snap["available_memory_estimate_bytes"] < required_ram or disk < required_disk:
        raise RuntimeError("capacity_gate_failed:" + json.dumps(snap))
    return snap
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
def run_phase(name, command, max_seconds):
    global active
    if time.time() >= deadline - 3: raise RuntimeError("whole_deadline_before_" + name)
    cap = capacity()
    out = root / (name + ".stdout.log"); err = root / (name + ".stderr.log")
    begin = time.monotonic()
    rec = {"name": name, "command": command, "started_utc": now(), "capacity": cap,
           "max_seconds": max_seconds}
    result["phases"].append(rec)
    with out.open("wb") as stdout, err.open("wb") as stderr:
        active = subprocess.Popen(command, cwd=root, stdout=stdout, stderr=stderr, start_new_session=True,
            env={**os.environ, "TMPDIR": str(root / "tmp"), "CLANG_MODULE_CACHE_PATH": str(root / "cache")})
        groups.add(active.pid); rec.update(pid=active.pid, pgid=active.pid)
        while active.poll() is None:
            current = owned(rows())
            rss = sum(r["rss"] for r in current) + probe_rss
            disk = allocated()
            result["observed_peak_aggregate_rss_bytes"] = max(result["observed_peak_aggregate_rss_bytes"], rss)
            result["maximum_new_allocated_bytes"] = max(result["maximum_new_allocated_bytes"], disk)
            if rss > budget_rss or disk > budget_new:
                stop_owned(); raise RuntimeError("owned_resource_budget_exceeded:" + name)
            if time.monotonic() - begin > max_seconds or time.time() > deadline - 3:
                stop_owned(); raise RuntimeError("owned_deadline_exceeded:" + name)
            time.sleep(0.1)
        rec["returncode"] = active.returncode
    rec["elapsed_seconds"] = time.monotonic() - begin; rec["completed_utc"] = now()
    rec["stdout_sha256"] = digest(out); rec["stderr_sha256"] = digest(err)
    rec["closure"] = owned(rows(), include_controller=False)
    if rec["closure"]:
        stop_owned(); raise RuntimeError("phase_descendants_unclosed:" + name)
    active = None
    write("RESULT.json", result)
    if rec["returncode"] != 0:
        raise RuntimeError("original_phase_failed:" + name)
    return rec
def verify_inputs():
    actual = {}
    for name, expected in inputs["files"].items():
        path = root / name
        actual[name] = {"bytes": path.stat().st_size, "sha256": digest(path)}
        if actual[name] != expected:
            raise RuntimeError("immutable_source_changed:" + name)
    return actual
def variant(name, metadata, expected):
    folder = root / "fixtures" / name
    folder.mkdir(parents=True, exist_ok=False)
    (folder / "seforim.db").write_bytes(b"")
    (folder / "lexical.db").write_bytes(b"")
    index = folder / "zayit-search-index"; index.mkdir()
    if metadata is not None:
        (index / "zayit-index-metadata.json").write_bytes(metadata)
    return {"name": name, "folder": str(folder), "expected": expected}
def invoke(label, stage, variants):
    variant_file = root / (label + "-" + stage + "-VARIANTS.json")
    checks_file = root / (label + "-" + stage + "-CHECKS.json")
    write(variant_file.name, variants)
    rec = run_phase(label + "-" + stage + "-run",
        [str(root / (label + "-admission")), str(variant_file), str(checks_file)], 5)
    checks = json.loads(checks_file.read_text())
    if len(checks) != len(variants) * 2 + 1 or not all(x["passed"] for x in checks):
        raise RuntimeError("original_checks_mismatch:" + label + "/" + stage)
    rec["checks_sha256"] = digest(checks_file)
    rec["checks"] = checks
    return checks
try:
    result["runner_capacity"] = capacity()
    result["source_before"] = verify_inputs()
    if os.geteuid() == 0: raise RuntimeError("fixture_requires_normal_user")
    if time.time() >= deadline - 3: raise RuntimeError("whole_deadline_expired")
    initial = rows()
    owned(initial)
    compilers = [r for r in initial if pathlib.Path(r["comm"]).name in {
        "swiftc", "swift-frontend", "swift-driver", "xcodebuild", "clang", "clang++", "cargo", "rustc"}]
    if compilers: raise RuntimeError("foreign_compiler_requires_join:" + json.dumps(compilers))
    for label in ["baseline", "candidate"]:
        command = [swiftc, "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
            "-j", "1", "-sdk", sdk, "-module-cache-path", str(root / "cache"),
            "ZayitSearchModels.swift", label + "-ZayitSearchDataValidator.swift",
            "OriginalManifestDeclaration.swift", "ZayitIndexVersionAdmission.swift",
            "-o", str(root / (label + "-admission"))]
        run_phase(label + "-compile", command, 45)
    original_metadata = (root / "OriginalIndexMetadata.json").read_bytes()
    original_object = json.loads(original_metadata)
    if original_object["schema_version"] != 3:
        raise RuntimeError("wrong_original_metadata")
    variants = [variant("schema3", original_metadata, True),
        variant("schema2", json.dumps(dict(original_object, schema_version=2)).encode(), False),
        variant("missing_metadata", None, False),
        variant("malformed_metadata", b"{ malformed", False),
        variant("missing_schema", b"{}", False),
        variant("schema4", json.dumps(dict(original_object, schema_version=4)).encode(), False),
        variant("string_schema3", json.dumps(dict(original_object, schema_version="3")).encode(), False),
        variant("boolean_schema", json.dumps(dict(original_object, schema_version=True)).encode(), False),
        variant("empty_metadata", b"", False)]
    directory = variant("metadata_directory", None, False)
    directory_path = pathlib.Path(directory["folder"]) / "zayit-search-index/zayit-index-metadata.json"
    directory_path.mkdir(); variants.append(directory)
    alias = variant("regular_file_alias", None, True)
    alias_path = pathlib.Path(alias["folder"]) / "zayit-search-index/zayit-index-metadata.json"
    alias_path.symlink_to(root / "OriginalIndexMetadata.json"); variants.append(alias)
    directory_alias = variant("directory_alias", None, False)
    (pathlib.Path(directory_alias["folder"]) / "zayit-search-index/zayit-index-metadata.json").symlink_to(
        directory_path, target_is_directory=True)
    variants.append(directory_alias)
    unreadable = variant("unreadable_metadata", original_metadata, False)
    unreadable_metadata = pathlib.Path(unreadable["folder"]) / "zayit-search-index/zayit-index-metadata.json"
    unreadable_metadata.chmod(0); variants.append(unreadable)
    boundary = variant("exact_16MiB_valid_JSON", None, True)
    boundary_path = pathlib.Path(boundary["folder"]) / "zayit-search-index/zayit-index-metadata.json"
    with boundary_path.open("wb") as file:
        file.write(original_metadata)
        remaining = maximum_metadata_bytes - len(original_metadata)
        while remaining:
            size = min(65536, remaining); file.write(b" " * size); remaining -= size
    result["boundary_exact"] = {"bytes": boundary_path.stat().st_size, "sha256": digest(boundary_path),
        "base_metadata_sha256": digest(root / "OriginalIndexMetadata.json"), "padding": "JSON whitespace"}
    assert result["boundary_exact"]["bytes"] == maximum_metadata_bytes
    baseline_at_limit = invoke("baseline", "at-limit", variants + [boundary])
    candidate_at_limit = invoke("candidate", "at-limit", variants + [boundary])
    # Reuse the sole owned boundary fixture after both processes returned:
    # this retains the exact and over-limit observations without two large copies.
    with boundary_path.open("ab") as file: file.write(b" ")
    result["boundary_plus_one"] = {"bytes": boundary_path.stat().st_size, "sha256": digest(boundary_path),
        "mutation": "one JSON whitespace byte appended after both at-limit runs closed"}
    assert result["boundary_plus_one"]["bytes"] == maximum_metadata_bytes + 1
    baseline_over = invoke("baseline", "over-limit", [
        dict(boundary, name="16MiB_plus_one_valid_JSON", expected=True)])
    candidate_over = invoke("candidate", "over-limit", [
        dict(boundary, name="16MiB_plus_one_valid_JSON", expected=False)])
    original_accepts = all(x["observedAllowed"] for x in baseline_over[:-1])
    candidate_rejects = all(not x["observedAllowed"] for x in candidate_over[:-1])
    result["regression"] = {"original_over_limit_allowed": original_accepts,
        "candidate_over_limit_rejected": candidate_rejects,
        "baseline_expected_documents_old_behavior": True,
        "at_limit_both_accepted": all(x["observedAllowed"] for x in
            baseline_at_limit[-3:-1] + candidate_at_limit[-3:-1])}
    result["source_after"] = verify_inputs()
    if not all(result["regression"][k] for k in [
        "original_over_limit_allowed", "candidate_over_limit_rejected", "at_limit_both_accepted"]):
        raise RuntimeError("regression_not_established")
    result["status"] = "BOUNDED_METADATA_QUALIFIED"
except BaseException as exc:
    result["status"] = "REFUSED_OR_ABORTED"; result["error"] = str(exc)
finally:
    if owned(rows(), include_controller=False): stop_owned()
    if unreadable_metadata is not None and unreadable_metadata.exists():
        unreadable_metadata.chmod(0o400)
        result["unreadable_fixture_mode_restored_after_runtime"] = True
    result["closure_observation_1"] = {"utc": now(), "remaining": owned(rows(), include_controller=False)}
    result["final_allocated_bytes"] = allocated()
    result["disk_free_after_bytes"] = shutil.disk_usage("/System/Volumes/Data").free
    result["completed_utc"] = now()
    result["closure_observation_2"] = {"utc": now(), "remaining": owned(rows(), include_controller=False)}
    result["seen_identities"] = list(seen.values())
    result["reaped_observation_identities"] = list(probe_identities.values())
    result["known_process_groups"] = sorted(groups)
    result["process_guard_origin_sha256"] = "88b18f70dbe9d9022b17e8ff6316dc22a86834416dc40c8a59fe05d2880e84ad"
    if any(result[k]["remaining"] for k in ["closure_observation_1", "closure_observation_2"]):
        result["status"] = "OWNED_CLOSURE_UNCONFIRMED"
    write("RESULT.json", result)
    print(json.dumps(result, indent=2, ensure_ascii=False), flush=True)
    for phase in result["phases"]:
        if phase["name"].endswith("compile") and phase.get("returncode") != 0:
            print("COMPILER_DIAGNOSTIC", phase["name"],
                  (root / (phase["name"] + ".stderr.log")).read_text()[:8000], flush=True)
sys.exit(0 if result["status"] == "BOUNDED_METADATA_QUALIFIED" else 2)

