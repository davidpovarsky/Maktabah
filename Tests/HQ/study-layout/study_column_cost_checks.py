#!/usr/bin/env python3
"""Exact original Study column planner baseline/candidate proof.

Controlled Foundation inputs are not rendered/native-viewport/full-v40 evidence.
The original partition assertions and exhaustive-cut oracle stay unchanged.
"""
import argparse
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import statistics
import struct
import subprocess
import time
import traceback

PRODUCT = "Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift"
ORIGINAL = "Tests/HQ/study-layout/StudyColumnChecks.swift"
FIXTURE = "Tests/HQ/study-layout/StudyColumnCostChecks.swift"
DRIVER = "Tests/HQ/study-layout/study_column_cost_checks.py"
HISTORICAL = "Tests/HQ/study-layout/column-checks-receipt.json"
FRAMES = "Tests/HQ/study-layout/native-columns-component-receipt.json"
BASE_SHA = "7e9909992589ce51a06dc3937a110fb9235f3a84"
BASE_PRODUCT = "dd13870ae4fa1ef4e64db2a509878948b3fc6e582eb940a4b148cf7f58317eb8"
ORIGINAL_SHA = "c710b39654e29d4d376f2c0e71de693a9a7fbf118237fc6c672c940d1b35621e"
FRAMES_SHA = "49ea49876640a9bdc9f7a1129a7f4ba50720f3a9930ac1673d3e2d91f27b37ab"
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
TARGET = "arm64-apple-macosx15.0"
FLAGS = ["-swift-version", "6", "-strict-concurrency=complete",
         "-O", "-parse-as-library", "-target", TARGET]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def atomic_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

def git(root, *args):
    result = subprocess.run(["git", *args], cwd=root, capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(result.stderr.decode()[-1500:])
    return result.stdout

def bits(value):
    return struct.pack(">d", value).hex()

def inputs_from_original_frames(frames):
    cases = []
    def add(name, cohort, heights, columns, spacing, exhaustive=False, nonempty=True, samples=1):
        cases.append({"id": name, "cohort": cohort, "heights": [bits(v) for v in heights],
                      "spacing": bits(spacing), "columns": columns, "exhaustive": exhaustive,
                      "nonempty": nonempty, "samples": samples})
    # Exhaustive finite dyadic inputs keep exact arithmetic in the independent oracle.
    for n in range(7):
        for index, heights in enumerate(itertools.product([0.0, 0.25, 1.5, 37.75], repeat=n)):
            columns = range(1, min(3, n) + 1) if n else [-3, 0, 1, 2, 3, 9]
            for k in columns:
                for gap in [0.0, 0.5, 20.0]:
                    add(f"exhaustive/{n}/{index}/{k}/{bits(gap)}", "exhaustive-dyadic",
                        heights, k, gap, exhaustive=True)
    # Replay only the recorded height inputs in Foundation. No UIKit/frame test is rerun.
    for index, frame in enumerate(frames["native_frame_observations"]):
        observed = frame["observation"]
        add(f"retained-frame-heights/{index}", "retained-native-height-input",
            [float(s["height"]) for s in observed["measuredSubviews"]],
            observed["columns"], 20.0, exhaustive=True)

    extreme = [
        [0.0, -0.0, 0.0, 0.0], [44.0] * 6,
        [math.inf, 1.0, 2.0], [0.0, math.inf, 1.0],
        [-math.inf, -1.0, 0.0], [math.nan, 1.0, 2.0],
        [1.0, math.nan, 2.0], [1.0, 2.0, math.nan],
        [float.fromhex("0x1.fffffffffffffp+1023")] * 2 + [1.0, 0.0],
        [2.0**53, 1.0, 1.0, 1.0, 0.0],
        [2.0**53, 0.0, 2.0**-30, 1.0, 2.0**53],
        [float.fromhex("0x0.0000000000001p-1022"), 2.0**-1022, 2.0**-53, 0.0],
        [2.0**500, 2.0**-500, 2.0**-50, 0.0, 1.0],
        [3.0, -12.5, 0.0, 0.25, 44.0, 1.0],
    ]
    for index, heights in enumerate(extreme):
        for k in sorted(set([-5, 0, 1, 2, 3, len(heights), len(heights) + 7])):
            for gap in [0.0, -1.0, 0.25, 20.0, math.inf, math.nan,
                        float.fromhex("0x1.fffffffffffffp+1023")]:
                add(f"extreme/{index}/{k}/{bits(gap)}", "exact-floating-extreme",
                    heights, k, gap, nonempty=False)
    # Explicit fixed integer generator; no host random-module behavior.
    state = 0x5C7D2A1149
    exponents = [-1000, -500, -53, -1, 0, 1, 53, 500, 1000]
    for index in range(192):
        n = 3 + index % 30
        heights = []
        for offset in range(n):
            state = (state * 6364136223846793005 + 1442695040888963407) & ((1 << 64) - 1)
            value = math.ldexp(1.0 + (state & 15) / 16.0, exponents[(state >> 8) % len(exponents)])
            if (state >> 16) % 9 == 0:
                value = 0.0
            if (state >> 24) % 11 == 0:
                value = -value
            heights.append(value)
        for k in sorted(set([1, 2, 3, n, n + 4])):
            for gap in [0.0, 0.5]:
                add(f"fractional-stress/{index}/{k}/{bits(gap)}", "exact-floating-stress",
                    heights, k, gap, nonempty=False)
    # Sizes name fragment counts only. These are deliberately controlled vectors.
    for n in [100, 500, 2006, 4096]:
        for kind in ["original-long-pattern", "fractional-pattern", "equal-44"]:
            if kind == "original-long-pattern":
                heights = [[19.0, 200.0, 51.0, 7.0][i % 4] for i in range(n)]
            elif kind == "fractional-pattern":
                heights = [float((i * 17 + i * i * 3) % 101) * 0.25 for i in range(n)]
            else:
                heights = [44.0] * n
            for k in [1, 2, 3]:
                add(f"benchmark/{kind}/{n}/{k}", "controlled-component-benchmark",
                    heights, k, 20.0, samples=3)
    assert len({c["id"] for c in cases}) == len(cases)
    return {"schema": 1, "cases": cases}

def prepare(args):
    root = args.source_root.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    records = {}
    names = {
        PRODUCT: "LibraryStudyColumnPlan.swift",
        ORIGINAL: "StudyColumnChecks.original.swift",
        FIXTURE: "StudyColumnCostChecks.swift",
        DRIVER: "study_column_cost_checks.py",
        HISTORICAL: "historical-1447.json",
        FRAMES: "original-native-frames.json",
    }
    for path, name in names.items():
        data = git(root, "show", args.source_sha + ":" + path)
        (out / name).write_bytes(data)
        records[path] = {"bytes": len(data), "sha256": sha(data),
                         "gitBlob": git(root, "rev-parse", args.source_sha + ":" + path).decode().strip(),
                         "local": name}
    assert records[ORIGINAL]["sha256"] == ORIGINAL_SHA
    assert records[FRAMES]["sha256"] == FRAMES_SHA
    original = (out / names[ORIGINAL]).read_text()
    marker = "@main\nstruct StudyColumnChecks {"
    assert original.count(marker) == 1
    adapted = original.replace(marker, "@MainActor\nstruct StudyColumnChecks {", 1)
    (out / "OriginalPartitionControls.swift").write_text(adapted)
    assert adapted.replace("@MainActor\nstruct StudyColumnChecks {", marker, 1) == original
    if args.reuse_inputs:
        previous = args.reuse_inputs.resolve()
        manifest = json.loads((previous / "PREPARATION.json").read_bytes())
        for path in [ORIGINAL, FIXTURE, DRIVER, HISTORICAL, FRAMES]:
            assert records[path]["sha256"] == manifest["sources"][path]["sha256"], path
        data = (previous / "INPUTS.json").read_bytes()
        assert sha(data) == manifest["inputs"]["sha256"]
        (out / "INPUTS.json").write_bytes(data)
        reused = {"path": str(previous), "preparationSHA256": sha((previous / "PREPARATION.json").read_bytes())}
    else:
        data = json.dumps(inputs_from_original_frames(json.loads((out / names[FRAMES]).read_bytes())),
                          sort_keys=True, separators=(",", ":"), allow_nan=False).encode()
        (out / "INPUTS.json").write_bytes(data)
        reused = None
    inputs = json.loads(data)
    report = {
        "schema": 1, "status": "PREPARED_EXACT_SOURCE_ONLY", "source": args.source_sha,
        "sources": records, "inputs": {"bytes": len(data), "sha256": sha(data),
            "vectors": len(inputs["cases"]),
            "cohorts": {c: sum(x["cohort"] == c for x in inputs["cases"]) for c in sorted({x["cohort"] for x in inputs["cases"]})}},
        "fixtureBoundary": {"originalEntryPoint": marker, "replacementEntryPoint": "@MainActor\nstruct StudyColumnChecks {",
            "originalAssertionsUnchanged": True, "onlyOriginalMethodExecuted": "partitions",
            "adaptedSHA256": sha(adapted.encode())},
        "reusedInputs": reused,
        "scope": "Exact Foundation component; recorded native height inputs only; no live native viewport/provider/app claim",
    }
    atomic_json(out / "PREPARATION.json", report)
    print(json.dumps(report))

def run(args):
    packet = args.packet.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    manifest_bytes = (packet / "PREPARATION.json").read_bytes()
    manifest = json.loads(manifest_bytes)
    for record in manifest["sources"].values():
        data = (packet / record["local"]).read_bytes()
        assert len(data) == record["bytes"] and sha(data) == record["sha256"]
    assert sha((packet / "OriginalPartitionControls.swift").read_bytes()) == manifest["fixtureBoundary"]["adaptedSHA256"]
    assert sha((packet / "INPUTS.json").read_bytes()) == manifest["inputs"]["sha256"]
    if args.phase == "baseline":
        assert manifest["sources"][PRODUCT]["sha256"] == BASE_PRODUCT
        assert not args.baseline
    else:
        assert args.baseline
    env = dict(os.environ)
    env["DEVELOPER_DIR"] = DEVELOPER
    env.pop("SDKROOT", None)
    env.pop("SDK_DIR", None)
    env["TMPDIR"] = str(out / "tmp") + "/"
    (out / "tmp").mkdir()
    env["CLANG_MODULE_CACHE_PATH"] = str(out / "module-cache")
    def command(name, argv, timeout=120):
        start = time.monotonic()
        p = subprocess.run(argv, env=env, cwd=packet, capture_output=True, timeout=timeout)
        (out / (name + ".stdout")).write_bytes(p.stdout)
        (out / (name + ".stderr")).write_bytes(p.stderr)
        record = {"name": name, "argv": argv, "exitCode": p.returncode, "seconds": time.monotonic() - start}
        with (out / "COMMANDS.jsonl").open("a") as f:
            f.write(json.dumps(record) + "\n")
        return p, record
    result = {
        "schema": 1, "phase": args.phase, "source": manifest["source"],
        "preparationSHA256": sha(manifest_bytes), "inputs": manifest["inputs"], "sources": manifest["sources"],
        "status": "NOT_RUN", "scope": manifest["scope"], "flags": FLAGS, "target": TARGET,
    }
    try:
        xcode, _ = command("xcode", ["/usr/bin/xcodebuild", "-version"], 20)
        swift, _ = command("swift", ["/usr/bin/xcrun", "swiftc", "--version"], 20)
        sdk, _ = command("sdk", ["/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path"], 20)
        assert xcode.returncode == swift.returncode == sdk.returncode == 0
        assert xcode.stdout.decode().strip() == "Xcode 27.2\nBuild version 27B52"
        assert "swiftlang-6.4.2.1.9" in swift.stdout.decode()
        sdk_path = sdk.stdout.decode().strip()
        assert sdk_path.startswith(DEVELOPER + "/Platforms/MacOSX.platform/") and sdk_path.endswith("MacOSX27.2.sdk")
        env["SDKROOT"] = sdk_path
        result["toolchain"] = {"developerDir": DEVELOPER, "xcode": xcode.stdout.decode().strip(),
                               "swift": swift.stdout.decode().strip(), "sdk": sdk_path}
        binary = out / "StudyColumnCostChecks"
        sources = [packet / "LibraryStudyColumnPlan.swift", packet / "OriginalPartitionControls.swift",
                   packet / "StudyColumnCostChecks.swift"]
        argv = ["/usr/bin/xcrun", "--sdk", "macosx", "swiftc", *FLAGS, "-sdk", sdk_path, "-module-cache-path", str(out / "module-cache"),
                *map(str, sources), "-o", str(binary)]
        compiled, record = command("compile", argv)
        result["compile"] = record
        if compiled.returncode:
            raise RuntimeError("Actual compiler failed; runtime was not executed")
        result["binary"] = {"bytes": binary.stat().st_size, "sha256": sha(binary.read_bytes())}
        executed, record = command("run", [str(binary), str(packet / "INPUTS.json"), str(out)], 180)
        result["run"] = record
        if executed.returncode:
            raise RuntimeError("Actual original component controls failed")
        observed = json.loads((out / "OBSERVATION.json").read_bytes())
        assert observed["status"] == "PASS_EXACT_ORIGINAL_PARTITION_CONTROLS" and not observed["failures"]
        assert observed["vectorCount"] == manifest["inputs"]["vectors"]
        outcome_bytes = (out / "RANGES.json").read_bytes()
        outcomes = json.loads(outcome_bytes)
        inputs = json.loads((packet / "INPUTS.json").read_bytes())["cases"]
        assert [x["id"] for x in outcomes] == [x["id"] for x in inputs]
        result["observation"] = observed
        result["ranges"] = {"bytes": len(outcome_bytes), "sha256": sha(outcome_bytes)}
        measurements = json.loads((out / "MEASUREMENTS.json").read_bytes())
        result["measurements"] = {"sha256": sha((out / "MEASUREMENTS.json").read_bytes()), "cases": len(measurements)}
        if args.phase == "candidate":
            previous = args.baseline.resolve()
            baseline_bytes = (previous / "RESULT.json").read_bytes()
            baseline = json.loads(baseline_bytes)
            assert baseline["status"] == "PASS_ORIGINAL_COMPONENT_BASELINE"
            assert baseline["toolchain"] == result["toolchain"] and baseline["flags"] == FLAGS
            assert baseline["inputs"] == result["inputs"]
            for path in [ORIGINAL, FIXTURE, DRIVER, HISTORICAL, FRAMES]:
                assert baseline["sources"][path]["sha256"] == result["sources"][path]["sha256"], path
            assert baseline["observation"] == observed
            original_ranges = (previous / "RANGES.json").read_bytes()
            assert sha(original_ranges) == baseline["ranges"]["sha256"]
            assert outcome_bytes == original_ranges, "Exact original partition ranges differ"
            old = json.loads((previous / "MEASUREMENTS.json").read_bytes())
            assert sha((previous / "MEASUREMENTS.json").read_bytes()) == baseline["measurements"]["sha256"]
            assert [x["id"] for x in old] == [x["id"] for x in measurements]
            comparisons = []
            for left, right in zip(old, measurements):
                assert len(left["nanoseconds"]) == len(right["nanoseconds"]) == 3
                before = statistics.median(left["nanoseconds"])
                after = statistics.median(right["nanoseconds"])
                comparisons.append({"id": left["id"], "fragments": left["fragments"], "columns": left["columns"],
                                    "baselineMedianNanoseconds": before, "candidateMedianNanoseconds": after,
                                    "speedup": before / max(1, after)})
            large = [x for x in comparisons if x["fragments"] >= 500]
            result["exactBaselineReuse"] = {"path": str(previous), "resultSHA256": sha(baseline_bytes),
                                           "allRangeOutputsByteEqual": True, "nativeBaselineReplayed": False}
            result["performance"] = {
                "scope": "Controlled pure Foundation vectors; not real v40 rendering or perceived scroll latency",
                "comparisons": comparisons,
                "largeAggregateSpeedup": sum(x["baselineMedianNanoseconds"] for x in large)
                                            / max(1, sum(x["candidateMedianNanoseconds"] for x in large))}
            result["status"] = "PASS_EXACT_PARTITION_EQUIVALENCE"
        else:
            result["status"] = "PASS_ORIGINAL_COMPONENT_BASELINE"
    except BaseException:
        result["status"] = "FAILED"
        result["failure"] = traceback.format_exc()
        raise
    finally:
        atomic_json(out / "RESULT.json", result)
        print(json.dumps(result))

def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="command", required=True)
    prep = sub.add_parser("prepare")
    prep.add_argument("--source-root", type=Path, required=True)
    prep.add_argument("--source-sha", required=True)
    prep.add_argument("--out", type=Path, required=True)
    prep.add_argument("--reuse-inputs", type=Path)
    native = sub.add_parser("run")
    native.add_argument("--packet", type=Path, required=True)
    native.add_argument("--out", type=Path, required=True)
    native.add_argument("--phase", choices=["baseline", "candidate"], required=True)
    native.add_argument("--baseline", type=Path)
    args = p.parse_args()
    (prepare if args.command == "prepare" else run)(args)

if __name__ == "__main__":
    main()
