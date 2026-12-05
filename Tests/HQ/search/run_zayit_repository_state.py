#!/usr/bin/env python3
"""Focused Swift lifecycle test; no Rust build and no corpus access."""
import argparse
import datetime
import hashlib
import json
import platform
import subprocess
import sys
import time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--label", default="candidate", choices=("baseline", "candidate"))
parser.add_argument("--baseline-ref")
args = parser.parse_args()
root = Path(__file__).resolve().parents[3]
out = root / "build" / "zayit-state" / args.label
out.mkdir(parents=True, exist_ok=True)
relative = "Vendor/ZayitSearchPort/Swift/"
repository = root / relative / "ZayitSearchRepository.swift"
if args.baseline_ref:
    repository = out / "ZayitSearchRepository.swift"
    repository.write_bytes(subprocess.check_output(
        ["git", "show", args.baseline_ref + ":" + relative + "ZayitSearchRepository.swift"], cwd=root))
sources = [root / relative / "ZayitSearchModels.swift",
           root / relative / "ZayitSearchEngineBridge.swift", repository,
           root / "Tests/HQ/search/ZayitRepositoryStateAcceptance.swift"]
fixture = root / "Tests/HQ/search/ZayitRepositoryStateABI.c"
receipt = {
    "label": args.label,
    "baselineRef": args.baseline_ref,
    "startedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "host": platform.node(), "machine": platform.machine(),
    "compiler": subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip(),
    "sources": {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in [*sources, fixture]},
    "stages": []
}
def stage(name, command):
    start = time.monotonic()
    result = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = out / (name + ".log")
    log.write_bytes(result.stdout)
    receipt["stages"].append({
        "name": name, "command": command, "exitCode": result.returncode,
        "durationSeconds": round(time.monotonic() - start, 3),
        "log": str(log), "logSHA256": hashlib.sha256(result.stdout).hexdigest()
    })
    print(name, "exit", result.returncode)
    return result.returncode
object_file = out / "fixture.o"
binary = out / "acceptance"
code = stage("compile-c", ["xcrun", "--sdk", "macosx", "clang", "-std=c11", "-Wall", "-Wextra",
                          "-Werror", "-c", str(fixture), "-o", str(object_file)])
if code == 0:
    code = stage("compile-swift", [
        "xcrun", "--sdk", "macosx", "swiftc", "-swift-version", "6",
        "-strict-concurrency=complete", "-warnings-as-errors",
        *map(str, sources), str(object_file), "-o", str(binary)])
if code == 0:
    receipt["binarySHA256"] = hashlib.sha256(binary.read_bytes()).hexdigest()
    code = stage("runtime", [str(binary), str(out / "report.json")])
    if (out / "report.json").exists():
        receipt["result"] = json.loads((out / "report.json").read_text())
receipt["exitCode"] = code
(out / "receipt.json").write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n")
print(json.dumps(receipt.get("result", {}), ensure_ascii=False, sort_keys=True))
sys.exit(code)
