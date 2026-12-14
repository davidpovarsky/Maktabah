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

// New composite/order cases. The nine preceding CRUD controls remain exact.
private struct OrderImage: Codable, Equatable {
    let entries: [Int]
    let pending: [String]
    let order: [Int]
}

private struct OrderResult: Codable {
    let name: String
    let assertions: Int
    let failures: [String]
    let observations: [String: OrderImage]
}

private final class OrderHook: @unchecked Sendable {
    let table: String
    let operation: Int32
    let replacement: Replacement
    init(table: String, operation: Int32, replacement: Replacement) {
        self.table = table
        self.operation = operation
        self.replacement = replacement
    }
}

private func replaceOnSelectedWrite(_ context: UnsafeMutableRawPointer?, _ operation: Int32,
                                    _ database: UnsafePointer<CChar>?, _ table: UnsafePointer<CChar>?,
                                    _ rowID: sqlite3_int64) {
    guard let context, let table else { return }
    let hook = Unmanaged<OrderHook>.fromOpaque(context).takeUnretainedValue()
    guard operation == hook.operation, String(cString: table) == hook.table else { return }
    hook.replacement.perform()
}

@MainActor
private enum OrderChecks {
    static var root: URL!
    static var assertions = 0
    static var failures: [String] = []
    static var observations: [String: OrderImage] = [:]
    static var results: [OrderResult] = []

    static func check(_ value: Bool, _ message: String) {
        assertions += 1
        if !value { failures.append(message) }
    }

    static func image(_ database: SQLiteDatabase) throws -> OrderImage {
        OrderImage(
            entries: try database.fetch(query: "SELECT book_id FROM reading_entries ORDER BY book_id;") { $0.int(at: 0) },
            pending: try database.fetch(query: "SELECT ck_record_id, operation FROM sync_pending ORDER BY ck_record_id;") {
                ($0.string(at: 0) ?? "<null>") + ":" + ($0.string(at: 1) ?? "<null>")
            },
            order: try database.fetch(query: "SELECT book_id FROM history_order ORDER BY position;") { $0.int(at: 0) }
        )
    }

    static func reopen(_ folder: URL) throws -> OrderImage {
        try image(SQLiteDatabase(path: folder.appendingPathComponent("History.sqlite").path))
    }

    static func record(_ context: Context) throws -> (OrderImage, OrderImage) {
        let original = try reopen(context.folder)
        let replacement = try reopen(context.folder.appendingPathComponent("replacement", isDirectory: true))
        observations["original_independently_reopened"] = original
        observations["replacement_independently_reopened"] = replacement
        return (original, replacement)
    }

    static func replaceDuring(_ context: Context, table: String, operation: Int32,
                              _ body: () throws -> Void) throws {
        let ownerRoot = root!
        let replacement = Replacement {
            let folder = context.folder.appendingPathComponent("replacement", isDirectory: true)
            try FixturePaths.select(folder, below: ownerRoot)
            try context.subject.setupDatabaseThrowing(at: folder)
            // Seed a distinguishable second store through the actual manager.
            // The callback neither writes to nor closes the original handle.
            try context.subject.upsertEntries([Checks.entry(90)], trackPending: false)
            try context.subject.replaceHistoryOrder([90])
        }
        let hook = OrderHook(table: table, operation: operation, replacement: replacement)
        sqlite3_update_hook(context.original.dbPointer, replaceOnSelectedWrite, Unmanaged.passUnretained(hook).toOpaque())
        defer { sqlite3_update_hook(context.original.dbPointer, nil, nil) }
        try body()
        check(replacement.calls == 1, "The actual SQLite update callback must replace the manager exactly once")
        check(replacement.error == nil, "The real replacement setup and distinct seed must succeed")
        check(try context.subject.fixtureDatabase() !== context.original, "A different connection must actually be published")
    }

    static func seed(_ context: Context) throws {
        try context.subject.upsertEntries([Checks.entry(1), Checks.entry(2)], trackPending: false)
        try context.subject.replaceHistoryOrder([1, 2])
    }

    static func rejectOrderThree(_ context: Context) throws {
        try context.original.execute(query: "CREATE TRIGGER fixture_order_failure BEFORE INSERT ON history_order WHEN NEW.book_id = 3 BEGIN SELECT RAISE(ABORT, 'fixture order failure'); END;")
    }

    static let replacementSeed = OrderImage(entries: [90], pending: [], order: [90])
    static let originalSeed = OrderImage(entries: [1, 2], pending: [], order: [1, 2])

    static func run(_ name: String, _ body: (Context) throws -> Void) {
        assertions = 0; failures = []; observations = [:]
        do {
            let folder = root.appendingPathComponent(name, isDirectory: true)
            guard !FileManager.default.fileExists(atPath: folder.path) else { throw MigrationFixtureError.invalidPrivatePath }
            try FixturePaths.select(folder, below: root)
            let subject = HistoryDatabaseManager.shared
            defer { subject.disconnect() }
            if (try? subject.fixtureDatabase()) == nil { try subject.setupDatabaseThrowing(at: folder) }
            let context = Context(subject: subject, original: try subject.fixtureDatabase(), folder: folder)
            try seed(context)
            try body(context)
        } catch {
            failures.append("Unexpected original API or fixture error: \(error)")
        }
        results.append(OrderResult(name: name, assertions: assertions, failures: failures, observations: observations))
    }

    static func all() {
        run("order_direct_replacement") { context in
            // INSERT is used deliberately: SQLite's DELETE truncate optimization
            // need not issue update-hook callbacks for an unqualified DELETE.
            try replaceDuring(context, table: "history_order", operation: SQLITE_INSERT) {
                try context.subject.replaceHistoryOrder([3, 4])
            }
            let (old, new) = try record(context)
            check(old == OrderImage(entries: [1, 2], pending: [], order: [3, 4]), "Every order row must stay on the helper's original connection")
            check(new == replacementSeed, "A direct order write must leave the replacement's rows and order unchanged")
        }
        run("save_order_replacement") { context in
            try replaceDuring(context, table: "history_order", operation: SQLITE_INSERT) {
                context.subject.saveHistoryOrder([3, 4])
            }
            let (old, new) = try record(context)
            check(old == OrderImage(entries: [1, 2], pending: [], order: [3, 4]), "The public saved order must commit wholly in its captured store")
            check(new == replacementSeed, "The public saved order must not append to another store")
        }
        run("outer_order_rollback_after_replacement") { context in
            var expectedError = false
            try replaceDuring(context, table: "history_order", operation: SQLITE_INSERT) {
                do {
                    try context.subject.transaction {
                        try context.subject.replaceHistoryOrder([3, 4])
                        throw ExpectedFailure.outerRollback
                    }
                } catch ExpectedFailure.outerRollback { expectedError = true }
            }
            let (old, new) = try record(context)
            check(expectedError, "The original caller's outer transaction error must propagate")
            check(old == originalSeed, "Outer rollback must restore every old order row")
            check(new == replacementSeed, "No order row may escape rollback into the replacement")
        }
        run("cloudkit_composite_replacement") { context in
            try replaceDuring(context, table: "reading_entries", operation: SQLITE_DELETE) {
                try context.subject.saveCloudKitChanges(deletedIds: [1], upsertedEntries: [Checks.entry(3)], finalOrder: [2, 3])
            }
            let (old, new) = try record(context)
            check(old == OrderImage(entries: [2, 3], pending: [], order: [2, 3]), "CloudKit delete, upsert and order must commit together without pending writes")
            check(new == replacementSeed, "A CloudKit composite must not touch replacement entries or order")
        }
        run("migration_composite_replacement") { context in
            try replaceDuring(context, table: "reading_entries", operation: SQLITE_INSERT) {
                try context.subject.saveMigrationChanges(newEntries: [Checks.entry(3)], finalOrder: [1, 2, 3])
            }
            let (old, new) = try record(context)
            check(old == OrderImage(entries: [1, 2, 3], pending: ["record-3:upload"], order: [1, 2, 3]), "KVS composite entry, pending upload and order must remain one transaction")
            check(new == replacementSeed, "A KVS composite must leave replacement entries, pending and order unchanged")
        }
        run("cloudkit_composite_order_failure") { context in
            try rejectOrderThree(context)
            var failure: Error?
            try replaceDuring(context, table: "reading_entries", operation: SQLITE_DELETE) {
                do { try context.subject.saveCloudKitChanges(deletedIds: [1], upsertedEntries: [Checks.entry(3)], finalOrder: [2, 3]) }
                catch { failure = error }
            }
            let (old, new) = try record(context)
            check(failure != nil, "An original order-table failure must reach the public throwing CloudKit API")
            check(old == originalSeed, "An order failure must roll back the earlier original delete and upsert")
            check(new == replacementSeed, "A failed CloudKit composite must not leak writes to a replacement")
        }
        run("migration_composite_order_failure") { context in
            try rejectOrderThree(context)
            var failure: Error?
            try replaceDuring(context, table: "reading_entries", operation: SQLITE_INSERT) {
                do { try context.subject.saveMigrationChanges(newEntries: [Checks.entry(3)], finalOrder: [1, 2, 3]) }
                catch { failure = error }
            }
            let (old, new) = try record(context)
            check(failure != nil, "An original order-table failure must reach the public throwing KVS composite API")
            check(old == originalSeed, "An order failure must roll back the earlier entry and pending upload")
            check(new == replacementSeed, "A failed KVS composite must not write into its replacement")
        }
        run("nonfavorite_removal_original_caller") { context in
            try replaceDuring(context, table: "reading_entries", operation: SQLITE_DELETE) {
                // Each product variant appends its own byte-exact DB block
                // extracted from handleNonFavoritedHistoryRemoval in Core.
                try context.subject.fixtureNonFavoriteRemoval(deletedIds: [1], order: [2])
            }
            let (old, new) = try record(context)
            check(old == OrderImage(entries: [2], pending: ["record-1:delete"], order: [2]), "The actual nonfavorite removal caller must retain pending deletion and final order on its original store")
            check(new == replacementSeed, "The actual nonfavorite removal caller must not replace the newly published store's order")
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
            OrderChecks.root = root
            OrderChecks.all()
            struct Summary: Codable {
                let scope: String
                let cases: Int
                let assertions: Int
                let passed: Int
                let failed: Int
                let regressionCases: Int
                let regressionAssertions: Int
                let regressionResults: [Result]
                let compositeCases: Int
                let compositeAssertions: Int
                let compositeResults: [OrderResult]
            }
            let regressionFailures = Checks.results.filter { !$0.failures.isEmpty }.count
            let compositeFailures = OrderChecks.results.filter { !$0.failures.isEmpty }.count
            let regressionAssertions = Checks.results.reduce(0) { $0 + $1.assertions }
            let compositeAssertions = OrderChecks.results.reduce(0) { $0 + $1.assertions }
            let failed = regressionFailures + compositeFailures
            let count = Checks.results.count + OrderChecks.results.count
            let report = Summary(scope: "Original nine bulk CRUD controls plus eight actual SQLite order/composite replacement cases; no app/native or legacy migration17 acceptance claim", cases: count,
                                 assertions: regressionAssertions + compositeAssertions, passed: count - failed, failed: failed,
                                 regressionCases: Checks.results.count, regressionAssertions: regressionAssertions, regressionResults: Checks.results,
                                 compositeCases: OrderChecks.results.count, compositeAssertions: compositeAssertions, compositeResults: OrderChecks.results)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            print(String(data: try encoder.encode(report), encoding: .utf8)!)
            exit(failed == 0 ? 0 : 1)
        } catch {
            print("Fixture setup failed: \(error)")
            exit(2)
        }
    }
}
