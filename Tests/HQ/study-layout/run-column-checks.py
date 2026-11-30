#!/usr/bin/env python3
"""Compile unchanged production planner, execute checks, bind receipt to bytes.

This is a portable Foundation check. It does not establish native SwiftUI
layout, TextKit measurement, device performance or three-provider acceptance.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--swiftc", default="swiftc")
parser.add_argument("--receipt", type=pathlib.Path)
args = parser.parse_args()
root = pathlib.Path(__file__).resolve().parents[3]
sources = [
    root / "Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift",
    root / "Tests/HQ/study-layout/StudyColumnChecks.swift",
]
receipt = {
    "suite": "StudyColumnChecks",
    "sources": {str(path.relative_to(root)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources},
    "compiler": subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, check=True).stdout.strip(),
    "scope": "Production Foundation source; not native app or provider acceptance",
}
with tempfile.TemporaryDirectory(prefix="study-column-checks-") as directory:
    executable = pathlib.Path(directory) / "checks.exe"
    command = [args.swiftc, "-parse-as-library", *map(str, sources), "-o", str(executable)]
    compiled = subprocess.run(command, capture_output=True, text=True)
    receipt["compile_exit"] = compiled.returncode
    receipt["compile_stdout"] = compiled.stdout
    receipt["compile_stderr"] = compiled.stderr
    if compiled.returncode == 0:
        executed = subprocess.run([str(executable)], capture_output=True, text=True)
        receipt["run_exit"] = executed.returncode
        receipt["run_stdout"] = executed.stdout
        receipt["run_stderr"] = executed.stderr
    receipt["passed"] = receipt["compile_exit"] == 0 and receipt.get("run_exit") == 0
    if args.receipt:
        args.receipt.parent.mkdir(parents=True, exist_ok=True)
        args.receipt.write_text(json.dumps(receipt, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(receipt, ensure_ascii=False, sort_keys=True))
    raise SystemExit(0 if receipt["passed"] else 1)
