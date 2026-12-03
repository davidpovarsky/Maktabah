#!/usr/bin/env python3
"""Execute the exact original saved-note inspection with explicit boundary doubles.

This is a Swift component concurrency check. It does not qualify SwiftUI, the
original Anytype SDK, native storage, transport, or installed applications.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import sys

PRODUCT = "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift"


def body(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    level = 1
    end = opening + 1
    while level:
        if source[end] == "{":
            level += 1
        elif source[end] == "}":
            level -= 1
        end += 1
    return source[start:end], source[opening + 1:end - 1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=pathlib.Path)
    parser.add_argument("--fixtures", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    source = args.source.read_text()
    method, _ = body(source, "private func inspectSavedNote(")
    entry = source[:source.index("private final class AnnotationCloudConflictReviewOwner")]
    _, disappear = body(entry, ".onDisappear {\n")
    # The relevant entry's disappearance hook is the multiline one following
    # its task/scene-phase handlers, not the conflict-view one-line closure.
    generated = args.fixtures.read_text().replace(
        "    // __PRODUCTION_METHOD__", "    " + method.replace("private func", "func", 1)
    ).replace("        // __PRODUCTION_DISAPPEAR__", disappear)
    generated_path = args.output / "InspectionChecks.swift"
    generated_path.write_text(generated)
    receipt = {
        "schema": "otzaria.original-editor-inspection.component.v1",
        "scope": "exact-method Swift component with explicit SDK/SQLite/SwiftUI boundary doubles",
        "productPath": PRODUCT,
        "productSHA256": hashlib.sha256(source.encode()).hexdigest(),
        "methodSHA256": hashlib.sha256(method.encode()).hexdigest(),
        "disappearSHA256": hashlib.sha256(disappear.encode()).hexdigest(),
        "fixtureSHA256": hashlib.sha256(args.fixtures.read_bytes()).hexdigest(),
        "generatedSHA256": hashlib.sha256(generated.encode()).hexdigest(),
        "changesToExtractedMethod": ["private visibility removed"],
        "nativeUIAcceptance": "NOT_RUN",
    }
    if args.prepare_only:
        (args.output / "INPUTS.json").write_text(json.dumps(receipt, indent=2) + "\n")
        print(json.dumps(receipt, indent=2))
        return 0
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True)
    receipt["toolchain"] = version.stdout.strip()
    binary = args.output / "inspection-checks"
    command = [args.swiftc, "-parse-as-library", "-swift-version", "6",
               str(generated_path), "-o", str(binary)]
    compile_result = subprocess.run(command, capture_output=True, text=True)
    (args.output / "compile.log").write_text(compile_result.stdout + compile_result.stderr)
    receipt["compileCommand"] = command
    receipt["compileExit"] = compile_result.returncode
    if compile_result.returncode:
        receipt["checks"] = []
        receipt["status"] = "COMPILE_FAILED"
    else:
        result = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (args.output / "run.stdout").write_text(result.stdout)
        (args.output / "run.stderr").write_text(result.stderr)
        receipt["executionExit"] = result.returncode
        receipt["checks"] = json.loads(result.stdout)
        receipt["passed"] = sum(x["passed"] for x in receipt["checks"])
        receipt["failed"] = len(receipt["checks"]) - receipt["passed"]
        receipt["status"] = "PASS" if result.returncode == 0 else "CHECKS_FAILED"
    (args.output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
