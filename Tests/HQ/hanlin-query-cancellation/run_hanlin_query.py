#!/usr/bin/env python3
"""Finite original-query comparison and complete-file iOS AppIntents typecheck.

The behavioral component uses exact query bytes and the original failure policy.
Storage and framework presentation declarations are explicit ports. The separate
iOS typecheck uses the complete original source and real AppIntents SDK, with
only the storage dependency declared by the same boundary. No native UI, actual
Keychain, shared preferences, provider, signing or network operation is claimed.
"""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--root", type=Path, required=True)
args = parser.parse_args()
root = args.root.resolve()
assert sys.platform == "darwin" and root.parent == Path("/Users/m1/builds")
assert root.name.startswith("otz-maya-v5-hanlin-query-7f1757a3-")
assert subprocess.check_output(["hostname"], text=True, timeout=3).strip() == "b9c3396a-d75c-4700-870e-9cb7387c97ae"
output = root / "results"
assert not output.exists()
output.mkdir()
started = time.monotonic()
deadline = started + 150
ram_cap, new_cap = 2 * 1024**3, 512 * 1024**2
inputs = root / "inputs"
manifest = json.loads((inputs / "MANIFEST.json").read_text())
oracle = json.loads((inputs / "ORACLE.json").read_text())
children, known, groups = [], {}, set()
receipt = {"scope": "EXACT_QUERY_COMPONENT_AND_REAL_IOS_APPINTENTS_TYPECHECK",
           "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
           "budget": {"RAM": ram_cap, "NEW": new_cap, "whole_seconds": 180},
           "native_runtime": "NOT_RUN", "keychain": "NOT_OPENED", "network": "NOT_USED",
           "steps": [], "samples": [], "comparisons": {}}


def source_pins():
    result = {}
    for name, expected in manifest.items():
        path = inputs / name
        raw = path.read_bytes()
        result[name] = {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}
        assert result[name] == expected, name
    return result


def rows():
    result = []
    for line in subprocess.check_output(["ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], text=True, timeout=3).splitlines():
        fields = line.split(None, 9)
        if len(fields) == 10:
            result.append({"pid": int(fields[0]), "ppid": int(fields[1]), "pgid": int(fields[2]),
                           "rss": int(fields[3]) * 1024, "birth": " ".join(fields[4:9])})
    return result


def owned(current):
    ids = {row["pid"] for row in current if known.get(row["pid"]) == row["birth"]}
    for child in children:
        if child.poll() is None:
            ids.update(row["pid"] for row in current if row["pid"] == child.pid)
    while True:
        more = {row["pid"] for row in current if row["ppid"] in ids}
        if more.issubset(ids):
            break
        ids |= more
    matching = [row for row in current if row["pid"] in ids]
    for row in matching:
        known[row["pid"]] = row["birth"]
    return matching


def observe():
    current = rows()
    matching = owned(current)
    rss = sum(row["rss"] for row in matching) + sum(row["rss"] for row in current if row["pid"] == os.getpid())
    allocated = sum(path.lstat().st_blocks * 512 for path in root.rglob("*")) + 1024**2
    memory = int(subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True, timeout=3))
    availability = subprocess.check_output(["memory_pressure", "-Q"], text=True, timeout=3)
    percentage = re.search(r"System-wide memory free percentage:\s*(\d+)%", availability)
    assert percentage, "Original Mac2 availability measurement missing"
    available = memory * int(percentage.group(1)) // 100
    disk = os.statvfs(root)
    free_disk = disk.f_bavail * disk.f_frsize
    pressure = int(subprocess.check_output(["sysctl", "-n", "kern.memorystatus_vm_pressure_level"], text=True, timeout=3))
    record = {"elapsed": time.monotonic() - started, "owned_RSS": rss, "owned_NEW": allocated,
              "available_RAM": available, "free_disk": free_disk, "pressure": pressure}
    receipt["samples"].append(record)
    assert rss <= ram_cap and allocated <= new_cap, "own finite resource forecast exceeded"
    assert available >= 3 * 1024**3 + max(0, ram_cap - rss), "remaining RAM does not cofit"
    assert free_disk >= 13 * 1024**3 + max(0, new_cap - allocated), "remaining disk does not cofit"
    assert pressure == 1, "memory pressure"


def step(name, command, expected_exit, seconds):
    observe()
    phase = {"name": name, "command": command}
    receipt["steps"].append(phase)
    phase_start = time.monotonic()
    with (output / (name + ".stdout")).open("wb") as stdout, (output / (name + ".stderr")).open("wb") as stderr:
        child = subprocess.Popen(command, cwd=root, stdout=stdout, stderr=stderr, start_new_session=True)
        children.append(child)
        groups.add(child.pid)
        phase["pid"] = child.pid
        while True:
            observe()
            assert time.monotonic() < min(deadline, phase_start + seconds), "finite phase deadline"
            try:
                code = child.wait(timeout=.2)
                break
            except subprocess.TimeoutExpired:
                pass
        phase.update(exit=code, seconds=time.monotonic() - phase_start)
        assert not owned(rows()), "owned descendants remain"
        assert code == expected_exit, name + " unexpected exit"


try:
    receipt["source_before"] = source_pins()
    receipt["toolchain"] = subprocess.check_output(["xcrun", "swiftc", "--version"], text=True, stderr=subprocess.STDOUT, timeout=5)
    cache = output / "ModuleCache"
    common = [inputs / "HanlinQueryBoundary.swift", inputs / "HanlinQueryCancellationChecks.swift", inputs / "MaktabahHanlinRequestPolicy.swift"]
    for variant in ("baseline", "candidate"):
        binary = output / (variant + "-checks")
        step(variant + "-compile", ["/usr/bin/time", "-l", "xcrun", "swiftc", "-j", "1", "-swift-version", "6",
             "-strict-concurrency=complete", "-parse-as-library", "-module-cache-path", str(cache),
             *map(str, common), str(inputs / variant / "OriginalQuery.swift"), "-o", str(binary)], 0, 45)
        step(variant + "-runtime", ["/usr/bin/time", "-l", str(binary)], 1 if variant == "baseline" else 0, 5)
        actual = json.loads((output / (variant + "-runtime.stdout")).read_text().splitlines()[0])
        assert [row["name"] for row in actual] == oracle["names"]
        failed = [row["name"] for row in actual if not row["passed"]]
        assert failed == oracle[variant + "_failures"]
        receipt["comparisons"][variant] = {"passed": len(actual) - len(failed), "failed": len(failed), "cases": actual}
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True, timeout=5).strip()
    receipt["native_sdk"] = {"path": sdk, "target": "arm64-apple-ios27.0-simulator", "storage": "EXPLICIT_DECLARATION_PORT", "framework": "REAL_APPINTENTS"}
    step("ios-appintents-typecheck", ["/usr/bin/time", "-l", "xcrun", "swiftc", "-j", "1", "-swift-version", "6",
         "-strict-concurrency=complete", "-parse-as-library", "-typecheck", "-D", "NATIVE_APPINTENTS_TYPECHECK",
         "-sdk", sdk, "-target", "arm64-apple-ios27.0-simulator", "-module-cache-path", str(output / "IOSModuleCache"),
         str(inputs / "candidate/CompleteOriginal.swift"), str(inputs / "HanlinQueryBoundary.swift"),
         str(inputs / "MaktabahHanlinRequestPolicy.swift")], 0, 50)
    receipt["status"] = "RED_GREEN_7_TO_16_AND_IOS_TYPECHECK_PASS"
except BaseException as error:
    receipt["status"] = "FAILED"
    receipt["error"] = repr(error)
finally:
    forced = []
    for child in children:
        for row in owned(rows()):
            if known.get(row["pid"]) == row["birth"]:
                try:
                    os.kill(row["pid"], signal.SIGKILL)
                    forced.append(row)
                except ProcessLookupError:
                    pass
        if child.poll() is None:
            child.kill()
            child.wait(timeout=5)
    checks = []
    for index in range(2):
        current = rows()
        matches = owned(current)
        checks.append({"owned": matches, "ambiguous_groups": [row for row in current if row["pgid"] in groups and row not in matches]})
        if index == 0:
            time.sleep(.2)
    receipt["closure"] = checks
    receipt["forced_cleanup"] = forced
    receipt["owned_identities"] = known
    receipt["owned_groups"] = sorted(groups)
    receipt["source_after"] = source_pins()
    receipt["seconds"] = time.monotonic() - started
    receipt["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    closed = all(not check["owned"] and not check["ambiguous_groups"] for check in checks)
    receipt["future_RAM"] = receipt["future_NEW"] = 0 if closed else None
    if not closed or forced or receipt["seconds"] >= 180:
        receipt["status"] = "FAILED"
    (output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"status": receipt["status"], "error": receipt.get("error"), "seconds": receipt["seconds"],
                      "comparisons": {k: {n: v[n] for n in ("passed", "failed")} for k, v in receipt["comparisons"].items()},
                      "closure": checks, "future_RAM": receipt["future_RAM"], "future_NEW": receipt["future_NEW"]}))
sys.exit(0 if receipt["status"] == "RED_GREEN_7_TO_16_AND_IOS_TYPECHECK_PASS" else 1)
