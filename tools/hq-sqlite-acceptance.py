#!/usr/bin/env python3
"""Compile the entire original SQLiteDatabase.swift against actual installed SQLite.

No production database is modified. Failure/lock/interrupt tests use fresh
owned fixture databases. Optional source-db checks open mode=ro&immutable=1.
The default suites keep an unused fail-on-call ZSTD boundary. The book-nass
suite executes the whole original compressor against an authenticated original
pinned native archive; it never resolves or builds a replacement dependency.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import platform
import shutil
import sqlite3
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]
SOURCE_SQL = """SELECT CAST(l.id AS TEXT), CAST(l.bookId AS TEXT), CAST(l.lineIndex AS TEXT), b.title
FROM line l JOIN book b ON b.id = l.bookId WHERE l.bookId = 1 ORDER BY l.lineIndex, l.id LIMIT 5"""

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def book_copy_sources(owned, compressed_nass=False):
    """Project exact original members; unrelated provider admission is never substituted."""
    root_sql = ROOT / "Source/Features/Library/Database/Updater/BookUpdateMgr+SQLite.swift"
    root_import = ROOT / "Source/Features/Library/Database/Updater/BookUpdateMgr+Import.swift"
    root_manager = ROOT / "Source/Features/Library/Database/Updater/BookUpdateManager.swift"
    root_archive = ROOT / "Source/Core/Database/ArchiveDatabaseTools.swift"
    original = {path: path.read_text(encoding="utf-8")
                for path in (root_sql, root_import, root_manager, root_archive)}
    members = []

    def member(path, marker, optional=False):
        text = original[path]
        needle = "    " + marker
        if optional and needle not in text:
            return ""
        if text.count(needle) != 1:
            raise RuntimeError("Expected one original declaration: " + marker)
        start = text.index(needle)
        end = text.index("\n    }", start) + len("\n    }")
        declaration = text[start:end] + "\n"
        members.append({"path": str(path.relative_to(ROOT)), "marker": marker,
                        "start": start, "end": end,
                        "sha256": hashlib.sha256(declaration.encode()).hexdigest()})
        return declaration

    manager = original[root_manager]
    start = manager.index("    let sqliteTransient = unsafeBitCast(")
    end = manager.index("\n    )", start) + len("\n    )")
    property_source = manager[start:end] + "\n"
    members.append({"path": str(root_manager.relative_to(ROOT)), "marker": "let sqliteTransient",
                    "start": start, "end": end,
                    "sha256": hashlib.sha256(property_source.encode()).hexdigest()})
    body = ["import Foundation\nimport SQLite3\n",
            "final class BookUpdateManager {\n" + property_source + "}\n",
            "extension BookUpdateManager {\n"]
    for marker in ["func exec(", "func bindColumnValue(", "private func bindColumnText(",
                   "private func bindColumnBlob(", "func sqliteError("]:
        body.append(member(root_sql, marker, optional=marker.startswith("private func bindColumn")))
    for marker in ["private func copyRowsCompressingNass(", "private func bindCompressedNass("]:
        body.append(member(root_import, marker))
    body.append("""
    // Test-only access in the same file; the complete private original member above is unchanged.
    func hqCopyRows(db: OpaquePointer, sourceTable: String, targetTable: String,
                    columns: [ArchiveDatabaseTools.TableColumnInfo]) throws {
        try copyRowsCompressingNass(db: db, sourceTable: sourceTable,
                                   targetTable: targetTable, columns: columns)
    }
""")
    if compressed_nass:
        declaration = original[root_import].split("private func bindCompressedNass(", 1)[1].split("{", 1)[0]
        throwing = "throws" in declaration
        body.append("""
    // Test-only access; this invokes the complete original private binder above.
    func hqBindNass(from source: OpaquePointer, to target: OpaquePointer, column: Int32) throws {
        """ + ("try " if throwing else "") + """bindCompressedNass(from: source, to: target, colIndex: column)
    }
""")
    body.append("}\n")
    if not compressed_nass:
        body.append("""
extension ZstdDecompressor {
    static func compressData(_ value: String) -> Data? {
        fatalError("Compressed nass is outside this scalar-copy acceptance scope")
    }
}
""")
    body.append("enum ArchiveDatabaseTools {\n")
    body.append(member(root_archive, "struct TableColumnInfo"))
    body.append("    private enum SQL {\n")
    for key in ("beginTx", "commitTx", "rollbackTx"):
        matches = [line for line in original[root_archive].splitlines()
                   if line.startswith("        static let " + key + " = ")]
        if len(matches) != 1:
            raise RuntimeError("Expected one original transaction literal: " + key)
        body.append(matches[0] + "\n")
        members.append({"path": str(root_archive.relative_to(ROOT)), "marker": "SQL." + key,
                        "sha256": hashlib.sha256((matches[0] + "\n").encode()).hexdigest()})
    body.append("    }\n")
    for marker in ["static func withTransaction(", "static func makeCreateTableSQL(",
                   "private static func prepareStatement(", "private static func exec(",
                   "private static func sqliteError("]:
        body.append(member(root_archive, marker))
    body.append("}\n")
    generated = owned / "OriginalBookCopy.swift"
    generated.write_text("\n".join(body), encoding="utf-8")
    report = {
        "input_files": {str(path.relative_to(ROOT)): digest(path) for path in original},
        "exact_original_members": members,
        "generated_sha256": digest(generated),
        "test_only_owner_and_access_boundary": True,
        "provider_authentication_not_executed_or_bypassed": True,
        "compression_boundary_fails_on_call": not compressed_nass
    }
    return generated, report

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifacts-dir", type=Path, default=ROOT / "build/artifacts/sqlite-source")
    parser.add_argument("--source-db", action="append", type=Path, default=[])
    parser.add_argument("--suite", choices=("original", "text-binding", "fts-literal-near", "book-copy", "book-nass"), default="original")
    parser.add_argument("--zstd-archive", type=Path)
    args = parser.parse_args()
    artifacts = args.artifacts_dir.resolve()
    artifacts.mkdir(parents=True, exist_ok=True)
    owned = artifacts / ("owned-fixture-" + str(uuid.uuid4()))
    owned.mkdir()
    harnesses = {
        "original": "Tests/HQ/sqlite/SQLiteDatabaseAcceptance.swift",
        "text-binding": "Tests/HQ/sqlite/SQLiteDatabaseTextBindingAcceptance.swift",
        "fts-literal-near": "Tests/HQ/search/FTSLiteralNearAcceptance.swift",
        "book-copy": "Tests/HQ/sqlite/BookUpdateSQLiteCopyAcceptance.swift",
        "book-nass": "Tests/HQ/sqlite/BookUpdateCompressedNassAcceptance.swift",
    }
    sources = [
        ROOT / "Source/Core/Database/SQLiteDatabase.swift",
        ROOT / "Tests/HQ/sqlite/UnusedZstdBoundary.swift",
        ROOT / harnesses[args.suite],
    ]
    reference_sources = []
    if args.suite == "fts-literal-near":
        sources += [ROOT / name for name in [
            "Source/Core/SearchEngine/FtsQueryParser.swift",
            "Source/Core/SearchEngine/SearchMode.swift",
            "Source/Core/TextProcessing/String+Arabic.swift",
        ]]
        # Exact original declarations keep unrelated app UI outside this component check.
        mode_source = ROOT / "Source/LibraryBackend/LibraryBackendModels.swift"
        text_source = ROOT / "Source/Core/TextProcessing/String+TextCleaning.swift"
        modes, text = mode_source.read_text(), text_source.read_text()
        mode_start = "enum LibrarySearchMode:"
        mode_end = "\nenum LibrarySearchMatchMode:"
        method_start = "    func removingHarakat() -> String {"
        method_end = "\n    func removingHarakatWithEvents("
        if any(body.count(marker) != 1 for body, marker in [
            (modes, mode_start), (modes, mode_end), (text, method_start), (text, method_end)
        ]):
            raise RuntimeError("Original declaration projection boundaries changed")
        original_modes = modes[modes.index(mode_start):modes.index(mode_end, modes.index(mode_start))]
        original_method = text[text.index(method_start):text.index(method_end, text.index(method_start))]
        declarations = owned / "OriginalSearchDeclarations.swift"
        declarations.write_text("import Foundation\n" + original_modes
                                + "\nextension String {\n" + original_method + "\n}\n")
        sources.append(declarations)
        reference_sources = [mode_source, text_source]
    component_projection = None
    if args.suite in ("book-copy", "book-nass"):
        generated, component_projection = book_copy_sources(owned, compressed_nass=args.suite == "book-nass")
        sources.append(generated)
    zstd_reuse = None
    if args.suite == "book-nass":
        if sys.platform != "darwin" or args.zstd_archive is None:
            raise RuntimeError("book-nass requires Apple and the authenticated original pinned Zstd archive")
        archive = args.zstd_archive.resolve(strict=True)
        expected_archive = "3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790"
        expected_result = "6e17485d7587f8612d5734db577e9179b7c499944f7c9184210ef2f737a85b04"
        expected_manifest = "8c04744f44692769db52d10e88622664e63e28f746eef2e71943ec7bab2198fe"
        dependency_result = archive.parent / "RESULT.json"
        dependency_manifest = archive.parent.parent / "dependency-source01/MANIFEST.json"
        if digest(archive) != expected_archive or digest(dependency_result) != expected_result or digest(dependency_manifest) != expected_manifest:
            raise RuntimeError("The retained original Zstd artifact or custody receipt changed")
        manifest = json.loads(dependency_manifest.read_text())
        lock = json.loads((ROOT / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved").read_text())
        pins = lock["pins"] if "pins" in lock else lock["object"]["pins"]
        pin = "f8745da6ff1ad1e7bab384bd1f9d742439278e99"
        if not any(row["state"].get("revision") == pin for row in pins):
            raise RuntimeError("The application no longer pins the authenticated Zstd source")
        if manifest["pin"] != pin or len(manifest["entries"]) != 74:
            raise RuntimeError("Unexpected original Zstd source manifest")
        for row in manifest["entries"]:
            source = dependency_manifest.parent / "source" / row["path"]
            if digest(source) != row["sha256"] or source.stat().st_size != row["bytes"]:
                raise RuntimeError("Original Zstd source custody changed: " + row["path"])
        result = json.loads(dependency_result.read_text())
        if result["exit"] != 0 or not result["source_inputs_unchanged_after"] or result["archive_sha256"] != expected_archive:
            raise RuntimeError("Original Zstd native compilation did not pass")
        zstd_reuse = {"archive": str(archive), "archive_sha256": expected_archive,
                      "archive_bytes": archive.stat().st_size, "pin": pin,
                      "build_result_sha256": expected_result, "source_manifest_sha256": expected_manifest,
                      "original_source_files_verified": len(manifest["entries"]),
                      "native_dependency_rebuilt": False}
        sources.remove(ROOT / "Tests/HQ/sqlite/UnusedZstdBoundary.swift")
        sources.extend(ROOT / relative for relative in (
            "Source/Core/Database/ZstdDecompressor.swift",
            "Source/Core/Database/ZSTDContextWrapper.swift",
            "Source/Core/Database/ZstdShim.swift",
            "Source/Core/Configuration/AppLogger.swift",
        ))
    compiler = shutil.which("swiftc")
    if compiler is None:
        raise RuntimeError("An existing Swift compiler is required; no toolchain installation is performed")
    command = [compiler, "-parse-as-library", "-swift-version", "6",
               "-Xfrontend", "-strict-concurrency=complete"]
    control_sources = []
    control_command = None
    control_inputs = None
    link_inputs = []
    if os.name == "nt":
        sdk_root = Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "Windows Kits/10"
        sdks = sorted((sdk_root / "Include").glob("*"), key=lambda p: p.name, reverse=True)
        sdk = next((p for p in sdks if (p / "um/winsqlite/winsqlite3.h").is_file()), None)
        if sdk is None:
            raise RuntimeError("Installed Windows SDK winsqlite headers required")
        module = owned / "SQLite3"
        module.mkdir()
        header = (sdk / "um/winsqlite/winsqlite3.h").as_posix()
        (module / "module.modulemap").write_text(
            'module SQLite3 [system] { header "' + header + '" link "winsqlite3" export * }\n',
            encoding="utf-8")
        command += ["-I", str(owned), "-L", str(sdk_root / "Lib" / sdk.name / "um/x64")]
    elif sys.platform == "darwin":
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
        c_compiler = subprocess.check_output(["xcrun", "--find", "clang"], text=True).strip()
        if Path(c_compiler).resolve().parent != Path(compiler).resolve().parent:
            raise RuntimeError("The SQLite control requires the same installed Apple C and Swift toolchain")
        control_header = ROOT / "Tests/HQ/sqlite/SQLiteMemoryStatusControl.h"
        control_source = ROOT / "Tests/HQ/sqlite/SQLiteMemoryStatusControl.c"
        control_object = owned / "SQLiteMemoryStatusControl.o"
        control_sources = [control_source, control_header]
        control_command = [c_compiler, "-std=c11", "-Wall", "-Wextra", "-Werror",
                           "-isysroot", sdk, "-c", str(control_source), "-o", str(control_object)]
        control_inputs = {
            "compiler": str(Path(c_compiler).resolve()),
            "compiler_sha256": digest(Path(c_compiler).resolve()),
            "sdk": sdk,
            "sqlite_header_sha256": digest(Path(sdk) / "usr/include/sqlite3.h"),
            "sqlite_link_stub_sha256": digest(Path(sdk) / "usr/lib/libsqlite3.tbd"),
            "command": control_command,
            "purpose": "Test-only fixed-signature call to original sqlite3_config before initialization",
        }
        command += ["-sdk", sdk, "-import-objc-header", str(control_header)]
        link_inputs = [str(control_object)]
    else:
        raise RuntimeError("This focused harness currently supports installed Windows or Apple toolchains")
    if zstd_reuse is not None:
        link_inputs.append(zstd_reuse["archive"])
    executable = owned / ("sqlite-acceptance.exe" if os.name == "nt" else "sqlite-acceptance")
    command += [str(p) for p in sources] + link_inputs + ["-o", str(executable)]
    oracles = []
    for index, database in enumerate(args.source_db):
        database = database.resolve(strict=True)
        uri = database.as_uri() + "?mode=ro&immutable=1"
        with sqlite3.connect(uri, uri=True) as connection:
            expected = connection.execute(SOURCE_SQL).fetchall()
        if not expected:
            raise RuntimeError("Actual source book1 is missing; do not substitute synthetic source rows")
        oracles.append({"label": str(index), "uri": uri, "expected": expected})
    oracle_path = owned / "source-oracles.json"
    oracle_path.write_text(json.dumps(oracles, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    compiler_version = subprocess.check_output([compiler, "--version"], text=True, encoding="utf-8")
    report = {
        "observed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "host": platform.platform(), "swift": compiler_version.strip(),
        "suite": args.suite,
        "source_sha": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "source_files": {str(p.relative_to(ROOT)).replace("\\", "/"): digest(p) for p in sources + control_sources},
        "source_reference_files": {p.relative_to(ROOT).as_posix(): digest(p) for p in reference_sources},
        "command": command, "compile_exit": None,
        "owned_fixture": str(owned), "real_source_readonly_count": len(oracles),
        "native_ui_executed": 0, "physical_device_executed": 0,
        "sqlite_is_real": True, "zstd_boundary_is_unexecuted": args.suite != "book-nass",
    }
    if zstd_reuse is not None:
        report["reused_original_zstd_native"] = zstd_reuse
    if component_projection is not None:
        report["component_source_projection"] = component_projection
    if control_command is not None:
        control_build = subprocess.run(control_command, cwd=ROOT, capture_output=True,
                                       text=True, encoding="utf-8", timeout=30)
        (artifacts / "control-compile.log").write_text(control_build.stdout + control_build.stderr, encoding="utf-8")
        control_inputs["compile_exit"] = control_build.returncode
        report["memory_status_control"] = control_inputs
        if control_build.returncode != 0:
            report["status"] = "FAILED_CONTROL_SETUP"
            (artifacts / "RESULT.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(control_build.stderr[-6000:])
            return control_build.returncode
        control_inputs["object_sha256"] = digest(control_object)
    build = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", timeout=150)
    (artifacts / "compile.log").write_text(build.stdout + build.stderr, encoding="utf-8")
    report["compile_exit"] = build.returncode
    result = build.returncode
    if build.returncode == 0:
        run = subprocess.run([str(executable), str(owned), str(oracle_path)], cwd=ROOT,
                             capture_output=True, text=True, encoding="utf-8", timeout=90)
        (artifacts / "tests.log").write_text(run.stdout + run.stderr, encoding="utf-8")
        result = run.returncode
        report["execute_exit"] = run.returncode
        if (owned / "RESULT.json").exists():
            report["actual_sqlite"] = json.loads((owned / "RESULT.json").read_text(encoding="utf-8"))
        print(run.stdout)
        if run.stderr:
            print(run.stderr[-3000:])
    else:
        print(build.stderr[-6000:])
    report["status"] = "EXECUTED_PASS_ACTUAL_SQLITE" if result == 0 else "FAILED"
    (artifacts / "RESULT.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({k:report[k] for k in ["status", "compile_exit", "owned_fixture", "source_files"]}, ensure_ascii=False))
    return result

if __name__ == "__main__":
    raise SystemExit(main())
