#!/usr/bin/env python3
"""Run only the original AppKit RTF component in a fresh, caller-owned directory."""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import subprocess
import sys

SOURCES = [
    "Source/Features/Annotations/macOS/OutlineView/AnnotationRTFExporter.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Extensions/Date+Formatting.swift",
    "Source/Extensions/PlatformColor+Hex.swift",
]
TESTS = ["MetadataBoundaries.swift", "Cases.swift"]

def digest(data):
    return hashlib.sha256(data).hexdigest()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--label", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("AppKit requires the actual macOS SDK and runtime.")
    args.out.mkdir(parents=True, exist_ok=False)
    test_root = pathlib.Path(__file__).resolve().parent
    inputs = []
    source_files = []
    for relative in SOURCES:
        original = args.source_root / relative
        data = original.read_bytes()
        destination = args.out / "inputs" / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        source_files.append(str(destination))
        inputs.append({"path": relative, "sha256": digest(data), "bytes": len(data), "kind": "complete-original-production-file"})
    for name in TESTS:
        data = (test_root / name).read_bytes()
        destination = args.out / "inputs" / "Tests" / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        source_files.append(str(destination))
        inputs.append({"path": "Tests/AnnotationRTFBookTitleExport/" + name, "sha256": digest(data), "bytes": len(data), "kind": "declared-test-boundary" if name.startswith("Metadata") else "test-cases"})
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    swift = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    toolchain = subprocess.check_output([swift, "--version"], text=True, stderr=subprocess.STDOUT).strip()
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True).strip()
    target = platform.machine() + "-apple-macosx15.0"
    executable = args.out / "RTFBookTitleCases"
    command = [swift, "-swift-version", "6", "-parse-as-library", "-j", "1", "-sdk", sdk,
               "-target", target, "-module-cache-path", str(args.out / "module-cache"),
               *source_files, "-o", str(executable)]
    manifest = {"label": args.label, "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                "toolchain": toolchain, "xcode": xcode, "sdk": sdk, "target": target,
                "sources": inputs, "command": command,
                "scope": "Seven complete original production files; actual AppKit exporter and native RTF decode; in-memory read-only metadata ports. No database, UserDefaults, SDK, package resolution, App or UI execution."}
    (args.out / "INPUTS.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    compilation = subprocess.run(command, capture_output=True, text=True, timeout=120)
    compile_output = compilation.stdout + compilation.stderr
    (args.out / "compile.log").write_text(compile_output)
    result = {"label": args.label, "compile_exit": compilation.returncode,
              "inputs_sha256": digest((args.out / "INPUTS.json").read_bytes()),
              "compile_log_sha256": digest(compile_output.encode())}
    if compilation.returncode != 0:
        result["test_state"] = "NOT_RUN"
    else:
        execution = subprocess.run([str(executable)], capture_output=True, timeout=30)
        (args.out / "run.json").write_bytes(execution.stdout)
        (args.out / "run.stderr.log").write_bytes(execution.stderr)
        result.update({"run_exit": execution.returncode,
                       "executable_sha256": digest(executable.read_bytes()),
                       "run_sha256": digest(execution.stdout),
                       "stderr_sha256": digest(execution.stderr)})
        try:
            checks = json.loads(execution.stdout)
            result.update({"passed": checks["passed"], "failed": checks["failed"],
                           "failed_checks": [check["name"] for check in checks["checks"] if not check["passed"]],
                           "test_state": "EXECUTED_PASS" if checks["failed"] == 0 else "EXECUTED_FAIL"})
        except (ValueError, KeyError):
            result["test_state"] = "PROCESS_FAILED_NO_RESULT"
    (args.out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return compilation.returncode or result.get("run_exit", 1)

if __name__ == "__main__":
    sys.exit(main())
