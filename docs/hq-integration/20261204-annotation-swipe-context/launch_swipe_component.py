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

ROOT = Path("/Users/m1/builds/Maktabah-9d7aa7a6-annotation-swipe-context-29cba681")
PRODUCT = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDelegate.swift"
RUNNER = "Tests/HQ/annotations/AnnotationSwipeDeleteRoutingControls.py"
RUNNER_SHA = "61cb6248956c9b3b141b0273fc8602896450d811b2ea70b540d7082aa8165ec6"
DEPENDENCIES = {
    "Source/Features/Annotations/Models/Annotation.swift": "f6d5f3d1066455f23b0ed55188cafc84e00060da24773d676a577d2482e959d7",
    "Source/Features/Annotations/Models/AnnotationNode.swift": "c27ace715087039f77265ea395f04fe041ce80dd87a283282cd0ad5f898b124f",
    "Source/Features/Annotations/Models/AnnotationSortOption.swift": "85a4ca3f8d64598d27e291302bae29c24e4f76b838625bdf1e272ca78355d453",
    "Source/LibraryBackend/LibraryBackendModels.swift": "b05a2e40eca5577441992d6fa1648ec7ae9ef617a23d52ef8a7f1e46e2c9d14d",
    "Source/Core/Configuration/AppLogger.swift": "ef0aa1dd4836c46fbd2306111e3795a8228ddfeb7b2663d88019640546460436",
    "Source/Features/Annotations/macOS/OutlineView/AnnotationMenu.swift": "e7b0097194135b02a24b0abfb4f91426c1cff12f15b57988e50f98e1b46deb6b",
    "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDataSource.swift": "6aadc7d1f2e5b097f2bfe7991e79bb6474682205f5546de0634c34a7ba3b55cc",
    "Source/Core/Configuration/ReusableFunc.swift": "3def2955693e56cd370ae3b84ec65a27bd7f720f695f7f9c15fd75ece382ef2f",
    "Source/Core/TextProcessing/StringExt.swift": "abe131690c68119906c7f8c51cac97d9d1d0ab1bd5dec635c19a86f37132a0d6",
    "Source/Features/Annotations/Database/AnnotationStore.swift": "ab7bf992319ce811e0b6729e8efa0982d63eab4f16eafb941430643d73afb292",
    "Tests/HQ/miniapps/run_saved_note_presentation_checks.py": "71a2c02054dc60ccfa8a83bb0fba82186af6703fbf3d0bdc295912280d3679d8",
    "Source/Features/Annotations/Models/Annotation.xcstrings": "1dfe01236dca2623e014985336eb27bea9cacc2962fdb26c98218887ffd3a049"
}

ENV_KEYS = [
    "DEVELOPER_DIR", "SDKROOT", "TOOLCHAINS", "SWIFT_EXEC",
    "SWIFT_DRIVER_SWIFT_FRONTEND_EXEC", "SWIFT_MODULE_CACHE_PATH",
    "CLANG_MODULE_CACHE_PATH", "MODULE_CACHE_DIR", "XDG_CACHE_HOME",
    "TMPDIR", "MACOSX_DEPLOYMENT_TARGET", "ARCHS",
    "DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH",
    "DYLD_FALLBACK_FRAMEWORK_PATH", "DYLD_FALLBACK_LIBRARY_PATH",
    "DYLD_INSERT_LIBRARIES", "PATH", "SWIFTFLAGS", "CFLAGS", "CXXFLAGS",
    "CPATH", "LIBRARY_PATH",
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
    parser = argparse.ArgumentParser()
    parser.add_argument("phase")
    parser.add_argument("source_sha")
    parser.add_argument("source_ref")
    args = parser.parse_args()
    assert re.fullmatch(r"(baseline|candidate)[0-9]{2}", args.phase)
    assert os.getuid() == 501 and platform.node() == "b9c3396a-d75c-4700-870e-9cb7387c97ae"
    assert ROOT.is_dir() and not ROOT.is_symlink()
    source, runner = ROOT / "source" / PRODUCT, ROOT / "source" / RUNNER
    assert sha(source) == args.source_sha and sha(runner) == RUNNER_SHA
    for relative, expected in DEPENDENCIES.items():
        assert sha(ROOT / "source" / relative) == expected, relative
    assert not (ROOT / args.phase).exists()
    assert not (ROOT / (args.phase + "-LAUNCH.json")).exists()
    prior_scope = existing_scope()
    fit = {
        "at": datetime.now(timezone.utc).isoformat(), "hostname": platform.node(),
        "uid": os.getuid(), "disk": shutil.disk_usage(ROOT)._asdict(),
        "load_average": os.getloadavg(), "commands": [],
        "estimate": {"incrementalDiskBytes": 2 * 1024 ** 3, "diskMarginBytes": 2 * 1024 ** 3,
                     "incrementalRAMBytes": 1024 ** 3,
                     "scope": "one nice10/j1 Swift compiler plus original catalog tools; five whole originals, two member/driver shells and actual symbols; unmounted AppKit objects, no DB/App/SPM/window"},
        "inherited_environment": {key: os.environ.get(key) for key in ENV_KEYS},
        "existing_own_scope": prior_scope,
    }
    outputs = {}
    for name, argv in [
        ("memory-pressure", ["/usr/bin/memory_pressure", "-Q"]),
        ("vm-stat", ["/usr/bin/vm_stat"]),
        ("memory-size", ["/usr/sbin/sysctl", "-n", "hw.memsize"]),
        ("swap", ["/usr/sbin/sysctl", "vm.swapusage"]),
        ("processes", ["/bin/ps", "-axo", "pid=,ppid=,pgid=,%cpu=,rss=,etime=,comm="]),
        ("swiftc-location", ["/usr/bin/xcrun", "--find", "swiftc"]),
        ("sdk-path", ["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path"]),
        ("sdk-version", ["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-version"]),
        ("xcode-select", ["/usr/bin/xcode-select", "-p"]),
        ("arch", ["/usr/bin/arch"]),
        ("os-version", ["/usr/bin/sw_vers"]),
    ]:
        record = command_record(argv)
        outputs[name] = record["stdout"]
        fit["commands"].append({"name": name, **record})
        assert record["exit"] == 0, record
    compiler = Path(outputs["swiftc-location"].strip())
    sdk = Path(outputs["sdk-path"].strip())
    fit["compiler"] = {"path": str(compiler), "resolved": str(compiler.resolve()),
                       "sha256": sha(compiler), "resolvedSHA256": sha(compiler.resolve())}
    fit["compiler"]["version"] = command_record([str(compiler), "--version"])
    assert fit["compiler"]["version"]["exit"] == 0
    settings = sdk / "SDKSettings.plist"
    fit["sdk"] = {"path": str(sdk), "resolved": str(sdk.resolve()),
                  "version": outputs["sdk-version"].strip(),
                  "settingsSHA256": sha(settings) if settings.is_file() else None}
    fit["python"] = {"path": sys.executable, "resolved": str(Path(sys.executable).resolve()),
                     "sha256": sha(Path(sys.executable).resolve()), "version": sys.version}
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
    fit["pressureInterpretation"] = "Evaluate actual free/inactive/speculative capacity for one 1GiB component, without double-counting purgeable pages. Peer process presence/load is recorded, not an automatic exclusion."
    fit["admitted"] = (fit["disk"]["free"] >= 4 * 1024 ** 3
                       and available >= 1024 ** 3 and not prior_scope["rows"])
    write(ROOT / (args.phase + "-FIT.json"), fit)
    if not fit["admitted"]:
        print(json.dumps({"phase": args.phase, "started": False,
                          "reason": "actual incremental capacity or exact existing own scope prevents admission"}))
        return 75
    child_env = dict(os.environ)
    child_env["PYTHONDONTWRITEBYTECODE"] = "1"
    child_env["CLANG_MODULE_CACHE_PATH"] = str(ROOT / args.phase / "module-cache")
    child_env["SWIFT_MODULE_CACHE_PATH"] = str(ROOT / args.phase / "module-cache")
    child_env["TMPDIR"] = str(ROOT / (args.phase + "-tmp"))
    Path(child_env["TMPDIR"]).mkdir(exist_ok=False)
    command = ["/usr/bin/nice", "-n", "10", sys.executable, str(runner),
               "--repo", str(ROOT / "source"), "--out", str(ROOT / args.phase),
               "--source-ref", args.source_ref,
               "--swiftc", str(compiler), "--sdk", str(sdk)]
    stdout_path = ROOT / (args.phase + "-wrapper.stdout")
    stderr_path = ROOT / (args.phase + "-wrapper.stderr")
    started = time.monotonic()
    actions, timed_out, orchestration_error = [], False, None
    with stdout_path.open("xb") as stdout, stderr_path.open("xb") as stderr:
        proc = subprocess.Popen(command, cwd=ROOT, env=child_env,
                                stdout=stdout, stderr=stderr, start_new_session=True)
        leader = next((p for p in processes() if p["pid"] == proc.pid), None)
        if leader is None:
            code = proc.wait(timeout=5)
            write(ROOT / (args.phase + "-EARLY-EXIT.json"), {
                "pid": proc.pid, "exit": code, "argv": command,
                "stdoutSHA256": sha(stdout_path), "stderrSHA256": sha(stderr_path),
                "group": [p for p in processes() if p["pgid"] == proc.pid],
                "scope": "Exited before leader identity capture; no native qualification or signal.",
            })
            return 3
        assert leader["pgid"] == proc.pid
        launch = {
            "at": datetime.now(timezone.utc).isoformat(), "pid": proc.pid, "pgid": leader["pgid"],
            "leader_identity": leader, "argv": command, "cwd": str(ROOT),
            "python": fit["python"], "compiler": fit["compiler"], "sdk": fit["sdk"],
            "child_environment": {key: child_env.get(key) for key in ENV_KEYS},
            "launcherSHA256": sha(Path(__file__)), "sourceSHA256": sha(source),
            "runnerSHA256": sha(runner), "sourceRef": args.source_ref, "fitSHA256": sha(ROOT / (args.phase + "-FIT.json")),
        }
        write(ROOT / (args.phase + "-LAUNCH.json"), launch)
        try:
            code = proc.wait(timeout=240)
        except subprocess.TimeoutExpired:
            timed_out = True
            actions.append({"outer_timeout_seconds": 240})
            drain_group(proc, leader, actions)
            code = proc.poll()
        except BaseException as error:
            orchestration_error = repr(error)
            actions.append({"orchestration_error": orchestration_error})
            drain_group(proc, leader, actions)
            code = proc.poll()
    own = [p for p in processes() if p["pgid"] == leader["pgid"]]
    if own:
        own = drain_group(proc, leader, actions)
    write(ROOT / (args.phase + "-AFTER.json"), {
        "at": datetime.now(timezone.utc).isoformat(), "ownProcessGroup": own,
        "cleanup": actions, "disk": shutil.disk_usage(ROOT)._asdict(),
    })
    inputs_unchanged = (
        sha(source) == args.source_sha and sha(runner) == RUNNER_SHA
        and all(sha(ROOT / "source" / p) == v for p, v in DEPENDENCIES.items()))
    outer_exit = (124 if timed_out else 3 if own or not inputs_unchanged
                  or code is None or orchestration_error else code)
    component_path = ROOT / args.phase / "RESULT.json"
    component = json.loads(component_path.read_text()) if component_path.is_file() else {}
    qualified_completion = (not timed_out and not orchestration_error and not own
                            and inputs_unchanged and component.get("qualified") is True
                            and code == component.get("strict_wrapper_exit"))
    result = {
        "phase": args.phase, "started": True, "childExit": code, "exit": outer_exit,
        "qualifiedComponentCompletion": qualified_completion,
        "componentResultSHA256": sha(component_path) if component_path.is_file() else None,
        "seconds": time.monotonic() - started, "outerTimedOut": timed_out,
        "orchestrationError": orchestration_error,
        "stdoutSHA256": sha(stdout_path), "stderrSHA256": sha(stderr_path),
        "ownProcessGroup": own, "cleanup": actions, "inputsUnchanged": inputs_unchanged,
    }
    write(ROOT / (args.phase + "-WRAPPER.json"), result)
    print(json.dumps(result))
    return outer_exit


if __name__ == "__main__":
    raise SystemExit(main())
