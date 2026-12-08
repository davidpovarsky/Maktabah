#!/usr/bin/env python3
"""Original Reader jump-source publication with original SQLite and pinned Zstd.

Both original jump methods and the complete existing updateContentState method
are extracted verbatim into an explicit Reader receiver with original observed
fields, currentBook observer, connection accessor and edition invalidation. Only
the two Task expressions receive reversible lifetime-handle observation. Negative
controls await those actual tasks. A top-level SQLite trace gate pauses the real
query; there is no replacement dispatcher, query, decoder or sleep oracle.

Whole original BookConnection, SQLiteDatabase, ZstdDecompressor/context/shim,
macOS adapter (disabled), BackendCoordinator and original model/cache closure are
compiled. Zstd is built once privately from the exact app-pinned f8745da6 revision
by the separately retained sequential builder and reused byte-exact for both
phases. The original coordinator shared initializer receives only a reversible
disposable-suite substitution. Archive/abbreviation metadata and history,
annotations, window callbacks are explicit confined ports; unused qualified
provider persistence fails if reached. No user files or original suite runs.

This proves current-scope publication, allowing exact source ABA and normal
same-book arrivals. It does not prove atomic DB/adapter snapshots, cache source
isolation, request cancellation, enabled iOS adapters, rendered UI or full App.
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

PRODUCT = 'Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift'
READER = 'Source/Features/Reader/ViewModel/ReaderViewModel.swift'
COORDINATOR = 'Source/LibraryBackend/BackendCoordinator.swift'
WHOLE = ['Source/Core/Database/BookConnection.swift', 'Source/Core/Database/SQLiteDatabase.swift', 'Source/Otzaria/Compatibility/OtzariaBookConnectionAdapter.swift', 'Source/Core/Database/ArchiveErrors.swift', 'Source/Core/Configuration/AppLogger.swift', 'Source/Features/Reader/Models/BookContent.swift', 'Source/Features/Reader/Models/CleanedTextKey.swift', 'Source/Features/Reader/Models/ProcessedArabicContent.swift', 'Source/Features/Reader/Models/TOC.swift', 'Source/Features/Reader/Models/TOCNode.swift', 'Source/Features/Reader/Cache/BookPageCache.swift', 'Source/Features/Library/Models/BooksData.swift', 'Source/Core/TextProcessing/StringInterner.swift', 'Source/Core/TextProcessing/String+Arabic.swift', 'Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift', 'Source/LibraryBackend/LibraryBackendModels.swift', 'Source/LibraryBackend/LibraryBackendProtocols.swift', 'Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift', 'Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift', 'Source/Sefaria/Domain/SefariaModels.swift', 'Source/LibraryBackend/BackendCoordinator.swift', 'Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift', 'Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift', 'Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift', 'Source/Core/ViewModels/Base/ViewModelBase.swift', 'Source/Core/Models/NotificationToken.swift', 'Source/Core/Database/ZstdDecompressor.swift', 'Source/Core/Database/ZSTDContextWrapper.swift', 'Source/Core/Database/ZstdShim.swift']
REFERENCES = ['Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift', 'Source/Features/Reader/ViewModel/ReaderViewModel.swift', 'Source/Core/Database/DatabaseManager.swift', 'Source/Core/TextProcessing/String+TextCleaning.swift', 'Source/Core/TextProcessing/ArabicTextRenderer.swift', 'Source/Features/Library/Database/LibraryDataManager.swift', 'Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift', 'Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift', 'Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift', 'Source/Features/Reader/macOS/Navigation.swift', 'Source/Features/Reader/iOS/Toolbar/iOSReaderNavigationPopoverView.swift', 'Source/Otzaria/Compatibility/OtzariaBackendActivation.swift', 'Package.swift', 'Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved', 'PROJECT_AGENT_GUIDANCE.md']

TEXT_A = "א בְּרֵאשִׁית ﷲ 👨‍👩‍👧‍👦"
TEXT_B = "ב מקור חלופי 📖"
INITIAL = "INITIAL"
CHECK_NAMES = ["content_utf16", "payload_utf16", "payload_book", "payload_content",
               "part", "page", "he_ref", "current_id", "content_id", "effects", "task_count"]
EVENTS = [
    "ordinary", "book-changed", "equal-id-different-book", "book-cleared",
    "same-book-locator-mutated", "connection-replaced-before-access",
    "connection-replaced-during-query", "same-connection-reopened",
    "same-connection-other-archive", "same-connection-cleared", "backend-id-changed",
    "backend-id-aba", "backend-resource-generation-changed", "exact-book-aba",
    "part-changed-while-pending", "ordinary-initial-content-finish", "same-resource-witness",
    "missing-book-at-entry", "qualified-book-at-entry", "disconnected-at-entry",
    "missing-content", "reentrant-content", "reentrant-payload-callback",
    "reentrant-part", "reentrant-current-id", "reentrant-history",
    "reentrant-annotations", "reentrant-window", "same-book-second-arrival", "rejected-then-fresh-retry",
]
REJECTED = {"book-changed", "equal-id-different-book", "book-cleared", "same-book-locator-mutated",
            "connection-replaced-before-access", "connection-replaced-during-query",
            "same-connection-reopened", "same-connection-other-archive", "same-connection-cleared",
            "backend-id-changed", "backend-id-aba", "backend-resource-generation-changed",
            "missing-book-at-entry", "qualified-book-at-entry", "disconnected-at-entry", "missing-content"}
SPECS = []
for method in ("part", "page"):
    for event in EVENTS:
        # Page reentry at the part publication uses an independently different
        # currentPart before the SQL gate is released, so its real observation fires.
        SPECS.append({"name": method + ":" + event, "method": method, "event": event,
                      "initialPart": 1, "target": 2 if method == "part" else 8})
for value, label in [(None, "nil"), (0, "zero"), (-4, "negative")]:
    SPECS.append({"name": "page:original-" + label + "-part-normalization", "method": "page",
                  "event": "ordinary", "initialPart": value, "target": 8})


def code_units(s):
    b = s.encode("utf-16-le")
    return ",".join(str(int.from_bytes(b[i:i + 2], "little")) for i in range(0, len(b), 2))


def expectation(s, index):
    book = 430000100 + index
    part, page, content_id = (2, 12, 212) if s["method"] == "part" else (1, 8, 108)
    initial_part = "nil" if s["initialPart"] is None else str(s["initialPart"])
    event = s["event"]
    values = [code_units(TEXT_A), code_units(TEXT_A), str(book), str(content_id), str(part), str(page),
              "nil", str(content_id), str(content_id)]
    effects = [f"payload:{book}:{content_id}", f"history:{book}:{content_id}", "annotations",
               f"content:{content_id}", f"window:{book}:{part}:{page}", "limits"]
    tasks = 1
    if event in REJECTED:
        values = [code_units(INITIAL), code_units(INITIAL), "nil", "nil", initial_part, "2", "INITIAL-REF", "-11", "-12"]
        effects = []
        if event in ("missing-book-at-entry", "qualified-book-at-entry"):
            tasks = 0
    elif event == "reentrant-content":
        values[1:] = [code_units(INITIAL), "nil", "nil", initial_part, "2", "INITIAL-REF", "-11", "-12"]
        effects = []
    elif event == "reentrant-payload-callback":
        values[4:] = [initial_part, "2", "INITIAL-REF", "-11", "-12"]
        effects = effects[:1]
    elif event == "reentrant-part":
        values[5:] = ["2", "INITIAL-REF", "-11", "-12"]
        effects = effects[:1]
    elif event == "reentrant-current-id":
        values[8] = "-12"
        effects = effects[:1]
    elif event == "reentrant-history":
        effects = effects[:2]
    elif event == "reentrant-annotations":
        effects = effects[:3]
    elif event == "reentrant-window":
        effects = effects[:5]
    elif event == "same-book-second-arrival":
        effects *= 2
        tasks = 2
    elif event == "rejected-then-fresh-retry":
        values[0:2] = [code_units(TEXT_B), code_units(TEXT_B)]
    return [*values, ",".join(effects), str(tasks)]


GLOBAL_SETUP = ["original-macos-adapter-disabled", "fresh-isolated-defaults", "fixture-root-confined",
                "original-zstd-version-10507", "original-shim-buffer-layout", "distinct-database-files",
                "original-readonly-open", "original-compressed-roundtrip", "original-content-query-fields",
                "original-content-query-trace", "original-coordinator-backend"]
CASE_SETUP = ["actual-task-values-awaited", "sql-only-fixture-book", "sql-gate-observation-qualified",
              "intended-scope-mutation-observed"]
CLEANUP_SETUP = ["database-bytes-unchanged", "database-inodes-unchanged", "trace-hooks-detached",
                 "no-sql-gate-timeouts", "only-owned-default-key", "isolated-defaults-cleared"]


def inventory():
    product = []
    for i, s in enumerate(SPECS):
        product += [{"group": s["name"], "name": n, "expected": v} for n, v in zip(CHECK_NAMES, expectation(s, i))]
        if s["event"] == "rejected-then-fresh-retry":
            rejected = dict(s, event="same-connection-other-archive")
            product += [{"group": s["name"], "name": "rejected_prefix_" + n, "expected": v}
                        for n, v in zip(CHECK_NAMES, expectation(rejected, i))]
    setup = [("global", n) for n in GLOBAL_SETUP]
    setup += [(s["name"], n) for s in SPECS for n in CASE_SETUP]
    setup += [("cleanup", n) for n in CLEANUP_SETUP]
    assert len(SPECS) == 63 and len(product) == 715 and len(setup) == 269
    return {"product": product, "setup": [{"group": g, "name": n, "expected": "true"} for g, n in setup]}


BOUNDARIES = r'''
import Foundation
import SQLite3
import Synchronization

// These two metadata ports admit only newly created disposable archive files.
// Compression, content queries, parsing, caches and publication remain original.
enum FixtureArchives { static let paths = Mutex<[Int: String]>([:]) }
enum AppConfig {
    static func archiveDatabasePath(archiveId: Int) -> String? { FixtureArchives.paths.withLock { $0[archiveId] } }
}
final class DatabaseManager: Sendable {
    static let shared = DatabaseManager()
    func checkArchiveAvailability(archiveId: Int) -> Bool {
        guard let path = FixtureArchives.paths.withLock({ $0[archiveId] }) else { fatalError("Nonfixture archive") }
        return FileManager.default.fileExists(atPath: path)
    }
    func loadShortsForBook(_ book: String) -> ShortsMapping {
        guard let id = Int(book), (430000000...430009999).contains(id) else { fatalError("Nonfixture abbreviation lookup") }
        return ShortsMapping(map: [:], sortedKeys: [])
    }
}

// Actual original publication calls these endpoints. They record delivery and
// optional synchronous source changes, without accessing history/annotations/UI.
@MainActor final class FixtureEffects {
    static var active: FixtureEffects?
    var values: [String] = []
    var hook: (@MainActor (String) -> Void)?
    func record(_ value: String) { values.append(value); hook?(value) }
}
@MainActor final class HistoryViewModel {
    static let shared = HistoryViewModel()
    func updateLastContentId(_ id: Int, for book: Int) { FixtureEffects.active?.record("history:\(book):\(id)") }
}
actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()
    func record(_ locator: TextLocator, title: String) async throws { fatalError("Qualified provider record is not exercised") }
}
struct FixtureError: Error { let message: String }

// A gate is attached to the actual SQLITE_TRACE_STMT callback. It neither
// replaces nor executes SQL. The owned query may pause only after entering its
// real SQLite path. Task completion is a second explicit readiness outcome;
// there are no sleeps or deadlines used as evidence that publication did not run.
final class FixtureSQLGate: @unchecked Sendable {
    private let lock = NSLock()
    private let release = DispatchSemaphore(value: 0)
    private var entered = false
    private var finished = false
    private var waiting: CheckedContinuation<Bool, Never>?
    private var timeout = false
    private var background = true
    func observe(_ sql: String) {
        guard sql.contains("SELECT nass") else { return }
        lock.lock()
        if entered { lock.unlock(); return }
        entered = true
        background = !Thread.isMainThread
        let waiter = waiting; waiting = nil
        lock.unlock()
        waiter?.resume(returning: true)
        if !background { return }
        // A diagnostic deadlock ceiling, never a success/negative oracle.
        if release.wait(timeout: .now() + 10) == .timedOut {
            lock.lock(); timeout = true; lock.unlock()
        }
    }
    func waitForEntry() async -> Bool {
        await withCheckedContinuation { continuation in
            lock.lock()
            if entered { lock.unlock(); continuation.resume(returning: true) }
            else if finished { lock.unlock(); continuation.resume(returning: false) }
            else { waiting = continuation; lock.unlock() }
        }
    }
    func noteTaskFinished() {
        lock.lock(); finished = true
        let waiter = waiting; waiting = nil; let observed = entered
        lock.unlock(); waiter?.resume(returning: observed)
    }
    func allowOriginalQuery() { release.signal() }
    var didTimeout: Bool { lock.lock(); defer { lock.unlock() }; return timeout }
    var observedBackgroundQuery: Bool { lock.lock(); defer { lock.unlock() }; return entered && background }
}
final class FixtureSQLTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []
    private var gate: FixtureSQLGate?
    func setGate(_ value: FixtureSQLGate?) { lock.lock(); gate = value; lock.unlock() }
    func append(_ sql: String) {
        lock.lock(); entries.append(sql); let current = gate; lock.unlock()
        current?.observe(sql)
    }
    func snapshot() -> [String] { lock.lock(); defer { lock.unlock() }; return entries }
}
// The C entry point is top-level/nonisolated, not inherited from MainActor attach.
private func fixtureSQLiteTraceCallback(_ mask: UInt32, _ context: UnsafeMutableRawPointer?,
                                        _ statement: UnsafeMutableRawPointer?, _ other: UnsafeMutableRawPointer?) -> Int32 {
    guard let context, let statement, let sql = sqlite3_sql(OpaquePointer(statement)) else { return 0 }
    Unmanaged<FixtureSQLTrace>.fromOpaque(context).takeUnretainedValue().append(String(cString: sql))
    return 0
}
@MainActor final class FixtureTraceAttachments {
    private var handles: [SQLiteDatabase] = []
    let recorder = FixtureSQLTrace()
    func attach(_ database: SQLiteDatabase?) throws {
        guard let database, !handles.contains(where: { $0 === database }) else { return }
        let status = sqlite3_trace_v2(database.dbPointer, UInt32(SQLITE_TRACE_STMT), fixtureSQLiteTraceCallback,
                                    Unmanaged.passUnretained(recorder).toOpaque())
        guard status == SQLITE_OK else { throw FixtureError(message: "sqlite3_trace_v2 failed: \(status)") }
        handles.append(database)
    }
    func detach() -> Bool {
        var result = true
        for database in handles { result = (sqlite3_trace_v2(database.dbPointer, 0, nil, nil) == SQLITE_OK) && result }
        handles.removeAll()
        return result
    }
}

// Read-only dependency version witness; the actual compressor/decompressor and
// all content calls use the unchanged original ZstdShim declarations.
@_silgen_name("ZSTD_versionNumber")
func fixtureOriginalZstdVersionNumber() -> UInt32
'''

DRIVER = r'''
import Foundation
import Observation
import SQLite3

@main @MainActor struct ReaderJumpSourceIntegrityControls {
    struct Spec: Decodable {
        let name: String
        let method: String
        let event: String
        let initialPart: Int?
        let target: Int
        let expected: [String]
        let rejectedPrefixExpected: [String]?
    }
    struct Check: Encodable {
        let group: String; let name: String; let actual: String; let expected: String
        var passed: Bool { actual == expected }
        enum CodingKeys: String, CodingKey { case group, name, actual, expected, passed }
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(group, forKey: .group); try c.encode(name, forKey: .name)
            try c.encode(actual, forKey: .actual); try c.encode(expected, forKey: .expected)
            try c.encode(passed, forKey: .passed)
        }
    }
    struct Evidence: Encodable {
        let checks: [Check]; let setupChecks: [Check]; let setupErrors: [String]
        let queries: [String: [String]]; let taskObservations: [String: Int]
        let sqlGateObservations: [String: String]
        let defaultsBeforeCleanup: [String]; let defaultsAfterCleanup: [String]
        let sqliteVersion: String; let zstdVersion: UInt32; let completed: Bool
        let boundary: String
    }
    static let specsData = Data(#"__SPECS_JSON__"#.utf8)
    static let names = __CHECK_NAMES__
    static let firstArchive = 720001
    static let secondArchive = 720002
    static let firstBookID = 430000100
    static let preflightBookID = 430009999
    static let textA = "א בְּרֵאשִׁית ﷲ 👨‍👩‍👧‍👦"
    static let textB = "ב מקור חלופי 📖"
    static var checks: [Check] = []
    static var setupChecks: [Check] = []
    static var setupErrors: [String] = []
    static var queries: [String: [String]] = [:]
    static var taskObservations: [String: Int] = [:]
    static var gateObservations: [String: String] = [:]
    static var allTracesDetached = true
    static var allGatesWithoutTimeout = true

    static func record(_ group: String, _ name: String, _ actual: String, _ expected: String) {
        checks.append(.init(group: group, name: name, actual: actual, expected: expected))
    }
    static func setup(_ group: String, _ name: String, _ value: Bool) {
        setupChecks.append(.init(group: group, name: name, actual: String(value), expected: "true"))
    }
    static func require(_ value: Bool, _ message: String) throws {
        if !value { throw FixtureError(message: message) }
    }
    static func units(_ value: String) -> String { value.utf16.map(String.init).joined(separator: ",") }
    static func number(_ value: Int?) -> String { value.map(String.init) ?? "nil" }
    static func locator() -> TextLocator { .init(backend: .sefaria, workKey: "Fixture", position: .canonicalRef("Fixture 1")) }
    static func witness(_ value: UInt64) -> BackendCoordinator.ResourceWitness {
        .init(databaseGeneration: value, searchRevision: 1, profileID: "fixture", databasePath: nil, searchFingerprint: nil)
    }
    static func book(_ id: Int, archive: Int = firstArchive) -> BooksData {
        .init(id: id, book: "ספר בדיקה \(id)", archive: archive, muallif: 0)
    }
    static func buildDatabase(_ path: URL, text: String, count: Int) throws {
        guard let compressed = ZstdDecompressor.compressData(text, level: 1) else { throw FixtureError(message: "Original compression failed") }
        let hex = compressed.map { String(format: "%02x", $0) }.joined()
        let database = try SQLiteDatabase(path: path.path)
        try database.transaction {
            for id in [preflightBookID] + Array(firstBookID..<(firstBookID + count)) {
                try database.execute(query: "CREATE TABLE b\(id) (id INTEGER NOT NULL, part INTEGER NOT NULL, page INTEGER NOT NULL, nass BLOB NOT NULL);")
                for (content, part, page) in [(102, 1, 2), (108, 1, 8), (212, 2, 12), (218, 2, 18)] {
                    try database.execute(query: "INSERT INTO b\(id) (id, part, page, nass) VALUES (\(content), \(part), \(page), X'\(hex)');")
                }
            }
        }
    }
    static func inode(_ path: URL) throws -> String {
        let a = try FileManager.default.attributesOfItem(atPath: path.path)
        return "\(a[.systemNumber] ?? "missing"):\(a[.systemFileNumber] ?? "missing")"
    }
    static func resetValues(_ reader: ReaderViewModel, part: Int?) {
        reader.currentPart = part; reader.currentPage = 2; reader.currentHeRef = "INITIAL-REF"
        reader.currentID = -11; reader.currentContentId = -12
        reader.contentText = "INITIAL"; reader.contentPayload = .init(text: "INITIAL", keepScrollPosition: false)
    }
    static func snapshot(_ reader: ReaderViewModel, _ effects: FixtureEffects) -> [String] {
        [units(reader.contentText), units(reader.contentPayload.text), number(reader.contentPayload.bookId),
         number(reader.contentPayload.content?.id), number(reader.currentPart), number(reader.currentPage),
         reader.currentHeRef ?? "nil", number(reader.currentID), String(reader.currentContentId),
         effects.values.joined(separator: ","), String(reader.fixtureOriginalTasks.count)]
    }
    static func invoke(_ s: Spec, _ reader: ReaderViewModel) {
        if s.method == "part" { reader.jumpToPart(s.event == "missing-content" ? 99 : s.target) }
        else { reader.jumpToPage(s.event == "missing-content" ? 99 : s.target) }
    }
    static func finishTasks(_ reader: ReaderViewModel) async -> Int {
        let originals = reader.fixtureOriginalTasks
        for task in originals { await task.value }
        return originals.count
    }
    static func installCallbacks(_ reader: ReaderViewModel, _ effects: FixtureEffects) {
        reader.onPayloadChanged = { payload in effects.record("payload:\(number(payload.bookId)):\(number(payload.content?.id))") }
        reader.onContentChanged = { content in effects.record("content:\(content.id)") }
        reader.onNavigationLimitsChanged = { effects.record("limits") }
    }
    static func armReentry(_ s: Spec, _ reader: ReaderViewModel, _ original: BooksData, _ effects: FixtureEffects) {
        let replace: @MainActor () -> Void = { [weak reader] in reader?.currentBook = book(original.id + 100000) }
        switch s.event {
        case "reentrant-content":
            withObservationTracking { _ = reader.contentText } onChange: { MainActor.assumeIsolated { replace() } }
        case "reentrant-part":
            // The page target was captured before this pending-state change.
            // Arm only afterward, so the actual result's part assignment fires.
            if s.method == "page" { reader.currentPart = 99 }
            withObservationTracking { _ = reader.currentPart } onChange: { MainActor.assumeIsolated { replace() } }
        case "reentrant-current-id":
            withObservationTracking { _ = reader.currentID } onChange: { MainActor.assumeIsolated { replace() } }
        case "reentrant-payload-callback", "reentrant-history", "reentrant-annotations", "reentrant-window":
            let prefix: String
            switch s.event {
            case "reentrant-payload-callback": prefix = "payload:"
            case "reentrant-history": prefix = "history:"
            case "reentrant-annotations": prefix = "annotations"
            default: prefix = "window:"
            }
            effects.hook = { value in if value.hasPrefix(prefix) { replace() } }
        default: break
        }
    }
    static func run(_ s: Spec, index: Int) async throws {
        let coordinator = BackendCoordinator.shared
        try require(coordinator.commit(.otzaria), "Original isolated coordinator reset refused")
        let id = firstBookID + index
        let original = book(id)
        let reader = ReaderViewModel()
        reader.currentBook = original
        resetValues(reader, part: s.initialPart)
        let connection = reader.bookConnection
        if s.event != "disconnected-at-entry" { try connection.connect(archive: firstArchive) }
        let database = connection.db
        let attachments = FixtureTraceAttachments()
        try attachments.attach(database)
        defer {
            allTracesDetached = attachments.detach() && allTracesDetached
            FixtureEffects.active = nil
            BookPageCache.shared.remove(bookId: id)
        }
        let effects = FixtureEffects(); FixtureEffects.active = effects
        installCallbacks(reader, effects)
        if s.event == "missing-book-at-entry" { reader.currentBook = nil }
        if s.event == "qualified-book-at-entry" { original.backendLocator = locator() }
        var request: ReaderInitialContentRequest?
        var observation: ReaderInitialContentSourceObservation?
        if s.event == "ordinary-initial-content-finish" {
            let source = ReaderInitialContentRequest.Source(reader: ObjectIdentifier(reader), book: ObjectIdentifier(original),
                bookID: id, bookLocator: nil, input: .initial(nil), backend: coordinator.activeBackendID,
                backendGeneration: coordinator.generation, originalDestination: nil)
            request = reader.contentLoadCoordinator.beginInitialContentRequest(source: source)
            try require(request != nil && reader.contentLoadCoordinator.claimInitialContentRequest(request!, source: source), "Original initial request admission")
            observation = reader.contentLoadCoordinator.initialContentSourceObservation()
            try require(observation?.isCurrent == true, "Original pending observation")
        }
        if s.event == "same-resource-witness" || s.event == "backend-resource-generation-changed" {
            coordinator.observeResourceWitness(witness(1), for: .otzaria)
        }
        let generation = coordinator.generation
        let entryOnly = ["missing-book-at-entry", "qualified-book-at-entry", "disconnected-at-entry"].contains(s.event)
        let beforeAccess = s.event == "connection-replaced-before-access"
        let gate: FixtureSQLGate? = entryOnly || beforeAccess ? nil : FixtureSQLGate()
        defer { gate?.allowOriginalQuery() }
        attachments.recorder.setGate(gate)
        invoke(s, reader)
        var mutation = true
        if beforeAccess {
            let replacement = BookConnection(); try replacement.connect(archive: secondArchive)
            try attachments.attach(replacement.db)
            reader.bookConnectionMutex.withLock { $0 = replacement }
            mutation = reader.bookConnection !== connection && replacement.currentArchiveId == secondArchive
        }
        var readiness = true
        var observer: Task<Void, Never>?
        if let gate {
            guard let originalTask = reader.fixtureOriginalTasks.last else { throw FixtureError(message: "Missing actual original Task for gated case") }
            observer = Task { await originalTask.value; gate.noteTaskFinished() }
            readiness = await gate.waitForEntry()
            try require(readiness && gate.observedBackgroundQuery, "Owned original query did not reach background SQL gate: \(s.name)")
        }
        // This mutation occurs only after the real query has entered SQLite,
        // except the separately named pre-access original MainActor-turn control.
        switch s.event {
        case "book-changed": reader.currentBook = book(id + 100000); mutation = reader.currentBook?.id == id + 100000
        case "equal-id-different-book": reader.currentBook = book(id); mutation = reader.currentBook !== original && reader.currentBook?.id == id
        case "book-cleared": reader.currentBook = nil; mutation = reader.currentBook == nil
        case "same-book-locator-mutated": original.backendLocator = locator(); mutation = reader.currentBook === original && original.backendLocator != nil
        case "connection-replaced-during-query":
            let replacement = BookConnection(); try replacement.connect(archive: secondArchive)
            try attachments.attach(replacement.db); reader.bookConnectionMutex.withLock { $0 = replacement }
            mutation = reader.bookConnection !== connection && replacement.currentArchiveId == secondArchive
        case "same-connection-reopened":
            try connection.connect(archive: firstArchive, force: true); try attachments.attach(connection.db)
            mutation = reader.bookConnection === connection && connection.db !== database && connection.currentArchiveId == firstArchive
        case "same-connection-other-archive", "rejected-then-fresh-retry":
            if s.event == "rejected-then-fresh-retry" { reader.currentBook = book(id, archive: secondArchive) }
            try connection.connect(archive: secondArchive); try attachments.attach(connection.db)
            mutation = reader.bookConnection === connection && connection.db !== database && connection.currentArchiveId == secondArchive
        case "same-connection-cleared": connection.setDatabase(nil); mutation = connection.db == nil && connection.currentArchiveId == nil
        case "backend-id-changed": mutation = coordinator.commit(.sefaria) && coordinator.activeBackendID == .sefaria
        case "backend-id-aba": mutation = coordinator.commit(.sefaria) && coordinator.commit(.otzaria) && coordinator.generation > generation
        case "backend-resource-generation-changed":
            coordinator.observeResourceWitness(witness(2), for: .otzaria); mutation = coordinator.generation == generation + 1
        case "exact-book-aba": reader.currentBook = book(id + 100000); reader.currentBook = original; mutation = reader.currentBook === original
        case "part-changed-while-pending": reader.currentPart = 99; mutation = reader.currentPart == 99
        case "ordinary-initial-content-finish":
            reader.contentLoadCoordinator.finishInitialContentRequest(request!)
            mutation = request?.state?.phase == .completed && observation?.isCurrent == false
        case "same-resource-witness": coordinator.observeResourceWitness(witness(1), for: .otzaria); mutation = coordinator.generation == generation
        default: break
        }
        armReentry(s, reader, original, effects)
        gate?.allowOriginalQuery()
        var awaited = await finishTasks(reader)
        if let observer { await observer.value }
        allGatesWithoutTimeout = !(gate?.didTimeout ?? false) && allGatesWithoutTimeout
        attachments.recorder.setGate(nil)
        var rejectedPrefix: [String]?
        if s.event == "rejected-then-fresh-retry" {
            rejectedPrefix = snapshot(reader, effects)
            reader.fixtureOriginalTasks.removeAll(); effects.values.removeAll()
            resetValues(reader, part: s.initialPart)
            invoke(s, reader)
            awaited = await finishTasks(reader)
        } else if s.event == "same-book-second-arrival" {
            invoke(s, reader)
            awaited = await finishTasks(reader)
        }
        if s.event.hasPrefix("reentrant-") {
            mutation = reader.currentBook?.id == id + 100000 && reader.currentBook !== original
        } else if s.event == "missing-book-at-entry" {
            mutation = reader.currentBook == nil
        } else if s.event == "qualified-book-at-entry" {
            mutation = reader.currentBook === original && original.backendLocator != nil
        } else if s.event == "disconnected-at-entry" {
            mutation = reader.bookConnection === connection && connection.db == nil
        } else if ["ordinary", "missing-content", "same-book-second-arrival"].contains(s.event) {
            mutation = reader.currentBook === original && original.backendLocator == nil
                && reader.bookConnection === connection && connection.db === database
        }
        let values = snapshot(reader, effects)
        try require(values.count == names.count && s.expected.count == names.count, "Fixed product fields")
        for (i, name) in names.enumerated() { record(s.name, name, values[i], s.expected[i]) }
        if let rejectedPrefix, let expected = s.rejectedPrefixExpected {
            for (i, name) in names.enumerated() { record(s.name, "rejected_prefix_" + name, rejectedPrefix[i], expected[i]) }
        }
        taskObservations[s.name] = awaited
        queries[s.name] = attachments.recorder.snapshot()
        gateObservations[s.name] = gate == nil ? "not-required-entry-or-preaccess" : "actual-background-SQL-entered-and-Task-value-awaited"
        setup(s.name, "actual-task-values-awaited", awaited == reader.fixtureOriginalTasks.count)
        setup(s.name, "sql-only-fixture-book", queries[s.name]!.allSatisfy {
            $0.contains("FROM b\(id)") && !$0.contains("INSERT") && !$0.contains("UPDATE") && !$0.contains("DELETE")
        })
        setup(s.name, "sql-gate-observation-qualified", readiness && !(gate?.didTimeout ?? false))
        setup(s.name, "intended-scope-mutation-observed", mutation)
    }
    static func main() async {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let fixture = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let suite = ProcessInfo.processInfo.environment["OTZ_JUMP_SOURCE_SUITE"]!
        let defaults = UserDefaults(suiteName: suite)!
        var beforeKeys: [String] = []; var afterKeys: [String] = []
        var completed = false
        do {
            let specs = try JSONDecoder().decode([Spec].self, from: specsData)
            setup("global", "original-macos-adapter-disabled", !OtzariaBookConnectionAdapter.isEnabled)
            setup("global", "fresh-isolated-defaults", (defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)
            setup("global", "fixture-root-confined", fixture.deletingLastPathComponent() == output.deletingLastPathComponent())
            setup("global", "original-zstd-version-10507", fixtureOriginalZstdVersionNumber() == 10507)
            setup("global", "original-shim-buffer-layout", MemoryLayout<ZSTD_inBuffer>.size == 24 && MemoryLayout<ZSTD_outBuffer>.size == 24
                && MemoryLayout<ZSTD_inBuffer>.offset(of: \.pos) == 16 && MemoryLayout<ZSTD_outBuffer>.offset(of: \.pos) == 16)
            try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: false)
            let first = fixture.appendingPathComponent("first.sqlite"), second = fixture.appendingPathComponent("second.sqlite")
            try buildDatabase(first, text: textA, count: specs.count); try buildDatabase(second, text: textB, count: specs.count)
            let bytes = [try Data(contentsOf: first), try Data(contentsOf: second)]
            let inodes = [try inode(first), try inode(second)]
            setup("global", "distinct-database-files", inodes[0] != inodes[1] && bytes[0] != bytes[1])
            FixtureArchives.paths.withLock { $0 = [firstArchive: first.path, secondArchive: second.path] }
            let preflight = BookConnection(); try preflight.connect(archive: firstArchive)
            setup("global", "original-readonly-open", preflight.db != nil && sqlite3_db_readonly(preflight.db!.dbPointer, "main") == 1)
            let compressed = ZstdDecompressor.compressData(textA, level: 1)
            setup("global", "original-compressed-roundtrip", compressed != nil && ZstdDecompressor.decompressData(compressed).utf16.elementsEqual(textA.utf16))
            let trace = FixtureTraceAttachments(); try trace.attach(preflight.db)
            let content = preflight.getContent(bkid: String(preflightBookID), part: 2, page: 12)
            setup("global", "original-content-query-fields", content?.id == 212 && content?.part == 2 && content?.page == 12
                && content?.nash.utf16.elementsEqual(textA.utf16) == true && content?.backendLocator == nil)
            let preflightQueries = trace.recorder.snapshot(); queries["preflight"] = preflightQueries
            setup("global", "original-content-query-trace", preflightQueries.count == 1 && preflightQueries[0].contains("SELECT nass")
                && preflightQueries[0].contains("FROM b\(preflightBookID)") && preflightQueries[0].contains("WHERE part = ? AND page = ?"))
            allTracesDetached = trace.detach() && allTracesDetached
            BookPageCache.shared.remove(bookId: preflightBookID)
            setup("global", "original-coordinator-backend", BackendCoordinator.shared.activeBackendID == .otzaria)
            for (index, spec) in specs.enumerated() { try await run(spec, index: index) }
            setup("cleanup", "database-bytes-unchanged", [try Data(contentsOf: first), try Data(contentsOf: second)] == bytes)
            setup("cleanup", "database-inodes-unchanged", [try inode(first), try inode(second)] == inodes)
            setup("cleanup", "trace-hooks-detached", allTracesDetached)
            setup("cleanup", "no-sql-gate-timeouts", allGatesWithoutTimeout)
            beforeKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            setup("cleanup", "only-owned-default-key", beforeKeys == [BackendCoordinator.selectionDefaultsKey])
            defaults.removePersistentDomain(forName: suite); _ = defaults.synchronize()
            afterKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            setup("cleanup", "isolated-defaults-cleared", afterKeys.isEmpty)
            FixtureArchives.paths.withLock { $0.removeAll() }
            completed = true
        } catch {
            setupErrors.append(String(describing: error))
            defaults.removePersistentDomain(forName: suite); _ = defaults.synchronize()
        }
        let result = Evidence(checks: checks, setupChecks: setupChecks, setupErrors: setupErrors, queries: queries,
            taskObservations: taskObservations, sqlGateObservations: gateObservations,
            defaultsBeforeCleanup: beforeKeys, defaultsAfterCleanup: afterKeys,
            sqliteVersion: String(cString: sqlite3_libversion()), zstdVersion: fixtureOriginalZstdVersionNumber(), completed: completed,
            boundary: "Original SQLite/BookConnection/Zstd1.5.7 and original Reader jumps/publication; real Task.value and diagnostic SQL gate; memory publication endpoints and isolated original coordinator defaults. Current-scope ABA permitted, no atomic DB/cache transaction, enabled iOS adapter, UI, App or latest-request cancellation claim.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(result).write(to: output)
        } catch { FileHandle.standardError.write(Data("Unable to preserve CASES.json: \(error)\n".utf8)); exit(2) }
        let success = completed && checks.count == 715 && setupChecks.count == 269
            && Set(checks.map { $0.group + ":" + $0.name }).count == 715
            && Set(setupChecks.map { $0.group + ":" + $0.name }).count == 269
            && checks.allSatisfy(\.passed) && setupChecks.allSatisfy(\.passed) && setupErrors.isEmpty
        print("PRODUCT \(checks.filter(\.passed).count) PASS / \(checks.filter { !$0.passed }.count) FAIL; SETUP \(setupChecks.filter(\.passed).count)/\(setupChecks.count)")
        exit(success ? 0 : 1)
    }
}
'''

def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def member(s: str, marker: str):
    assert s.count(marker) == 1, marker
    start = s.index(marker)
    opening = s.index("{", start)
    depth = 0
    for i in range(opening, len(s)):
        if s[i] == "{": depth += 1
        elif s[i] == "}":
            depth -= 1
            if depth == 0: return s[start:i + 1], start, i + 1
    raise ValueError(marker)


def prepare(repo: Path, out: Path):
    out.mkdir(parents=True, exist_ok=False)
    generated = out / "generated"; generated.mkdir()
    inputs = {}
    manifest = {"whole_sources": WHOLE, "source_inputs": {}, "extractions": [], "generated": {}, "boundary": __doc__}
    for path in WHOLE + REFERENCES:
        raw = (repo / path).read_bytes(); inputs[path] = raw
        p = out / "inputs" / path; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(raw)
        manifest["source_inputs"][path] = {"sha256": sha(raw), "bytes": len(raw),
            "git_blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}
    (out / "runner.py").write_bytes(Path(__file__).read_bytes())
    manifest["runner_sha256"] = sha(Path(__file__).read_bytes())
    expected = inventory()
    (out / "EXPECTED-INVENTORY.json").write_text(json.dumps(expected, indent=2) + "\n")
    manifest["expected_inventory_sha256"] = sha((out / "EXPECTED-INVENTORY.json").read_bytes())
    compiled = []
    original_init = "static let shared = BackendCoordinator()"
    isolated_init = 'static let shared = BackendCoordinator(defaults: UserDefaults(suiteName: ProcessInfo.processInfo.environment["OTZ_JUMP_SOURCE_SUITE"]!)!, initialBackend: .otzaria)'
    for index, path in enumerate(WHOLE):
        raw = inputs[path]; text = raw.decode()
        if path == COORDINATOR:
            assert text.count(original_init) == 1
            text = text.replace(original_init, isolated_init)
            assert text.replace(isolated_init, original_init).encode() == raw
            manifest["coordinator_isolation"] = {"before": original_init, "after": isolated_init, "inverse_exact": True}
        p = generated / f"{index:02d}-{Path(path).name}"; p.write_text(text); compiled.append(str(p))

    def extract(path, marker):
        text, start, end = member(inputs[path].decode(), marker)
        manifest["extractions"].append({"path": path, "marker": marker, "start": start, "end": end, "sha256": sha(text.encode())})
        return text

    def line(path, prefix):
        lines = inputs[path].decode().splitlines(keepends=True)
        matches = [l.removesuffix("\n") for l in lines if l.startswith(prefix)]
        assert len(matches) == 1, prefix
        text = matches[0]; start = inputs[path].decode().index(text)
        manifest["extractions"].append({"path": path, "marker": prefix, "start": start, "end": start+len(text), "sha256": sha(text.encode())})
        return text

    reader_members = [extract(READER, "    var currentBook: BooksData? {")]
    for prefix in ["    var currentPart:", "    var currentPage:", "    var currentHeRef:", "    var currentContentId:",
                   "    var recordHistory:", "    var contentText:", "    var _currentID:",
                   "    var onContentChanged:", "    var onPayloadChanged:", "    var onNavigationLimitsChanged:",
                   "    let historyVM:", "    let bookConnectionMutex =", "    let contentLoadCoordinator =",
                   "    var backendLoadTask:", "    private(set) var selectedTextVersion:", "    private(set) var loadedBackendTextVersion:",
                   "    private(set) var loadedBackendContentToken:", "    @ObservationIgnored private var loadedBackendBookContent:"]:
        reader_members.append(line(READER, prefix))
    payload_start = inputs[READER].decode().index("    var contentPayload: ContentRenderPayload = .init(")
    payload_end = inputs[READER].decode().index("\n    )", payload_start) + len("\n    )")
    payload = inputs[READER].decode()[payload_start:payload_end]
    manifest["extractions"].append({"path": READER, "marker": "    var contentPayload: ContentRenderPayload = .init(",
        "start": payload_start, "end": payload_end, "sha256": sha(payload.encode())})
    reader_members.append(payload)
    reader_members.extend([extract(READER, "    var currentID: Int? {"),
                           extract(READER, "    @ObservationIgnored\n    var bookConnection:"),
                           extract(READER, "    @discardableResult\n    func applyTextVersion("),
                           extract(READER, "    private func invalidateBackendTextContent()"),
                           extract(READER, "    func updateContentState(with content: BookContent,")])
    observed_methods = []
    manifest["task_observations"] = []
    for marker in ["    func jumpToPart(_ part: Int)", "    func jumpToPage(_ page: Int)"]:
        method = extract(PRODUCT, marker)
        task_before = "        Task.detached { [weak self] in"
        task_after = "        let fixtureOriginalTask = Task.detached { [weak self] in"
        assert method.count(task_before) == 1
        observed = method.replace(task_before, task_after)
        closing = observed.rfind("\n    }"); assert closing > 0 and observed[closing:] == "\n    }"
        appendix = "\n        fixtureOriginalTasks.append(fixtureOriginalTask)"
        observed = observed[:closing] + appendix + observed[closing:]
        assert observed.replace(task_after, task_before).replace(appendix, "") == method
        manifest["task_observations"].append({"marker": marker, "before": task_before, "after": task_after, "appendix": appendix,
            "inverse_exact": True, "original_method_sha256": sha(method.encode()), "observed_method_sha256": sha(observed.encode())})
        observed_methods.append(observed)
    ports = r"""
    @ObservationIgnored var fixtureOriginalTasks: [Task<Void, Never>] = []
    func loadAnnotations() { FixtureEffects.active?.record("annotations") }
    func updateWindowTitle(book: BooksData?, page: Int?, part: Int?) {
        FixtureEffects.active?.record("window:\(book?.id.description ?? "nil"):\(part?.description ?? "nil"):\(page?.description ?? "nil")")
    }
"""
    receiver = "import Foundation\nimport Observation\nimport Synchronization\n\n@Observable\nclass ReaderViewModel: ViewModelBase {\n" + "\n\n".join(reader_members) + ports + "\n\n" + "\n\n".join(observed_methods) + "\n}\n"
    helper = "import Foundation\n\n" + extract("Source/Core/Database/DatabaseManager.swift", "struct ShortsMapping:")
    helper += "\n\n" + extract("Source/Core/TextProcessing/ArabicTextRenderer.swift", "struct HonorificReplacementEvent {")
    helper += "\n\nextension String {\n" + extract("Source/Core/TextProcessing/String+TextCleaning.swift", "    func removingHarakat()") + "\n}\n"
    library = "Source/Features/Library/Database/LibraryDataManager.swift"
    helper += "\nextension Notification.Name {\n" + line(library, "    static let bookIdMigrated =") + "\n}\n"
    helper += "\nextension Notification {\n" + extract(library, "    var bookIdMigration:") + "\n}\n"
    helper += "\n\n" + extract("Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift", "struct ContentRenderPayload:")
    frozen_specs = []
    for index, spec in enumerate(SPECS):
        row = dict(spec, expected=expectation(spec, index))
        if spec["event"] == "rejected-then-fresh-retry":
            row["rejectedPrefixExpected"] = expectation(dict(spec, event="same-connection-other-archive"), index)
        frozen_specs.append(row)
    driver = DRIVER.replace("__SPECS_JSON__", json.dumps(frozen_specs, ensure_ascii=False, separators=(",", ":")))
    driver = driver.replace("__CHECK_NAMES__", json.dumps(CHECK_NAMES))
    for name, text in [("OriginalReaderReceiver.swift", receiver), ("OriginalUtilityMembers.swift", helper),
                       ("FixtureBoundaries.swift", BOUNDARIES), ("Controls.swift", driver)]:
        p = generated / name; p.write_text(text); compiled.append(str(p))
    manifest["generated"] = {p.name: sha(p.read_bytes()) for p in generated.glob("*.swift")}
    manifest["compile_inputs"] = compiled
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest, compiled


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo", type=Path, required=True); p.add_argument("--out", type=Path, required=True)
    p.add_argument("--prepare-only", action="store_true")
    p.add_argument("--dependency", type=Path)
    p.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = p.parse_args(); args.repo = args.repo.resolve(); args.out = args.out.resolve()
    manifest, compiled = prepare(args.repo, args.out)
    if args.prepare_only:
        print(json.dumps({"prepared": True, "inputs": len(manifest["source_inputs"]), "whole": len(WHOLE),
            "compiled": len(compiled), "extractions": len(manifest["extractions"]), "product_checks": 715, "setup_checks": 269,
            "runner_sha256": manifest["runner_sha256"], "manifest_sha256": sha((args.out/"INPUTS.json").read_bytes())}))
        return 0
    assert args.dependency is not None, "Exact completed private dependency build is required"
    dependency = args.dependency.resolve()
    build_result_raw = (dependency / "RESULT.json").read_bytes()
    build_result = json.loads(build_result_raw)
    assert build_result["pin"] == "f8745da6ff1ad1e7bab384bd1f9d742439278e99"
    assert build_result["exit"] == 0 and build_result["source_inputs_unchanged_after"] is True
    assert len(build_result["commands"]) == 32 and all(x["exit"] == 0 for x in build_result["commands"])
    archive = Path(build_result["archive"])
    assert archive.parent == dependency and sha(archive.read_bytes()) == build_result["archive_sha256"]
    plan = json.loads((dependency / "PLAN.json").read_text())
    dep_snapshot = Path(plan["snapshot"])
    dep_manifest_raw = (dep_snapshot / "MANIFEST.json").read_bytes()
    assert sha(dep_manifest_raw) == "8c04744f44692769db52d10e88622664e63e28f746eef2e71943ec7bab2198fe"
    dep_manifest = json.loads(dep_manifest_raw)
    assert all(sha((dep_snapshot / "source" / x["path"]).read_bytes()) == x["sha256"] for x in dep_manifest["entries"])
    manifest["dependency"] = {"build_result_sha256": sha(build_result_raw), "source_manifest_sha256": sha(dep_manifest_raw),
        "archive_sha256": build_result["archive_sha256"], "archive": str(archive), "pin": build_result["pin"],
        "builder_sha256": build_result["builder_sha256"], "whole_source_files": len(dep_manifest["entries"])}
    started = time.monotonic(); commands = []
    result = {"compile_exit": None, "runtime_exit": None, "passed": 0, "failed": 0,
              "setup_passed": 0, "setup_failed": 0, "setup_errors": [], "checks": [], "setup_checks": []}

    def run(label, command, timeout, env=None):
        step = {"label": label, "command": command, "timeout_seconds": timeout}
        try:
            r = subprocess.run(command, capture_output=True, timeout=timeout, env=env)
            stdout, stderr, code = r.stdout, r.stderr, r.returncode
        except subprocess.TimeoutExpired as e:
            stdout, stderr, code = e.stdout or b"", e.stderr or b"", 124
            step["timed_out"] = True
        except OSError as e:
            stdout, stderr, code = b"", repr(e).encode(), 125
            step["spawn_error"] = repr(e)
        (args.out / (label+".stdout")).write_bytes(stdout); (args.out / (label+".stderr")).write_bytes(stderr)
        step.update(exit_code=code, stdout_sha256=sha(stdout), stderr_sha256=sha(stderr))
        commands.append(step)
        return code, stdout.decode(errors="replace"), stderr.decode(errors="replace")

    compiler = Path(args.swiftc).absolute()
    version = run("version", [str(compiler), "--version"], 25)
    sdk = run("sdk", ["xcrun", "--sdk", "macosx", "--show-sdk-path"], 25)
    if version[0] != 0 or sdk[0] != 0:
        result["setup_errors"].append("Compiler/SDK setup failed")
    else:
        binary = args.out / "reader-jump-source-integrity-controls"
        command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
                   "-sdk", sdk[1].strip(), "-target", "arm64-apple-macos15.0",
                   "-module-cache-path", str(args.out/"module-cache"), "-parse-as-library", *compiled, str(archive), "-o", str(binary)]
        manifest["compiler"] = {"path": str(compiler), "resolved": str(compiler.resolve()),
            "sha256": sha(compiler.read_bytes()), "version": version[1], "sdk": sdk[1].strip(), "platform": platform.platform()}
        manifest["compile_command"] = command
        compilation = run("compile", command, 150); result["compile_exit"] = compilation[0]
        if compilation[0] == 0:
            env = os.environ.copy(); env["OTZ_JUMP_SOURCE_SUITE"] = "org.otzaria.component.jump-source." + uuid.uuid4().hex
            result["defaults_suite"] = env["OTZ_JUMP_SOURCE_SUITE"]
            runtime = run("runtime", [str(binary), str(args.out/"CASES.json"), str(args.out/"fixture")], 90, env)
            result["runtime_exit"] = runtime[0]
            try:
                cases = json.loads((args.out/"CASES.json").read_text())
                result["checks"] = cases["checks"]; result["setup_checks"] = cases["setupChecks"]
                result["setup_errors"].extend(cases["setupErrors"])
                expected = inventory()
                for label, key in [("product", "checks"), ("setup", "setupChecks")]:
                    actual = [{k: c[k] for k in ("group", "name", "expected")} for c in cases[key]]
                    if actual != expected[label]: result["setup_errors"].append(label+" ordered fixed inventory mismatch")
                    if any(c["passed"] is not (c["actual"] == c["expected"]) for c in cases[key]):
                        result["setup_errors"].append(label+" actual/expected/verdict mismatch")
                if cases["completed"] is not True: result["setup_errors"].append("Child did not complete all cases")
            except Exception as e: result["setup_errors"].append("Required raw case evidence: "+repr(e))
    for prefix, key in [("", "checks"), ("setup_", "setup_checks")]:
        result[prefix+"passed"] = sum(c["passed"] is True for c in result[key])
        result[prefix+"failed"] = sum(c["passed"] is not True for c in result[key])
    result["source_inputs_unchanged_after"] = all(sha((args.repo/p).read_bytes()) == v["sha256"] for p,v in manifest["source_inputs"].items())
    result["dependency_unchanged_after"] = (sha(archive.read_bytes()) == build_result["archive_sha256"]
        and all(sha((dep_snapshot / "source" / x["path"]).read_bytes()) == x["sha256"] for x in dep_manifest["entries"]))
    result["elapsed_seconds"] = time.monotonic()-started
    result["runner_exit"] = 0 if (all(c["exit_code"] == 0 for c in commands) and result["compile_exit"] == 0
        and result["runtime_exit"] == 0 and result["passed"] == 715 and result["failed"] == 0
        and result["setup_passed"] == 269 and result["setup_failed"] == 0 and not result["setup_errors"]
        and result["source_inputs_unchanged_after"] and result["dependency_unchanged_after"]) else 1
    (args.out/"INPUTS.json").write_text(json.dumps(manifest, indent=2)+"\n")
    (args.out/"COMMANDS.json").write_text(json.dumps(commands, indent=2)+"\n")
    result["input_manifest_sha256"] = sha((args.out/"INPUTS.json").read_bytes())
    (args.out/"RESULT.json").write_text(json.dumps(result, indent=2)+"\n")
    print(json.dumps({k:v for k,v in result.items() if k not in ("checks","setup_checks")}, indent=2))
    return result["runner_exit"]


if __name__ == "__main__":
    raise SystemExit(main())
