#!/usr/bin/env python3
"""Compile the complete production Coordinator and exercise plain-file retention.

This is a Foundation component test, not native MiniApps/editor/UI acceptance.
The caller supplies an isolated, unused output directory. No shared cache, user
Documents directory, simulator, signing asset or producer package is modified.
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
parser.add_argument("--source-root", required=True, type=Path)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args()
assert sys.platform == "darwin"
root = args.source_root.resolve()
output = args.output.resolve()
assert output.is_relative_to(root) and not output.exists()
output.mkdir(parents=True)
started = time.monotonic()
deadline = started + 150
ram_cap, new_cap = 2 * 1024**3, 512 * 1024**2
sources = ["Source/ChavrusaText/MiniApps/OtzariaMiniAppsCoordinator.swift",
           "Tests/HQ/miniapps/OtzariaMiniAppsAttachmentRetentionChecks.swift"]
receipt = {"scope": "COMPLETE_PRODUCTION_RETENTION_HELPER_FOUNDATION_COMPONENT",
           "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
           "budget": {"RAM": ram_cap, "NEW": new_cap, "whole_seconds": 180},
           "app_ui": "NOT_RUN", "native_editor": "NOT_RUN", "steps": [], "samples": []}
children, known, groups = [], {}, set()


def pins():
    return {name: {"sha256": hashlib.sha256((root / name).read_bytes()).hexdigest(),
                   "bytes": (root / name).stat().st_size} for name in sources}


def rows():
    result = []
    for line in subprocess.check_output(["ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="],
                                        text=True, timeout=3).splitlines():
        fields = line.split(None, 9)
        if len(fields) == 10:
            result.append({"pid": int(fields[0]), "ppid": int(fields[1]), "pgid": int(fields[2]),
                           "rss": int(fields[3]) * 1024, "birth": " ".join(fields[4:9])})
    return result


def owned(current):
    ids = {row["pid"] for row in current if known.get(row["pid"]) == row["birth"]}
    live_groups = {row["pgid"] for row in current if row["pid"] in ids}
    for child in children:
        if child.returncode is None:
            try:
                if os.getpgid(child.pid) == child.pid:
                    live_groups.add(child.pid)
                    ids.add(child.pid)
            except ProcessLookupError:
                pass
    ids |= {row["pid"] for row in current if row["pgid"] in live_groups and row["pgid"] in groups}
    while True:
        more = {row["pid"] for row in current if row["ppid"] in ids}
        if more.issubset(ids):
            break
        ids |= more
    matching = [row for row in current if row["pid"] in ids]
    for row in matching:
        known[row["pid"]] = row["birth"]
    return matching


def allocation():
    return sum(path.lstat().st_blocks * 512 for path in root.rglob("*")) + 1024 * 1024


def observe():
    current = rows()
    processes = owned(current)
    rss = sum(row["rss"] for row in processes) + sum(row["rss"] for row in current if row["pid"] == os.getpid())
    vm = subprocess.check_output(["vm_stat"], text=True, timeout=3)
    page = int(re.search(r"page size of (\d+) bytes", vm).group(1))
    available = sum(int(re.search(r"Pages " + name + r":\s+(\d+)", vm).group(1))
                    for name in ("free", "inactive", "speculative")) * page
    disk = os.statvfs(root)
    free_disk = disk.f_bavail * disk.f_frsize
    pressure = int(subprocess.check_output(["sysctl", "-n", "kern.memorystatus_vm_pressure_level"], text=True, timeout=3))
    sample = {"at_seconds": time.monotonic() - started, "owned_RSS": rss,
              "owned_NEW": allocation(), "available_RAM": available, "free_disk": free_disk,
              "pressure": pressure}
    receipt["samples"].append(sample)
    assert rss <= ram_cap and sample["owned_NEW"] <= new_cap, "own finite forecast exceeded"
    assert available >= 3 * 1024**3 + max(0, ram_cap - rss), "remaining RAM reserve"
    assert free_disk >= 13 * 1024**3 + max(0, new_cap - sample["owned_NEW"]), "remaining disk reserve"
    assert pressure == 1, "memory pressure"
    return processes


def step(name, command, seconds):
    observe()
    phase = {"name": name, "command": command}
    receipt["steps"].append(phase)
    phase_start = time.monotonic()
    phase_deadline = min(deadline, phase_start + seconds)
    with (output / (name + ".stdout")).open("wb") as stdout, (output / (name + ".stderr")).open("wb") as stderr:
        child = subprocess.Popen(command, cwd=root, stdout=stdout, stderr=stderr, start_new_session=True)
        children.append(child)
        groups.add(child.pid)
        phase["pid"] = child.pid
        observe()
        while True:
            assert time.monotonic() < phase_deadline, "finite phase deadline"
            try:
                code = child.wait(timeout=min(.2, max(.001, phase_deadline - time.monotonic())))
                break
            except subprocess.TimeoutExpired:
                observe()
        phase.update(exit=code, seconds=time.monotonic() - phase_start)
        current = rows()
        assert not owned(current) and not any(row["pgid"] in groups for row in current), "owned descendants remained after phase"
        assert code == 0, name + " failed"


try:
    receipt["source_before"] = pins()
    receipt["toolchain"] = subprocess.check_output(["xcrun", "swiftc", "--version"], text=True, stderr=subprocess.STDOUT, timeout=5)
    cache = output / "ModuleCache"
    binary = output / "retention-checks"
    step("compile", ["/usr/bin/time", "-l", "xcrun", "swiftc", "-j", "1", "-swift-version", "6",
                     "-strict-concurrency=complete", "-parse-as-library", "-module-cache-path", str(cache),
                     *[str(root / source) for source in sources], "-o", str(binary)], 100)
    step("runtime", ["/usr/bin/time", "-l", str(binary), str(output / "fixtures")], 30)
    text = (output / "runtime.stdout").read_text()
    assert sum(line.startswith("PASS ") for line in text.splitlines()) == 9 and "RESULT 9 PASS / 0 FAIL" in text
    receipt["status"] = "PASS_RETENTION_COMPONENT_9"
except BaseException as error:
    receipt["status"] = "FAILED"
    receipt["error"] = repr(error)
finally:
    forced = []
    for child in children:
        survivors = owned(rows())
        if child.returncode is None or survivors:
            # Only this controller's freshly-created sessions and positively
            # observed descendants are eligible for cleanup.
            for row in survivors:
                if known.get(row["pid"]) == row["birth"]:
                    try:
                        os.kill(row["pid"], signal.SIGKILL)
                        forced.append(row)
                    except ProcessLookupError:
                        pass
            if child.returncode is None:
                child.kill()
                child.wait(timeout=5)
    closure = []
    for index in range(2):
        current = rows()
        matched = owned(current)
        closure.append({"owned": matched,
                        "ambiguous_groups": [row for row in current if row["pgid"] in groups and row not in matched]})
        if index == 0:
            time.sleep(.2)
    receipt["closure"] = closure
    receipt["forced_cleanup"] = forced
    receipt["source_after"] = pins()
    receipt["owned_NEW_final"] = allocation()
    receipt["seconds"] = time.monotonic() - started
    receipt["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    returned = all(not observation["owned"] and not observation["ambiguous_groups"] for observation in closure)
    if not returned or forced or receipt.get("source_before") != receipt["source_after"] or receipt["seconds"] >= 180 or receipt["owned_NEW_final"] > new_cap:
        receipt["status"] = "FAILED"
    receipt["future_RAM"] = receipt["future_NEW"] = 0 if returned else None
    (output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt))
sys.exit(0 if receipt["status"] == "PASS_RETENTION_COMPONENT_9" else 1)
