#!/usr/bin/env python3
"""Run the unchanged original Share class with explicit SDK/storage boundaries.

This focused concurrency fixture preserves the entire production class, including
Observation. It does not qualify the original SDK, SQLite, UIKit or three apps.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import sys

PRODUCT = "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift"

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--source", type=pathlib.Path, required=True)
    p.add_argument("--fixtures", type=pathlib.Path, required=True)
    p.add_argument("--output", type=pathlib.Path, required=True)
    p.add_argument("--swiftc", required=True)
    a = p.parse_args()
    a.output.mkdir(parents=True, exist_ok=False)
    source = a.source.read_text()
    marker = "@MainActor @Observable\nprivate final class AnnotationOriginalEditorSharePresentation"
    start = source.index(marker)
    end = source.index("\n@MainActor\nprivate struct AnnotationOriginalEditorShareView", start)
    original = source[start:end].strip()
    generated = a.fixtures.read_text().replace("// __PRODUCTION_SHARE_CLASS__", original)
    generated_path = a.output / "ShareLifecycleChecks.swift"
    generated_path.write_text(generated)
    receipt = {
        "schema": "otzaria.original-editor-share.component.v1",
        "scope": "byte-identical Share class; explicit original SDK/SQLite/UI boundary doubles",
        "productPath": PRODUCT,
        "productSHA256": hashlib.sha256(a.source.read_bytes()).hexdigest(),
        "classSHA256": hashlib.sha256(original.encode()).hexdigest(),
        "fixtureSHA256": hashlib.sha256(a.fixtures.read_bytes()).hexdigest(),
        "generatedSHA256": hashlib.sha256(generated.encode()).hexdigest(),
        "changesToExtractedProduction": [],
        "nativeSDKSQLiteUIAcceptance": "NOT_RUN",
    }
    receipt["toolchain"] = subprocess.run([a.swiftc, "--version"], capture_output=True, text=True).stdout.strip()
    binary = a.output / "share-checks"
    command = [a.swiftc, "-parse-as-library", "-swift-version", "6", str(generated_path), "-o", str(binary)]
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=60)
    (a.output / "compile.log").write_text(compiled.stdout + compiled.stderr)
    receipt["compileCommand"] = command
    receipt["compileExit"] = compiled.returncode
    if compiled.returncode:
        receipt["status"] = "COMPILE_FAILED"
    else:
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (a.output / "run.stdout").write_text(run.stdout)
        (a.output / "run.stderr").write_text(run.stderr)
        receipt["executionExit"] = run.returncode
        receipt["checks"] = json.loads(run.stdout)
        receipt["passed"] = sum(x["passed"] for x in receipt["checks"])
        receipt["failed"] = len(receipt["checks"]) - receipt["passed"]
        receipt["status"] = "PASS" if run.returncode == 0 else "CHECKS_FAILED"
    (a.output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))
    return 0 if receipt["status"] == "PASS" else 1

if __name__ == "__main__":
    sys.exit(main())
