#!/usr/bin/env python3
"""Original Reader navigation-limit publication with real original SQLite reads.

Complete BookConnection, SQLiteDatabase, macOS-disabled Otzaria adapter, backend
coordinator, content coordinator and model/value dependencies are compiled.
The Reader receiver contains exact original observed properties, currentBook
observer, edition invalidation, connection accessor and entire allocated method.
Only the original detached Task expression is bound to a test-only local handle
and appended after creation; its full inverse is verified. Every negative case
awaits that actual Task.value. There is no replacement dispatcher or sleep oracle.

The full BackendCoordinator has only a reversible shared initializer substitution
to a new disposable UserDefaults suite. Its actual commit and resource witness
methods exercise metadata changes with no registered providers or participants.
BookConnection.connect uses the real original read-only SQLite open. AppConfig
and archive availability ports admit only the two newly created fixture files;
unrelated compressed-data and abbreviation operations fail if reached.

This is current-scope publication, including allowed exact scope-preserving ABA.
It is not general request cancellation, atomic cross-thread DB/bridge publication,
actual iOS adapter/provider/corpus transition, mounted UI, or full App acceptance.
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

PRODUCT = "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift"
READER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
COORDINATOR = "Source/LibraryBackend/BackendCoordinator.swift"
WHOLE = [
    "Source/Core/Database/BookConnection.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/Otzaria/Compatibility/OtzariaBookConnectionAdapter.swift",
    "Source/Core/Database/ArchiveErrors.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/Features/Reader/Models/BookContent.swift",
    "Source/Features/Reader/Models/CleanedTextKey.swift",
    "Source/Features/Reader/Models/ProcessedArabicContent.swift",
    "Source/Features/Reader/Models/TOC.swift",
    "Source/Features/Reader/Models/TOCNode.swift",
    "Source/Features/Reader/Cache/BookPageCache.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    COORDINATOR,
    "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
    "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
    "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift",
    "Source/Core/ViewModels/Base/ViewModelBase.swift",
    "Source/Core/Models/NotificationToken.swift",
]
REFERENCES = [
    PRODUCT, READER,
    "Source/Core/Database/DatabaseManager.swift",
    "Source/Core/TextProcessing/String+TextCleaning.swift",
    "Source/Core/TextProcessing/ArabicTextRenderer.swift",
    "Source/Features/Library/Database/LibraryDataManager.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift",
    "Source/Features/Reader/macOS/Navigation.swift",
    "Source/Features/Reader/iOS/Toolbar/iOSReaderNavigationPopoverView.swift",
    "Source/Otzaria/Compatibility/OtzariaBackendActivation.swift",
]
SENTINELS = [-901, -902, -903]
CHECK_NAMES = ["total_parts", "minimum_page", "maximum_page", "callback_count",
               "callback_payloads", "observed_write_order", "created_task_count"]


def spec(name, values=None, *, part=1, tasks=1, callbacks=1, writes=None):
    values = [3, 2, 8] if values is None else values
    if writes is None:
        writes = ["total", "minimum", "maximum"] if callbacks else []
    return dict(name=name, part=part, values=values, tasks=tasks, callbacks=callbacks,
                writes=writes, payloads=[":".join(map(str, values))] * callbacks)


SPECS = [
    spec("ordinary-part-one"),
    spec("ordinary-part-two", [3, 12, 18], part=2),
    spec("zero-part-original-clamp", part=0),
    spec("negative-part-original-clamp", part=-4),
    spec("same-scope-cached-repeat", tasks=2, callbacks=2,
         writes=["total", "minimum", "maximum"] * 2),
    spec("missing-book-at-entry", SENTINELS, tasks=0, callbacks=0),
    spec("missing-part-at-entry", SENTINELS, tasks=0, callbacks=0),
    spec("qualified-book-at-entry", SENTINELS, tasks=0, callbacks=0),
    spec("disconnected-at-entry", [0, 0, 0]),
    *[spec(n, SENTINELS, callbacks=0) for n in [
        "book-changed", "equal-id-different-book", "part-changed", "book-cleared",
        "part-cleared", "same-book-locator-mutated", "connection-replaced",
        "same-connection-reopened", "same-connection-other-archive",
        "same-connection-cleared", "backend-id-changed", "backend-id-aba",
        "backend-resource-generation-changed",
    ]],
    spec("exact-book-aba"),
    spec("exact-part-aba"),
    spec("same-backend-resource-witness"),
    spec("ordinary-initial-content-finish"),
    spec("reentrant-after-total", [3, -902, -903], callbacks=0, writes=["total"]),
    spec("reentrant-after-minimum", [3, 2, -903], callbacks=0, writes=["total", "minimum"]),
    spec("reentrant-after-maximum", [3, 2, 8], callbacks=0, writes=["total", "minimum", "maximum"]),
    spec("reopened-connection-successful-retry", [7, 102, 108]),
]
assert len(SPECS) == 30


def inventory():
    rows = []
    for s in SPECS:
        expected = [*map(str, s["values"]), str(s["callbacks"]),
                    ",".join(s["payloads"]), ",".join(s["writes"]), str(s["tasks"])]
        assert len(CHECK_NAMES) == len(expected)
        rows.extend({"group": s["name"], "name": n, "expected": v}
                    for n, v in zip(CHECK_NAMES, expected))
        if s["name"] == "reopened-connection-successful-retry":
            rows.extend({"group": s["name"], "name": n, "expected": v} for n,v in [
                ("obsolete_prefix_total", "-901"), ("obsolete_prefix_minimum", "-902"),
                ("obsolete_prefix_maximum", "-903"), ("obsolete_prefix_callback_count", "0")])
    setup = [("global", n) for n in [
        "macos-original-adapter-disabled", "fresh-disposable-suite-empty",
        "fixture-root-under-output", "two-distinct-original-database-files",
        "original-coordinator-initial-backend", "original-database-readonly-open",
        "original-three-query-values", "original-three-query-trace",
    ]]
    for s in SPECS:
        setup.extend((s["name"], n) for n in [
            "actual-task-values-awaited", "sql-confined-to-fixture-book",
        ])
    setup.extend(("special", n) for n in [
        "reconnect-replaced-actual-database-object", "other-archive-replaced-database-object",
        "ordinary-finish-original-request-completed", "ordinary-finish-original-observation-retired",
        "same-resource-kept-original-generation", "changed-resource-advanced-original-generation",
        "backend-aba-advanced-original-generation", "same-scope-repeat-used-original-total-cache",
    ])
    setup.extend(("cleanup", n) for n in [
        "both-database-bytes-unchanged", "both-database-inodes-unchanged",
        "all-owned-trace-endpoints-detached", "only-known-disposable-default-key",
        "disposable-defaults-empty-after-removal",
    ])
    assert len(rows) == 214 and len(setup) == 81
    return {"product": rows, "setup": [{"group": g, "name": n, "expected": "true"} for g, n in setup]}


BOUNDARIES = r'''
import Foundation
import SQLite3
import Synchronization

// The only archive directory/availability boundary. No user paths are read.
enum FixtureArchives {
    static let paths = Mutex<[Int: String]>([:])
}
enum AppConfig {
    static func archiveDatabasePath(archiveId: Int) -> String? {
        FixtureArchives.paths.withLock { $0[archiveId] }
    }
}
final class DatabaseManager: Sendable {
    static let shared = DatabaseManager()
    func checkArchiveAvailability(archiveId: Int) -> Bool {
        guard let path = FixtureArchives.paths.withLock({ $0[archiveId] }) else {
            fatalError("Unqualified archive availability endpoint")
        }
        return FileManager.default.fileExists(atPath: path)
    }
    func loadShortsForBook(_ book: String) -> ShortsMapping {
        fatalError("Unqualified original abbreviation/decompression path")
    }
}
enum ZstdDecompressor {
    static func decompressData(from value: UnsafeRawBufferPointer?) -> String {
        fatalError("Unqualified compressed-column path")
    }
}

// Real SQLite diagnostic hook only: it neither executes nor changes a query.
final class FixtureSQLTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []
    func append(_ sql: String) { lock.lock(); entries.append(sql); lock.unlock() }
    func snapshot() -> [String] { lock.lock(); defer { lock.unlock() }; return entries }
}
// A top-level C callback has no MainActor inheritance from attach(_:).
private func fixtureSQLiteTraceCallback(_ mask: UInt32, _ context: UnsafeMutableRawPointer?,
                                        _ statement: UnsafeMutableRawPointer?, _ other: UnsafeMutableRawPointer?) -> Int32 {
    guard let context, let statement,
          let sql = sqlite3_sql(OpaquePointer(statement)) else { return 0 }
    Unmanaged<FixtureSQLTrace>.fromOpaque(context).takeUnretainedValue().append(String(cString: sql))
    return 0
}
@MainActor final class FixtureTraceAttachments {
    private var handles: [SQLiteDatabase] = []
    let recorder = FixtureSQLTrace()
    func attach(_ database: SQLiteDatabase?) throws {
        guard let database, !handles.contains(where: { $0 === database }) else { return }
        let status = sqlite3_trace_v2(database.dbPointer, UInt32(SQLITE_TRACE_STMT),
            fixtureSQLiteTraceCallback, Unmanaged.passUnretained(recorder).toOpaque())
        guard status == SQLITE_OK else { throw FixtureError(message: "sqlite3_trace_v2 failed: \(status)") }
        handles.append(database)
    }
    func detach() -> Bool {
        var result = true
        for database in handles {
            result = (sqlite3_trace_v2(database.dbPointer, 0, nil, nil) == SQLITE_OK) && result
        }
        handles.removeAll()
        return result
    }
}
struct FixtureError: Error { let message: String }
'''


DRIVER = r'''
import Foundation
import Observation
import SQLite3

@MainActor final class PublicationRecorder {
    var writes: [String] = []
    var payloads: [String] = []
    var reentry: (@MainActor (String) -> Void)?
    func arm(_ reader: ReaderViewModel) {
        withObservationTracking { _ = reader.totalParts } onChange: { [weak self] in
            MainActor.assumeIsolated { self?.willWrite("total") }
        }
        withObservationTracking { _ = reader.minPageInPart } onChange: { [weak self] in
            MainActor.assumeIsolated { self?.willWrite("minimum") }
        }
        withObservationTracking { _ = reader.maxPageInPart } onChange: { [weak self] in
            MainActor.assumeIsolated { self?.willWrite("maximum") }
        }
        reader.onNavigationLimitsChanged = { [weak self, weak reader] in
            guard let self, let reader else { return }
            self.payloads.append("\(reader.totalParts):\(reader.minPageInPart):\(reader.maxPageInPart)")
        }
    }
    private func willWrite(_ property: String) {
        writes.append(property)
        reentry?(property)
    }
}

@main @MainActor struct ReaderNavigationLimitsControls {
    struct Spec: Decodable {
        let name: String
        let part: Int
        let values: [Int]
        let tasks: Int
        let callbacks: Int
        let writes: [String]
        let payloads: [String]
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
        let defaultsBeforeCleanup: [String]; let defaultsAfterCleanup: [String]
        let sqliteVersion: String; let completed: Bool
        let boundary: String
    }
    static var checks: [Check] = []
    static var setupChecks: [Check] = []
    static var setupErrors: [String] = []
    static var queries: [String: [String]] = [:]
    static var taskObservations: [String: Int] = [:]
    static var special: [String: Bool] = [:]
    static var retryPrefixValues: [Int] = []
    static var retryPrefixCallbacks = -1
    static var tracesDetached = true
    static let firstArchive = 710001
    static let secondArchive = 710002
    static let firstBookID = 420000100
    static let preflightBookID = 420009999
    static let specsData = Data(#"__SPECS_JSON__"#.utf8)

    static func record(_ group: String, _ name: String, _ actual: String, _ expected: String) {
        checks.append(.init(group: group, name: name, actual: actual, expected: expected))
    }
    static func setup(_ group: String, _ name: String, _ value: Bool) {
        setupChecks.append(.init(group: group, name: name, actual: String(value), expected: "true"))
    }
    static func require(_ value: Bool, _ message: String) throws {
        if !value { throw FixtureError(message: message) }
    }
    static func witness(_ generation: UInt64) -> BackendCoordinator.ResourceWitness {
        .init(databaseGeneration: generation, searchRevision: 1, profileID: "fixture",
              databasePath: nil, searchFingerprint: nil)
    }
    static func locator() -> TextLocator {
        .init(backend: .sefaria, workKey: "Fixture", position: .canonicalRef("Fixture 1"))
    }
    static func book(_ id: Int, archive: Int = firstArchive) -> BooksData {
        .init(id: id, book: "ספר בדיקה \(id)", archive: archive, muallif: 0)
    }
    static func buildDatabase(_ path: URL, alternate: Bool, count: Int) throws {
        let database = try SQLiteDatabase(path: path.path)
        try database.transaction {
            for id in [preflightBookID] + Array(firstBookID..<(firstBookID + count)) {
                try database.execute(query: "CREATE TABLE b\(id) (part INTEGER NOT NULL, page INTEGER NOT NULL);")
                let values = alternate ? [(1, 102), (1, 108), (2, 112), (2, 118), (7, 172), (7, 178)]
                                       : [(1, 2), (1, 8), (2, 12), (2, 18), (3, 22), (3, 28)]
                for (part, page) in values {
                    try database.execute(query: "INSERT INTO b\(id) (part, page) VALUES (?, ?);", parameters: [part, page])
                }
            }
        }
    }
    static func inode(_ path: URL) throws -> String {
        let a = try FileManager.default.attributesOfItem(atPath: path.path)
        return "\(a[.systemNumber] ?? "missing"):\(a[.systemFileNumber] ?? "missing")"
    }
    static func finishTasks(_ reader: ReaderViewModel) async -> Int {
        let tasks = reader.fixtureOriginalTasks
        for task in tasks { await task.value }
        return tasks.count
    }
    static func recordValues(_ s: Spec, _ reader: ReaderViewModel, _ recorder: PublicationRecorder) {
        record(s.name, "total_parts", String(reader.totalParts), String(s.values[0]))
        record(s.name, "minimum_page", String(reader.minPageInPart), String(s.values[1]))
        record(s.name, "maximum_page", String(reader.maxPageInPart), String(s.values[2]))
        record(s.name, "callback_count", String(recorder.payloads.count), String(s.callbacks))
        record(s.name, "callback_payloads", recorder.payloads.joined(separator: ","), s.payloads.joined(separator: ","))
        record(s.name, "observed_write_order", recorder.writes.joined(separator: ","), s.writes.joined(separator: ","))
        record(s.name, "created_task_count", String(reader.fixtureOriginalTasks.count), String(s.tasks))
        if s.name == "reopened-connection-successful-retry" {
            record(s.name, "obsolete_prefix_total", String(retryPrefixValues[0]), "-901")
            record(s.name, "obsolete_prefix_minimum", String(retryPrefixValues[1]), "-902")
            record(s.name, "obsolete_prefix_maximum", String(retryPrefixValues[2]), "-903")
            record(s.name, "obsolete_prefix_callback_count", String(retryPrefixCallbacks), "0")
        }
    }
    static func run(_ s: Spec, index: Int) async throws {
        let coordinator = BackendCoordinator.shared
        try require(coordinator.commit(.otzaria), "Original isolated coordinator reset refused")
        let reader = ReaderViewModel()
        let id = firstBookID + index
        let originalBook = book(id)
        let originalConnection = reader.bookConnection
        reader.currentBook = originalBook
        reader.currentPart = s.part
        reader.totalParts = -901; reader.minPageInPart = -902; reader.maxPageInPart = -903
        if s.name != "disconnected-at-entry" { try originalConnection.connect(archive: firstArchive) }
        if s.name == "missing-book-at-entry" { reader.currentBook = nil }
        if s.name == "missing-part-at-entry" { reader.currentPart = nil }
        if s.name == "qualified-book-at-entry" { originalBook.backendLocator = locator() }
        let attachments = FixtureTraceAttachments()
        try attachments.attach(originalConnection.db)
        defer { tracesDetached = attachments.detach() && tracesDetached }
        let recorder = PublicationRecorder()
        recorder.arm(reader)
        let initialDatabase = originalConnection.db
        var initialRequest: ReaderInitialContentRequest?
        var initialObservation: ReaderInitialContentSourceObservation?
        if s.name == "ordinary-initial-content-finish" {
            let source = ReaderInitialContentRequest.Source(reader: ObjectIdentifier(reader),
                book: ObjectIdentifier(originalBook), bookID: id, bookLocator: nil, input: .initial(nil),
                backend: coordinator.activeBackendID, backendGeneration: coordinator.generation,
                originalDestination: nil)
            initialRequest = reader.contentLoadCoordinator.beginInitialContentRequest(source: source)
            try require(initialRequest != nil, "Original initial request was not created")
            try require(reader.contentLoadCoordinator.claimInitialContentRequest(initialRequest!, source: source),
                        "Original initial request was not claimed")
            initialObservation = reader.contentLoadCoordinator.initialContentSourceObservation()
            try require(initialObservation?.isCurrent == true, "Original pending observation was not current")
        }
        if s.name == "same-backend-resource-witness" || s.name == "backend-resource-generation-changed" {
            coordinator.observeResourceWitness(witness(1), for: .otzaria)
        }
        let generationBefore = coordinator.generation
        if s.name.hasPrefix("reentrant-after-") {
            recorder.reentry = { [weak reader] property in
                guard let reader else { return }
                if s.name == "reentrant-after-total" && property == "total" {
                    reader.currentBook = book(id)
                } else if s.name == "reentrant-after-minimum" && property == "minimum" {
                    reader.currentPart = 2
                } else if s.name == "reentrant-after-maximum" && property == "maximum" {
                    do {
                        try originalConnection.connect(archive: firstArchive, force: true)
                        try attachments.attach(originalConnection.db)
                    } catch { setupErrors.append("reentrant reconnect: \(error)") }
                }
            }
        }
        reader.updateNavigationLimits()
        // All changes happen in the same original MainActor turn, before it
        // yields to the real pending publication. No artificial task scheduler.
        switch s.name {
        case "book-changed": reader.currentBook = book(id + 100000)
        case "equal-id-different-book": reader.currentBook = book(id)
        case "part-changed": reader.currentPart = 2
        case "book-cleared": reader.currentBook = nil
        case "part-cleared": reader.currentPart = nil
        case "same-book-locator-mutated": originalBook.backendLocator = locator()
        case "connection-replaced":
            let replacement = BookConnection(); try replacement.connect(archive: secondArchive)
            try attachments.attach(replacement.db)
            reader.bookConnectionMutex.withLock { $0 = replacement }
        case "same-connection-reopened":
            try originalConnection.connect(archive: firstArchive, force: true)
            try attachments.attach(originalConnection.db)
            special["reconnect-replaced-actual-database-object"] = originalConnection.db !== initialDatabase
        case "same-connection-other-archive":
            try originalConnection.connect(archive: secondArchive)
            try attachments.attach(originalConnection.db)
            special["other-archive-replaced-database-object"] = originalConnection.db !== initialDatabase
                && originalConnection.currentArchiveId == secondArchive
        case "same-connection-cleared": originalConnection.setDatabase(nil)
        case "backend-id-changed": try require(coordinator.commit(.sefaria), "Original backend commit refused")
        case "backend-id-aba":
            try require(coordinator.commit(.sefaria) && coordinator.commit(.otzaria), "Original backend ABA refused")
            special["backend-aba-advanced-original-generation"] = coordinator.generation > generationBefore
                && coordinator.activeBackendID == .otzaria
        case "backend-resource-generation-changed":
            coordinator.observeResourceWitness(witness(2), for: .otzaria)
            special["changed-resource-advanced-original-generation"] = coordinator.generation == generationBefore + 1
        case "exact-book-aba": reader.currentBook = book(id + 100000); reader.currentBook = originalBook
        case "exact-part-aba": reader.currentPart = 2; reader.currentPart = s.part
        case "same-backend-resource-witness":
            coordinator.observeResourceWitness(witness(1), for: .otzaria)
            special["same-resource-kept-original-generation"] = coordinator.generation == generationBefore
        case "ordinary-initial-content-finish":
            reader.contentLoadCoordinator.finishInitialContentRequest(initialRequest!)
            special["ordinary-finish-original-request-completed"] = initialRequest?.state?.phase == .completed
            special["ordinary-finish-original-observation-retired"] = initialObservation?.isCurrent == false
        case "reopened-connection-successful-retry":
            // Change the original owner/connection while its actual first
            // task is pending, await it, then retry from the new source.
            reader.currentBook = book(id, archive: secondArchive)
            try originalConnection.connect(archive: secondArchive)
            try attachments.attach(originalConnection.db)
            _ = await finishTasks(reader)
            retryPrefixValues = [reader.totalParts, reader.minPageInPart, reader.maxPageInPart]
            retryPrefixCallbacks = recorder.payloads.count
            reader.fixtureOriginalTasks.removeAll()
            // The original total cache is keyed only by book ID; evict only
            // this disposable test book before reading the different archive.
            // Cache replacement policy itself is outside this product scope.
            BookConnection.totalPartsCache.removeObject(forKey: String(id) as NSString)
            // A rejected prefix has not consumed its one-shot observations.
            // Issue distinct fixture reset values to drain those original
            // observations before arming the retry; retain prefix evidence.
            reader.totalParts = -801; reader.minPageInPart = -802; reader.maxPageInPart = -803
            reader.totalParts = -901; reader.minPageInPart = -902; reader.maxPageInPart = -903
            recorder.writes.removeAll(); recorder.payloads.removeAll()
            recorder.arm(reader); reader.updateNavigationLimits()
        default: break
        }
        var completed = await finishTasks(reader)
        if s.name == "same-scope-cached-repeat" {
            let firstQueries = attachments.recorder.snapshot()
            // Reset without an armed observation. The second read still uses
            // the original total cache and emits real changed-value events.
            reader.totalParts = -901; reader.minPageInPart = -902; reader.maxPageInPart = -903
            recorder.arm(reader); reader.updateNavigationLimits()
            completed = await finishTasks(reader)
            let after = attachments.recorder.snapshot()
            special["same-scope-repeat-used-original-total-cache"] = firstQueries.count == 3
                && after.count == 5
                && BookConnection.totalPartsCache.object(forKey: String(id) as NSString)?.intValue == 3
        }
        taskObservations[s.name] = completed
        queries[s.name] = attachments.recorder.snapshot()
        recordValues(s, reader, recorder)
        setup(s.name, "actual-task-values-awaited", completed == reader.fixtureOriginalTasks.count)
        setup(s.name, "sql-confined-to-fixture-book", queries[s.name]!.allSatisfy {
            $0.contains("FROM b\(id)") && !$0.contains("INSERT") && !$0.contains("UPDATE") && !$0.contains("DELETE")
        })
        BookConnection.totalPartsCache.removeObject(forKey: String(id) as NSString)
    }
    static func main() async {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let fixture = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let suite = ProcessInfo.processInfo.environment["OTZ_NAV_LIMITS_SUITE"]!
        let defaults = UserDefaults(suiteName: suite)!
        var beforeKeys: [String] = []; var afterKeys: [String] = []
        var completed = false
        do {
            let specs = try JSONDecoder().decode([Spec].self, from: specsData)
            setup("global", "macos-original-adapter-disabled", !OtzariaBookConnectionAdapter.isEnabled)
            setup("global", "fresh-disposable-suite-empty", (defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)
            setup("global", "fixture-root-under-output", fixture.deletingLastPathComponent() == output.deletingLastPathComponent())
            try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: false)
            let first = fixture.appendingPathComponent("first.sqlite")
            let second = fixture.appendingPathComponent("second.sqlite")
            try buildDatabase(first, alternate: false, count: specs.count)
            try buildDatabase(second, alternate: true, count: specs.count)
            let bytes = [try Data(contentsOf: first), try Data(contentsOf: second)]
            let inodes = [try inode(first), try inode(second)]
            setup("global", "two-distinct-original-database-files", inodes[0] != inodes[1] && bytes[0] != bytes[1])
            FixtureArchives.paths.withLock { $0 = [firstArchive: first.path, secondArchive: second.path] }
            setup("global", "original-coordinator-initial-backend", BackendCoordinator.shared.activeBackendID == .otzaria)
            let preflight = BookConnection(); try preflight.connect(archive: firstArchive)
            setup("global", "original-database-readonly-open", preflight.currentArchiveId == firstArchive
                && preflight.db != nil && sqlite3_db_readonly(preflight.db!.dbPointer, "main") == 1)
            let trace = FixtureTraceAttachments(); try trace.attach(preflight.db)
            let a = preflight.getTotalParts(bkid: String(preflightBookID))
            let b = preflight.getMinPagesInPart(bkid: String(preflightBookID), part: 1)
            let c = preflight.getPagesInPart(bkid: String(preflightBookID), part: 1)
            setup("global", "original-three-query-values", [a, b, c] == [3, 2, 8])
            let sql = trace.recorder.snapshot(); queries["preflight"] = sql
            setup("global", "original-three-query-trace", sql.count == 3 && sql[0].contains("SELECT MAX(")
                && sql[1].contains("SELECT MIN(page)") && sql[2].contains("SELECT MAX(page)"))
            tracesDetached = trace.detach() && tracesDetached
            BookConnection.totalPartsCache.removeObject(forKey: String(preflightBookID) as NSString)
            for (index, s) in specs.enumerated() { try await run(s, index: index) }
            for name in ["reconnect-replaced-actual-database-object", "other-archive-replaced-database-object",
                         "ordinary-finish-original-request-completed", "ordinary-finish-original-observation-retired",
                         "same-resource-kept-original-generation", "changed-resource-advanced-original-generation",
                         "backend-aba-advanced-original-generation", "same-scope-repeat-used-original-total-cache"] {
                setup("special", name, special[name] == true)
            }
            setup("cleanup", "both-database-bytes-unchanged", [try Data(contentsOf: first), try Data(contentsOf: second)] == bytes)
            setup("cleanup", "both-database-inodes-unchanged", [try inode(first), try inode(second)] == inodes)
            setup("cleanup", "all-owned-trace-endpoints-detached", tracesDetached)
            beforeKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            setup("cleanup", "only-known-disposable-default-key", beforeKeys == [BackendCoordinator.selectionDefaultsKey])
            defaults.removePersistentDomain(forName: suite); _ = defaults.synchronize()
            afterKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
            setup("cleanup", "disposable-defaults-empty-after-removal", afterKeys.isEmpty)
            FixtureArchives.paths.withLock { $0.removeAll() }
            completed = true
        } catch {
            setupErrors.append(String(describing: error))
            defaults.removePersistentDomain(forName: suite); _ = defaults.synchronize()
        }
        let result = Evidence(checks: checks, setupChecks: setupChecks, setupErrors: setupErrors,
            queries: queries, taskObservations: taskObservations, defaultsBeforeCleanup: beforeKeys,
            defaultsAfterCleanup: afterKeys, sqliteVersion: String(cString: sqlite3_libversion()), completed: completed,
            boundary: "Whole original SQLite/BookConnection/macOS adapter/BackendCoordinator; extracted original Reader receiver and method; real Task.value observation; isolated archive ports/defaults; no iOS provider, App, UI or atomic cross-thread scope claim.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(result).write(to: output)
        } catch { FileHandle.standardError.write(Data("Unable to retain CASES.json: \(error)\n".utf8)); exit(2) }
        let success = completed && checks.count == 214 && setupChecks.count == 81
            && Set(checks.map { $0.group + ":" + $0.name }).count == 214
            && Set(setupChecks.map { $0.group + ":" + $0.name }).count == 81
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
    isolated_init = 'static let shared = BackendCoordinator(defaults: UserDefaults(suiteName: ProcessInfo.processInfo.environment["OTZ_NAV_LIMITS_SUITE"]!)!, initialBackend: .otzaria)'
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
    for prefix in ["    var currentPart:", "    var totalParts:", "    var minPageInPart:", "    var maxPageInPart:",
                   "    var onNavigationLimitsChanged:", "    let bookConnectionMutex =", "    let contentLoadCoordinator =",
                   "    var backendLoadTask:", "    private(set) var selectedTextVersion:", "    private(set) var loadedBackendTextVersion:",
                   "    private(set) var loadedBackendContentToken:", "    @ObservationIgnored private var loadedBackendBookContent:"]:
        reader_members.append(line(READER, prefix))
    reader_members.extend([extract(READER, "    @ObservationIgnored\n    var bookConnection:"),
                           extract(READER, "    @discardableResult\n    func applyTextVersion("),
                           extract(READER, "    private func invalidateBackendTextContent()")])
    method = extract(PRODUCT, "    func updateNavigationLimits()")
    task_before = "        Task.detached { [weak self] in"
    task_after = "        let fixtureOriginalTask = Task.detached { [weak self] in"
    assert method.count(task_before) == 1
    observed = method.replace(task_before, task_after)
    closing = observed.rfind("\n    }"); assert closing > 0 and observed[closing:] == "\n    }"
    appendix = "\n        fixtureOriginalTasks.append(fixtureOriginalTask)"
    observed = observed[:closing] + appendix + observed[closing:]
    assert observed.replace(task_after, task_before).replace(appendix, "") == method
    manifest["task_observation"] = {"before": task_before, "after": task_after, "appendix": appendix,
        "inverse_exact": True, "original_method_sha256": sha(method.encode()), "observed_method_sha256": sha(observed.encode())}
    receiver = "import Foundation\nimport Observation\nimport Synchronization\n\n@Observable\nclass ReaderViewModel: ViewModelBase {\n" + "\n\n".join(reader_members) + "\n\n    @ObservationIgnored var fixtureOriginalTasks: [Task<Void, Never>] = []\n\n" + observed + "\n}\n"
    helper = "import Foundation\n\n" + extract("Source/Core/Database/DatabaseManager.swift", "struct ShortsMapping:")
    helper += "\n\n" + extract("Source/Core/TextProcessing/ArabicTextRenderer.swift", "struct HonorificReplacementEvent {")
    helper += "\n\nextension String {\n" + extract("Source/Core/TextProcessing/String+TextCleaning.swift", "    func removingHarakat()") + "\n}\n"
    library = "Source/Features/Library/Database/LibraryDataManager.swift"
    helper += "\nextension Notification.Name {\n" + line(library, "    static let bookIdMigrated =") + "\n}\n"
    helper += "\nextension Notification {\n" + extract(library, "    var bookIdMigration:") + "\n}\n"
    driver = DRIVER.replace("__SPECS_JSON__", json.dumps(SPECS, separators=(",", ":")))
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
    p.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = p.parse_args(); args.repo = args.repo.resolve(); args.out = args.out.resolve()
    manifest, compiled = prepare(args.repo, args.out)
    if args.prepare_only:
        print(json.dumps({"prepared": True, "inputs": len(manifest["source_inputs"]), "whole": len(WHOLE),
            "compiled": len(compiled), "extractions": len(manifest["extractions"]), "product_checks": 214, "setup_checks": 81,
            "runner_sha256": manifest["runner_sha256"], "manifest_sha256": sha((args.out/"INPUTS.json").read_bytes())}))
        return 0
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
        binary = args.out / "reader-navigation-limits-controls"
        command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
                   "-sdk", sdk[1].strip(), "-target", "arm64-apple-macos15.0",
                   "-module-cache-path", str(args.out/"module-cache"), "-parse-as-library", *compiled, "-o", str(binary)]
        manifest["compiler"] = {"path": str(compiler), "resolved": str(compiler.resolve()),
            "sha256": sha(compiler.read_bytes()), "version": version[1], "sdk": sdk[1].strip(), "platform": platform.platform()}
        manifest["compile_command"] = command
        compilation = run("compile", command, 150); result["compile_exit"] = compilation[0]
        if compilation[0] == 0:
            env = os.environ.copy(); env["OTZ_NAV_LIMITS_SUITE"] = "org.otzaria.component.navigation-limits." + uuid.uuid4().hex
            result["defaults_suite"] = env["OTZ_NAV_LIMITS_SUITE"]
            runtime = run("runtime", [str(binary), str(args.out/"CASES.json"), str(args.out/"fixture")], 45, env)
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
    result["elapsed_seconds"] = time.monotonic()-started
    result["runner_exit"] = 0 if (all(c["exit_code"] == 0 for c in commands) and result["compile_exit"] == 0
        and result["runtime_exit"] == 0 and result["passed"] == 214 and result["failed"] == 0
        and result["setup_passed"] == 81 and result["setup_failed"] == 0 and not result["setup_errors"]
        and result["source_inputs_unchanged_after"]) else 1
    (args.out/"INPUTS.json").write_text(json.dumps(manifest, indent=2)+"\n")
    (args.out/"COMMANDS.json").write_text(json.dumps(commands, indent=2)+"\n")
    result["input_manifest_sha256"] = sha((args.out/"INPUTS.json").read_bytes())
    (args.out/"RESULT.json").write_text(json.dumps(result, indent=2)+"\n")
    print(json.dumps({k:v for k,v in result.items() if k not in ("checks","setup_checks")}, indent=2))
    return result["runner_exit"]


if __name__ == "__main__":
    raise SystemExit(main())
