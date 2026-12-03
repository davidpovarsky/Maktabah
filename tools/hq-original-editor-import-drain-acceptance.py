#!/usr/bin/env python3
"""Exercise original import history/invoke/drain; preparation and SDK are doubles."""
import argparse
import hashlib
import json
import pathlib
import subprocess
import sys

def body(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    level, end = 1, opening + 1
    while level:
        if source[end] == "{":
            level += 1
        elif source[end] == "}":
            level -= 1
        end += 1
    return source[start:end]

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--source", required=True, type=pathlib.Path)
    p.add_argument("--fixtures", required=True, type=pathlib.Path)
    p.add_argument("--output", required=True, type=pathlib.Path)
    p.add_argument("--swiftc", required=True)
    p.add_argument("--cases", type=pathlib.Path)
    a = p.parse_args()
    a.output.mkdir(parents=True, exist_ok=False)
    source = a.source.read_text()
    history = body(source, "@MainActor\nfinal class AnnotationOriginalEditorImportHistory")
    attempt = body(source, "@MainActor\nfinal class AnnotationOriginalEditorImportAttempt")
    preparation = body(attempt, "    static func prepare(")
    attempt = attempt.replace(preparation, "")
    fixture = a.fixtures.read_text()
    if a.cases:
        fixture = fixture[:fixture.index("@main struct ImportDrainChecks")] + a.cases.read_text()
    retry_call = ("return try await drainAdmittedOutcome(retrying: true)"
                  if "func drainAdmittedOutcome(retrying: Bool" in attempt
                  else "return try await drainAdmittedOutcome()")
    generated = fixture.replace("// __PRODUCTION_HISTORY__", history).replace("// __PRODUCTION_ATTEMPT__", attempt).replace("// __EXPLICIT_RETRY_CALL__", retry_call)
    generated_path = a.output / "ImportDrainChecks.swift"
    generated_path.write_text(generated)
    receipt = {
        "schema": "otzaria.original-editor-import-drain.component.v1",
        "scope": "unchanged import history and invoke/drain; explicit SDK/SQLite/persistence boundaries",
        "productSHA256": hashlib.sha256(a.source.read_bytes()).hexdigest(),
        "historySHA256": hashlib.sha256(history.encode()).hexdigest(),
        "attemptSHA256": hashlib.sha256(attempt.encode()).hexdigest(),
        "fixtureSHA256": hashlib.sha256(a.fixtures.read_bytes()).hexdigest(),
        "generatedSHA256": hashlib.sha256(generated.encode()).hexdigest(),
        "changesToExtractedProduction": ["unrelated static prepare factory omitted; constructor/invoke/history/drain unchanged"],
        "nativeSDKSQLiteUIAcceptance": "NOT_RUN",
        "focusedCasesSHA256": hashlib.sha256(a.cases.read_bytes()).hexdigest() if a.cases else None,
        "retryCallBinding": retry_call if a.cases else None,
    }
    receipt["toolchain"] = subprocess.run([a.swiftc, "--version"], capture_output=True, text=True).stdout.strip()
    binary = a.output / "import-drain-checks"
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
