#!/usr/bin/env python3
"""Finite original SourceAnchor + snapshot Swift component check; no app/SDK UI."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def run(command, timeout, log, records):
    started = time.monotonic()
    with log.open("w") as output:
        process = subprocess.Popen(command, stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
        expired = False
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            expired = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                code = process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                code = process.wait(timeout=2)
    records.append({"command": command, "pid": process.pid, "exit": code, "timeout": expired,
                    "seconds": round(time.monotonic() - started, 3), "log": str(log), "sha256": sha(log)})
    return code, expired

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--swiftc", required=True, type=Path)
    parser.add_argument("--sdk", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if not args.swiftc.is_absolute() or not os.access(args.swiftc, os.X_OK) or not args.sdk.is_dir():
        parser.error("Use the existing approved compiler and SDK; no installation is performed")
    pins = json.loads((ROOT / "acceptance" / "PINS.json").read_text())
    for relative, expected in pins["sha256"].items():
        if sha(ROOT / relative) != expected:
            raise RuntimeError("Input differs: " + relative)
    args.out.mkdir(parents=True, exist_ok=False)
    records = []
    result = {"scope": "pure original SourceAnchor and local DTO/selection validation",
        "result": "INCOMPLETE", "original_source": pins["original_source"],
        "input_sha256": pins["sha256"], "language_mode": "Swift 5", "commands": records,
        "app_build": "NOT_RUN", "native": "NOT_RUN", "physical": "NOT_RUN", "testflight": "NOT_RUN",
        "live_capture": "NOT_IMPLEMENTED", "wire_framing": "PENDING_OWNER_ACK",
        "started_utc": datetime.datetime.now(datetime.timezone.utc).isoformat()}
    try:
        binary = args.out / "snapshot-fixture"
        sources = [str(ROOT / relative) for relative in pins["compile_inputs"]]
        command = [str(args.swiftc), "-swift-version", "5", "-parse-as-library", "-j", "1",
                   "-module-cache-path", str(args.out / "module-cache"), *sources,
                   "-o", str(binary), "-sdk", str(args.sdk)]
        code, expired = run(command, 45, args.out / "compile.log", records)
        if code or expired:
            raise RuntimeError("Snapshot component compilation failed; preserve original log")
        code, expired = run([str(binary)], 10, args.out / "run.log", records)
        lines = (args.out / "run.log").read_text().splitlines()
        if code or expired or "SUMMARY passed=36 failed=0" not in lines or sum(s.startswith("PASS ") for s in lines) != 36:
            raise RuntimeError("Snapshot component checks did not pass all 36 cases")
        if not all(sha(ROOT / p) == h for p, h in pins["sha256"].items()):
            raise RuntimeError("Input changed during check")
        result["result"] = "COMPONENT_PASS"
    finally:
        result["completed_utc"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (args.out / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps(result, ensure_ascii=False))

if __name__ == "__main__":
    main()
