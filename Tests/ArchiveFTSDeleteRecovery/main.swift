import Foundation
import SQLite3

private struct FixtureError: Error, CustomStringConvertible {
    let description: String
}

private final class DeletePolicy {
    var rejectedDeletes = 0
}

private let rejectArchiveDelete: @convention(c) (
    UnsafeMutableRawPointer?, Int32, UnsafePointer<CChar>?, UnsafePointer<CChar>?,
    UnsafePointer<CChar>?, UnsafePointer<CChar>?
) -> Int32 = { raw, action, object, _, _, _ in
    guard let raw, action == SQLITE_DELETE, let object,
          String(cString: object) == "archive_fts" else { return SQLITE_OK }
    let policy = Unmanaged<DeletePolicy>.fromOpaque(raw).takeUnretainedValue()
    policy.rejectedDeletes += 1
    return SQLITE_DENY
}

private final class Fixture {
    static let bookID = 7
    static let oldRow = (Int64(7) << 32) | 900
    static let otherRow = (Int64(8) << 32) | 900
    static let freshRow = (Int64(7) << 32) | 1
    let path: String
    var db: OpaquePointer!
    let policy = DeletePolicy()

    init(directory: URL, name: String, legacyContentless: Bool = false) throws {
        path = directory.appendingPathComponent(name + ".sqlite").path
        try open()
        try exec("PRAGMA journal_mode=WAL;")
        try exec("CREATE TABLE source_rows(id INTEGER PRIMARY KEY,nass TEXT,page INTEGER,part INTEGER);")
        try exec("INSERT INTO source_rows VALUES(1,'fresh שלום',10,2);")
        try exec("CREATE TABLE surrounding_work(marker INTEGER);")
        if legacyContentless {
            try exec("CREATE TABLE archive_index(rowid INTEGER PRIMARY KEY,book_id INTEGER,page INTEGER,id INTEGER,part INTEGER);")
            try exec("CREATE VIRTUAL TABLE archive_fts USING fts5(nass_clean,content='');")
        } else {
            try ArchiveDatabaseTools.createUnifiedFTS(db: db, ftsSchema: "main")
        }
        try exec("INSERT INTO archive_index VALUES(\(Self.oldRow),7,90,900,9),(\(Self.otherRow),8,90,900,9);")
        try exec("INSERT INTO archive_fts(rowid,nass_clean) VALUES(\(Self.oldRow),'retained'),(\(Self.otherRow),'unrelated');")
    }

    deinit {
        if let db {
            sqlite3_set_authorizer(db, nil, nil)
            sqlite3_close_v2(db)
        }
    }

    func open() throws {
        var pointer: OpaquePointer?
        guard sqlite3_open_v2(path, &pointer, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let pointer else { throw FixtureError(description: "fixture open failed") }
        db = pointer
    }

    func reopen() throws {
        try clearDeleteGuard()
        guard sqlite3_close(db) == SQLITE_OK else { throw FixtureError(description: "live statement at reopen") }
        db = nil
        try open()
    }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw FixtureError(description: String(cString: sqlite3_errmsg(db)))
        }
    }

    func rows(_ sql: String) throws -> [[String]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw FixtureError(description: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        var result: [[String]] = []
        var code = sqlite3_step(statement)
        while code == SQLITE_ROW {
            result.append((0..<sqlite3_column_count(statement)).map { index in
                guard let value = sqlite3_column_text(statement, index) else { return "<SQL NULL>" }
                return String(cString: value)
            })
            code = sqlite3_step(statement)
        }
        guard code == SQLITE_DONE else { throw FixtureError(description: String(cString: sqlite3_errmsg(db))) }
        return result
    }

    func count(_ sql: String) throws -> Int {
        guard let first = try rows(sql).first?.first, let value = Int(first) else {
            throw FixtureError(description: "expected scalar integer")
        }
        return value
    }

    func installDeleteGuard() throws {
        guard sqlite3_set_authorizer(db, rejectArchiveDelete, Unmanaged.passUnretained(policy).toOpaque()) == SQLITE_OK else {
            throw FixtureError(description: "native authorizer installation failed")
        }
    }

    func clearDeleteGuard() throws {
        guard sqlite3_set_authorizer(db, nil, nil) == SQLITE_OK else {
            throw FixtureError(description: "native authorizer removal failed")
        }
    }

    func append() throws {
        try ArchiveDatabaseTools.appendBookToUnifiedFTS(
            db: db, ftsSchema: "main", sourceSchema: "main",
            sourceTable: "source_rows", bookId: Self.bookID, isNassCompressed: false
        )
    }

    func snapshot() throws -> [String: Any] {
        let metadata = try count("SELECT count(*) FROM sqlite_master WHERE name='metadata' AND type='table';")
        return [
            "index": try rows("SELECT rowid,book_id,page,id,part FROM archive_index ORDER BY rowid;"),
            "fts_rows": try rows("SELECT rowid FROM archive_fts ORDER BY rowid;"),
            "retained": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'retained';"),
            "unrelated": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'unrelated';"),
            "fresh": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'fresh';"),
            "metadata_tables": metadata,
            "metadata": metadata == 0 ? [] : try rows("SELECT key,value FROM metadata ORDER BY key;"),
            "surrounding_work": try rows("SELECT marker FROM surrounding_work ORDER BY marker;"),
            "autocommit": sqlite3_get_autocommit(db),
            "journal": try rows("PRAGMA journal_mode;")
        ]
    }

    func isSuccessfulReplacement() throws -> Bool {
        let index = try rows("SELECT rowid,book_id,page,id,part FROM archive_index ORDER BY rowid;")
        let exactIndex = [
            [String(Self.freshRow), "7", "10", "1", "2"],
            [String(Self.otherRow), "8", "90", "900", "9"]
        ]
        let retained = try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'retained';")
        let fresh = try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'fresh';")
        let other = try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'unrelated';")
        let metadata = try rows("SELECT value FROM metadata WHERE key='fts_version';")
        return index == exactIndex && retained.isEmpty
            && fresh == [[String(Self.freshRow)]]
            && other == [[String(Self.otherRow)]]
            && metadata == [[String(AppConfig.currentFtsVersion)]]
    }
}

private func canonical(_ value: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}

@main
private struct ArchiveFTSDeleteRecovery {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        var cases: [[String: Any]] = []
        func run(_ name: String, _ block: () throws -> [String: Any]) {
            do {
                var record = try block()
                record["name"] = name
                cases.append(record)
            } catch {
                cases.append(["name": name, "passed": false, "fixture_error": String(describing: error)])
            }
        }

        run("native_delete_denial_preserves_wal_snapshot") {
            let fixture = try Fixture(directory: directory, name: "denied")
            let before = try fixture.snapshot()
            try fixture.installDeleteGuard()
            var caught: String?
            do { try fixture.append() } catch { caught = String(describing: error) }
            try fixture.clearDeleteGuard()
            let immediate = try fixture.snapshot()
            try fixture.reopen()
            let reopened = try fixture.snapshot()
            let unchanged = try canonical(before) == canonical(immediate) && canonical(before) == canonical(reopened)
            return ["passed": caught != nil && fixture.policy.rejectedDeletes > 0 && unchanged,
                    "caught": caught as Any? ?? NSNull(), "rejected_native_deletes": fixture.policy.rejectedDeletes,
                    "before": before, "after": immediate, "reopened": reopened, "unchanged": unchanged]
        }

        run("original_contentless_schema_error_preserves_index") {
            let fixture = try Fixture(directory: directory, name: "legacy", legacyContentless: true)
            let before = try fixture.snapshot()
            var caught: String?
            do { try fixture.append() } catch { caught = String(describing: error) }
            let immediate = try fixture.snapshot()
            try fixture.reopen()
            let reopened = try fixture.snapshot()
            let unchanged = try canonical(before) == canonical(immediate) && canonical(before) == canonical(reopened)
            return ["passed": caught?.contains("contentless") == true && unchanged,
                    "caught": caught as Any? ?? NSNull(), "native_authorizer_installed": false,
                    "before": before, "after": immediate, "reopened": reopened, "unchanged": unchanged]
        }

        run("failure_reaches_original_outer_transaction") {
            let fixture = try Fixture(directory: directory, name: "outer")
            let before = try fixture.snapshot()
            try fixture.installDeleteGuard()
            var caught: String?
            var advanced = false
            do {
                try ArchiveDatabaseTools.withTransaction(db: fixture.db) {
                    try fixture.exec("INSERT INTO surrounding_work VALUES(91);")
                    try fixture.append()
                    advanced = true
                }
            } catch { caught = String(describing: error) }
            try fixture.clearDeleteGuard()
            let immediate = try fixture.snapshot()
            let unchanged = try canonical(before) == canonical(immediate)
            return ["passed": caught != nil && !advanced && unchanged && fixture.policy.rejectedDeletes > 0,
                    "caught": caught as Any? ?? NSNull(), "caller_advanced": advanced,
                    "before": before, "after": immediate, "unchanged": unchanged]
        }

        run("same_connection_retry_after_delete_refusal") {
            let fixture = try Fixture(directory: directory, name: "retry")
            let before = try fixture.snapshot()
            try fixture.installDeleteGuard()
            var caught: String?
            do { try fixture.append() } catch { caught = String(describing: error) }
            try fixture.clearDeleteGuard()
            let afterFailure = try fixture.snapshot()
            let retained = try canonical(before) == canonical(afterFailure)
            try fixture.append()
            let exact = try fixture.isSuccessfulReplacement()
            try fixture.reopen()
            let durable = try fixture.isSuccessfulReplacement()
            return ["passed": caught != nil && retained && exact && durable,
                    "caught": caught as Any? ?? NSNull(), "snapshot_retained_on_refusal": retained,
                    "retry_exact": exact, "reopened_exact": durable, "after_retry": try fixture.snapshot()]
        }

        run("ordinary_replacement_removes_old_tokens_and_preserves_other_book") {
            let fixture = try Fixture(directory: directory, name: "ordinary")
            try fixture.append()
            let immediate = try fixture.isSuccessfulReplacement()
            try fixture.reopen()
            let durable = try fixture.isSuccessfulReplacement()
            return ["passed": immediate && durable, "immediate_exact": immediate,
                    "reopened_exact": durable, "after": try fixture.snapshot()]
        }

        let passed = cases.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = [
            "scope": "WHOLE_ORIGINAL_FTS_DELETE_RECOVERY_REAL_APPLE_SQLITE_NO_APP_ACCEPTANCE",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "passed": passed, "failed": cases.count - passed, "total": cases.count, "cases": cases
        ]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]))
        FileHandle.standardOutput.write(Data([10]))
        exit(passed == cases.count ? 0 : 1)
    }
}
