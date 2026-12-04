#!/usr/bin/env python3
"""Compile the complete original editor preferences against Apple Foundation/Observation."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import shutil
import subprocess
import time
from datetime import datetime, timezone

PRODUCT = "Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPreferences.swift"
TEST = "Tests/AnnotationEditorPreferenceTypes"
INPUTS = [PRODUCT, TEST + "/Cases.swift", TEST + "/run.py"]
EXPECTED_CASES = 122

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output-root", type=Path, required=True)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--base-commit", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("This qualified component requires original Apple Foundation and Observation")
    root, out = args.source_root.resolve(), args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    manifest = {
        "phase": args.phase, "base_commit": args.base_commit,
        "at": datetime.now(timezone.utc).isoformat(), "inputs": [], "commands": [],
        "qualification": {
            "whole_original_source": PRODUCT,
            "source_extractions": 0, "production_substitutions": 0,
            "execution": "Actual complete original class and Foundation UserDefaults; isolated unique test suites only.",
            "oracle": "Actual Foundation property-list snapshots of the stored object, typed refusals, model values and reopened instances.",
            "not_claimed": ["standard preference domain", "cross-process durability", "late concurrent writes", "database", "annotation import", "UI", "App", "SDK", "release"],
        },
    }
    for relative in INPUTS:
        data = (root / relative).read_bytes()
        target = out / "inputs" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({
            "path": relative, "bytes": len(data), "sha256": sha(data),
            "git_blob": hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest(),
        })
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    version = subprocess.run([swiftc, "--version"], capture_output=True, text=True)
    manifest["toolchain"] = {
        "swiftc": swiftc, "compiler_sha256": sha(Path(swiftc).read_bytes()),
        "swift": version.stdout.strip(), "swift_version_stderr": version.stderr,
        "swift_version_exit": version.returncode,
        "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "sdk": sdk, "host": platform.platform(), "target": "arm64-apple-macos15.0", "jobs": 1,
    }
    def command(name, argv):
        start = time.time()
        result = subprocess.run(argv, capture_output=True, text=True, timeout=120)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        manifest["commands"].append({
            "name": name, "command": argv, "exit": result.returncode,
            "started": start, "seconds": round(time.time() - start, 6),
        })
        return result
    binary = out / "preference-type-controls"
    compile_result = command("compile", [
        swiftc, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
        "-warnings-as-errors", "-parse-as-library", "-sdk", sdk,
        "-target", "arm64-apple-macos15.0",
        "-module-cache-path", str(out / "module-cache"),
        str(out / "inputs" / PRODUCT), str(out / "inputs" / TEST / "Cases.swift"),
        "-o", str(binary),
    ])
    runtime_exit, passed, failed, validation_error = None, None, None, None
    wrapper_exit = compile_result.returncode
    if compile_result.returncode == 0:
        runtime = command("run", [str(binary), str(out / "CASES.json")])
        runtime_exit = runtime.returncode
        wrapper_exit = runtime.returncode
        try:
            cases = json.loads((out / "CASES.json").read_text())
            rows = cases["cases"]
            names = [row["name"] for row in rows]
            assert len(rows) == EXPECTED_CASES and len(set(names)) == EXPECTED_CASES
            assert all(isinstance(name, str) and name for name in names)
            assert all(type(row["passed"]) is bool for row in rows)
            assert cases["setupErrors"] == []
            assert len(cases["suiteNames"]) == 14 and len(set(cases["suiteNames"])) == 14
            assert all(name.startswith("org.otzaria.completion.preference-types.") for name in cases["suiteNames"])
            passed = sum(row["passed"] for row in rows)
            failed = len(rows) - passed
            assert (passed, failed) == (cases["passed"], cases["failed"])
            assert runtime_exit == (1 if failed else 0)
        except (AssertionError, KeyError, TypeError, ValueError, OSError) as error:
            validation_error = repr(error)
            wrapper_exit = wrapper_exit or 2
    manifest["inputs_unchanged"] = all(
        sha((root / item["path"]).read_bytes()) == item["sha256"]
        for item in manifest["inputs"]
    )
    if not manifest["inputs_unchanged"]:
        wrapper_exit = wrapper_exit or 2
    manifest_path = out / "MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    result = {
        "phase": args.phase, "compile_exit": compile_result.returncode,
        "runtime_exit": runtime_exit, "wrapper_exit": wrapper_exit,
        "passed": passed, "failed": failed, "expected_case_count": EXPECTED_CASES,
        "validation_error": validation_error, "inputs_unchanged": manifest["inputs_unchanged"],
        "manifest_sha256": sha(manifest_path.read_bytes()),
        "finished_at": datetime.now(timezone.utc).isoformat(),
    }
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    raise SystemExit(wrapper_exit)

if __name__ == "__main__":
    main()
