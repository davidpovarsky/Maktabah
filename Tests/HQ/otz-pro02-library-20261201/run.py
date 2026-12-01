#!/usr/bin/env python3
"""Compile complete original storage sources and execute focused manifest controls.

Apple component evidence only. No app, search engine, production corpus or UI claim.
The optional source override is a complete baseline file, never extracted methods.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import shutil
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[3]
PRODUCT = "Source/Otzaria/Storage/ITorahSharedContainer.swift"
SUPPORT = [
    "Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
    "Source/Otzaria/DataProfiles/OtzariaArtifactStorage.swift",
    "Vendor/OtzariaDataProfileTests/AppConfigShim.swift",
]
CONTROL = "Tests/HQ/otz-pro02-library-20261201/ManifestControls.swift"

def digest(path):
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=pathlib.Path, default=ROOT)
    parser.add_argument("--source-file", type=pathlib.Path)
    parser.add_argument("--expected-source-sha256")
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    report = {
        "status": "STARTED_NOT_ACCEPTED",
        "scope": "complete-production-storage-source-real-filesystem-SQLite",
        "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "host": platform.node(), "platform": platform.platform(),
        "ui_acceptance": False, "production_corpus_acceptance": False,
        "index_engine_acceptance": False,
        "boundary": "Original DataProfile/Registry/ArtifactStorage; existing AppConfigShim only. Actual Apple Foundation and SQLite3.",
    }
    result = 2
    try:
        if sys.platform != "darwin":
            raise RuntimeError("Apple host required; no Python mirror or portable fallback is an acceptance result")
        inputs = out / "inputs"
        inputs.mkdir()
        selected = [(PRODUCT, args.source_file or args.source_root / PRODUCT)]
        selected += [(name, args.source_root / name) for name in SUPPORT + [CONTROL]]
        copies = []
        report["inputs"] = {}
        for relative, source in selected:
            source = source.resolve(strict=True)
            report["inputs"][relative] = digest(source)
            target = inputs / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(source.read_bytes())
            if digest(target) != report["inputs"][relative]:
                raise RuntimeError("Source copy differs: " + relative)
            copies.append(target)
        observed = report["inputs"][PRODUCT]["sha256"]
        if args.expected_source_sha256 and observed != args.expected_source_sha256:
            raise RuntimeError("Selected complete source file does not match expected SHA256")
        report["source_override"] = args.source_file is not None
        compiler = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True, timeout=30).strip()
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True, timeout=30).strip()
        report["compiler"] = subprocess.check_output([compiler, "--version"], text=True, timeout=30).strip()
        report["sdk"] = sdk
        binary = out / "manifest-controls"
        argv = [compiler, "-swift-version", "6", "-sdk", sdk, "-parse-as-library",
                "-module-cache-path", str(out / "module-cache"), "-o", str(binary)] + list(map(str, copies))
        report["compile_command"] = argv
        started = time.monotonic()
        compiled = subprocess.run(argv, text=True, capture_output=True, timeout=180)
        (out / "compile.stdout.log").write_text(compiled.stdout)
        (out / "compile.stderr.log").write_text(compiled.stderr)
        report["compile_exit"] = compiled.returncode
        report["compile_seconds"] = time.monotonic() - started
        if compiled.returncode:
            raise RuntimeError("Original source/control compile failed; no controls executed")
        report["binary"] = digest(binary)
        started = time.monotonic()
        executed = subprocess.run([str(binary)], text=True, capture_output=True, timeout=90)
        (out / "controls.stdout.jsonl").write_text(executed.stdout)
        (out / "controls.stderr.log").write_text(executed.stderr)
        report["execution_exit"] = executed.returncode
        report["execution_seconds"] = time.monotonic() - started
        rows = [json.loads(line) for line in executed.stdout.splitlines() if line.strip()]
        cases = [row for row in rows if "case" in row]
        summaries = [row for row in rows if "passed" in row and "failed" in row]
        if len(summaries) != 1 or not cases:
            raise RuntimeError("Missing original executed-control summary")
        summary = summaries[0]
        if summary["passed"] + summary["failed"] != len(cases) or summary["skipped"] != 0:
            raise RuntimeError("Original case count does not match summary")
        if len({row["case"] for row in cases}) != len(cases):
            raise RuntimeError("Duplicate control identifiers")
        report["summary"] = summary
        report["failed_cases"] = [row for row in cases if row["status"] != "PASS"]
        for relative, source in selected:
            if digest(source.resolve(strict=True)) != report["inputs"][relative]:
                raise RuntimeError("Input source changed during execution: " + relative)
        if digest(binary) != report["binary"]:
            raise RuntimeError("Executed binary changed")
        result = executed.returncode
        report["status"] = "PASS_COMPONENT_ONLY" if result == 0 and summary["failed"] == 0 else "FAIL_COMPONENT_CONTROLS"
    except Exception as error:
        report["status"] = "NOT_ACCEPTED"
        report["error"] = type(error).__name__ + ": " + str(error)
    finally:
        report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (out / "RESULT.json").write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
        print(json.dumps({key: report.get(key) for key in ("status", "summary", "error")}, ensure_ascii=False))
    return result

if __name__ == "__main__":
    sys.exit(main())
