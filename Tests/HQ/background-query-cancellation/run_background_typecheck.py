#!/usr/bin/env python3
"""Separate complete-file iOS AppIntents typecheck using accepted runtime evidence.

The behavioral component uses exact six query bodies and original identity codecs.
Library service, catalog, preferences and presentation declarations are explicit ports. The separate
iOS typecheck uses the complete original source and real AppIntents SDK, with
only the library/catalog dependencies declared by the same boundary. No native UI, actual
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
assert root.name.startswith("otz-maya-v5-background-query-7f1757a3-")
assert subprocess.check_output(["hostname"], text=True, timeout=3).strip() == "1f624907-58ac-4503-b147-02480113b67a"
output = root / "typecheck02"
assert not output.exists()
output.mkdir()
started = time.monotonic()
deadline = started + 150
ram_cap, new_cap = 2 * 1024**3, 512 * 1024**2
inputs = root / "typecheck02-inputs"
manifest = json.loads((inputs / "MANIFEST.json").read_text())
oracle = json.loads((inputs / "ORACLE.json").read_text())
children, known, groups = [], {}, set()
receipt = {"scope": "SEPARATE_REAL_IOS_APPINTENTS_TYPECHECK_ONLY",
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
    vm = subprocess.check_output(["vm_stat"], text=True, timeout=3)
    page = int(re.search(r"page size of (\d+) bytes", vm).group(1))
    available = sum(int(re.search(r"Pages " + name + r":\s+(\d+)", vm).group(1)) for name in ("free", "inactive", "speculative")) * page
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
    domain = inputs / "domain"
    core = [domain / name for name in ("ActionJSON.swift", "ActionRequest.swift", "ActionReferences.swift", "ActionSearch.swift")]
    common = [*core, domain / "RuntimeIdentity.swift", domain / "RuntimeBackgroundModels.swift",
              inputs / "BackgroundQueryBoundary.swift", inputs / "BackgroundQueryCancellationChecks.swift"]
    capture = json.loads((inputs / "TYPECHECK-CAPTURE.json").read_text())
    prior_raw = (root / "results/RESULT.json").read_bytes()
    assert hashlib.sha256(prior_raw).hexdigest() == capture["prior_component_result_sha256"]
    prior = json.loads(prior_raw)
    assert prior["status"] == "FAILED" and prior["error"] == "AssertionError('ios-appintents-typecheck unexpected exit')"
    for variant in ("baseline", "candidate"):
        actual = prior["comparisons"][variant]["cases"]
        assert [row["name"] for row in actual] == oracle["names"]
        assert [row["name"] for row in actual if not row["passed"]] == oracle[variant + "_failures"]
    assert prior["comparisons"]["baseline"]["passed"] == 17 and prior["comparisons"]["candidate"]["passed"] == 30
    assert all(manifest[name] == pin for name, pin in prior["source_after"].items())
    receipt["prior_runtime_component"] = {"sha256": capture["prior_component_result_sha256"],
        "baseline_passed": 17, "candidate_passed": 30, "replayed": False,
        "prior_overall_status": "FAILED_IOS_TYPECHECK_MISSING_ORIGINAL_ACTION_SEARCH_CONTRACT"}
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True, timeout=5).strip()
    receipt["native_sdk"] = {"path": sdk, "target": "arm64-apple-ios27.0-simulator",
        "library_service": "EXPLICIT_DECLARATION_PORT", "framework": "REAL_APPINTENTS",
        "core_contracts": "ORIGINAL_COMPLETE_JSON_REQUEST_REFERENCE_FILES_AND_IDENTITY_CODEC"}
    modules = output / "IOSModules"
    modules.mkdir()
    ios = ["/usr/bin/time", "-l", "xcrun", "swiftc", "-j", "1", "-swift-version", "6",
           "-strict-concurrency=complete", "-parse-as-library", "-sdk", sdk,
           "-target", "arm64-apple-ios27.0-simulator", "-module-cache-path", str(output / "IOSModuleCache")]
    step("ios-original-action-contracts", [*ios, "-emit-module", "-module-name", "OtzariaActionCore",
         "-emit-module-path", str(modules / "OtzariaActionCore.swiftmodule"), *map(str, core)], 0, 45)
    step("ios-original-background-contracts", [*ios, "-I", str(modules), "-emit-module",
         "-module-name", "MaayanotBackgroundCore", "-emit-module-path", str(modules / "MaayanotBackgroundCore.swiftmodule"),
         str(domain / "CompleteIdentity.swift"), str(domain / "IOSBackgroundModels.swift")], 0, 45)
    step("ios-appintents-typecheck", [*ios, "-I", str(modules), "-typecheck",
         "-D", "NATIVE_APPINTENTS_TYPECHECK", str(inputs / "candidate/CompleteOriginal.swift"),
         str(inputs / "BackgroundQueryBoundary.swift")], 0, 50)
    receipt["status"] = "IOS_APPINTENTS_TYPECHECK_ONLY_PASS"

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
sys.exit(0 if receipt["status"] == "IOS_APPINTENTS_TYPECHECK_ONLY_PASS" else 1)

