#!/usr/bin/env python3
"""Isolated component admission and owned-process completion; no foreign signals."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path("/Users/m1/validation/otz-completion-reader-jump-source-integrity-29cba681")
PRODUCT = "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift"
RUNNER = "Tests/HQ/reader/ReaderJumpSourceIntegrityControls.py"
BUILDER = "docs/hq-integration/20261204-reader-jump-source-integrity/BuildOriginalZstd.py"
RUNNER_SHA = "0bca94ba7c5d5b96c0df82948f8c74e7352a0a7f070c260e443b45945402502a"
BUILDER_SHA = "d02231d5893f2db79da432108187529566a46b51a926218d20b82d81c9e1fc45"
STAGED_SHA = "b2b3f4b3d353ab3e3d5e37486d5d421642ef259042d55c6df51b8c1cbe762b3f"
ORIGINAL_SHA = "493faa9900538d798bab1bc6ad88ce040a53784e078de8c36541ffe7d559b22a"
ENV_KEYS = [
    "DEVELOPER_DIR", "SDKROOT", "TOOLCHAINS", "SWIFT_EXEC",
    "SWIFT_DRIVER_SWIFT_FRONTEND_EXEC", "SWIFT_MODULE_CACHE_PATH",
    "CLANG_MODULE_CACHE_PATH", "MODULE_CACHE_DIR", "XDG_CACHE_HOME",
    "TMPDIR", "MACOSX_DEPLOYMENT_TARGET", "ARCHS",
    "DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH",
    "DYLD_FALLBACK_FRAMEWORK_PATH", "DYLD_FALLBACK_LIBRARY_PATH",
    "DYLD_INSERT_LIBRARIES",
]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def command_record(argv, timeout=15):
    p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
    return {"argv": argv, "exit": p.returncode, "stdout": p.stdout, "stderr": p.stderr}


def processes():
    r = command_record(["/bin/ps", "-axo", "pid=,ppid=,pgid=,lstart=,stat=,comm="])
    assert r["exit"] == 0, r
    rows = []
    for line in r["stdout"].splitlines():
        fields = line.split(None, 9)
        if len(fields) == 10:
            rows.append({"pid": int(fields[0]), "ppid": int(fields[1]),
                         "pgid": int(fields[2]), "start": " ".join(fields[3:8]),
                         "stat": fields[8], "comm": fields[9]})
    return rows


def scope_witness(row, pgid):
    """A PID must still be the same member and have this private component cwd."""
    current = next((p for p in processes() if p["pid"] == row["pid"]), None)
    if current is None:
        return {"pid": row["pid"], "terminal": True}
    if current["pgid"] != pgid or current["start"] != row["start"]:
        return {"pid": row["pid"], "refused": "identity/group changed", "current": current}
    cwd = command_record(["/usr/sbin/lsof", "-n", "-a", "-p", str(row["pid"]), "-d", "cwd", "-Fn"])
    names = [line[1:] for line in cwd["stdout"].splitlines() if line.startswith("n")]
    if not names and not any(p["pid"] == row["pid"] for p in processes()):
        return {"pid": row["pid"], "terminal": True}
    owned = any(name == str(ROOT) or name.startswith(str(ROOT) + "/") for name in names)
    return {"pid": row["pid"], "row": current, "cwd_read": cwd, "owned": owned}


def existing_scope():
    """Observe exact own cwd before admission; no inspection changes any process."""
    rows = processes()
    parents = {p["pid"]: p["ppid"] for p in rows}
    ancestors = {os.getpid()}
    current = parents.get(os.getpid())
    while current and current not in ancestors:
        ancestors.add(current)
        current = parents.get(current)
    record = command_record(["/usr/sbin/lsof", "-n", "-a", "-d", "cwd", "-Fn"], 30)
    assert record["exit"] in [0, 1], record
    found, pid = [], None
    for line in record["stdout"].splitlines():
        if line.startswith("p"):
            pid = int(line[1:])
        elif line.startswith("n") and pid not in ancestors:
            cwd = line[1:]
            if cwd == str(ROOT) or cwd.startswith(str(ROOT) + "/"):
                found.append({"pid": pid, "cwd": cwd,
                              "identity": next((r for r in rows if r["pid"] == pid), None)})
    return {"argv": record["argv"], "exit": record["exit"],
            "stdout_sha256": hashlib.sha256(record["stdout"].encode()).hexdigest(),
            "stderr": record["stderr"], "rows": found, "own_ancestors": sorted(ancestors)}


def drain_group(proc, leader, actions):
    """Drain only this new session. Preserve every check and observed action."""
    pgid = leader["pgid"]
    current = next((p for p in processes() if p["pid"] == leader["pid"]), None)
    if current and current["start"] == leader["start"] and current["pgid"] == pgid:
        witness = scope_witness(current, pgid)
        actions.append({"signal": "TERM_GROUP", "witness": witness})
        if witness.get("owned"):
            try:
                os.killpg(pgid, signal.SIGTERM)
            except ProcessLookupError:
                actions.append({"group_already_terminal": pgid})
    try:
        proc.wait(timeout=3)
    except subprocess.TimeoutExpired:
        pass
    # If the leader has exited, do not signal a group by a possibly reused ID.
    # Revalidate each still-owned PID/start/cwd immediately before each signal.
    for sig in [signal.SIGTERM, signal.SIGKILL]:
        members = [p for p in processes() if p["pgid"] == pgid]
        for row in members:
            witness = scope_witness(row, pgid)
            actions.append({"signal": int(sig), "witness": witness})
            if witness.get("owned"):
                again = next((p for p in processes() if p["pid"] == row["pid"]), None)
                if again and again["pgid"] == pgid and again["start"] == row["start"]:
                    try:
                        os.kill(row["pid"], sig)
                    except ProcessLookupError:
                        actions.append({"pid_already_terminal": row["pid"]})
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            pass
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline:
            if not any(p["pgid"] == pgid for p in processes()):
                break
            time.sleep(0.1)
    return [p for p in processes() if p["pgid"] == pgid]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase")
    args = parser.parse_args()
    assert re.fullmatch(r"(dependency-build|baseline|candidate)[0-9]{2}", args.phase)
    dependency_phase = args.phase.startswith("dependency-build")
    assert not dependency_phase or args.phase == "dependency-build01"
    assert os.getuid() == 501 and platform.node() == "b9c3396a-d75c-4700-870e-9cb7387c97ae"
    assert ROOT.is_dir() and not ROOT.is_symlink()
    source_root = ROOT / "input01"
    source, runner, builder = source_root / PRODUCT, source_root / RUNNER, source_root / BUILDER
    assert sha(ROOT / "STAGED01.json") == STAGED_SHA
    staged = json.loads((ROOT / "STAGED01.json").read_text())
    assert len(staged["files"]) == 46
    expected = {r["path"]: r["sha256"] for r in staged["files"]}
    assert expected[PRODUCT] == ORIGINAL_SHA and expected[RUNNER] == RUNNER_SHA and expected[BUILDER] == BUILDER_SHA
    candidate = None
    if args.phase.startswith("candidate"):
        candidate = json.loads((ROOT / "CANDIDATE-STAGED.json").read_text())
        assert candidate["staging_exit"] == 0
        assert set(candidate["methods"]) == {"jumpToPart", "jumpToPage"}
        original = (ROOT / candidate["baseline_phase"] / "inputs" / PRODUCT).read_text()
        raw = source.read_text()
        inverse = raw
        for method in candidate["methods"].values():
            assert inverse.count(method["after"]) == original.count(method["before"]) == 1
            inverse = inverse.replace(method["after"], method["before"], 1)
        assert inverse == original and sha(source) == candidate["product_sha256"]
        assert sha(ROOT / candidate["baseline_phase"] / "RESULT.json") == candidate["baseline_result_sha256"]
        expected[PRODUCT] = candidate["product_sha256"]
    assert all(sha(source_root / p) == v for p, v in expected.items())
    assert not (ROOT / args.phase).exists() and not (ROOT / (args.phase + "-LAUNCH.json")).exists()
    assert not os.environ.get("DYLD_INSERT_LIBRARIES"), "Unqualified inherited runtime interposition"
    prior_scope = existing_scope()
    fit = {
        "at": datetime.now(timezone.utc).isoformat(), "hostname": platform.node(), "uid": os.getuid(),
        "disk": shutil.disk_usage(ROOT)._asdict(), "load_average": os.getloadavg(), "commands": [],
        "estimate": {"incrementalDiskBytes": 1024 ** 3, "diskMarginBytes": 1024 ** 3,
                     "incrementalRAMBytes": (512 if dependency_phase else 1536) * 1024 ** 2,
                     "scope": "one nice10 sequential C compiler or j1 33-input original Swift component; no App/SPM/window"},
        "inherited_environment": {key: os.environ.get(key) for key in ENV_KEYS}, "existing_own_scope": prior_scope,
    }
    outputs = {}
    for name, argv in [
        ("pressure", ["/usr/sbin/sysctl", "kern.memorystatus_vm_pressure_level"]),
        ("vm-stat", ["/usr/bin/vm_stat"]), ("swap", ["/usr/sbin/sysctl", "vm.swapusage"]),
        ("processes", ["/bin/ps", "-axo", "pid=,ppid=,pgid=,%cpu=,rss=,etime=,args="]),
        ("swiftc-location", ["/usr/bin/xcrun", "--find", "swiftc"]),
        ("sdk-path", ["/usr/bin/xcrun", "--show-sdk-path"]),
        ("sdk-version", ["/usr/bin/xcrun", "--show-sdk-version"]),
        ("xcode-select", ["/usr/bin/xcode-select", "-p"]),
        ("arch", ["/usr/bin/arch"]), ("os-version", ["/usr/bin/sw_vers"]),
    ]:
        record = command_record(argv)
        outputs[name] = record["stdout"]
        fit["commands"].append({"name": name, **record})
        assert record["exit"] == 0, record
    compiler = Path(outputs["swiftc-location"].strip())
    sdk = Path(outputs["sdk-path"].strip())
    fit["compiler"] = {"path": str(compiler), "resolved": str(compiler.resolve()), "sha256": sha(compiler)}
    fit["sdk"] = {"path": str(sdk), "resolved": str(sdk.resolve()), "version": outputs["sdk-version"].strip(),
                  "settingsSHA256": sha(sdk / "SDKSettings.plist")}
    fit["python"] = {"path": sys.executable, "resolved": str(Path(sys.executable).resolve()),
                     "sha256": sha(Path(sys.executable).resolve()), "version": sys.version}
    dependency_manifest = json.loads((ROOT / "dependency-source01/MANIFEST.json").read_text())
    assert fit["compiler"]["sha256"] == dependency_manifest["tools"]["swiftc"]["sha256"]
    assert str(sdk) == dependency_manifest["sdk"]
    vm = outputs["vm-stat"]
    page_size = int(re.search(r"page size of (\d+) bytes", vm).group(1))
    pages = {}
    for key in ["Pages free", "Pages inactive", "Pages speculative", "Pages purgeable"]:
        match = re.search(re.escape(key) + r":\s+(\d+)\.", vm)
        assert match, key
        pages[key] = int(match.group(1))
    available = page_size * sum(pages[k] for k in ["Pages free", "Pages inactive", "Pages speculative"])
    fit["pageSize"] = page_size
    fit["pages"] = pages
    fit["reclaimableEstimateBytes"] = available
    pressure = int(outputs["pressure"].rsplit(":", 1)[1])
    fit["pressureInterpretation"] = "No free-percent or peer-process-count cutoff; compare actual pressure and non-double-counted free/inactive/speculative bytes to this single component's bounded incremental footprint."
    reasons = []
    if pressure >= 4: reasons.append("Actual critical OS memory pressure")
    if available < fit["estimate"]["incrementalRAMBytes"]: reasons.append("Actual estimated headroom below explicit single component footprint")
    if fit["disk"]["free"] < 2 * 1024 ** 3: reasons.append("Actual disk below own 1GiB compile estimate plus 1GiB margin")
    if prior_scope["rows"]: reasons.append("Existing process in exact own namespace; reconcile first")
    fit["admitted"] = not reasons
    fit["reasons"] = reasons
    write(ROOT / (args.phase + "-FIT.json"), fit)
    if reasons:
        result = {"phase": args.phase, "started": False, "status": "NOT_STARTED", "reasons": reasons}
        write(ROOT / (args.phase + "-WRAPPER.json"), result)
        print(json.dumps(result)); return 75
    child_env = dict(os.environ)
    child_env["CLANG_MODULE_CACHE_PATH"] = str(ROOT / args.phase / "module-cache")
    child_env["SWIFT_MODULE_CACHE_PATH"] = str(ROOT / args.phase / "module-cache")
    child_env["TMPDIR"] = str(ROOT / (args.phase + "-tmp"))
    Path(child_env["TMPDIR"]).mkdir(exist_ok=False)
    if dependency_phase:
        command = ["/usr/bin/nice", "-n", "10", sys.executable, str(builder), "--snapshot", str(ROOT / "dependency-source01"), "--out", str(ROOT / args.phase)]
    else:
        command = ["/usr/bin/nice", "-n", "10", sys.executable, str(runner), "--repo", str(source_root),
                   "--out", str(ROOT / args.phase), "--dependency", str(ROOT / "dependency-build01"), "--swiftc", str(compiler)]
    stdout_path, stderr_path = ROOT / (args.phase + "-wrapper.stdout"), ROOT / (args.phase + "-wrapper.stderr")
    started = time.monotonic()
    actions, timed_out, orchestration_error = [], False, None
    with stdout_path.open("xb") as stdout, stderr_path.open("xb") as stderr:
        proc = subprocess.Popen(command, cwd=ROOT, env=child_env, stdout=stdout, stderr=stderr, start_new_session=True)
        leader = next((p for p in processes() if p["pid"] == proc.pid), None)
        if leader is None:
            code = proc.wait(timeout=5)
            write(ROOT / (args.phase + "-EARLY-EXIT.json"), {"pid": proc.pid, "exit": code, "argv": command,
                  "stdoutSHA256": sha(stdout_path), "stderrSHA256": sha(stderr_path),
                  "group": [p for p in processes() if p["pgid"] == proc.pid],
                  "scope": "Exited before identity capture; no native qualification or signal."})
            return 3
        assert leader["pgid"] == proc.pid
        launch = {"at": datetime.now(timezone.utc).isoformat(), "pid": proc.pid, "pgid": leader["pgid"],
                  "leader_identity": leader, "argv": command, "cwd": str(ROOT),
                  "python": fit["python"], "compiler": fit["compiler"], "sdk": fit["sdk"],
                  "child_environment": {key: child_env.get(key) for key in ENV_KEYS},
                  "launcherSHA256": sha(Path(__file__)), "sourceSHA256": sha(source),
                  "runnerSHA256": sha(runner), "builderSHA256": sha(builder), "fitSHA256": sha(ROOT / (args.phase + "-FIT.json"))}
        write(ROOT / (args.phase + "-LAUNCH.json"), launch)
        try:
            code = proc.wait(timeout=300)
        except subprocess.TimeoutExpired:
            timed_out = True; actions.append({"outer_timeout_seconds": 300})
            drain_group(proc, leader, actions); code = proc.poll()
        except BaseException as error:
            orchestration_error = repr(error); actions.append({"orchestration_error": orchestration_error})
            drain_group(proc, leader, actions); code = proc.poll()
    own = [p for p in processes() if p["pgid"] == leader["pgid"]]
    if own: own = drain_group(proc, leader, actions)
    write(ROOT / (args.phase + "-AFTER.json"), {"at": datetime.now(timezone.utc).isoformat(), "ownProcessGroup": own,
          "cleanup": actions, "disk": shutil.disk_usage(ROOT)._asdict(),
          "native_processes": command_record(["/bin/ps", "-axo", "pid=,ppid=,pgid=,%cpu=,rss=,etime=,args="])})
    inputs_unchanged = all(sha(source_root / p) == v for p, v in expected.items())
    outer_exit = 124 if timed_out else 3 if own or not inputs_unchanged or code is None or orchestration_error else code
    result = {"phase": args.phase, "started": True, "childExit": code, "exit": outer_exit,
              "seconds": time.monotonic() - started, "outerTimedOut": timed_out, "orchestrationError": orchestration_error,
              "stdoutSHA256": sha(stdout_path), "stderrSHA256": sha(stderr_path),
              "ownProcessGroup": own, "cleanup": actions, "inputsUnchanged": inputs_unchanged}
    write(ROOT / (args.phase + "-WRAPPER.json"), result)
    print(json.dumps(result)); return outer_exit


if __name__ == "__main__":
    raise SystemExit(main())


