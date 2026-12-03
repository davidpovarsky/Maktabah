#!/usr/bin/env python3
"""Focused actual-source SQLite lifetime controls. No package resolve/native run."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import resource
import signal
import subprocess
import sys
import time

BASE = "f14bc210f2dd72b86f9714e74f8f3f9913cd1027"
BASE_CONNECTION = "cd813cd219f84f3a6cabbb926cb9217197ef5c20b1bda28a36aa2df486395823"
COMPILER = Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc")
SOURCES = (
    "Source/Otzaria/Core/OtzariaSQLiteConnection.swift",
    "Source/Otzaria/Core/OtzariaSQLiteError.swift",
    "Source/Otzaria/Core/OtzariaSQLiteStatement.swift",
    "Tests/HQ/sqlite/OtzariaSQLiteLifetimeAcceptance.swift",
)
CASES = ("same-queue-deinit", "off-queue-deinit",
         "held-read-lifetime", "explicit-close-serialization")

def stamp():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def identity(path):
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}

def save(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")

def limits():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))

def process(command, output, prefix, timeout):
    start = stamp()
    monotonic = time.monotonic()
    with (output / (prefix + ".stdout")).open("xb") as stdout, \
         (output / (prefix + ".stderr")).open("xb") as stderr:
        child = subprocess.Popen(command, stdout=stdout, stderr=stderr,
                                 start_new_session=True, preexec_fn=limits)
        timed_out = False
        try:
            returncode = child.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            # Only this exact owned child process group, after its finite bound.
            os.killpg(child.pid, signal.SIGTERM)
            try:
                returncode = child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL)
                returncode = child.wait(timeout=3)
    return {
        "command": command, "pid": child.pid, "started_at": start,
        "ended_at": stamp(), "wall_seconds": time.monotonic() - monotonic,
        "returncode": returncode, "terminating_signal": -returncode if returncode < 0 else None,
        "timed_out": timed_out,
        "stdout": {"path": prefix + ".stdout", **identity(output / (prefix + ".stdout"))},
        "stderr": {"path": prefix + ".stderr", **identity(output / (prefix + ".stderr"))},
    }

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("baseline", "candidate"), required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    output = args.output.resolve()
    allowed = root / "build/sqlite-lifetime-fix-20261202"
    if not output.is_relative_to(allowed) or output == allowed or output.exists():
        raise RuntimeError("Output must be a new owned attempt directory; no overwrite")
    if subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip() != BASE:
        raise RuntimeError("The reviewed original base changed")
    output.mkdir(parents=True)
    result = {"scope": "Linux actual original SQLite source; no App/native/QA stress",
              "base": BASE, "mode": args.mode, "started_at": stamp(),
              "producer_qa_stress_replayed": False, "cases": []}
    try:
        inputs = {rel: identity(root / rel) for rel in SOURCES}
        inputs["Tests/HQ/sqlite/run_otzaria_lifetime.py"] = identity(Path(__file__))
        result["inputs"] = inputs
        for rel in SOURCES:
            destination = output / "inputs" / rel
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes((root / rel).read_bytes())
        if args.mode == "baseline" and inputs[SOURCES[0]]["sha256"] != BASE_CONNECTION:
            raise RuntimeError("Baseline must be the exact failing original connection bytes")
        if args.mode == "candidate" and inputs[SOURCES[0]]["sha256"] == BASE_CONNECTION:
            raise RuntimeError("Candidate must include the reviewed source correction")
        sqlite_header = Path("/usr/include/sqlite3.h")
        module = output / "SQLite3/module.modulemap"
        module.parent.mkdir()
        module.write_text('module SQLite3 [system] {\n  header "/usr/include/sqlite3.h"\n'
                          '  link "sqlite3"\n  export *\n}\n')
        result["system_sqlite_header"] = {"path": str(sqlite_header), **identity(sqlite_header)}
        result["modulemap"] = identity(module)
        result["compiler"] = {
            "path": str(COMPILER), "resolved_path": str(COMPILER.resolve()),
            "version": subprocess.check_output([str(COMPILER), "--version"], text=True),
        }
        binary = output / "sqlite-lifetime"
        command = [str(COMPILER), "-swift-version", "6", "-O", "-g", "-parse-as-library",
                   "-module-name", "OtzariaSQLiteLifetime", "-module-cache-path", str(output / "ModuleCache"),
                   "-I", str(module.parent), *[str(root / rel) for rel in SOURCES],
                   "-o", str(binary), "-lsqlite3"]
        result["compile"] = process(command, output, "compile", 90)
        if result["compile"]["returncode"] != 0:
            raise RuntimeError("Focused original-source compilation failed")
        result["binary"] = identity(binary)
        selected = CASES[:1] if args.mode == "baseline" else CASES
        for name in selected:
            item = process([str(binary), name, str(output / (name + ".sqlite"))],
                           output, name, 15)
            item["case"] = name
            result["cases"].append(item)
        after = {rel: identity(root / rel) for rel in inputs}
        result["inputs_after"] = after
        if after != inputs:
            raise RuntimeError("Actual control/source input drift")
        if args.mode == "baseline":
            first = result["cases"][0]
            result["status"] = ("REPRODUCED_SIGILL" if first["returncode"] == -signal.SIGILL
                                and not first["timed_out"] else "BASELINE_NOT_REPRODUCED")
            success = result["status"] == "REPRODUCED_SIGILL"
        else:
            success = all(row["returncode"] == 0 and not row["timed_out"] for row in result["cases"])
            result["status"] = "PASS" if success else "FAIL"
        result["ended_at"] = stamp()
        save(output / "RESULT.json", result)
        print(json.dumps({"result": str(output / "RESULT.json"), **identity(output / "RESULT.json"),
                          "status": result["status"], "cases": len(result["cases"])}))
        return 0 if success else 1
    except Exception as exc:
        result["status"] = "FAIL"
        result["error"] = type(exc).__name__ + ": " + str(exc)
        result["ended_at"] = stamp()
        save(output / "RESULT.json", result)
        print(json.dumps({"result": str(output / "RESULT.json"), **identity(output / "RESULT.json"),
                          "status": result["status"], "error": result["error"]}))
        return 1

if __name__ == "__main__":
    sys.exit(main())
