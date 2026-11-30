#!/usr/bin/env python3
"""Verify original app-hosted XCTest execution; never counts as UI acceptance."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import runpy
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
TARGET = "Maktabah-iOSNativeTests"
SCHEMA = "otzaria.hosted-xctest/1"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def case_id(value):
    from urllib.parse import unquote
    match = re.search(r"(?:^|/)(\w+)/(test\w+)(?:\(\))?$", unquote(value))
    require(match is not None, "Invalid named hosted case: " + value)
    return match[1] + "/" + match[2]


def verify(summary, tree, log, required_cases, *, expected_device, expected_os_major=27):
    required = [case_id(value) for value in required_cases]
    require(required and len(required) == len(set(required)), "Missing or duplicate hosted case selection")
    require(isinstance(summary, dict) and summary.get("result") == "Passed", "Hosted xcresult did not pass")
    for key in ("totalTestCount", "passedTests", "failedTests", "skippedTests", "expectedFailures"):
        require(type(summary.get(key)) is int and summary[key] >= 0, "Invalid actual XCTest count: " + key)
    require(summary["failedTests"] == summary["skippedTests"] == summary["expectedFailures"] == 0
            and summary.get("testFailures") == [], "Hosted run contains failed, skipped or expected-failure tests")
    require(summary["totalTestCount"] == summary["passedTests"] >= len(required), "Hosted result count is inconsistent")
    require(isinstance(tree, dict) and isinstance(tree.get("testNodes"), list), "Missing actual hosted test tree")
    cases = {}
    def visit(node, bundle=None, suite=None):
        require(isinstance(node, dict), "Malformed hosted xcresult node")
        kind, name, outcome = node.get("nodeType"), node.get("name", ""), node.get("result")
        require(outcome is None or outcome in {"Passed", "Success"}, "Nonpassing hosted test node")
        require(kind != "UI test bundle", "A UI bundle cannot satisfy this original app-hosted lane")
        if kind == "Unit test bundle":
            bundle = name.removesuffix(".xctest")
            require(bundle == TARGET, "Unexpected hosted test bundle")
        elif kind == "Test Suite":
            suite = name.split(".")[-1]
        elif kind == "Test Case":
            require(bundle == TARGET and outcome == "Passed", "Test is not an explicitly passed original hosted case")
            identifier = node.get("testIdentifier") or node.get("nodeIdentifier")
            if identifier and re.search(r"/test\w+(?:\(\))?$", identifier):
                identity = case_id(identifier)
            else:
                require(suite and re.fullmatch(r"test\w+(?:\(\))?", name), "Missing hosted XCTest identity")
                identity = suite + "/" + name.removesuffix("()")
            require(identity not in cases, "Repeated hosted case cannot mask a retry")
            cases[identity] = {"result": "Passed", "target": bundle}
        for child in node.get("children", []):
            visit(child, bundle, suite)
    for node in tree["testNodes"]:
        visit(node)
    require(len(cases) == summary["totalTestCount"], "Hosted summary/tree count mismatch")
    require(set(required) <= set(cases), "Required hosted cases were not executed")
    devices = tree.get("devices", [])
    require(isinstance(devices, list) and len(devices) == 1
            and devices[0].get("deviceId") == expected_device
            and str(devices[0].get("osVersion", "")).split(".")[0] == str(expected_os_major),
            "Wrong actual hosted device or OS")
    # Reuse only the canonical log parser; its UI-only verifier stays unchanged.
    parser = runpy.run_path(str(ROOT / "tools/verify_xcresult_zero_skips.py"))["parse_xcodebuild_log"]
    observed = parser(log)
    require(not observed["failed"] and not observed["skipped"]
            and set(observed["passed"]) == set(cases) and observed["executed"] == len(cases),
            "Hosted native log and xcresult disagree")
    require(re.search(r"^\*\* TEST(?: EXECUTE)? SUCCEEDED \*\*\s*$", log, re.M)
            and not re.search(r"^\*\* TEST(?: EXECUTE| BUILD)? (?:FAILED|CANCELLED|ABORTED) \*\*\s*$", log, re.M),
            "Missing or contradictory actual hosted execution footer")
    return {"schema": SCHEMA, "status": "HOSTED_XCTEST_EXECUTED_PASS", "target": TARGET,
            "required_hosted_cases": sorted(required), "cases": cases, "executed_total": len(cases),
            "failed": 0, "skipped": 0, "expected_device": expected_device,
            "expected_os_major": expected_os_major, "native_ui_acceptance": False}


def item(path):
    path = Path(path)
    raw = path.read_bytes()
    return {"relativePath": path.name, "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


def read_input(directory, record):
    name = record.get("relativePath", "")
    require(name and "/" not in name and "\\" not in name and ".." not in name, "Hosted evidence must use a flat basename")
    path = Path(directory) / name
    require(path.is_file() and not path.is_symlink()
            and path.resolve() == path.absolute() and path.stat().st_size <= 20_000_000,
            "Missing, linked or oversized hosted evidence")
    raw = path.read_bytes()
    require(record.get("bytes") == len(raw) and record.get("sha256") == hashlib.sha256(raw).hexdigest(),
            "Hosted evidence bytes changed")
    return raw


def verify_receipt(path):
    path = Path(path)
    data = json.loads(path.read_text(encoding="utf-8"))
    require(data.get("schema") == SCHEMA and data.get("status") == "HOSTED_XCTEST_EXECUTED_PASS"
            and data.get("native_ui_acceptance") is False, "Missing actual hosted-only result")
    inputs = data.get("inputs", {})
    require(set(inputs) == {"summary", "tests", "log"}, "Actual hosted xcresult/log input set differs")
    raw = {key: read_input(path.parent, value) for key, value in inputs.items()}
    observed = verify(json.loads(raw["summary"]), json.loads(raw["tests"]), raw["log"].decode("utf-8"),
                      data["required_hosted_cases"], expected_device=data["expected_device"],
                      expected_os_major=data["expected_os_major"])
    require({key: value for key, value in data.items() if key != "inputs"} == observed,
            "Retained hosted result differs from its actual raw native inputs")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xcresult", type=Path, required=True)
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--required-case", action="append", required=True)
    parser.add_argument("--expected-device", required=True)
    parser.add_argument("--expected-os-major", type=int, default=27)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    report = {"schema": SCHEMA, "status": "FAIL", "native_ui_acceptance": False}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    try:
        require(args.xcresult.is_dir(), "Missing real hosted xcresult")
        values, retained = {}, {}
        for key, subcommand in [("summary", "summary"), ("tests", "tests")]:
            result = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", subcommand,
                                     "--path", str(args.xcresult)], check=True, capture_output=True, timeout=120)
            values[key] = json.loads(result.stdout)
            target = args.out.with_name(args.out.stem + "." + key + ".json")
            target.write_bytes(result.stdout)
            retained[key] = item(target)
        native_log = args.log.read_bytes()
        target = args.out.with_name(args.out.stem + ".native.log")
        if target.resolve() != args.log.resolve():
            target.write_bytes(native_log)
        retained["log"] = item(target)
        report = verify(values["summary"], values["tests"], native_log.decode("utf-8"), args.required_case,
                        expected_device=args.expected_device, expected_os_major=args.expected_os_major)
        report["inputs"] = retained
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        report["error"] = str(error)
    args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "HOSTED_XCTEST_EXECUTED_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
