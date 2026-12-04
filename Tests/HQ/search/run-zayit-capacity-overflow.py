#!/usr/bin/env python3
"""Exercise the complete original Zayit capacity helper in isolated processes.

Each child has core dumps disabled. Inputs are integers only: there are no real
archives, downloads, corpus accesses, or large allocations. The existing Int64
contract saturates at max; it cannot distinguish hypothetical available==max
from a mathematical requirement exceeding max, and this test makes no such claim.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import resource
import shutil
import subprocess
import time

MAXIMUM = 2**63 - 1
RESERVE = 1_073_741_824
SOURCES = ["Source/ZayitSearch/ZayitInstallCapacityPolicy.swift",
           "Tests/HQ/search/ZayitCapacityOverflowTests.swift"]


def disable_core_dumps():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path)
    args = parser.parse_args()
    if args.swiftc:
        compiler = [str(args.swiftc)]
    elif platform.system() == "Darwin":
        compiler = ["xcrun", "swiftc"]
    elif shutil.which("swiftc"):
        compiler = [shutil.which("swiftc")]
    else:
        parser.error("Pass the installed Swift compiler with --swiftc.")
    args.output.mkdir(parents=True, exist_ok=False)
    inputs = {}
    for relative in SOURCES:
        data = (args.source_root / relative).read_bytes()
        inputs[relative] = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    version = subprocess.run(compiler + ["--version"], check=True, capture_output=True,
                             text=True, timeout=10).stdout
    binary = args.output / "ZayitCapacityChecks"
    command = compiler + ["-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
                          "-module-cache-path", str(args.output / "cache"),
                          *[str(args.source_root / relative) for relative in SOURCES], "-o", str(binary)]
    start = time.monotonic()
    build = subprocess.run(command, capture_output=True, text=True, timeout=30)
    result = {"at": datetime.datetime.now(datetime.timezone.utc).isoformat(), "compiler": version,
              "inputs": inputs, "command": command, "compileExit": build.returncode,
              "compileSeconds": time.monotonic() - start,
              "compilerStdout": build.stdout, "compilerStderr": build.stderr,
              "contractLimit": "Int64.max sentinel follows original Otzaria policy; equal-max availability is not distinguished from overflow."}
    if build.returncode != 0:
        (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
        print(json.dumps(result))
        return build.returncode

    # Independent mathematical requirements use Python's unbounded integers.
    # Explicit expected values protect the original streaming/resume contract.
    cases = [
        ("empty-parts", 0, [], 0, RESERVE),
        ("ordinary-streaming", 4096, [1024, 2048, 512], 0, RESERVE + 6144),
        ("largest-part-not-total", 4096, [2048, 2048, 2048], 0, RESERVE + 6144),
        ("partial-resume", 4096, [1024, 2048], 512, RESERVE + 5632),
        ("complete-largest-part", 4096, [1024, 2048], 2048, RESERVE + 4096),
        ("oversized-partial", 4096, [1024, 2048], 4096, RESERVE + 4096),
        ("negative-partial-retains-clamp", 4096, [1024, 2048], -100, RESERVE + 6144),
        ("no-parts-with-partial", 4096, [], 2048, RESERVE + 4096),
        ("exact-representable-maximum", MAXIMUM - RESERVE - 1024, [1024], 0, MAXIMUM),
        ("one-below-maximum", MAXIMUM - RESERVE - 1025, [1024], 0, MAXIMUM - 1),
        ("overflow-in-reserve-addition", MAXIMUM - RESERVE + 1, [], 0, MAXIMUM),
        ("overflow-in-first-addition", MAXIMUM, [1], 0, MAXIMUM),
        ("maximum-compressed-part", 0, [MAXIMUM], 0, MAXIMUM),
        ("maximum-part-already-cached", 4096, [MAXIMUM], MAXIMUM, RESERVE + 4096),
        ("maximum-extracted-and-part", MAXIMUM, [MAXIMUM], 0, MAXIMUM),
    ]
    rows = []
    for name, extracted, parts, partial, expected in cases:
        largest = max(parts, default=0)
        mathematical = extracted + max(0, largest - max(0, partial)) + RESERVE
        assert expected == min(MAXIMUM, mathematical), name
        start = time.monotonic()
        run = subprocess.run([str(binary), str(extracted), str(partial), ",".join(map(str, parts))],
                             capture_output=True, text=True, timeout=5,
                             preexec_fn=disable_core_dumps, start_new_session=True)
        actual = int(run.stdout.strip()) if run.returncode == 0 else None
        passed = run.returncode == 0 and actual == expected
        overflow = mathematical > MAXIMUM
        if overflow and actual is not None:
            passed = passed and all(available < actual for available in (0, RESERVE, MAXIMUM - 1))
        (args.output / (name + ".stderr")).write_text(run.stderr)
        rows.append({"name": name, "extracted": extracted, "parts": parts, "partial": partial,
                     "mathematicalRequirement": str(mathematical), "expected": expected,
                     "actual": actual, "overflow": overflow, "returncode": run.returncode,
                     "seconds": time.monotonic() - start, "passed": passed,
                     "stderrBytes": len(run.stderr.encode()),
                     "stderrSHA256": hashlib.sha256(run.stderr.encode()).hexdigest()})
    result.update(binarySHA256=hashlib.sha256(binary.read_bytes()).hexdigest(), cases=rows,
                  passed=sum(row["passed"] for row in rows), failed=sum(not row["passed"] for row in rows),
                  coreDumpLimit=0, diskDataAllocated=0)
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({key: value for key, value in result.items() if key not in ("inputs", "command", "cases")} | {
        "failures": [{key: value for key, value in row.items() if key != "parts"}
                     for row in rows if not row["passed"]]
    }))
    return 1 if result["failed"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
