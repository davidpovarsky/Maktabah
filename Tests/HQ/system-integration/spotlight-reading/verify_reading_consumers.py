#!/usr/bin/env python3
"""Focused original reading consumer controls; no Apple/native acceptance claim.

Uses actual SQLite and original reading/identity/provider methods, with explicit
platform/session admission boundaries and a disposable synthetic source database.
Reuses hash-verified Core modules from the completed catalog qualification.
Never rebuilds or reruns the prior catalog / Hybrid / indexing controls.
"""
import argparse, datetime, hashlib, json, pathlib, re, shutil, sqlite3, subprocess, sys

parser = argparse.ArgumentParser()
parser.add_argument("--swiftc", type=pathlib.Path, required=True)
parser.add_argument("--output", type=pathlib.Path, required=True)
parser.add_argument("--core-receipt", type=pathlib.Path, required=True)
parser.add_argument("--zstd-header", type=pathlib.Path, required=True)
parser.add_argument("--baseline", action="store_true")
parser.add_argument("--core-override", type=pathlib.Path, help="Independent owner build RESULT.json for the sole ActionExecutor truncation fix")
parser.add_argument("--only", action="append", default=[], help="Exact new control name; leave accepted controls untouched")
parser.add_argument("--identity-source", type=pathlib.Path, help="Exact reviewed API prerequisite worktree; required for candidate")
args = parser.parse_args()
repo = pathlib.Path(__file__).resolve().parents[4]
ref = "0cf84851f062f0d689a718665907fa5419ee7f5a"
output = args.output.resolve()
if output.exists(): raise SystemExit("Use a new output path; prior receipts are immutable.")
output.mkdir(parents=True)
test_dir = pathlib.Path(__file__).resolve().parent
env = dict(__import__("os").environ, GIT_NO_LAZY_FETCH="1")
def git(*parts):
    return subprocess.check_output(["git", "-C", str(repo), *parts], env=env)
def sha(data): return hashlib.sha256(data).hexdigest()
report = {
    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "head": git("rev-parse", "HEAD").decode().strip(),
    "source_baseline": ref,
    "baseline_execution": args.baseline,
    "native_runtime_executed": False,
    "whole_app_compiled": False,
    "prior_catalog_or_hybrid_controls_rerun": False,
    "actual_sqlite_and_original_reading_unit_service": True,
    "provider_ios_branch_selected_for_linux": True,
    "original_inputs": {}, "method_slices": {}, "boundary_inputs": {}, "commands": [],
}
def source(path, working=False):
    p = repo / path
    data = p.read_bytes() if working and not args.baseline else git("show", ref + ":" + path)
    report["original_inputs"][path] = sha(data)
    return data.decode()
def write(name, text):
    p = output / "inputs" / name
    p.parent.mkdir(parents=True, exist_ok=True); p.write_text(text)
    return p
def method(text, signature):
    start = text.index("    " + signature)
    match = re.search(r"^    }\n", text[start:], re.M)
    if not match: raise RuntimeError(signature)
    return text[start:start + match.end()]
def selected_ios(text, signature):
    raw = method(text, signature)
    report["method_slices"][signature] = {"original_slice_sha256": sha(raw.encode())}
    start = raw.index("        #if os(iOS)\n")
    end = raw.rindex("        #else\n")
    selected = raw[:start] + raw[start + len("        #if os(iOS)\n"):end] + "    }\n"
    report["method_slices"][signature]["selected_body_sha256"] = sha(selected.encode())
    return selected
def declaration(text, marker):
    assert text.count(marker) == 1, marker
    start = text.index(marker); brace = text.index("{", start); depth = 0
    for end in range(brace, len(text)):
        if text[end] == "{": depth += 1
        elif text[end] == "}":
            depth -= 1
            if depth == 0: return text[start:end + 1]
    raise RuntimeError("Unclosed declaration: " + marker)
def prerequisite(path):
    assert args.identity_source is not None, "Candidate requires immutable actual API prerequisite"
    manifest_path = args.identity_source / "MANIFEST.json"
    manifest = json.loads(manifest_path.read_text())
    row, = [row for row in manifest["files"] if row["path"] == path]
    p = args.identity_source / pathlib.Path(row["retainedPath"]).name
    data = p.read_bytes()
    assert sha(data) == row["sha256"], "API prerequisite differs from immutable manifest: " + path
    report["prerequisite_manifest_sha256"] = sha(manifest_path.read_bytes())
    report["prerequisite_base"] = manifest["base"]
    report.setdefault("prerequisite_inputs", {})[str(p)] = sha(data)
    return data.decode()
def boundary(path):
    data = (test_dir / path).read_bytes()
    report["boundary_inputs"][path] = sha(data)
    return data.decode()
def run(name, command):
    result = subprocess.run(list(map(str, command)), capture_output=True, text=True, env=env)
    log = output / (name + ".log")
    log.write_text(result.stdout + result.stderr)
    report["commands"].append({"name": name, "command": list(map(str, command)),
                              "exit_code": result.returncode, "log_sha256": sha(log.read_bytes())})
    print(json.dumps({"name": name, "exit_code": result.returncode,
                      "diagnostic": (result.stdout + result.stderr)[-10000:]}), flush=True)
    return result

try:
    receipt = json.loads(args.core_receipt.read_text())
    for path, expected in receipt["dependency_sha256"].items():
        if sha(git("show", ref + ":" + path)) != expected:
            raise RuntimeError("Core dependency differs from retained build: " + path)
    objects = [pathlib.Path(p) for p in receipt["linked_original_objects_sha256"]]
    for p in objects:
        if sha(p.read_bytes()) != receipt["linked_original_objects_sha256"][str(p)]:
            raise RuntimeError("Retained object differs: " + str(p))
    modules = objects[0].parent
    report["reused_core_receipt_sha256"] = sha(args.core_receipt.read_bytes())
    report["reused_core_dependencies"] = receipt["dependency_sha256"]
    report["reused_core_object_sha256"] = receipt["linked_original_objects_sha256"]
    core_modules = modules
    if args.core_override:
        override_bytes = args.core_override.read_bytes()
        override = json.loads(override_bytes)
        assert override["exit_code"] == 0 and override["sources_unchanged"] and override["native_executions"] == 0
        manifest_path = args.core_override.parent / "SOURCE-MANIFEST.json"
        manifest_bytes = manifest_path.read_bytes()
        assert sha(manifest_bytes) == override["source_manifest_sha256"]
        manifest = json.loads(manifest_bytes)
        changed = [path for path, expected in manifest.items() if sha(git("show", ref + ":" + path)) != expected]
        executor_path = "Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift"
        assert changed == [executor_path], "Only original ActionExecutor truncation predicate may differ"
        assert manifest[executor_path] == "68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7"
        core_modules = pathlib.Path(override["products_directory"])
        for path, expected in override["artifacts"].items():
            assert sha((core_modules / path).read_bytes()) == expected, "New Core artifact changed: " + path
        objects = [core_modules / p.name if p.name == "OtzariaActionCore.o" else p for p in objects]
        report["independent_core_override"] = {
            "receipt": str(args.core_override), "receipt_sha256": sha(override_bytes),
            "source_manifest_sha256": sha(manifest_bytes), "source_delta": changed,
            "source_sha256": override["source_sha256"], "artifacts": override["artifacts"],
            "core_compiled_by_this_runner": False,
        }
    report["linked_core_object_sha256"] = {str(p): sha(p.read_bytes()) for p in objects}
    report["reused_module_sha256"] = {
        p.name: sha(p.read_bytes()) for p in modules.glob("*.swiftmodule") if p.is_file()
    }
    report["compiler"] = subprocess.check_output([str(args.swiftc), "--version"], text=True).strip()
    report["zstd_header_sha256"] = sha(args.zstd_header.read_bytes())
    files = []
    full = [
        "Source/LibraryBackend/LibraryBackendModels.swift",
        "Source/LibraryBackend/LibraryBackendProtocols.swift",
        "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
        "Source/LibraryBackend/LibraryTextSectionWindow.swift",
        "Source/Sefaria/Domain/SefariaModels.swift",
        "Source/Sefaria/Offline/SefariaExportModels.swift",
        "Source/Sefaria/Reading/SefariaHybridCatalogStore.swift",
        "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
        "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
        "Source/Core/Database/SQLiteDatabase.swift",
        "Source/Core/TextProcessing/StringInterner.swift",
        "Source/Core/TextProcessing/String+Arabic.swift",
        "Source/Features/Library/Models/BooksData.swift",
        "Source/Features/Reader/Models/TOC.swift",
        "Source/Otzaria/Core/OtzariaSQLiteError.swift",
        "Source/Otzaria/Core/OtzariaSQLiteStatement.swift",
        "Source/Otzaria/Core/String+OtzariaText.swift",
        "Source/Otzaria/Data/OtzariaSchema.swift",
        "Source/Otzaria/Domain/OtzariaModels.swift",
        "Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift",
        "Source/Otzaria/Reading/OtzariaLineAnchor.swift",
        "Source/Otzaria/Reading/OtzariaReadingUnit.swift",
        "Source/Otzaria/Reading/OtzariaReadingUnitDescriptor.swift",
        "Source/Otzaria/Reading/OtzariaReadingUnitService.swift",
        "Source/Otzaria/Reading/OtzariaRelationshipClassifier.swift",
    ]
    for path in full: files.append(write(path, source(path)))
    cleaning = source("Source/Core/TextProcessing/String+TextCleaning.swift")
    removing = method(cleaning, "func removingHarakat()")
    report["method_slices"]["func removingHarakat()"] = {"original_slice_sha256": sha(removing.encode())}
    files.append(write("OriginalBookTextDependency.swift", "import Foundation\nextension String {\n" + removing + "}\n"))
    service_path = "Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift"
    service = source(service_path, working=True)
    files.append(write(service_path, service))
    source("Source/ChavrusaText/SystemIntegration/Spotlight/Routing/MaktabahSpotlightRouter.swift", working=True)
    provider = source("Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift")
    provider_methods = selected_ios(provider, "func section(at ")
    provider_methods += selected_ios(provider, "func tableOfContents(for ")
    provider_methods += method(provider, "func navigationItems(for ")
    provider_methods += method(provider, "func normalizedLocator(")
    report["method_slices"]["func normalizedLocator("] = {"original_slice_sha256": sha(method(provider, "func normalizedLocator(").encode())}
    report["method_slices"]["func navigationItems(for "] = {
        "original_slice_sha256": sha(method(provider, "func navigationItems(for ").encode())
    }
    files.append(write("OriginalProviderMethods.swift", "import Foundation\nstruct OtzariaGenericBackendAdapter {\n" + provider_methods + "}\n"))
    identity = provider[provider.index("enum OtzariaSearchHitIdentity {"):]
    files.append(write("OriginalSearchIdentity.swift", "import Foundation\n" + identity))
    report["method_slices"]["OtzariaSearchHitIdentity"] = {"original_slice_sha256": sha(identity.encode())}
    mapper_source = source("Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift")
    mapper = mapper_source[:mapper_source.index("struct OtzariaInspectorRelationshipsProvider:")]
    files.append(write("OriginalInspectorMapper.swift", mapper))
    report["method_slices"]["OtzariaInspectorDocumentMapper"] = {"original_slice_sha256": sha(mapper.encode())}
    sidecache_source = source("Source/Otzaria/Reading/OtzariaMaktabahBridge+LineAnchors.swift")
    sidecache = sidecache_source[:sidecache_source.index("extension OtzariaMaktabahBridge {")]
    files.append(write("OriginalReadingUnitSideCache.swift", sidecache))
    report["method_slices"]["OtzariaReadingUnitSideCache"] = {"original_slice_sha256": sha(sidecache.encode())}
    bridge = source("Source/Otzaria/App/OtzariaAppContainer.swift")
    signatures = ["func generationSnapshot()", "func withDatabase<", "func fetchAllBooks()",
                  "func fetchBook(byId ", "func resolveBook(stableKey: ", "func getTOCEntries(for ",
                  "func withReadingUnitService<", "func withCachedReadingUnit("]
    pieces = []
    for signature in signatures:
        if signature == "func generationSnapshot()":
            text = next(line + "\n" for line in bridge.splitlines() if line.startswith("    " + signature))
        else: text = method(bridge, signature)
        report["method_slices"][signature] = {"original_slice_sha256": sha(text.encode())}
        pieces.append(text)
    reading_boundary = boundary("ReadingSourceBoundary.swift")
    assert reading_boundary.count("    // ORIGINAL_BRIDGE_METHODS") == 1
    reading_boundary = reading_boundary.replace("    // ORIGINAL_BRIDGE_METHODS", "\n".join(pieces))
    files.append(write("ReadingSourceBoundary.swift", reading_boundary))
    # Reuse established unrelated framework/extension composition boundaries.
    old_path = "Tests/HQ/system-integration/spotlight/BackgroundCatalogProviderBoundary.swift"
    old_boundary = source(old_path)
    coordinator_start = old_boundary.index("@MainActor final class BackendCoordinator {")
    coordinator_end = old_boundary.index("@MainActor enum BackendComposition", coordinator_start)
    old_boundary = old_boundary[:coordinator_start] + old_boundary[coordinator_end:]
    bridge_start = old_boundary.index("final class OtzariaMaktabahBridge: Sendable {")
    bridge_end = old_boundary.index("enum ITorahSharedContainer {", bridge_start)
    old_boundary = old_boundary[:bridge_start] + old_boundary[bridge_end:]
    if not args.baseline:
        facade_start = old_boundary.index("@MainActor final class ActionBackendCoordinatorFacade:")
        facade_end = old_boundary.index("enum ITorahSharedContainer {", facade_start)
        old_boundary = old_boundary[:facade_start] + old_boundary[facade_end:]
        actual_facade = prerequisite("Source/Otzaria/Actions/Integration/ActionBackendCoordinatorFacade.swift")
        actual_live = prerequisite("Source/Otzaria/Actions/Integration/ActionLiveBackendBridge.swift")
        files.append(write("FullActualPublicIdentityFacade.swift", actual_facade))
        identity = declaration(actual_live, "private enum ActionLiveOtzariaWorkIdentity")
        forwarded = method(actual_live, "static func publicReference(for ")
        report["method_slices"]["ActionLiveOtzariaWorkIdentity"] = {"original_slice_sha256": sha(identity.encode())}
        report["method_slices"]["ActionLiveBackendBridge.publicReference"] = {"original_slice_sha256": sha(forwarded.encode())}
        factory = boundary("ReadingActualFacadeComposition.swift")
        assert factory.count("// ORIGINAL_LIVE_IDENTITY") == 1
        assert factory.count("    // ORIGINAL_FOREGROUND_FORWARDER") == 1
        factory = factory.replace("// ORIGINAL_LIVE_IDENTITY", identity)
        factory = factory.replace("    // ORIGINAL_FOREGROUND_FORWARDER", forwarded)
        files.append(write("ReadingActualFacadeComposition.swift", factory))
        files.append(write("ReadingActionPublicationBoundary.swift", boundary("ReadingActionPublicationBoundary.swift")))
    files.append(write("PlatformBoundary.swift", old_boundary))
    files.append(write("ReadingConsumerAcceptance.swift", boundary("ReadingConsumerAcceptance.swift")))

    database = output / "reading-source.sqlite"
    db = sqlite3.connect(database)
    db.executescript("""
      CREATE TABLE book(id INTEGER PRIMARY KEY,title TEXT,categoryId INTEGER,orderIndex INTEGER,
                        totalLines INTEGER,heShortDesc TEXT,filePath TEXT,fileType TEXT);
      CREATE TABLE book_author(bookId INTEGER,authorId INTEGER);
      CREATE TABLE line(id INTEGER PRIMARY KEY,bookId INTEGER,lineIndex INTEGER,content TEXT,heRef TEXT);
      CREATE TABLE tocText(id INTEGER PRIMARY KEY,text TEXT);
      CREATE TABLE tocEntry(id INTEGER PRIMARY KEY,parentId INTEGER,level INTEGER,textId INTEGER,
                            lineId INTEGER,bookId INTEGER,lineIndex INTEGER);
      CREATE TABLE line_toc(lineId INTEGER,tocEntryId INTEGER);
    """)
    books = [(31, "תנ״ך/ספר.txt", [3, 7, 11]),
             (32, None, [0, 4]), (33, "תנ״ך/בלי-תוכן.txt", [0, 8]),
             (34, None, [17, 19]), (35, "אחר/ספר.txt", [3]),
             (36, None, [2]), (37, None, [])]
    for id_, path, lines in books:
        db.execute("INSERT INTO book VALUES(?,?,?,?,?,?,?,?)",
                   (id_, "ספר " + str(id_), 1, id_, len(lines), "", path, "txt"))
        for line in lines:
            text = ("א" * 40000) if id_ == 36 else f"תוכן מקורי {id_}:{line}"
            db.execute("INSERT INTO line VALUES(?,?,?,?,?)",
                       (id_ * 100 + line, id_, line, text, f"מקור {id_}:{line}"))
    db.execute("INSERT INTO tocText VALUES(1,'פרק א')")
    db.execute("INSERT INTO tocEntry VALUES(1,NULL,1,1,3103,31,3)")
    for line in [3, 7, 11]: db.execute("INSERT INTO line_toc VALUES(?,1)", (3100 + line,))
    db.commit(); db.close()
    report["fixture_database_sha256"] = sha(database.read_bytes())
    report["fixture_database_contains_user_data"] = False
    empty_database = output / "empty-reading-source.sqlite"
    shutil.copyfile(database, empty_database)
    empty = sqlite3.connect(empty_database)
    for table in ["line_toc", "tocEntry", "tocText", "line", "book_author", "book"]:
        empty.execute("DELETE FROM " + table)
    empty.commit(); empty.close()
    report["empty_fixture_database_sha256"] = sha(empty_database.read_bytes())

    sqlite_module = output / "SQLite3"
    sqlite_module.mkdir()
    (sqlite_module / "module.modulemap").write_text('module SQLite3 [system] { header "/usr/include/sqlite3.h" link "sqlite3" export * }\n')
    executable = output / "reading-consumer-controls"
    command = [args.swiftc, "-swift-version", "6", "-parse-as-library", "-D", "MAKTABAH_EXTENSION"]
    if "enum MaktabahOriginalReadingUnit {" in service: command += ["-D", "FIXED_READING_UNIT"]
    command += ["-module-cache-path", output / "ModuleCache", "-Xcc", "-fmodules-cache-path=" + str(output / "ModuleCache"),
                "-I", core_modules, "-I", modules, "-I", sqlite_module, "-import-objc-header", args.zstd_header,
                "-Xlinker", "-l:libzstd.so.1", "-o", executable] + files + objects
    report["compiled_source_sha256"] = {str(p): sha(p.read_bytes()) for p in files}
    compiled = run("compile-original-reading-consumers", command)
    if compiled.returncode:
        report["exit_code"] = compiled.returncode
        raise SystemExit(compiled.returncode)
    for bundle in core_modules.glob("OtzariaActionCore_OtzariaActionCore.*"):
        if bundle.is_dir(): shutil.copytree(bundle, output / bundle.name)
    report["selected_controls"] = args.only
    runtime = run("reading-consumer-controls", [executable, database] + args.only)
    try:
        marker = runtime.stdout.rfind("\n{\n") + 1
        report["result"] = json.loads(runtime.stdout[marker:])
    except json.JSONDecodeError:
        report["unexpected_output"] = runtime.stdout[-4000:]
    report["exit_code"] = runtime.returncode
    report["prerequisite_inputs_unchanged"] = all(sha(pathlib.Path(p).read_bytes()) == value for p, value in report.get("prerequisite_inputs", {}).items())
    assert sha(empty_database.read_bytes()) == report["empty_fixture_database_sha256"], "Empty source fixture was mutated"
    if sha(database.read_bytes()) != report["fixture_database_sha256"]:
        raise RuntimeError("Read-only source fixture was mutated during controls.")
    raise SystemExit(runtime.returncode)
finally:
    report["runner_sha256"] = sha(pathlib.Path(__file__).read_bytes())
    (output / "RESULT.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
