#!/usr/bin/env python3
"""Run original MiniApps record-identity checks with an existing original bridge module."""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import subprocess

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--bridge-products", required=True)
    parser.add_argument("--sqlite-module", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--swiftc", default="swiftc")
    parser.add_argument("--case", choices=["journal", "persistence", "existing_receipts", "retained_files"], action="append",
                        help="Run only the selected original component cases")
    args = parser.parse_args()
    root = Path(args.root).resolve()
    output = Path(args.output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    bridge = Path(args.bridge_products).resolve()
    tests = root / "Tests/HQ/miniapps"
    source = root / "Source/ChavrusaText/MiniApps"
    persistence = source / "OtzariaMiniAppsPersistence.swift"
    text = persistence.read_text()
    prefix, suffix = "#if os(iOS)\n", "#endif\n"
    if not text.startswith(prefix) or not text.endswith(suffix):
        raise ValueError("Expected exactly the outer original iOS conditional")
    portable = output / "Persistence.swift"
    portable.write_text(text[len(prefix):-len(suffix)])

    original_guard = root / "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorPersistence.swift"
    body = original_guard.read_text()
    start = body.index("    static func requirePlainWrite(")
    end = body.index("\n    }\n}", start) + len("\n    }")
    guard = body[start:end]
    extracted = output / "OriginalPlainWriteGuard.swift"
    extracted.write_text("import Foundation\nimport SQLite3\nextension AnnotationLocalEditorPersistence {\n" + guard + "\n}\n")

    common = [
        root / "Source/Core/Database/SQLiteDatabase.swift",
        source / "OtzariaMiniAppsReceiptJournal.swift",
        tests / "SQLiteTextOnlyTestSupport.swift",
    ]
    cases = {
        "journal": [tests / "OtzariaMiniAppsDocumentIdentityChecks.swift"],
        "persistence": [
            source / "OtzariaMiniAppsDocument.swift", portable, extracted,
            tests / "OtzariaMiniAppsPersistenceIdentitySupport.swift",
            tests / "OtzariaMiniAppsPersistenceIdentityChecks.swift",
        ],
        "existing_receipts": [tests / "OtzariaMiniAppsReceiptChecks.swift"],
    }
    if args.case and "retained_files" in args.case:
        cases["retained_files"] = [
            source / "OtzariaMiniAppsDocument.swift", portable, extracted,
            tests / "OtzariaMiniAppsPersistenceIdentitySupport.swift",
            tests / "OtzariaMiniAppsRetainedFileChecks.swift",
        ]
    if args.case:
        cases = {name: cases[name] for name in dict.fromkeys(args.case)}
    reports = {}
    for name, specific in cases.items():
        folder = output / name
        folder.mkdir()
        inputs = common + specific
        binary = folder / "checks"
        command = [
            args.swiftc, "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-I", str(bridge), "-I", args.sqlite_module,
            "-module-cache-path", str(output / "module-cache"),
        ] + [str(path) for path in inputs] + [str(bridge / "HanlinMiniAppsBridge.o"), "-o", str(binary)]
        report = {
            "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "command": command, "input_sha256": {str(path): digest(path) for path in inputs},
            "original_plain_write_source_sha256": digest(original_guard),
            "original_plain_write_method_sha256": hashlib.sha256(guard.encode()).hexdigest(),
            "bridge_object_sha256": digest(bridge / "HanlinMiniAppsBridge.o"),
            "scope": "Original SQLite/journal and full MiniApps persistence except outer iOS guard; exact original plain-write guard; explicit repository/model/sync boundary doubles; no rich-ledger schema, native UI, SDK provider or whole-app claim",
        }
        compiled = subprocess.run(command, capture_output=True, text=True, timeout=120)
        (folder / "compile.stdout").write_text(compiled.stdout)
        (folder / "compile.stderr").write_text(compiled.stderr)
        report["compile_exit"] = compiled.returncode
        if compiled.returncode == 0:
            ran = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
            (folder / "run.stdout").write_text(ran.stdout)
            (folder / "run.stderr").write_text(ran.stderr)
            report.update(run_exit=ran.returncode,
                          passed=sum(line.startswith("PASS ") for line in ran.stdout.splitlines()),
                          failed=sum(line.startswith("FAIL ") for line in ran.stdout.splitlines()))
            print(ran.stdout, end="")
        else:
            print(compiled.stderr)
        report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (folder / "RESULT.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
        reports[name] = report
    (output / "RESULT.json").write_text(json.dumps(reports, ensure_ascii=False, indent=2) + "\n")
    return 0 if all(r.get("run_exit") == 0 for r in reports.values()) else 1

if __name__ == "__main__":
    raise SystemExit(main())
