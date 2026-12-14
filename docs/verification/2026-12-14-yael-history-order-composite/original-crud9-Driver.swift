import Foundation
import SQLite3

private struct Image: Codable, Equatable {
    let entries: [Int]
    let pending: [String]
}

private struct Result: Codable {
    let name: String
    let assertions: Int
    let failures: [String]
    let observations: [String: Image]
}

private struct Context {
    let subject: HistoryDatabaseManager
    let original: SQLiteDatabase
    let folder: URL
}

private final class Replacement: @unchecked Sendable {
    let action: () throws -> Void
    private let lock = NSLock()
    private(set) var calls = 0
    private(set) var error: String?
    init(_ action: @escaping () throws -> Void) { self.action = action }
    func perform() {
        lock.lock()
        guard calls == 0 else { lock.unlock(); return }
        calls = 1
        lock.unlock()
        do { try action() }
        catch { self.error = String(describing: error) }
    }
}

private func replaceOnOriginalWrite(_ context: UnsafeMutableRawPointer?, _ operation: Int32,
                                    _ database: UnsafePointer<CChar>?, _ table: UnsafePointer<CChar>?,
                                    _ rowID: sqlite3_int64) {
    guard operation == SQLITE_INSERT || operation == SQLITE_DELETE,
          let context, let table, String(cString: table) == "reading_entries" else { return }
    // The original SQLite handle is untouched inside the callback. Only the
    // real manager's publication changes, through opening a separate file.
    Unmanaged<Replacement>.fromOpaque(context).takeUnretainedValue().perform()
}

private enum ExpectedFailure: Error { case outerRollback }

@MainActor
private enum Checks {
    static var root: URL!
    static var checks = 0
    static var failures: [String] = []
    static var observations: [String: Image] = [:]
    static var results: [Result] = []

    static func check(_ value: Bool, _ message: String) {
        checks += 1
        if !value { failures.append(message) }
    }

    static func entry(_ id: Int) -> ReadingEntry {
        ReadingEntry(bookId: id, lastContentId: id * 10,
                     lastOpenedAt: Date(timeIntervalSince1970: 1_600_000_000),
                     favoritedAt: nil, positionUpdatedAt: nil,
                     updatedAt: Date(timeIntervalSince1970: 1_600_000_030),
                     isFavorite: false, ckRecordId: "record-\(id)")
    }

    static func image(_ database: SQLiteDatabase) throws -> Image {
        Image(entries: try database.fetch(query: "SELECT book_id FROM reading_entries ORDER BY book_id;") { $0.int(at: 0) },
              pending: try database.fetch(query: "SELECT ck_record_id, operation FROM sync_pending ORDER BY ck_record_id;") {
                  ($0.string(at: 0) ?? "<null>") + ":" + ($0.string(at: 1) ?? "<null>")
              })
    }

    static func reopen(_ folder: URL) throws -> Image {
        try image(SQLiteDatabase(path: folder.appendingPathComponent("History.sqlite").path))
    }

    static func record(_ c: Context) throws -> (Image, Image) {
        let original = try reopen(c.folder)
        let replacement = try reopen(c.folder.appendingPathComponent("replacement", isDirectory: true))
        observations["original_independently_reopened"] = original
        observations["replacement_independently_reopened"] = replacement
        return (original, replacement)
    }

    static func replacement(_ c: Context) -> Replacement {
        let ownerRoot = root!
        return Replacement {
            let next = c.folder.appendingPathComponent("replacement", isDirectory: true)
            try FixturePaths.select(next, below: ownerRoot)
            try c.subject.setupDatabaseThrowing(at: next)
        }
    }

    static func replaceDuring(_ c: Context, _ body: () throws -> Void) throws {
        let change = replacement(c)
        sqlite3_update_hook(c.original.dbPointer, replaceOnOriginalWrite, Unmanaged.passUnretained(change).toOpaque())
        defer { sqlite3_update_hook(c.original.dbPointer, nil, nil) }
        try body()
        check(change.calls == 1, "The real SQLite callback must replace the manager exactly once")
        check(change.error == nil, "The separate replacement database must open through the real setup API")
        check(try c.subject.fixtureDatabase() !== c.original, "The manager must actually publish a different connection")
    }

    static func rejectPending(_ c: Context) throws {
        try c.original.execute(query: "CREATE TRIGGER fixture_pending_failure BEFORE INSERT ON sync_pending BEGIN SELECT RAISE(ABORT, 'fixture pending failure'); END;")
    }

    static func run(_ name: String, _ body: (Context) throws -> Void) {
        checks = 0; failures = []; observations = [:]
        do {
            let folder = root.appendingPathComponent(name, isDirectory: true)
            guard !FileManager.default.fileExists(atPath: folder.path) else { throw MigrationFixtureError.invalidPrivatePath }
            try FixturePaths.select(folder, below: root)
            let subject = HistoryDatabaseManager.shared
            defer { subject.disconnect() }
            if (try? subject.fixtureDatabase()) == nil { try subject.setupDatabaseThrowing(at: folder) }
            try body(Context(subject: subject, original: subject.fixtureDatabase(), folder: folder))
        } catch {
            failures.append("Unexpected original API or fixture error: \(error)")
        }
        results.append(Result(name: name, assertions: checks, failures: failures, observations: observations))
    }

    static func all() {
        run("upsert_replacement") { c in
            try replaceDuring(c) { try c.subject.upsertEntries([entry(1)]) }
            let (old, new) = try record(c)
            check(old == Image(entries: [1], pending: ["record-1:upload"]), "The original row and its upload record must commit together")
            check(new == Image(entries: [], pending: []), "An upsert must not write its pending record into the replacement")
        }
        run("delete_replacement") { c in
            try c.subject.upsertEntries([entry(2)], trackPending: false)
            try replaceDuring(c) { try c.subject.deleteEntries(bookIds: [2]) }
            let (old, new) = try record(c)
            check(old == Image(entries: [], pending: ["record-2:delete"]), "The original deletion and its pending record must commit together")
            check(new == Image(entries: [], pending: []), "A delete must not write its pending record into the replacement")
        }
        run("upsert_two_chunks_replacement") { c in
            let entries = (1...51).map(entry)
            try replaceDuring(c) { try c.subject.upsertEntries(entries) }
            let (old, new) = try record(c)
            check(old.entries == Array(1...51), "Both original50-row chunks must write to the captured connection")
            check(old.pending == (1...51).map { "record-\($0)" }.sorted().map { "\($0):upload" }, "Pending records for both chunks must stay with their entries")
            check(new == Image(entries: [], pending: []), "A replacement must stay unchanged across both chunks")
        }
        run("upsert_pending_failure_after_replacement") { c in
            try rejectPending(c)
            var error: Error?
            try replaceDuring(c) {
                do { try c.subject.upsertEntries([entry(3)]) }
                catch let failure { error = failure }
            }
            let (old, new) = try record(c)
            check(error != nil, "The original pending-store failure must reach the public throwing API")
            check(old == Image(entries: [], pending: []), "A failed pending write must roll back the original entry")
            check(new == Image(entries: [], pending: []), "Rollback must leave no orphan pending record in the replacement")
        }
        run("delete_pending_failure_after_replacement") { c in
            try c.subject.upsertEntries([entry(4)], trackPending: false)
            try rejectPending(c)
            var error: Error?
            try replaceDuring(c) {
                do { try c.subject.deleteEntries(bookIds: [4]) }
                catch let failure { error = failure }
            }
            let (old, new) = try record(c)
            check(error != nil, "The original delete-pending failure must reach the public throwing API")
            check(old == Image(entries: [4], pending: []), "A failed pending write must restore the deleted original entry")
            check(new == Image(entries: [], pending: []), "A failed delete must leave no orphan pending record in the replacement")
        }
        run("ordinary_delete_precedence") { c in
            try c.original.execute(query: "INSERT INTO sync_pending(ck_record_id,operation,queued_at) VALUES ('record-5','delete',42);")
            try c.subject.upsertEntries([entry(5), entry(6)])
            check(try reopen(c.folder) == Image(entries: [5, 6], pending: ["record-5:delete", "record-6:upload"]), "Existing delete precedence must be preserved")
            try c.subject.deleteEntries(bookIds: [6])
            check(try reopen(c.folder) == Image(entries: [5], pending: ["record-5:delete", "record-6:delete"]), "Ordinary delete must replace its queued upload")
        }
        run("track_pending_false") { c in
            try replaceDuring(c) { try c.subject.upsertEntries([entry(7)], trackPending: false) }
            let (old, new) = try record(c)
            check(old == Image(entries: [7], pending: []), "trackPending=false must retain the original public contract")
            check(new == Image(entries: [], pending: []), "trackPending=false must leave the replacement untouched")
        }
        run("outer_rollback") { c in
            var expectedError = false
            do {
                try c.subject.transaction {
                    try c.subject.upsertEntries([entry(8)])
                    throw ExpectedFailure.outerRollback
                }
            } catch ExpectedFailure.outerRollback { expectedError = true }
            check(expectedError, "The unchanged original outer transaction must propagate its failure")
            check(try reopen(c.folder) == Image(entries: [], pending: []), "Nested upsert must leave both rows and pending records rolled back")
        }
        run("ordinary_pending_failure") { c in
            try rejectPending(c)
            var failed = false
            do { try c.subject.upsertEntries([entry(9)]) }
            catch { failed = true }
            check(failed, "Ordinary pending-store failure must still throw")
            check(try reopen(c.folder) == Image(entries: [], pending: []), "Ordinary pending-store failure must remain atomic")
        }
    }
}

@main
private struct Main {
    @MainActor static func main() {
        do {
            guard CommandLine.arguments.count == 2 else { throw MigrationFixtureError.unexpectedArguments }
            let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            guard root.lastPathComponent.hasPrefix("migration-fixture-"), !FileManager.default.fileExists(atPath: root.path) else { throw MigrationFixtureError.invalidPrivatePath }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            Checks.root = root
            Checks.all()
            struct Summary: Codable {
                let scope: String
                let cases: Int
                let assertions: Int
                let passed: Int
                let failed: Int
                let results: [Result]
            }
            let failed = Checks.results.filter { !$0.failures.isEmpty }.count
            let report = Summary(scope: "Full-source History bulk CRUD with actual SQLite replacement callbacks; no app/native or migration acceptance claim", cases: Checks.results.count,
                                 assertions: Checks.results.reduce(0) { $0 + $1.assertions }, passed: Checks.results.count - failed, failed: failed, results: Checks.results)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            print(String(data: try encoder.encode(report), encoding: .utf8)!)
            exit(failed == 0 ? 0 : 1)
        } catch {
            print("Fixture setup failed: \(error)")
            exit(2)
        }
    }
}
