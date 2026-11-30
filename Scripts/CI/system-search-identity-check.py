#!/usr/bin/env python3
"""Run exact original SQLite/record/projection controls, without an app host.

The app bootstrap boundary supplies only a disposable original SQLite handle.
Original fetchAllBooks/fetchBook/resolveBook/withDatabase, record models, schema
SQL and Action projection are compiled unchanged. No Tantivy/RPC/native UI runs.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import time


CASE_ROOT = "Tests/HQ/system-integration/search-identity"
CORE = "Source/Otzaria/Actions"
ADAPTER = "Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift"
APP = "Source/Otzaria/App/OtzariaAppContainer.swift"
SCHEMA = "Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift"
PROJECTION = CORE + "/Integration/ActionAppIdentityBridge.swift"
WHOLE = [
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    PROJECTION,
    "Tests/HQ/sqlite/UnusedZstdBoundary.swift",
    CASE_ROOT + "/OriginalRecordIdentityChecks.swift",
]
EXTRA = [
    APP, SCHEMA, ADAPTER, "Source/Core/TextProcessing/String+TextCleaning.swift",
    CASE_ROOT + "/OriginalRecordBoundary.swift", "tools/hq-cold-search-ownership.py",
    "Scripts/CI/system-search-identity-check.py",
]
CASES = [
    "original_numeric_search_key_reproduces_catalog_rejection",
    "stable_path_and_numeric_alias_keep_original_line",
    "empty_file_path_retains_original_numeric_fallback",
    "canonical_scoped_hit_preserves_cursor_and_snippet",
    "wrong_book_unknown_key_and_missing_record_are_rejected",
    "foreign_backend_wrong_line_and_invalid_numbers_are_rejected",
    "canonical_collision_is_rejected_by_original_resolver",
    "strict_catalog_and_scope_checks_are_unchanged",
    "original_generation_retirement_prevents_result_publication",
]


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def save(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n", encoding="utf-8")


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, env=dict(os.environ, GIT_ATTR_NOSYSTEM="1"))


def verified_inputs(root, source):
    paths = set(WHOLE + EXTRA)
    package_files = git(root, "ls-tree", "-r", "--name-only", source, "--", CORE).decode().splitlines()
    paths.update(package_files)
    rows = []
    for relative in sorted(paths):
        path = root / relative
        expected = git(root, "show", source + ":" + relative)
        if path.is_symlink() or not path.is_file() or path.read_bytes() != expected:
            raise ValueError("Actual input differs from canonical committed source: " + relative)
        rows.append({"path": relative, "bytes": len(expected), "sha256": sha(expected)})
    return rows, package_files


def run(argv, root, log, timeout):
    started = time.monotonic()
    with log.open("wb") as output:
        result = subprocess.run(argv, cwd=root, stdout=output, stderr=subprocess.STDOUT, timeout=timeout)
    record = {"argv": argv, "exitCode": result.returncode,
              "seconds": round(time.monotonic() - started, 3), "log": str(log),
              "logSHA256": sha(log.read_bytes())}
    if result.returncode:
        print(log.read_text(errors="replace")[-24000:], flush=True)
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root, output = args.repo.resolve(), args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    result = {"status": "SETUP_NOT_COMPLETED", "scope": "ORIGINAL_SQLITE_RECORD_IDENTITY_COMPONENT",
              "sourceSHA": args.source, "nativeUI": False, "actualSearchEngine": False,
              "fullApplicationBootstrap": False, "stages": {},
              "startedUTC": dt.datetime.now(dt.timezone.utc).isoformat()}
    try:
        if sys.platform != "darwin":
            raise ValueError("Actual Darwin Swift/Foundation/SQLite execution is required")
        if git(root, "rev-parse", "HEAD").decode().strip() != args.source:
            raise ValueError("Repository source does not match requested immutable commit")
        inputs, package_files = verified_inputs(root, args.source)
        result["inputs"] = inputs
        result["coreGitTree"] = git(root, "rev-parse", args.source + ":" + CORE).decode().strip()
        result["toolchain"] = {
            "swift": subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip(),
            "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
            "macOSSDK": subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-version"], text=True).strip(),
        }
        result["freeBefore"] = shutil.disk_usage(output).free
        if result["freeBefore"] < 500_000_000:
            raise ValueError("Insufficient bounded component compiler capacity")
        generated = output / "generated"
        generated.mkdir()
        for relative in WHOLE:
            shutil.copyfile(root / relative, generated / Path(relative).name)
        extractor = runpy.run_path(str(root / "tools/hq-cold-search-ownership.py"))["extract_block"]
        app = (root / APP).read_text()
        schema = (root / SCHEMA).read_text()
        adapter = (root / ADAPTER).read_text()
        chunks = {}
        for name, marker in [
            ("generation", "func generationSnapshot() -> UInt64"),
            ("withDatabase", "func withDatabase<T>"),
            ("fetchAllBooks", "func fetchAllBooks()"),
            ("fetchBook", "func fetchBook(byId bookId: Int)"),
            ("resolveBook", "func resolveBook(stableKey: String, expectedBookId: Int)"),
        ]:
            chunks[name] = extractor(app, marker)
        for name, marker in [
            ("bookSchemaProjection", "struct OtzariaBookSchemaProjection:"),
            ("bookSchema", "enum OtzariaBookSchemaCompatibility {"),
            ("sqliteColumns", "private func sqliteColumns("),
        ]:
            chunks[name] = extractor(schema, marker)
        chunks["identity"] = extractor(adapter, "enum OtzariaSearchHitIdentity {")
        chunks["removeHarakat"] = extractor((root / "Source/Core/TextProcessing/String+TextCleaning.swift").read_text(),
                                             "func removingHarakat() -> String")
        boundary = (root / CASE_ROOT / "OriginalRecordBoundary.swift").read_text()
        if boundary.count("// ORIGINAL_BRIDGE_READ_METHODS") != 1:
            raise ValueError("Original read-method insertion boundary changed")
        boundary = boundary.replace("// ORIGINAL_BRIDGE_READ_METHODS", "\n    ".join(
            chunks[key] for key in ["generation", "withDatabase", "fetchAllBooks", "fetchBook", "resolveBook"]))
        (generated / "OriginalRecordBoundary.swift").write_text(boundary)
        (generated / "OriginalBookSchema.swift").write_text("import Foundation\nimport SQLite3\n" +
            "\n\n".join(chunks[key] for key in ["bookSchemaProjection", "bookSchema", "sqliteColumns"]) + "\n")
        (generated / "OriginalSearchIdentity.swift").write_text("import Foundation\n" + chunks["identity"] + "\n")
        (generated / "OriginalRemoveHarakat.swift").write_text("import Foundation\nextension String {\n" +
            chunks["removeHarakat"] + "\n}\n")
        result["extractions"] = {key: {"bytes": len(value.encode()), "sha256": sha(value.encode())}
                                 for key, value in chunks.items()}
        result["generated"] = [{"path": p.name, "bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
                               for p in sorted(generated.glob("*.swift"))]
        save(output / "source-inputs.json", {"sourceSHA": args.source, "inputs": inputs,
            "extractions": result["extractions"], "generated": result["generated"]})

        package = output / "original-action-core"
        for relative in package_files:
            target = package / Path(relative).relative_to(CORE)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / relative, target)
        scratch = output / "action-core-build"
        build = run(["xcrun", "swift", "build", "--package-path", str(package), "--scratch-path", str(scratch),
                     "--configuration", "debug", "--target", "OtzariaActionCore", "--jobs", "2"],
                    root, output / "original-core-build.log", 240)
        result["stages"]["originalCore"] = build
        if build["exitCode"] != 0:
            raise ValueError("Original portable Action Core did not compile")
        # Swift 6.4's original SwiftPM build reports its actual product location;
        # do not assume the older native-build-system intermediate directory.
        module_dir = Path(subprocess.check_output(["xcrun", "swift", "build", "--package-path", str(package),
            "--scratch-path", str(scratch), "--configuration", "debug", "--show-bin-path"], text=True).strip()).resolve()
        module_dir.relative_to(scratch.resolve())
        module = module_dir / "OtzariaActionCore.swiftmodule"
        objects = [module_dir / "OtzariaActionCore.o"]
        if not module.is_dir() or not all(p.is_file() for p in objects):
            raise ValueError("Missing original SwiftPM-reported Core module or linker product")
        result["originalCoreProducts"] = [{"path": str(p), "bytes": p.stat().st_size, "sha256": sha(p.read_bytes())}
            for p in [*objects, *sorted(module.iterdir())] if p.is_file()]
        executable = output / "OriginalRecordIdentityChecks"
        command = ["xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
                   "-target", "arm64-apple-macos15.0", "-module-cache-path", str(output / "module-cache"),
                   "-j", "1", "-I", str(module_dir),
                   *map(str, sorted(generated.glob("*.swift"))), *map(str, objects), "-lsqlite3", "-o", str(executable)]
        compiled = run(command, root, output / "component-compile.log", 180)
        result["stages"]["componentCompile"] = compiled
        if compiled["exitCode"] != 0:
            raise ValueError("Original-record component did not compile")
        result["executableSHA256"] = sha(executable.read_bytes())
        report = output / "CHECKS.json"
        executed = run([str(executable), str(output / "owned-records"), str(report)], root,
                       output / "component-run.log", 45)
        result["stages"]["componentRun"] = executed
        checks = json.loads(report.read_bytes()) if report.is_file() else {}
        result["checks"] = checks
        expected = [{"name": name, "status": "PASS"} for name in CASES]
        actual = [{"name": row.get("name"), "status": row.get("status")} for row in checks.get("checks", [])]
        if executed["exitCode"] != 0 or actual != expected:
            raise ValueError("The exact original record identity controls did not all pass")
        if (checks.get("scope") != result["scope"] or checks.get("actualSQLite") is not True
                or checks.get("originalReadMethods") is not True or checks.get("actualSearchEngine") is not False
                or checks.get("nativeUI") is not False or checks.get("fullApplicationBootstrap") is not False):
            raise ValueError("Component result does not preserve its actual execution boundary")
        after, _ = verified_inputs(root, args.source)
        if after != inputs:
            raise ValueError("Actual source changed during qualification")
        result["status"] = "PASS_9_ORIGINAL_RECORD_IDENTITY_CONTROLS"
        result["freeAfter"] = shutil.disk_usage(output).free
        return 0
    except Exception as error:
        result["status"] = "FAIL"
        result["error"] = str(error)
        print(str(error), file=sys.stderr)
        return 1
    finally:
        save(output / "RESULT.json", result)
        print(json.dumps({key: result.get(key) for key in ["status", "sourceSHA", "error"]}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
