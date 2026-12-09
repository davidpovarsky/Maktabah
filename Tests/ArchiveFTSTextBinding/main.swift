import Foundation
import SQLite3

private struct FixtureError: Error, CustomStringConvertible {
    let description: String
}

private final class BindLimitPlan {
    var triggered = false
    var observedSourceBytes = 0
    var previousLimit: Int32 = 0
    let limit: Int32 = 1024
}

private let rowLimitTrace: @convention(c) (
    UInt32, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?
) -> Int32 = { event, context, rawStatement, _ in
    guard event == UInt32(SQLITE_TRACE_ROW), let context, let rawStatement else { return 0 }
    let plan = Unmanaged<BindLimitPlan>.fromOpaque(context).takeUnretainedValue()
    let statement = OpaquePointer(rawStatement)
    guard !plan.triggered, let sql = sqlite3_sql(statement),
          String(cString: sql).hasPrefix("SELECT id, nass") else { return 0 }
    // The actual source row has already reached SQLite's ROW trace. Tighten
    // only the following native bind, after preserving its real byte count.
    plan.observedSourceBytes = Int(sqlite3_column_bytes(statement, 1))
    plan.triggered = true
    plan.previousLimit = sqlite3_limit(sqlite3_db_handle(statement), SQLITE_LIMIT_LENGTH, plan.limit)
    return 0
}

private final class Fixture {
    let db: OpaquePointer
    let limitPlan = BindLimitPlan()
    static let sourceID: Int64 = 37
    static let bookID = 44
    static let oldRow: Int64 = (Int64(bookID) << 32) | 900

    init(directory: URL, name: String, text: String, compressed: Bool = false) throws {
        var pointer: OpaquePointer?
        let path = directory.appendingPathComponent(name + ".sqlite").path
        guard sqlite3_open_v2(path, &pointer, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let pointer else { throw FixtureError(description: "fixture database open failed") }
        db = pointer
        try exec("CREATE TABLE source_rows(id INTEGER PRIMARY KEY,nass,page INTEGER,part INTEGER);")
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO source_rows VALUES(37,?,5,2);", -1, &statement, nil) == SQLITE_OK,
              let statement else { throw FixtureError(description: "source insert prepare failed") }
        defer { sqlite3_finalize(statement) }
        let status: Int32
        if compressed {
            guard let data = ZstdDecompressor.compressData(text), !data.isEmpty else {
                throw FixtureError(description: "genuine original compressor failed")
            }
            status = data.withUnsafeBytes {
                sqlite3_bind_blob(statement, 1, $0.baseAddress, Int32($0.count), ArchiveDatabaseTools.sqliteTransient)
            }
        } else {
            status = text.withCString {
                sqlite3_bind_text64(statement, 1, $0, sqlite3_uint64(text.utf8.count),
                                    ArchiveDatabaseTools.sqliteTransient, UInt8(SQLITE_UTF8))
            }
        }
        guard status == SQLITE_OK, sqlite3_step(statement) == SQLITE_DONE else {
            throw FixtureError(description: "fixture did not preserve source text")
        }
        try exec("CREATE VIRTUAL TABLE engine_reference USING fts5(value,content='');")
        var reference: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO engine_reference(rowid,value) VALUES(37,?);", -1, &reference, nil) == SQLITE_OK,
              let reference else { throw FixtureError(description: "reference insert prepare failed") }
        defer { sqlite3_finalize(reference) }
        let referenceStatus = text.withCString {
            sqlite3_bind_text64(reference, 1, $0, sqlite3_uint64(text.utf8.count),
                                ArchiveDatabaseTools.sqliteTransient, UInt8(SQLITE_UTF8))
        }
        guard referenceStatus == SQLITE_OK, sqlite3_step(reference) == SQLITE_DONE else {
            throw FixtureError(description: "actual reference tokenizer insertion failed")
        }
    }

    deinit {
        sqlite3_trace_v2(db, 0, nil, nil)
        sqlite3_close_v2(db)
    }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw FixtureError(description: String(cString: sqlite3_errmsg(db)))
        }
    }

    func integers(_ sql: String, text: String? = nil) throws -> [Int64] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw FixtureError(description: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        if let text {
            let status = text.withCString {
                sqlite3_bind_text64(statement, 1, $0, sqlite3_uint64(text.utf8.count),
                                    ArchiveDatabaseTools.sqliteTransient, UInt8(SQLITE_UTF8))
            }
            guard status == SQLITE_OK else { throw FixtureError(description: "query bind failed") }
        }
        var result: [Int64] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            result.append(sqlite3_column_int64(statement, 0))
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw FixtureError(description: String(cString: sqlite3_errmsg(db))) }
        return result
    }

    func seedUnified() throws {
        try ArchiveDatabaseTools.createUnifiedFTS(db: db, ftsSchema: "main")
        try exec("INSERT INTO archive_index VALUES(\(Self.oldRow),44,90,900,9);")
        try exec("INSERT INTO archive_fts(rowid,nass_clean) VALUES(\(Self.oldRow),'retained');")
    }

    func build(unified: Bool, compressed: Bool) throws {
        if unified {
            try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                db: db, ftsSchema: "main", sourceTable: "source_rows",
                bookId: Self.bookID, isNassCompressed: compressed
            )
        } else {
            try ArchiveDatabaseTools.buildFTS(
                db: db, ftsSchema: "main", ftsTable: "b44_fts",
                sourceSchema: "main", sourceTable: "source_rows", isNassCompressed: compressed
            )
        }
    }

    func sourceMatches(_ text: String) throws -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT nass FROM source_rows;", -1, &statement, nil) == SQLITE_OK,
              let statement else { throw FixtureError(description: "source verification prepare failed") }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw FixtureError(description: "source verification had no row") }
        return statement.columnTextOrDecompressedBlob(0) == text
    }

    func installNativeBindLimit() throws {
        guard sqlite3_trace_v2(
            db, UInt32(SQLITE_TRACE_ROW), rowLimitTrace,
            Unmanaged.passUnretained(limitPlan).toOpaque()
        ) == SQLITE_OK else { throw FixtureError(description: "native ROW trace registration failed") }
    }

    func restoreNativeLimit() {
        sqlite3_trace_v2(db, 0, nil, nil)
        if limitPlan.triggered {
            sqlite3_limit(db, SQLITE_LIMIT_LENGTH, limitPlan.previousLimit)
        }
    }
}

@main
private struct ArchiveFTSTextBinding {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        var cases: [[String: Any]] = []
        func run(_ name: String, _ block: () throws -> [String: Any]) {
            do {
                var result = try block()
                result["name"] = name
                cases.append(result)
            } catch {
                cases.append(["name": name, "passed": false, "fixture_error": String(describing: error)])
            }
        }

        let fixtures: [(String, String, [String], Bool, Bool)] = [
            ("unified_text_after_nul", "before\0after", ["before", "after"], true, false),
            ("legacy_text_after_nul", "before\0after", ["before", "after"], false, false),
            ("unified_leading_nul", "\0אור", ["אור"], true, false),
            ("legacy_repeated_nul_unicode", "ראשון\0\0אחרון", ["ראשון", "אחרון"], false, false),
            ("unified_original_zstd_after_nul", "before\0אחרי", ["before", "אחרי"], true, true),
            ("legacy_original_zstd_after_nul", "before\0אחרי", ["before", "אחרי"], false, true),
            ("ordinary_text_unchanged", "before אחרי", ["before", "אחרי"], true, false),
        ]
        for (name, text, tokens, unified, compressed) in fixtures {
            run(name) {
                let fixture = try Fixture(directory: directory, name: name, text: text, compressed: compressed)
                let intact = try fixture.sourceMatches(text)
                var reference: [String: [Int64]] = [:]
                for token in tokens {
                    reference[token] = try fixture.integers(
                        "SELECT rowid FROM engine_reference WHERE engine_reference MATCH ?;", text: token
                    )
                }
                try fixture.build(unified: unified, compressed: compressed)
                let table = unified ? "archive_fts" : "b44_fts"
                let expectedID = unified ? (Int64(Fixture.bookID) << 32) | Fixture.sourceID : Fixture.sourceID
                var actual: [String: [Int64]] = [:]
                for token in tokens {
                    actual[token] = try fixture.integers(
                        "SELECT rowid FROM \(table) WHERE \(table) MATCH ?;", text: token
                    )
                }
                let referenceExact = tokens.allSatisfy { reference[$0] == [Fixture.sourceID] }
                let actualExact = tokens.allSatisfy { actual[$0] == [expectedID] }
                let version = try fixture.integers("SELECT value FROM metadata WHERE key='fts_version';")
                return [
                    "passed": intact && referenceExact && actualExact && version == [Int64(AppConfig.currentFtsVersion)],
                    "source_utf8_bytes": text.utf8.count, "nul_scalars": text.unicodeScalars.filter { $0.value == 0 }.count,
                    "source_preserved": intact, "actual_reference_tokenizer": reference,
                    "original_helper_hits": actual, "expected_rowid": expectedID,
                    "version": version, "compressed_original_zstd": compressed
                ]
            }
        }

        for unified in [true, false] {
            let name = unified ? "unified_native_toobig_rolls_back" : "legacy_native_toobig_rolls_back"
            run(name) {
                let text = "prefix " + String(repeating: "suffix ", count: 1024)
                let fixture = try Fixture(directory: directory, name: name, text: text)
                if unified { try fixture.seedUnified() }
                try fixture.installNativeBindLimit()
                var caught: String?
                do { try fixture.build(unified: unified, compressed: false) }
                catch { caught = String(describing: error) }
                fixture.restoreNativeLimit()
                let metadata = try fixture.integers("SELECT count(*) FROM sqlite_master WHERE type='table' AND name='metadata';")
                let table = unified ? "archive_fts" : "b44_fts"
                let rowIDs = try fixture.integers("SELECT rowid FROM \(table) ORDER BY rowid;")
                let expectedRows = unified ? [Fixture.oldRow] : []
                let retainedIndex = unified ? try fixture.integers("SELECT rowid FROM archive_index ORDER BY rowid;") : []
                let stateRestored = rowIDs == expectedRows && (!unified || retainedIndex == expectedRows)
                return [
                    "passed": caught != nil && fixture.limitPlan.triggered &&
                        fixture.limitPlan.observedSourceBytes == text.utf8.count &&
                        metadata == [0] && stateRestored,
                    "caught": caught as Any? ?? NSNull(),
                    "trace_triggered_after_actual_source_row": fixture.limitPlan.triggered,
                    "observed_source_bytes": fixture.limitPlan.observedSourceBytes,
                    "native_binding_limit": fixture.limitPlan.limit,
                    "metadata_tables": metadata, "remaining_fts_rowids": rowIDs,
                    "remaining_index_rowids": retainedIndex,
                    "autocommit": sqlite3_get_autocommit(fixture.db)
                ]
            }
        }

        let passed = cases.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = [
            "scope": "WHOLE_ORIGINAL_FTS_TEXT_BINDING_REAL_APPLE_SQLITE_AND_ORIGINAL_ZSTD_NO_APP_ACCEPTANCE",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "passed": passed, "failed": cases.count - passed, "total": cases.count, "cases": cases
        ]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]))
        FileHandle.standardOutput.write(Data([10]))
        exit(passed == cases.count ? 0 : 1)
    }
}
