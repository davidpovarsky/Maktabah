import Foundation
import SQLite3

private struct FixtureError: Error, CustomStringConvertible {
    let description: String
}

private final class SourceFailure {
    var failAt: Int64?
    let code: Int32
    var visited: [Int64] = []
    init(failAt: Int64?, code: Int32) {
        self.failAt = failAt
        self.code = code
    }
}

private let sourceGuard: @convention(c) (
    OpaquePointer?, Int32, UnsafeMutablePointer<OpaquePointer?>?
) -> Void = { context, count, arguments in
    guard let context, count == 1, let arguments,
          let raw = sqlite3_user_data(context) else { return }
    let plan = Unmanaged<SourceFailure>.fromOpaque(raw).takeUnretainedValue()
    let value = sqlite3_value_int64(arguments[0])
    plan.visited.append(value)
    if plan.failAt == value {
        sqlite3_result_error(context, "owned source-read fault", -1)
        sqlite3_result_error_code(context, plan.code)
    } else {
        sqlite3_result_int64(context, value)
    }
}

private final class Fixture {
    let path: String
    var db: OpaquePointer!
    let failure: SourceFailure

    init(directory: URL, name: String, failAt: Int64? = nil, code: Int32 = SQLITE_ERROR) throws {
        path = directory.appendingPathComponent(name + ".sqlite").path
        failure = SourceFailure(failAt: failAt, code: code)
        try open()
        try exec("PRAGMA journal_mode=WAL;")
        try exec("CREATE TABLE source_rows(id INTEGER PRIMARY KEY,nass,page INTEGER,part INTEGER);")
        try exec("CREATE VIEW incoming AS SELECT source_guard(id) AS id,nass,page,part FROM source_rows;")
    }

    deinit { if let db { sqlite3_close_v2(db) } }

    func open() throws {
        var value: OpaquePointer?
        guard sqlite3_open_v2(path, &value, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let value else { throw FixtureError(description: "fixture open failed") }
        db = value
        let code = sqlite3_create_function_v2(
            value, "source_guard", 1, SQLITE_UTF8,
            Unmanaged.passUnretained(failure).toOpaque(), sourceGuard, nil, nil, nil
        )
        guard code == SQLITE_OK else { throw FixtureError(description: "function registration failed") }
    }

    func reopen() throws {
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
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            result.append((0..<sqlite3_column_count(statement)).map { column in
                guard let value = sqlite3_column_text(statement, column) else { return "<SQL NULL>" }
                return String(cString: value)
            })
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw FixtureError(description: String(cString: sqlite3_errmsg(db))) }
        return result
    }

    func count(_ sql: String) throws -> Int {
        guard let first = try rows(sql).first?.first, let value = Int(first) else {
            throw FixtureError(description: "expected scalar integer")
        }
        return value
    }

    func sourceRows(compressed: Bool = false, blank: Bool = false) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO source_rows VALUES(?,?,?,?);", -1, &statement, nil) == SQLITE_OK,
              let statement else { throw FixtureError(description: "fixture insert prepare failed") }
        defer { sqlite3_finalize(statement) }
        for index in 1...5 {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
            guard sqlite3_bind_int64(statement, 1, Int64(index)) == SQLITE_OK,
                  sqlite3_bind_int(statement, 3, Int32(index * 10)) == SQLITE_OK,
                  sqlite3_bind_int(statement, 4, 2) == SQLITE_OK else {
                throw FixtureError(description: "fixture scalar bind failed")
            }
            let text = blank ? "<span></span>" : "fresh token\(index) שלום"
            let status: Int32
            if compressed {
                guard let data = ZstdDecompressor.compressData(text), !data.isEmpty else {
                    throw FixtureError(description: "original compression failed")
                }
                status = data.withUnsafeBytes {
                    sqlite3_bind_blob(statement, 2, $0.baseAddress, Int32($0.count), ArchiveDatabaseTools.sqliteTransient)
                }
            } else {
                status = text.withCString {
                    sqlite3_bind_text(statement, 2, $0, Int32(text.utf8.count), ArchiveDatabaseTools.sqliteTransient)
                }
            }
            guard status == SQLITE_OK, sqlite3_step(statement) == SQLITE_DONE else {
                throw FixtureError(description: "fixture source insertion failed")
            }
        }
    }

    func seedUnified() throws {
        try ArchiveDatabaseTools.createUnifiedFTS(db: db, ftsSchema: "main")
        let old = (Int64(7) << 32) | 900
        let other = (Int64(8) << 32) | 900
        try exec("INSERT INTO archive_index VALUES(\(old),7,90,900,9),(\(other),8,90,900,9);")
        try exec("INSERT INTO archive_fts(rowid,nass_clean) VALUES(\(old),'retained'),(\(other),'unrelated');")
    }

    func unifiedSnapshot() throws -> [String: Any] {
        [
            "index": try rows("SELECT rowid,book_id,page,id,part FROM archive_index ORDER BY rowid;"),
            "retained": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'retained';"),
            "unrelated": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'unrelated';"),
            "fresh": try rows("SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'fresh' ORDER BY rowid;"),
            "metadata_tables": try count("SELECT count(*) FROM sqlite_master WHERE name='metadata' AND type='table';"),
            "autocommit": sqlite3_get_autocommit(db),
            "journal": try rows("PRAGMA journal_mode;")
        ]
    }
}

private func canonical(_ value: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}

private func unifiedFailure(directory: URL, name: String, failAt: Int64, code: Int32) throws -> [String: Any] {
    let fixture = try Fixture(directory: directory, name: name, failAt: failAt, code: code)
    try fixture.sourceRows()
    try fixture.seedUnified()
    let before = try fixture.unifiedSnapshot()
    var caught: String?
    do {
        try ArchiveDatabaseTools.appendBookToUnifiedFTS(
            db: fixture.db, ftsSchema: "main", sourceTable: "incoming", bookId: 7, isNassCompressed: false
        )
    } catch { caught = String(describing: error) }
    let visits = fixture.failure.visited
    let immediate = try fixture.unifiedSnapshot()
    try fixture.reopen()
    let reopened = try fixture.unifiedSnapshot()
    let unchanged = try canonical(before) == canonical(immediate) && canonical(before) == canonical(reopened)
    return [
        "passed": caught != nil && unchanged && visits.last == failAt,
        "injected_sqlite_code": code, "failure_source_row": failAt,
        "visited_source_rows": visits, "caught": caught as Any? ?? NSNull(),
        "before": before, "after": immediate, "reopened": reopened,
        "retained_original_snapshot": unchanged
    ]
}

@main
private struct ArchiveFTSReadRecovery {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        var cases: [[String: Any]] = []
        func run(_ name: String, _ body: () throws -> [String: Any]) {
            do {
                var result = try body()
                result["name"] = name
                cases.append(result)
            } catch {
                cases.append(["name": name, "passed": false, "fixture_error": String(describing: error)])
            }
        }

        for compressed in [false, true] {
            let name = compressed ? "complete_unified_original_zstd" : "complete_unified_text"
            run(name) {
                let fixture = try Fixture(directory: directory, name: name)
                try fixture.sourceRows(compressed: compressed)
                try fixture.seedUnified()
                try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                    db: fixture.db, ftsSchema: "main", sourceTable: "incoming", bookId: 7, isNassCompressed: compressed
                )
                let state = try fixture.unifiedSnapshot()
                let fresh = try fixture.count("SELECT count(*) FROM archive_fts WHERE archive_fts MATCH 'fresh';")
                let book = try fixture.count("SELECT count(*) FROM archive_index WHERE book_id=7;")
                let version = try fixture.count("SELECT value FROM metadata WHERE key='fts_version';")
                return ["passed": fresh == 5 && book == 5 && version == AppConfig.currentFtsVersion,
                        "snapshot": state, "version": version, "source_rows": fixture.failure.visited]
            }
        }

        run("normalized_empty_rows_finish_successfully") {
            let fixture = try Fixture(directory: directory, name: "normalized_empty")
            try fixture.sourceRows(blank: true)
            try fixture.seedUnified()
            try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                db: fixture.db, ftsSchema: "main", sourceTable: "incoming", bookId: 7, isNassCompressed: false
            )
            let book = try fixture.count("SELECT count(*) FROM archive_index WHERE book_id=7;")
            let other = try fixture.count("SELECT count(*) FROM archive_index WHERE book_id=8;")
            let version = try fixture.count("SELECT value FROM metadata WHERE key='fts_version';")
            return ["passed": book == 0 && other == 1 && version == AppConfig.currentFtsVersion,
                    "book_rows": book, "other_book_rows": other, "version": version]
        }

        run("unified_later_error_preserves_wal_snapshot") {
            try unifiedFailure(directory: directory, name: "later_error", failAt: 3, code: SQLITE_ERROR)
        }
        run("unified_first_error_preserves_wal_snapshot") {
            try unifiedFailure(directory: directory, name: "first_error", failAt: 1, code: SQLITE_ERROR)
        }

        run("complete_legacy_index") {
            let fixture = try Fixture(directory: directory, name: "legacy_complete")
            try fixture.sourceRows()
            try ArchiveDatabaseTools.buildFTS(
                db: fixture.db, ftsSchema: "main", ftsTable: "b7_fts",
                sourceSchema: "main", sourceTable: "incoming"
            )
            let count = try fixture.count("SELECT count(*) FROM b7_fts WHERE b7_fts MATCH 'fresh';")
            let version = try fixture.count("SELECT value FROM metadata WHERE key='fts_version';")
            return ["passed": count == 5 && version == AppConfig.currentFtsVersion,
                    "indexed_rows": count, "version": version]
        }

        run("legacy_later_error_rolls_back_and_skips_metadata") {
            let fixture = try Fixture(directory: directory, name: "legacy_error", failAt: 3)
            try fixture.sourceRows()
            var caught: String?
            do {
                try ArchiveDatabaseTools.buildFTS(
                    db: fixture.db, ftsSchema: "main", ftsTable: "b7_fts",
                    sourceSchema: "main", sourceTable: "incoming"
                )
            } catch { caught = String(describing: error) }
            let count = try fixture.count("SELECT count(*) FROM b7_fts;")
            let metadata = try fixture.count("SELECT count(*) FROM sqlite_master WHERE name='metadata';")
            try fixture.reopen()
            let persisted = try fixture.count("SELECT count(*) FROM b7_fts;")
            return ["passed": caught != nil && count == 0 && persisted == 0 && metadata == 0,
                    "caught": caught as Any? ?? NSNull(), "partial_rows": count,
                    "reopened_rows": persisted, "metadata_tables": metadata,
                    "visited_source_rows": fixture.failure.visited]
        }

        run("bulk_ioerr_propagates_to_original_outer_transaction") {
            let fixture = try Fixture(directory: directory, name: "bulk_ioerr", failAt: 3, code: SQLITE_IOERR)
            try fixture.sourceRows(compressed: true)
            try fixture.seedUnified()
            let before = try fixture.unifiedSnapshot()
            var index: OpaquePointer?
            var fts: OpaquePointer?
            guard sqlite3_prepare_v2(fixture.db, "INSERT OR REPLACE INTO archive_index VALUES(?,?,?,?,?);", -1, &index, nil) == SQLITE_OK,
                  sqlite3_prepare_v2(fixture.db, "INSERT INTO archive_fts(rowid,nass_clean) VALUES(?,?);", -1, &fts, nil) == SQLITE_OK,
                  let index, let fts else { throw FixtureError(description: "bulk statement prepare failed") }
            defer { sqlite3_finalize(index); sqlite3_finalize(fts) }
            var caught: String?
            var advanced = false
            do {
                try ArchiveDatabaseTools.withTransaction(db: fixture.db) {
                    try fixture.exec("DELETE FROM archive_fts WHERE rowid IN (SELECT rowid FROM archive_index WHERE book_id=7);")
                    try fixture.exec("DELETE FROM archive_index WHERE book_id=7;")
                    try ArchiveDatabaseTools.appendBookFast(
                        db: fixture.db, sourceTable: "incoming", bookId: 7,
                        insertIndexStmt: index, insertFtsStmt: fts, isNassCompressed: true
                    )
                    try fixture.exec("CREATE TABLE metadata(key TEXT PRIMARY KEY,value INTEGER);")
                    try fixture.exec("INSERT INTO metadata VALUES('fts_version',\(AppConfig.currentFtsVersion));")
                    advanced = true
                }
            } catch { caught = String(describing: error) }
            let after = try fixture.unifiedSnapshot()
            let unchanged = try canonical(before) == canonical(after)
            return ["passed": caught != nil && unchanged && !advanced,
                    "caught": caught as Any? ?? NSNull(), "metadata_advance_reached": advanced,
                    "before": before, "after": after, "injected_sqlite_code": SQLITE_IOERR,
                    "visited_source_rows": fixture.failure.visited]
        }

        run("failed_unified_attempt_can_retry_same_connection") {
            let fixture = try Fixture(directory: directory, name: "retry", failAt: 3)
            try fixture.sourceRows()
            try fixture.seedUnified()
            var caught = false
            do {
                try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                    db: fixture.db, ftsSchema: "main", sourceTable: "incoming", bookId: 7, isNassCompressed: false
                )
            } catch { caught = true }
            let failedMetadata = try fixture.count("SELECT count(*) FROM sqlite_master WHERE name='metadata';")
            fixture.failure.failAt = nil
            try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                db: fixture.db, ftsSchema: "main", sourceTable: "incoming", bookId: 7, isNassCompressed: false
            )
            let fresh = try fixture.count("SELECT count(*) FROM archive_fts WHERE archive_fts MATCH 'fresh';")
            let book = try fixture.count("SELECT count(*) FROM archive_index WHERE book_id=7;")
            let other = try fixture.count("SELECT count(*) FROM archive_index WHERE book_id=8;")
            return ["passed": caught && failedMetadata == 0 && fresh == 5 && book == 5 && other == 1,
                    "first_attempt_threw": caught, "metadata_after_failure": failedMetadata,
                    "fresh_tokens_after_retry": fresh, "book_rows": book, "other_book_rows": other,
                    "autocommit": sqlite3_get_autocommit(fixture.db)]
        }

        let passed = cases.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = [
            "scope": "ORIGINAL_FTS_COMPONENT_REAL_APPLE_SQLITE_WAL_FIXTURES_NO_APP_ACCEPTANCE",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "passed": passed, "failed": cases.count - passed, "total": cases.count, "cases": cases
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([10]))
        exit(passed == cases.count ? 0 : 1)
    }
}
