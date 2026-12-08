#!/usr/bin/env python3
"""Original TOC selection recovery with a real disposable shared identity DB.

Fifteen complete original Swift files are compiled, including BookTOCViewModel,
LegacyIdentityRegistry, LegacyIdentitySharedDatabase, SQLiteDatabase and the
original storage error/lease file. The original removingHarakat member is the
only partial utility input. Registry.shared receives only a reversible fresh
UserDefaults suite substitution and a test-only observational drain appendix.

A second original SQLiteDatabase connection temporarily renames ONLY the new
fixture's identity table. The original registry then throws a real SQLite error
and the original selectStructure catch publishes failure. Restoring that table
allows the same original selection method to retry. No error state is seeded.
Provider/book-loader/decompression declarations fail if called; no backend,
compressed data, App, mounted UI, system menu, user DB or original suite runs.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import time
import uuid

SOURCE_PATHS = [
    "Source/Features/Reader/ViewModel/BookTOCViewModel.swift",
    "Source/Features/Reader/Models/TOCNode.swift",
    "Source/Features/Reader/Models/TOC.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/ChavrusaText/Navigation/TOCReadingLocationTracker.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/String+TextCleaning.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/LegacyIdentitySharedDatabase.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift",
]
REFERENCE_PATHS = [
    "Source/Features/Reader/iOS/Toolbar/iOSTOCView.swift",
    "Source/ChavrusaText/SystemIntegration/Menus/MaktabahSystemMenuActions.swift",
]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def member(source: str, signature: str) -> str:
    assert source.count(signature) == 1, signature
    start = source.index(signature)
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError("Unclosed original member: " + signature)


BOUNDARIES = r'''
import Foundation

// These unused ports permit the complete original model to typecheck.
// Selection never loads a book or calls a backend. Every operation fails shut.
struct BookConnection: Sendable {}
actor TOCLoaderRefCount {
    init(connFactory: @escaping @Sendable () -> BookConnection) {}
    func acquire(book: BooksData) -> Task<[TOCNode], Error> {
        fatalError("Unqualified original book loading was called")
    }
    func release(bookId: Int) { fatalError("Unqualified loader release was called") }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        fatalError("Unqualified backend transport was called")
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        fatalError("Unqualified backend transport was called")
    }
}
// The complete SQLiteDatabase source includes an unrelated compressed-column
// helper. Registry SQL uses ordinary text/integer columns, never this endpoint.
enum ZstdDecompressor {
    static func decompressData(from value: UnsafeRawBufferPointer?) -> String {
        fatalError("Unqualified compressed-column decompression was called")
    }
}
'''

REGISTRY_INSPECTION = r'''
// Test-only readback of original private state. The gate waits behind prior
// scheduled work on the original queue; it neither cancels nor rewrites it.
struct RegistryFixtureState: Codable {
    let scheduled: Bool
    let mutation: UInt64
    let persisted: UInt64
    let sharedStorageActive: Bool
    var isQuiescent: Bool { !scheduled && mutation == persisted }
}
extension LegacyIdentityRegistry {
    func fixtureDrainAndObservePersistence() -> RegistryFixtureState {
        let gate = DispatchSemaphore(value: 0)
        persistenceQueue.asyncAfter(deadline: .now() + persistenceDelay) { gate.signal() }
        gate.wait()
        persistenceQueue.sync {}
        return lock.synchronized {
            RegistryFixtureState(scheduled: persistenceScheduled,
                mutation: mutationGeneration, persisted: persistedGeneration,
                sharedStorageActive: sharedDatabase != nil)
        }
    }
}
'''

DRIVER = r'''
import Foundation
import SQLite3

@main @MainActor struct TOCErrorRecoveryControls {
    struct Check: Codable { let group: String; let name: String; let passed: Bool }
    struct Fault: Codable { let group: String; let type: String; let message: String }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let faults: [Fault]
        let sqliteVersion: String
        let fixtureDatabase: String
        let registryBeforeCleanup: RegistryFixtureState?
        let registryAfterCleanup: RegistryFixtureState?
        let suiteKeysBeforeCleanup: [String]
        let suiteKeysAfterCleanup: [String]
        let qualification: String
    }
    struct SetupError: Error { let message: String }
    struct DataState: Equatable {
        let selected: String
        let nodes: [ObjectIdentifier]
        let ranges: [String]
        let cache: [ObjectIdentifier?]
    }
    struct Callback {
        let structure: String
        let items: [LibraryNavigationItem]
        let healthy: Bool
        let loaded: Bool
        let coherent: Bool
    }
    static var checks: [Check] = []
    static var faults: [Fault] = []
    static var setupErrors: [String] = []

    static func check(_ group: String, _ name: String, _ passed: Bool) {
        checks.append(.init(group: group, name: name, passed: passed))
    }
    static func require(_ passed: Bool, _ message: String) throws {
        if !passed { throw SetupError(message: message) }
    }
    static func nodes(_ roots: [TOCNode]) -> [TOCNode] {
        roots.flatMap { [$0] + nodes($0.children) }
    }
    static func state(_ model: BookTOCViewModel) -> DataState {
        let all = nodes(model.tocNodes)
        return .init(selected: model.selectedStructureID, nodes: all.map(ObjectIdentifier.init),
            ranges: model.tocRanges.map { "\($0.start):\($0.end):\(ObjectIdentifier($0.node))" },
            cache: all.map { model.findNodeById($0.id).map(ObjectIdentifier.init) })
    }
    static func coherent(_ model: BookTOCViewModel) -> Bool {
        let all = nodes(model.tocNodes)
        return model.tocRanges.count == all.count
            && model.tocRanges.allSatisfy { $0.start == $0.node.id && $0.end == $0.node.id }
            && all.allSatisfy { model.findNodeById($0.id) === $0 }
    }
    static func locator(_ backend: BackendID, _ number: Int) -> TextLocator {
        let key = "TOC-recovery-\(backend.rawValue)"
        return .init(backend: backend, workKey: key,
            position: backend == .otzaria ? .legacyLine(number) : .canonicalRef("\(key) \(number)"))
    }
    static func structures(_ backend: BackendID) -> [LibraryNavigationStructure] {
        let old = LibraryTOCNode(locator: locator(backend, 10), title: "ישן", children: [
            .init(locator: locator(backend, 11), title: "פרק קודם", children: [])])
        let new = LibraryTOCNode(locator: locator(backend, 20), title: "חדש", children: [
            .init(locator: locator(backend, 21), title: "פרק ראשון", children: []),
            .init(locator: locator(backend, 22), title: "ענף", children: [
                .init(locator: locator(backend, 23), title: "פרק שני", children: [])])])
        let other = LibraryTOCNode(locator: locator(backend, 24), title: "פרק שלישי", children: [])
        return [
            .init(id: "old", title: "מקורי", nodes: [old]),
            .init(id: "new", title: "חלופי", nodes: [new, other]),
            .init(id: "empty", title: "ריק", nodes: []),
        ]
    }
    static func storedRows(_ db: SQLiteDatabase, archived: Bool = false) throws -> [String] {
        let table = archived ? "fixture_qualified_identities" : "qualified_identities"
        return try db.fetch(query: "SELECT identity_key, surrogate, locator FROM \(table) ORDER BY identity_key;",
            mapping: { "\($0.string(at: 0) ?? "")|\($0.int64(at: 1))|\($0.string(at: 2) ?? "")" })
    }
    static func hideTable(_ db: SQLiteDatabase) throws {
        try db.execute(query: "ALTER TABLE qualified_identities RENAME TO fixture_qualified_identities;")
    }
    static func restoreTable(_ db: SQLiteDatabase) throws {
        try db.execute(query: "ALTER TABLE fixture_qualified_identities RENAME TO qualified_identities;")
    }
    static func run(_ backend: BackendID, database: SQLiteDatabase) throws {
        let prefix = backend.rawValue
        let model = BookTOCViewModel(connFactory: { BookConnection() })
        model.navigationStructures = structures(backend)
        var callbacks: [Callback] = []
        var loadedCallbacks = 0
        var loadingCallbacks: [Bool] = []
        model.onTOCLoaded = { _ in loadedCallbacks += 1 }
        model.onTOCLoadingStateChanged = { loadingCallbacks.append($0) }
        model.onStructureChanged = { [weak model] items in
            guard let model else { fatalError("Unexpected receiver lifetime") }
            callbacks.append(.init(structure: model.selectedStructureID, items: items,
                healthy: model.loadFailure == nil, loaded: model.loadingStatus == .loaded,
                coherent: coherent(model)))
        }
        model.selectStructure(id: "old")
        let initial = state(model)
        let oldIDs = nodes(model.tocNodes).map(\.id)
        check(prefix + ".normal", "original selection and tree", model.selectedStructureID == "old" && nodes(model.tocNodes).count == 2)
        check(prefix + ".normal", "original conversion locators", nodes(model.tocNodes).map(\.backendLocator) == [locator(backend, 10), locator(backend, 11)])
        check(prefix + ".normal", "original point ranges and cache", coherent(model))
        check(prefix + ".normal", "original navigation leaf", model.flatNavigationItems(for: "old").map(\.locator) == [locator(backend, 11)])
        check(prefix + ".normal", "one original callback", callbacks.count == 1 && callbacks[0].structure == "old" && callbacks[0].coherent)
        let initialStatus = model.loadingStatus
        model.selectStructure(id: "old")
        check(prefix + ".normal", "same ID is a complete no-op", state(model) == initial && model.loadingStatus == initialStatus && callbacks.count == 1)
        model.selectStructure(id: "unknown")
        check(prefix + ".normal", "unknown ID is a complete no-op", state(model) == initial && model.loadingStatus == initialStatus && callbacks.count == 1)

        let priorRows = try storedRows(database)
        try hideTable(database)
        check(prefix + ".failure", "fault preserves actual stored rows", try storedRows(database, archived: true) == priorRows)
        var actualSQLiteError = false
        do {
            _ = try LegacyIdentityRegistry.shared.id(for: locator(backend, 20))
        } catch {
            actualSQLiteError = error is SQLiteError
            faults.append(.init(group: prefix + ".failure", type: String(reflecting: type(of: error)),
                message: error.localizedDescription))
        }
        try require(actualSQLiteError, "Fixture did not produce the required actual SQLite error")
        check(prefix + ".failure", "original registry really throws SQLite error", actualSQLiteError)
        model.selectStructure(id: "new")
        check(prefix + ".failure", "original catch publishes backend failure", model.loadFailure == .backend)
        check(prefix + ".failure", "original catch publishes failed status", model.loadingStatus == .failed(.backend))
        check(prefix + ".failure", "failed conversion preserves tree ranges and cache", state(model) == initial)
        check(prefix + ".failure", "failed conversion emits no structure callback", callbacks.count == 1)
        model.selectStructure(id: "unknown")
        model.selectStructure(id: "old")
        check(prefix + ".failure", "unknown and selected IDs preserve failure", model.loadFailure == .backend && model.loadingStatus == .failed(.backend) && state(model) == initial && callbacks.count == 1)
        model.selectStructure(id: "new")
        check(prefix + ".failure", "repeated original failure preserves publication", model.loadFailure == .backend && state(model) == initial && callbacks.count == 1)
        try restoreTable(database)
        check(prefix + ".failure", "repair preserves all prior identity rows", try storedRows(database) == priorRows)

        model.selectStructure(id: "new")
        check(prefix + ".retry", "retry selects the requested original structure", model.selectedStructureID == "new")
        check(prefix + ".retry", "successful retry clears the old failure", model.loadFailure == nil)
        check(prefix + ".retry", "successful retry publishes loaded status", model.loadingStatus == .loaded)
        check(prefix + ".retry", "retry publishes five original converted nodes", nodes(model.tocNodes).count == 5 && model.tocNodes.map(\.bab) == ["חדש", "פרק שלישי"])
        check(prefix + ".retry", "retry preserves exact qualified locators", nodes(model.tocNodes).map(\.backendLocator) == [20,21,22,23,24].map { locator(backend, $0) })
        check(prefix + ".retry", "retry publishes original point ranges and cache", coherent(model))
        check(prefix + ".retry", "old cache entries retired", oldIDs.allSatisfy { model.findNodeById($0) == nil })
        check(prefix + ".retry", "original locator lookup reaches new child", model.findNode(for: locator(backend, 23)) === model.tocNodes[0].children[1].children[0])
        let expectedItems = [21,23,24].enumerated().map {
            LibraryNavigationItem(locator: locator(backend, $0.element),
                title: ["פרק ראשון", "פרק שני", "פרק שלישי"][$0.offset], index: $0.offset)
        }
        check(prefix + ".retry", "original leaf ordering and indices retained", model.flatNavigationItems(for: "new") == expectedItems)
        check(prefix + ".retry", "exactly one original retry callback", callbacks.count == 2 && callbacks.last?.items == expectedItems && callbacks.last?.structure == "new")
        check(prefix + ".retry", "callback observes cleared failure", callbacks.last?.healthy == true)
        check(prefix + ".retry", "callback observes loaded status", callbacks.last?.loaded == true)
        check(prefix + ".retry", "callback observes coherent original cache and ranges", callbacks.last?.coherent == true)
        let successful = state(model)
        let successfulStatus = model.loadingStatus
        let successfulFailure = model.loadFailure
        model.selectStructure(id: "new")
        model.selectStructure(id: "unknown")
        check(prefix + ".retry", "later same and unknown IDs do not republish", state(model) == successful && model.loadingStatus == successfulStatus && model.loadFailure == successfulFailure && callbacks.count == 2)

        model.selectStructure(id: "old")
        check(prefix + ".ordinary", "ordinary later switch reuses original IDs", nodes(model.tocNodes).map(\.id) == oldIDs && coherent(model) && callbacks.count == 3)
        let beforeEmptyFailure = state(model)
        try hideTable(database)
        model.selectStructure(id: "new")
        check(prefix + ".empty", "empty recovery starts from actual failure", model.loadFailure == .backend && model.loadingStatus == .failed(.backend) && state(model) == beforeEmptyFailure && callbacks.count == 3)
        try restoreTable(database)
        let beforeEmptyRows = try storedRows(database)
        model.selectStructure(id: "empty")
        check(prefix + ".empty", "empty success clears failure", model.loadFailure == nil)
        check(prefix + ".empty", "empty success publishes loaded", model.loadingStatus == .loaded)
        check(prefix + ".empty", "empty original data and cache published", model.selectedStructureID == "empty" && model.tocNodes.isEmpty && model.tocRanges.isEmpty && oldIDs.allSatisfy { model.findNodeById($0) == nil })
        check(prefix + ".empty", "empty callback reports healthy loaded state", callbacks.count == 4 && callbacks.last?.items.isEmpty == true && callbacks.last?.healthy == true && callbacks.last?.loaded == true && callbacks.last?.coherent == true)
        check(prefix + ".empty", "empty selection allocates no identity rows", try storedRows(database) == beforeEmptyRows)
        check(prefix + ".preservation", "loading boolean and callbacks untouched", !model.isLoading && loadedCallbacks == 0 && loadingCallbacks.isEmpty)
        check(prefix + ".preservation", "navigation structures unchanged", model.navigationStructures == structures(backend))
        model.cleanUp()
        check(prefix + ".cleanup", "original cleanup resets original state", model.loadingStatus == .idle && model.loadFailure == nil && model.selectedStructureID.isEmpty && model.tocNodes.isEmpty && model.tocRanges.isEmpty)
    }
    static func main() {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let databaseURL = URL(fileURLWithPath: CommandLine.arguments[2])
        let suite = ProcessInfo.processInfo.environment["OTZ_TOC_RECOVERY_SUITE"]!
        let defaults = UserDefaults(suiteName: suite)!
        var before: RegistryFixtureState?
        var after: RegistryFixtureState?
        var beforeKeys: [String] = []
        var afterKeys: [String] = []
        do {
            try require(suite.hasPrefix("org.otzaria.component.toc.recovery."), "Disposable suite required")
            try require(!FileManager.default.fileExists(atPath: databaseURL.path), "Fixture database must be new")
            try require((defaults.persistentDomain(forName: suite) ?? [:]).isEmpty, "Fixture suite must be empty")
            try LegacyIdentityRegistry.shared.activateSharedStorage(at: databaseURL, mayMigrate: true)
            let control = try SQLiteDatabase(path: databaseURL.path)
            let versions = try control.fetch(query: "SELECT version FROM registry_meta;", mapping: { $0.int(at: 0) })
            try require(versions == [1], "Original shared registry did not prepare its schema")
            for backend in BackendID.allCases { try run(backend, database: control) }
            before = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
            beforeKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            check("fixture", "original shared storage remains active", before?.sharedStorageActive == true)
            check("fixture", "original persistence is quiescent before cleanup", before?.isQuiescent == true)
            check("fixture", "no fallback defaults writes", beforeKeys.isEmpty && before?.mutation == 0 && before?.persisted == 0)
            defaults.removePersistentDomain(forName: suite)
            after = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
            afterKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            check("fixture", "no late owned defaults values", afterKeys.isEmpty && after?.isQuiescent == true)
            check("fixture", "all three actual SQLite errors retained", faults.count == BackendID.allCases.count)
            control.checkpoint()
        } catch {
            setupErrors.append(String(reflecting: error))
        }
        let evidence = Evidence(checks: checks, setupErrors: setupErrors, faults: faults,
            sqliteVersion: String(cString: sqlite3_libversion()), fixtureDatabase: databaseURL.path,
            registryBeforeCleanup: before, registryAfterCleanup: after,
            suiteKeysBeforeCleanup: beforeKeys, suiteKeysAfterCleanup: afterKeys,
            qualification: "Whole original model, registry and SQLite on disposable data. Explicit unused provider/decompression ports; no mounted UI, App, live provider or broad acceptance.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(evidence).write(to: output)
        } catch { print("Cannot retain evidence: \(error)"); exit(2) }
        let failed = checks.filter { !$0.passed }
        print("\(checks.count - failed.count) PASS / \(failed.count) FAIL; \(setupErrors.count) setup errors")
        for item in failed { print("FAIL \(item.group): \(item.name)") }
        for error in setupErrors { print("SETUP \(error)") }
        exit(failed.isEmpty && setupErrors.isEmpty && !checks.isEmpty ? 0 : 1)
    }
}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    generated = out / "generated"
    generated.mkdir()
    sources = {p: (repo / p).read_bytes() for p in SOURCE_PATHS}
    references = {p: (repo / p).read_bytes() for p in REFERENCE_PATHS}
    for path, raw in {**sources, **references}.items():
        target = out / "inputs" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
    before = "static let shared = LegacyIdentityRegistry()"
    after = 'static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: ProcessInfo.processInfo.environment["OTZ_TOC_RECOVERY_SUITE"]!)!)'
    compiled, compiled_hashes, scopes = [], {}, {}
    for index, (path, raw) in enumerate(sources.items()):
        text = raw.decode()
        scopes[path] = "complete original source"
        if path.endswith("/LegacyIdentityRegistry.swift"):
            assert text.count(before) == 1
            text = text.replace(before, after) + REGISTRY_INSPECTION
            assert text.removesuffix(REGISTRY_INSPECTION).replace(after, before).encode() == raw
            scopes[path] = "complete original source, reversible suite substitution and observational queue drain appendix"
        if path.endswith("/String+TextCleaning.swift"):
            text = "import Foundation\nextension String {\n" + member(text, "    func removingHarakat()") + "\n}\n"
            scopes[path] = "verbatim original removingHarakat member; unrelated UI/font helpers excluded"
        target = generated / f"{index:02d}-{Path(path).name}"
        target.write_text(text)
        compiled.append(str(target))
        compiled_hashes[path] = digest(target.read_bytes())
    for name, source in [("Boundaries.swift", BOUNDARIES), ("Controls.swift", DRIVER)]:
        target = generated / name
        target.write_text(source)
        compiled.append(str(target))
    compiler = Path(args.swiftc).absolute()
    executable = out / "toc-error-recovery-controls"
    command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
        "-module-cache-path", str(out / "module-cache"), "-parse-as-library",
        *compiled, "-o", str(executable)]
    version = subprocess.run([str(compiler), "--version"], capture_output=True, text=True, check=True)
    manifest = {
        "at": time.time(), "platform": platform.platform(),
        "runner_sha256": digest(Path(__file__).read_bytes()),
        "original_sources": {p: digest(b) for p, b in sources.items()},
        "reference_sources": {p: digest(b) for p, b in references.items()},
        "compiled_original_sources": compiled_hashes, "compiled_source_scopes": scopes,
        "compiler_path": str(compiler), "compiler_binary_path": str(compiler.resolve()),
        "compiler_sha256": digest(compiler.read_bytes()), "compiler_version": version.stdout,
        "compiler_version_stderr": version.stderr, "compile_command": command,
        "boundaries_sha256": digest(BOUNDARIES.encode()), "driver_sha256": digest(DRIVER.encode()),
        "registry_substitution": {"before": before, "after": after, "exact_reverse_verified": True},
        "registry_inspection_sha256": digest(REGISTRY_INSPECTION.encode()), "qualification": __doc__,
    }
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    started = time.monotonic()
    compilation = subprocess.run(command, capture_output=True, text=True, timeout=150)
    (out / "compile.stdout").write_text(compilation.stdout)
    (out / "compile.stderr").write_text(compilation.stderr)
    result = {"compile_exit": compilation.returncode, "runtime_exit": None, "checks": [],
        "setup_errors": [], "passed": 0, "failed": 0, "input_manifest_sha256": digest((out / "INPUTS.json").read_bytes())}
    if compilation.returncode == 0:
        environment = os.environ.copy()
        environment["OTZ_TOC_RECOVERY_SUITE"] = "org.otzaria.component.toc.recovery." + uuid.uuid4().hex
        result["registry_suite"] = environment["OTZ_TOC_RECOVERY_SUITE"]
        fixture = out / "fixture"
        fixture.mkdir()
        runtime = subprocess.run([str(executable), str(out / "CASES.json"), str(fixture / "identity.sqlite")],
            env=environment, capture_output=True, text=True, timeout=45)
        (out / "runtime.stdout").write_text(runtime.stdout)
        (out / "runtime.stderr").write_text(runtime.stderr)
        result["runtime_exit"] = runtime.returncode
        if (out / "CASES.json").exists():
            cases = json.loads((out / "CASES.json").read_text())
            result["checks"], result["setup_errors"] = cases["checks"], cases["setupErrors"]
            result["passed"] = sum(c["passed"] is True for c in result["checks"])
            result["failed"] = sum(c["passed"] is not True for c in result["checks"])
            names = [(c["group"], c["name"]) for c in result["checks"]]
            if len(names) != len(set(names)):
                result["setup_errors"].append("Duplicate case identity")
        else:
            result["setup_errors"].append("Child did not retain required CASES.json")
    result["source_inputs_unchanged_after"] = all((repo / p).read_bytes() == b for p, b in {**sources, **references}.items())
    result["elapsed_seconds"] = time.monotonic() - started
    result["runner_exit"] = 0 if (result["compile_exit"] == 0 and result["runtime_exit"] == 0
        and result["checks"] and result["failed"] == 0 and not result["setup_errors"]
        and result["source_inputs_unchanged_after"]) else 1
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k != "checks"}, indent=2))
    return result["runner_exit"]


if __name__ == "__main__":
    raise SystemExit(main())
