#!/usr/bin/env python3
"""One finite Swift publication-capture component; no app, install or simulator."""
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
        parser.error("Existing approved compiler and SDK required; no installation")
    pins = json.loads((ROOT / "capture-acceptance/PINS.json").read_text())
    for relative, expected in pins["sha256"].items():
        if sha(ROOT / relative) != expected:
            raise RuntimeError("Input differs: " + relative)
    capture = (ROOT / "Source/Otzaria/Reading/OtzariaReaderStudyCapture.swift").read_bytes()
    extracted = (ROOT / "capture-acceptance/generated/OriginalCaptureBody.swift").read_bytes()
    if capture != b"#if os(iOS) && !MAKTABAH_EXTENSION\n" + extracted + b"#endif\n":
        raise RuntimeError("Capture body differs beyond outer platform guard")
    args.out.mkdir(parents=True, exist_ok=False)
    records = []
    result = {"scope": "original capture control flow + original load lifetime/renderer; explicit backend/corpus/Reader-shell ports",
        "result": "INCOMPLETE", "source_capture_sha256": sha(ROOT / "Source/Otzaria/Reading/OtzariaReaderStudyCapture.swift"),
        "input_sha256": pins["sha256"], "language_mode": "Swift 5", "commands": records,
        "app_typecheck": "NOT_RUN", "app_build": "NOT_RUN", "managed_corpus_acceptance": "NOT_RUN",
        "native": "NOT_RUN", "physical": "NOT_RUN", "testflight": "NOT_RUN",
        "started_utc": datetime.datetime.now(datetime.timezone.utc).isoformat()}
    try:
        binary = args.out / "capture-fixture"
        sources = [str(ROOT / relative) for relative in pins["compile_inputs"]]
        command = [str(args.swiftc), "-swift-version", "5", "-parse-as-library", "-j", "1",
                   "-module-name", "OtzariaPublicationCaptureFixture", "-module-cache-path", str(args.out / "module-cache"),
                   *sources, "-o", str(binary), "-sdk", str(args.sdk)]
        code, expired = run(command, 45, args.out / "compile.log", records)
        if code or expired:
            raise RuntimeError("Capture component compilation failed; keep original diagnostics")
        code, expired = run([str(binary)], 10, args.out / "run.log", records)
        lines = (args.out / "run.log").read_text().splitlines()
        if code or expired or "SUMMARY passed=25 failed=0" not in lines or sum(s.startswith("PASS ") for s in lines) != 25:
            raise RuntimeError("Capture component did not pass all 25 cases")
        if not all(sha(ROOT / relative) == expected for relative, expected in pins["sha256"].items()):
            raise RuntimeError("Inputs changed during the component")
        result["result"] = "COMPONENT_PASS"
    finally:
        result["completed_utc"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (args.out / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps(result, ensure_ascii=False))

if __name__ == "__main__":
    main()
