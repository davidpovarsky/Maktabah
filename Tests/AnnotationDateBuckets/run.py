#!/usr/bin/env python3
"""Exercise complete original annotation date models with Apple Foundation."""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys
import time

SOURCES = [
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
]
CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
TEST_ROOT = "Tests/AnnotationDateBuckets"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--output-root", required=True, type=Path)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--source-sha", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("Actual Apple Foundation and string symbol tools are required.")
    root = args.source_root.resolve()
    out = args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    generated = out / "generated"
    generated.mkdir()
    manifest = {
        "phase": args.phase, "base": args.source_sha,
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "qualification": {
            "fullOriginalProductionFiles": SOURCES,
            "originalSymbolResource": CATALOG,
            "extraction": None,
            "replacementModelsOrCalendarLogic": None,
            "notClaimed": ["full tree builder", "storage/database", "mounted UI", "SDK", "application acceptance"],
        },
        "inputs": [], "commands": [],
    }
    for relative in SOURCES + [CATALOG, TEST_ROOT + "/Cases.swift", TEST_ROOT + "/run.py"]:
        data = (root / relative).read_bytes()
        target = inputs / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({
            "path": relative, "bytes": len(data), "sha256": sha(data), "gitBlob": blob(data)
        })

    def run(name, command):
        started = time.time()
        result = subprocess.run(command, capture_output=True, text=True, timeout=90)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        manifest["commands"].append({
            "name": name, "command": command, "exit": result.returncode,
            "started": started, "seconds": round(time.time() - started, 4)
        })
        return result

    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    manifest["toolchain"] = {
        "swiftc": swiftc, "sdk": sdk, "host": platform.platform(),
        "swift": subprocess.check_output([swiftc, "--version"], text=True, stderr=subprocess.STDOUT).strip(),
        "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "target": "arm64-apple-macos15.0", "jobs": 1,
    }
    symbols = run("symbols", [
        "xcrun", "xcstringstool", "generate-symbols", str(inputs / CATALOG),
        "--output-directory", str(generated), "--language", "swift",
    ])
    generated_files = sorted(generated.glob("*.swift"))
    manifest["generatedSymbols"] = [
        {"name": p.name, "sha256": sha(p.read_bytes()), "bytes": p.stat().st_size}
        for p in generated_files
    ]
    compile_exit = None
    runtime_exit = None
    cases = None
    final_exit = symbols.returncode
    if not final_exit and not generated_files:
        final_exit = 1
    if not final_exit:
        executable = out / "AnnotationDateBucketCases"
        command = [
            swiftc, "-parse-as-library", "-swift-version", "6",
            "-strict-concurrency=complete", "-module-name", "Maktabah",
            "-target", manifest["toolchain"]["target"], "-sdk", sdk, "-j", "1",
            "-module-cache-path", str(out / "module-cache"),
            *[str(inputs / p) for p in SOURCES],
            *[str(p) for p in generated_files],
            str(inputs / TEST_ROOT / "Cases.swift"), "-o", str(executable),
        ]
        compilation = run("compile", command)
        compile_exit = compilation.returncode
        final_exit = compile_exit
        if not compile_exit:
            execution = run("cases", [str(executable)])
            runtime_exit = execution.returncode
            final_exit = runtime_exit
            (out / "CASES.json").write_text(execution.stdout)
            try:
                cases = json.loads(execution.stdout)
                if not isinstance(cases.get("checks"), list) or not cases["checks"]:
                    raise ValueError("Missing actual check rows")
                if cases["failed"] or cases["passed"] != len(cases["checks"]):
                    final_exit = final_exit or 1
            except (ValueError, TypeError, KeyError):
                final_exit = final_exit or 1

    (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    result = {
        "phase": args.phase, "symbolExit": symbols.returncode,
        "compileExit": compile_exit, "runExit": runtime_exit, "wrapperExit": final_exit,
        "passed": cases.get("passed") if cases else None,
        "failed": cases.get("failed") if cases else None,
        "failedChecks": [c["name"] for c in cases["checks"] if not c["passed"]] if cases else None,
        "manifestSHA256": sha((out / "MANIFEST.json").read_bytes()),
        "casesSHA256": sha((out / "CASES.json").read_bytes()) if (out / "CASES.json").exists() else None,
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return final_exit

if __name__ == "__main__":
    sys.exit(main())
