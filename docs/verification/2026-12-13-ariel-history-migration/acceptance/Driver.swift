import Foundation
import SQLite3
import Darwin

private let legacyKeys = ["CloudReadingEntries", "HistoryPendingUploads", "HistoryPendingDeletes"]
private let migrationFlag = "HistoryVM_SQLiteMigrated"

private struct PendingRow: Codable, Equatable {
    let id: String
    let operation: String
    let queuedAt: Int64
}

private struct DatabaseImage: Codable, Equatable {
    let entries: [ReadingEntry]
    let order: [Int]
    let pending: [PendingRow]
}

private struct CaseResult: Codable {
    let name: String
    let assertions: Int
    let failures: [String]
    let observations: [String: String]
}

private struct RestartPlan: Codable {
    let root: String
    let folder: String
    let suite: String
    let expected: String
}

private struct RunResult: Codable {
    let scope: String
    let caseCount: Int
    let assertions: Int
    let passed: Int
    let failed: Int
    let cases: [CaseResult]
    let restart: RestartPlan?
}

private struct CaseContext {
    let subject: HistoryDatabaseManager
    let database: SQLiteDatabase
    let folder: URL
    let suite: String
    let initial: DatabaseImage
}

private final class CommitRejection: @unchecked Sendable {
    private let lock = NSLock()
    private var attempts = 0
    func reject() -> Int32 {
        lock.lock(); attempts += 1; lock.unlock()
        return 1
    }
    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return attempts
    }
}

private func rejectFixtureCommit(_ context: UnsafeMutableRawPointer?) -> Int32 {
    guard let context else { return 1 }
    return Unmanaged<CommitRejection>.fromOpaque(context).takeUnretainedValue().reject()
}

private enum FixtureOuterError: Error { case rollback }

private final class OneShotDatabaseChange: @unchecked Sendable {
    private let lock = NSLock()
    private let action: () throws -> Void
    private var attempts = 0
    private var failure: String?
    init(_ action: @escaping () throws -> Void) { self.action = action }
    func perform() {
        lock.lock()
        guard attempts == 0 else { lock.unlock(); return }
        attempts = 1
        lock.unlock()
        do { try action() }
        catch { lock.lock(); failure = String(describing: error); lock.unlock() }
    }
    var count: Int { lock.lock(); defer { lock.unlock() }; return attempts }
    var error: String? { lock.lock(); defer { lock.unlock() }; return failure }
}

private func replaceDuringOriginalInsert(_ context: UnsafeMutableRawPointer?, _ operation: Int32,
                                     _ database: UnsafePointer<CChar>?, _ table: UnsafePointer<CChar>?,
                                     _ rowID: sqlite3_int64) {
    guard operation == SQLITE_INSERT, let context, let table,
          String(cString: table) == "reading_entries" else { return }
    // The original connection invoking this hook is never modified here. The
    // action opens a different private SQLite file and publishes that handle.
    Unmanaged<OneShotDatabaseChange>.fromOpaque(context).takeUnretainedValue().perform()
}

@MainActor
private enum MigrationChecks {
    static var results: [CaseResult] = []
    static var assertions = 0
    static var failures: [String] = []
    static var observations: [String: String] = [:]
    static var root: URL!
    static var restartPlan: RestartPlan?

    static func check(_ condition: Bool, _ message: String) {
        assertions += 1
        if !condition { failures.append(message) }
    }

    static func independentDefaults(_ suite: String) throws -> Foundation.UserDefaults {
        guard suite.hasPrefix(UserDefaults.suitePrefix),
              let defaults = Foundation.UserDefaults(suiteName: suite) else {
            throw MigrationFixtureError.preferencesUnavailable
        }
        return defaults
    }

    static func image(_ database: SQLiteDatabase) throws -> DatabaseImage {
        let entries = try database.fetch(query: "SELECT book_id, last_content_id, last_opened_at, favorited_at, position_updated_at, updated_at, is_favorite, ck_record_id FROM reading_entries ORDER BY book_id;", mapping: ReadingEntry.init(row:))
        let order = try database.fetch(query: "SELECT book_id FROM history_order ORDER BY position;") { $0.int(at: 0) }
        let pending = try database.fetch(query: "SELECT ck_record_id, operation, queued_at FROM sync_pending ORDER BY ck_record_id;") {
            PendingRow(id: $0.string(at: 0) ?? "", operation: $0.string(at: 1) ?? "", queuedAt: $0.int64(at: 2))
        }
        return DatabaseImage(entries: entries, order: order, pending: pending)
    }

    static func independentImage(_ folder: URL) throws -> DatabaseImage {
        let reopened = try SQLiteDatabase(path: folder.appendingPathComponent("History.sqlite").path)
        return try image(reopened)
    }

    static func makeEntry(_ id: Int, ckID: String? = nil) -> ReadingEntry {
        ReadingEntry(bookId: id, lastContentId: id * 10,
                     lastOpenedAt: Date(timeIntervalSince1970: 1_600_000_000 + Double(id)),
                     favoritedAt: id % 2 == 0 ? Date(timeIntervalSince1970: 1_600_000_010) : nil,
                     positionUpdatedAt: Date(timeIntervalSince1970: 1_600_000_020),
                     updatedAt: Date(timeIntervalSince1970: 1_600_000_030),
                     isFavorite: id % 2 == 0, ckRecordId: ckID ?? "entry-\(id)")
    }

    static func seedLegacy(entries: [ReadingEntry] = [makeEntry(1)],
                           order: [Int] = [1],
                           uploads: [String] = ["legacy-upload"],
                           deletes: [String] = ["legacy-delete"]) throws {
        let defaults = UserDefaults.standard
        defaults.set(try JSONEncoder().encode(StoredReadingEntries(historyOrder: order, entries: entries)), forKey: legacyKeys[0])
        defaults.set(try JSONEncoder().encode(uploads), forKey: legacyKeys[1])
        defaults.set(try JSONEncoder().encode(deletes), forKey: legacyKeys[2])
        guard defaults.synchronizeFixture() else { throw MigrationFixtureError.preferencesUnavailable }
    }

    static func sourceImage(_ suite: String) throws -> [String: Any] {
        let defaults = try independentDefaults(suite)
        return (defaults.persistentDomain(forName: suite) ?? [:]).filter { legacyKeys.contains($0.key) || $0.key == migrationFlag }
    }

    static func retained(_ context: CaseContext, source: [String: Any]) throws {
        _ = UserDefaults.standard.synchronizeFixture()
        let defaults = try independentDefaults(context.suite)
        let current = try sourceImage(context.suite)
        check(NSDictionary(dictionary: current).isEqual(to: source), "Every original preference value and flag must remain byte/value-identical")
        check(defaults.object(forKey: migrationFlag) == nil, "An unset migration flag must remain absent, not merely false")
        check(sqlite3_get_autocommit(context.database.dbPointer) == 1, "Failure must leave the original SQLite connection outside any open transaction")
        let reopened = try independentImage(context.folder)
        check(reopened.entries == context.initial.entries, "All reading rows must roll back and remain visible from a new SQLite connection")
        check(reopened.order == context.initial.order, "The entire original history order must remain unchanged")
        check(reopened.pending == context.initial.pending, "Every pending row and original queued_at must remain unchanged")
    }

    static func run(_ name: String, _ body: (CaseContext) throws -> Void) {
        assertions = 0; failures = []; observations = [:]
        let suite = UserDefaults.suitePrefix + UUID().uuidString
        let folder = root.appendingPathComponent(name, isDirectory: true)
        do {
            guard !FileManager.default.fileExists(atPath: folder.path) else { throw MigrationFixtureError.invalidPrivatePath }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FixturePaths.select(folder, below: root)
            try UserDefaults.standard.selectSuite(suite, requireEmpty: true)
            defer { if restartPlan?.suite != suite { UserDefaults.standard.removeOwnedSuite() } }
            let subject = HistoryDatabaseManager.shared
            defer { subject.disconnect() }
            if (try? subject.fixtureDatabase()) == nil { try subject.setupDatabaseThrowing(at: folder) }
            let database = try subject.fixtureDatabase()
            try subject.upsertEntries([makeEntry(999, ckID: "sentinel")], trackPending: false)
            try database.execute(query: "INSERT INTO history_order(position, book_id) VALUES (9, 999);")
            try database.execute(query: "INSERT INTO sync_pending(ck_record_id, operation, queued_at) VALUES ('keep-delete', 'delete', 42), ('keep-upload', 'upload', 43);")
            let context = CaseContext(subject: subject, database: database, folder: folder, suite: suite, initial: try image(database))
            try body(context)
        } catch {
            failures.append("Unexpected fixture or original API error: \(error)")
        }
        results.append(CaseResult(name: name, assertions: assertions, failures: failures, observations: observations))
    }

    static func all() {
        run("malformed_reading_payload") { c in
            try seedLegacy()
            UserDefaults.standard.set(Data("{not-json".utf8), forKey: legacyKeys[0])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            c.subject.migrateFromUserDefaultsIfNeeded()
            try retained(c, source: original)
        }

        run("malformed_upload_list") { c in
            try seedLegacy()
            UserDefaults.standard.set(Data("{\"not\":\"an array\"}".utf8), forKey: legacyKeys[1])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            c.subject.migrateFromUserDefaultsIfNeeded()
            try retained(c, source: original)
        }

        run("malformed_delete_list") { c in
            try seedLegacy()
            UserDefaults.standard.set(Data("[1,true]".utf8), forKey: legacyKeys[2])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            c.subject.migrateFromUserDefaultsIfNeeded()
            try retained(c, source: original)
        }

        run("existing_non_data_value") { c in
            try seedLegacy()
            UserDefaults.standard.set(["unique legacy value", "עברית"], forKey: legacyKeys[0])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            c.subject.migrateFromUserDefaultsIfNeeded()
            try retained(c, source: original)
        }

        run("sql_failure_after_first_50_rows") { c in
            try seedLegacy(entries: (1...52).map { makeEntry($0) }, order: Array(1...52))
            try c.database.execute(query: "CREATE TRIGGER fail_row BEFORE INSERT ON reading_entries WHEN NEW.book_id = 51 BEGIN SELECT RAISE(ABORT, 'fixture row failure'); END;")
            let original = try sourceImage(c.suite)
            let before = sqlite3_total_changes(c.database.dbPointer)
            c.subject.migrateFromUserDefaultsIfNeeded()
            observations["actual_sqlite_total_changes_delta"] = String(sqlite3_total_changes(c.database.dbPointer) - before)
            check(sqlite3_total_changes(c.database.dbPointer) - before >= 50, "The real database must have accepted the first 50 rows before the injected later failure")
            try retained(c, source: original)
            try c.database.execute(query: "DROP TRIGGER fail_row;")
            // Retry the same original payload after a real condition change.
            c.subject.migrateFromUserDefaultsIfNeeded()
            let afterRetry = try independentImage(c.folder)
            check(afterRetry.entries.map(\.bookId) == Array(1...52) + [999], "Retry must recover every row, including the formerly rejected row")
            check(afterRetry.order == Array(1...52), "Retry must restore the complete encoded history order")
            check((try independentDefaults(c.suite)).bool(forKey: migrationFlag), "Only a successful retry may set the migration flag")
        }

        run("sql_failure_in_second_pending_chunk") { c in
            try seedLegacy(uploads: (0...300).map { "queued-\($0)" }, deletes: ["delete-after-pending"])
            try c.database.execute(query: "CREATE TRIGGER fail_pending BEFORE INSERT ON sync_pending WHEN NEW.ck_record_id = 'queued-300' BEGIN SELECT RAISE(ABORT, 'fixture pending failure'); END;")
            let original = try sourceImage(c.suite)
            let before = sqlite3_total_changes(c.database.dbPointer)
            c.subject.migrateFromUserDefaultsIfNeeded()
            observations["actual_sqlite_total_changes_delta"] = String(sqlite3_total_changes(c.database.dbPointer) - before)
            check(sqlite3_total_changes(c.database.dbPointer) - before >= 300, "The real database must have accepted the first pending chunk before the injected later failure")
            try retained(c, source: original)
        }

        run("actual_commit_rejection_pending_only") { c in
            UserDefaults.standard.set(try JSONEncoder().encode(["commit-upload"]), forKey: legacyKeys[1])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            let hook = CommitRejection()
            sqlite3_commit_hook(c.database.dbPointer, rejectFixtureCommit, Unmanaged.passUnretained(hook).toOpaque())
            defer { sqlite3_commit_hook(c.database.dbPointer, nil, nil) }
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(hook.count == 1, "The real SQLite COMMIT hook must reject exactly one attempted commit")
            try retained(c, source: original)
        }

        run("nested_outer_transaction_rollback") { c in
            try seedLegacy()
            let original = try sourceImage(c.suite)
            var outerRolledBack = false
            do {
                try c.subject.transaction {
                    c.subject.migrateFromUserDefaultsIfNeeded()
                    throw FixtureOuterError.rollback
                }
            } catch FixtureOuterError.rollback { outerRolledBack = true }
            check(outerRolledBack, "The real caller-owned outer transaction must roll back")
            try retained(c, source: original)
        }

        run("retired_after_payload_read_before_write") { c in
            try seedLegacy()
            UserDefaults.standard.removeObject(forKey: legacyKeys[2])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            let changes = sqlite3_total_changes(c.database.dbPointer)
            let action = OneShotDatabaseChange { c.subject.disconnect() }
            // The third key is absent. In the candidate, both present payloads
            // have already been decoded when this last real read returns nil.
            UserDefaults.standard.afterNextRead(of: legacyKeys[2]) { action.perform() }
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(action.count == 1, "The real preferences boundary must retire the handle exactly once")
            check(action.error == nil, "The original disconnect must finish without a fixture error")
            check((try? c.subject.fixtureDatabase()) == nil, "The original owner must remain disconnected")
            check(sqlite3_total_changes(c.database.dbPointer) == changes, "A retired captured handle must be refused before the first migration write")
            try retained(c, source: original)
        }

        run("replaced_after_payload_read_before_write") { c in
            try seedLegacy()
            UserDefaults.standard.removeObject(forKey: legacyKeys[2])
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            let changes = sqlite3_total_changes(c.database.dbPointer)
            let replacement = c.folder.appendingPathComponent("replacement", isDirectory: true)
            let ownedRoot = root!
            let action = OneShotDatabaseChange {
                try FixturePaths.select(replacement, below: ownedRoot)
                try c.subject.setupDatabaseThrowing(at: replacement)
            }
            UserDefaults.standard.afterNextRead(of: legacyKeys[2]) { action.perform() }
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(action.count == 1, "The real preferences boundary must replace the handle exactly once")
            check(action.error == nil, "The original setup must finish on the other private SQLite file")
            check(try c.subject.fixtureDatabase() !== c.database, "The original owner must publish a genuinely different handle")
            check(try image(c.subject.fixtureDatabase()) == DatabaseImage(entries: [], order: [], pending: []), "Migration must not spill any row/order/pending into the replacement database")
            check(sqlite3_total_changes(c.database.dbPointer) == changes, "A replaced captured handle must be refused before writing")
            try retained(c, source: original)
        }

        run("handle_replaced_during_original_sql_write") { c in
            try seedLegacy(entries: [makeEntry(1), makeEntry(2)], order: [2, 1])
            let original = try sourceImage(c.suite)
            let changes = sqlite3_total_changes(c.database.dbPointer)
            let replacement = c.folder.appendingPathComponent("replacement", isDirectory: true)
            let ownedRoot = root!
            let action = OneShotDatabaseChange {
                try FixturePaths.select(replacement, below: ownedRoot)
                try c.subject.setupDatabaseThrowing(at: replacement)
            }
            sqlite3_update_hook(c.database.dbPointer, replaceDuringOriginalInsert, Unmanaged.passUnretained(action).toOpaque())
            defer { sqlite3_update_hook(c.database.dbPointer, nil, nil) }
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(action.count == 1, "The real SQLite update hook must replace the owner during the original INSERT callback")
            check(action.error == nil, "Opening the separate private file from the fixture hook must succeed")
            check(try c.subject.fixtureDatabase() !== c.database, "The owner handle must have changed after initial write admission")
            check(try image(c.subject.fixtureDatabase()) == DatabaseImage(entries: [], order: [], pending: []), "All migration phases must stay on the captured handle and never spill into its replacement")
            check(sqlite3_total_changes(c.database.dbPointer) > changes, "The original SQL attempt must report actual row changes while the final guard refuses its commit")
            try retained(c, source: original)
        }

        run("success_delete_wins_and_process_restart") { c in
            let first = makeEntry(1, ckID: "keep-delete")
            let second = makeEntry(2, ckID: "עברית\u{0000}record")
            try seedLegacy(entries: [first, second], order: [2, 1], uploads: ["queued-only", "same-key"], deletes: ["same-key", "gone"])
            c.subject.migrateFromUserDefaultsIfNeeded()
            _ = UserDefaults.standard.synchronizeFixture()
            let defaults = try independentDefaults(c.suite)
            let result = try independentImage(c.folder)
            check(result.entries == [first, second, makeEntry(999, ckID: "sentinel")], "All original row fields, dates, favorite state and Unicode/NUL record IDs must round-trip")
            check(result.order == [2, 1, 999], "The original replace-at-position behavior must preserve an unrelated existing position")
            let operations = Dictionary(uniqueKeysWithValues: result.pending.map { ($0.id, $0.operation) })
            check(operations == ["keep-delete": "delete", "keep-upload": "upload", "עברית\u{0000}record": "upload", "queued-only": "upload", "same-key": "delete", "gone": "delete"], "Entry delete-wins and legacy uploads-then-deletes precedence must be preserved")
            check(result.pending.first(where: { $0.id == "keep-delete" })?.queuedAt == 42, "Existing delete must keep its original queue timestamp")
            check(defaults.bool(forKey: migrationFlag), "Successful commit must set the migration flag")
            check(legacyKeys.allSatisfy { defaults.object(forKey: $0) == nil }, "All three source keys must actually be removed from Foundation preferences")

            c.subject.disconnect()
            try c.subject.setupDatabaseThrowing(at: c.folder)
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(try image(c.subject.fixtureDatabase()) == result, "A new original SQLite connection must remain idempotent")
            c.subject.disconnect()
            let expected = c.folder.appendingPathComponent("restart-expected.json")
            try JSONEncoder().encode(result).write(to: expected)
            // The outer controller must await this producer's actual exit,
            // then launch the same binary once with --verify-restart and these
            // exact private inputs. No old SQLite handle or process survives
            // into that verification. The suite is retained only until then.
            restartPlan = RestartPlan(root: root.path, folder: c.folder.path, suite: c.suite, expected: expected.path)
            observations["restart_status"] = "PENDING_SEPARATE_PROCESS_AFTER_PRODUCER_EXIT"

        }

        run("unrelated_public_crud_error_contract") { c in
            try c.database.execute(query: "CREATE TRIGGER fail_public BEFORE INSERT ON reading_entries WHEN NEW.book_id = 700 BEGIN SELECT RAISE(ABORT, 'fixture public error'); END;")
            var threw = false
            do { try c.subject.upsertEntries([makeEntry(700)]) } catch { threw = true }
            check(threw, "The existing throwing public upsertEntries must still propagate SQL failures")
            c.subject.upsertEntry(makeEntry(700))
            check(try independentImage(c.folder) == c.initial, "The existing void upsertEntry must remain silent and retain rollback behavior")
            try c.subject.upsertEntries([makeEntry(701)], trackPending: false)
            let after = try independentImage(c.folder)
            check(after.entries.map(\.bookId) == [701, 999], "Ordinary successful public writes must still work")
            check(after.pending == c.initial.pending, "trackPending=false must not introduce any pending row")
        }

        run("disconnected_does_not_consume_source") { c in
            try seedLegacy()
            let original = try sourceImage(c.suite)
            c.subject.disconnect()
            c.subject.migrateFromUserDefaultsIfNeeded()
            try retained(c, source: original)
        }

        run("missing_keys_are_a_valid_noop") { c in
            c.subject.migrateFromUserDefaultsIfNeeded()
            _ = UserDefaults.standard.synchronizeFixture()
            check(try independentImage(c.folder) == c.initial, "Absent legacy keys must not change any database table")
            check((try independentDefaults(c.suite)).bool(forKey: migrationFlag), "Absent keys may complete the original migration no-op")
        }

        run("already_migrated_preserves_new_values") { c in
            try seedLegacy()
            UserDefaults.standard.set(true, forKey: migrationFlag)
            _ = UserDefaults.standard.synchronizeFixture()
            let original = try sourceImage(c.suite)
            c.subject.migrateFromUserDefaultsIfNeeded()
            check(NSDictionary(dictionary: try sourceImage(c.suite)).isEqual(to: original), "An existing migration flag must prevent deletion of later preference values")
            check(try independentImage(c.folder) == c.initial, "An already completed migration must not replay rows or pending operations")
        }
    }

    static func verifyRestart(folder: URL, suite: String, expectedURL: URL) throws {
        guard expectedURL.deletingLastPathComponent() == folder else { throw MigrationFixtureError.invalidPrivatePath }
        try FixturePaths.select(folder, below: root)
        try UserDefaults.standard.selectSuite(suite, requireEmpty: false)
        defer { UserDefaults.standard.removeOwnedSuite() }
        let defaults = try independentDefaults(suite)
        let expected = try JSONDecoder().decode(DatabaseImage.self, from: Data(contentsOf: expectedURL))
        let subject = HistoryDatabaseManager.shared
        defer { subject.disconnect() }
        let before = try image(subject.fixtureDatabase())
        subject.migrateFromUserDefaultsIfNeeded()
        check(before == expected, "A separate process must recover the previously committed rows, order and pending values")
        check(try image(subject.fixtureDatabase()) == expected, "The original migration entry must be idempotent after actual process restart")
        check(defaults.bool(forKey: migrationFlag), "The real Foundation migration flag must survive process restart")
        check(legacyKeys.allSatisfy { defaults.object(forKey: $0) == nil }, "Deleted original preference keys must remain absent after process restart")
        results.append(CaseResult(name: "independent_process_restart", assertions: assertions, failures: failures, observations: ["pid": String(ProcessInfo.processInfo.processIdentifier)]))
    }

    static func finish() throws -> Never {
        let failed = results.filter { !$0.failures.isEmpty }.count
        let result = RunResult(scope: "Original SQLite/History/SyncPending component; private real Foundation preferences boundary port; original app/shared-folder/native UI not executed. Restart verification is a separate invocation required after this producer exits; only the fixture preference suite is explicitly synchronized before that invocation.", caseCount: results.count, assertions: results.reduce(0) { $0 + $1.assertions }, passed: results.count - failed, failed: failed, cases: results, restart: restartPlan)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}

@main
private struct MigrationMain {
    @MainActor static func main() {
        do {
            let args = CommandLine.arguments
            if args.count == 6 && args[1] == "--verify-restart" {
                MigrationChecks.root = URL(fileURLWithPath: args[2], isDirectory: true)
                try MigrationChecks.verifyRestart(folder: URL(fileURLWithPath: args[3], isDirectory: true), suite: args[4], expectedURL: URL(fileURLWithPath: args[5]))
            } else {
                guard args.count == 2 else { throw MigrationFixtureError.unexpectedArguments }
                let root = URL(fileURLWithPath: args[1], isDirectory: true)
                guard root.lastPathComponent.hasPrefix("migration-fixture-"), !FileManager.default.fileExists(atPath: root.path) else { throw MigrationFixtureError.invalidPrivatePath }
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                MigrationChecks.root = root
                MigrationChecks.all()
            }
            try MigrationChecks.finish()
        } catch {
            let text = String(describing: error).replacingOccurrences(of: "\"", with: "'")
            print("{\"setupError\":\"\(text)\"}")
            exit(2)
        }
    }
}
