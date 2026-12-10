import Foundation
import SQLite3

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    if !value() { throw CheckFailure(description: message) }
}
private func hex(_ bytes: Data) -> String {
    bytes.map { String(format: "%02X", $0) }.joined()
}
private func textLiteral(_ text: String) -> String {
    "CAST(X'\(hex(Data(text.utf8)))' AS TEXT)"
}
private final class OwnedDatabase {
    let db: OpaquePointer
    init(_ path: String, readOnly: Bool = false) throws {
        if !readOnly { try require(!FileManager.default.fileExists(atPath: path), "Existing fixture refused") }
        var handle: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        let code = sqlite3_open_v2(path, &handle, flags | SQLITE_OPEN_FULLMUTEX, nil)
        guard code == SQLITE_OK, let handle else {
            if let handle { sqlite3_close_v2(handle) }
            throw CheckFailure(description: "Fixture open failed: \(code)")
        }
        db = handle
    }
    deinit { sqlite3_close_v2(db) }
}
private func rows(_ db: OpaquePointer, _ sql: String) throws -> [[String]] {
    var statement: OpaquePointer?
    try require(sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, "Oracle prepare failed")
    guard let statement else { throw CheckFailure(description: "Oracle statement absent") }
    defer { sqlite3_finalize(statement) }
    var result: [[String]] = []
    var code = sqlite3_step(statement)
    while code == SQLITE_ROW {
        result.append((0..<sqlite3_column_count(statement)).map { index in
            guard let value = sqlite3_column_text(statement, index) else { return "<SQL-NULL>" }
            return String(cString: value)
        })
        code = sqlite3_step(statement)
    }
    try require(code == SQLITE_DONE, "Oracle read incomplete")
    return result
}
private var columns: [ArchiveDatabaseTools.TableColumnInfo] { [
    ArchiveDatabaseTools.TableColumnInfo(name: "id", type: "INTEGER", isPrimaryKey: true),
    ArchiveDatabaseTools.TableColumnInfo(name: "nass", type: "BLOB", isPrimaryKey: false)
] }
private func prepare(_ manager: BookUpdateManager, _ db: OpaquePointer, _ values: [String]) throws {
    for table in ["source_book", "converted_book"] {
        try manager.exec(db, ArchiveDatabaseTools.makeCreateTableSQL(tableName: table, columns: columns))
    }
    try manager.exec(db, "CREATE TABLE audit(marker INTEGER)")
    for (index, value) in values.enumerated() {
        try manager.exec(db, "INSERT INTO source_book(id,nass) VALUES (\(index + 1),\(value))")
    }
}
private func copy(_ manager: BookUpdateManager, _ db: OpaquePointer) throws {
    try ArchiveDatabaseTools.withTransaction(db: db) {
        try manager.exec(db, "INSERT INTO audit VALUES (1)")
        try manager.hqCopyRows(db: db, sourceTable: "source_book", targetTable: "converted_book", columns: columns)
    }
}
private func decoded(_ db: OpaquePointer) throws -> [[String]] {
    var statement: OpaquePointer?
    try require(sqlite3_prepare_v2(db, "SELECT id,typeof(nass),nass FROM converted_book ORDER BY id",
                                  -1, &statement, nil) == SQLITE_OK, "Decoder oracle prepare failed")
    guard let statement else { throw CheckFailure(description: "Decoder statement absent") }
    defer { sqlite3_finalize(statement) }
    var result: [[String]] = []
    var code = sqlite3_step(statement)
    while code == SQLITE_ROW {
        let id = String(sqlite3_column_int64(statement, 0))
        let type = statement.columnString(1) ?? "<missing>"
        let text = type == "null" ? "<SQL-NULL>" : hex(Data(statement.columnTextOrDecompressedBlob(2).utf8))
        result.append([id, type, text])
        code = sqlite3_step(statement)
    }
    try require(code == SQLITE_DONE, "Decoder oracle incomplete")
    return result
}

@main
private enum BookUpdateCompressedNassAcceptance {
    static func main() throws {
        try require(CommandLine.arguments.count == 3, "Expected owned fixture and empty oracle path")
        let owned = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let oracle = try JSONSerialization.jsonObject(with: Data(contentsOf:
            URL(fileURLWithPath: CommandLine.arguments[2]))) as? [Any]
        try require(oracle?.isEmpty == true, "Production corpus forbidden")
        let manager = BookUpdateManager()
        var cases: [[String: Any]] = []
        func check(_ name: String, _ body: (inout [String: Any]) throws -> Void) {
            var row: [String: Any] = ["name": name]
            do {
                try body(&row)
                row["status"] = "PASS"
            } catch {
                row["status"] = "FAIL"
                row["error"] = String(describing: error)
            }
            cases.append(row)
        }
        let validText: [String?] = ["שלום\u{0000}📚 סוף", "", nil, "\u{0000}first", "last\u{0000}"]
        let validSQL = validText.map { $0.map(textLiteral) ?? "NULL" }
        let expected = validText.enumerated().map { index, value in
            [String(index + 1), value == nil ? "null" : "blob", value.map { hex(Data($0.utf8)) } ?? "<SQL-NULL>"]
        }

        check("authentic_zstd_roundtrip_preserves_nul_unicode_empty_and_sql_null") { result in
            let database = try OwnedDatabase(owned.appendingPathComponent("valid.sqlite").path)
            try prepare(manager, database.db, validSQL)
            try copy(manager, database.db)
            let actual = try decoded(database.db)
            result["expected_id_storage_utf8hex"] = expected
            result["actual_id_storage_utf8hex"] = actual
            result["compressed_rows_type_hex"] = try rows(database.db, "SELECT id,typeof(nass),hex(nass) FROM converted_book ORDER BY id")
            try require(actual == expected, "Compressed copy changed full text bytes or empty/NULL storage class")
            try require(sqlite3_next_stmt(database.db, nil) == nil, "Copy leaked an original statement")
        }

        for (name, values) in [
            ("invalid_utf8_first_row_aborts_without_null_replacement", ["CAST(X'61FF0062' AS TEXT)"]),
            ("invalid_utf8_later_row_rolls_back_prior_compression", [textLiteral("first שלום"), textLiteral("second"), "CAST(X'FF0061' AS TEXT)"])
        ] {
            check(name) { result in
                let database = try OwnedDatabase(owned.appendingPathComponent(name + ".sqlite").path)
                try prepare(manager, database.db, values)
                let before = try rows(database.db, "SELECT id,typeof(nass),hex(nass) FROM source_book ORDER BY id")
                var rejected = false
                do { try copy(manager, database.db) } catch {
                    let failure = error as NSError
                    result["thrown_domain"] = failure.domain
                    result["thrown_code"] = failure.code
                    rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_MISMATCH)
                }
                let actual = try rows(database.db, "SELECT id,typeof(nass),hex(nass) FROM converted_book ORDER BY id")
                let audit = try rows(database.db, "SELECT marker FROM audit")
                let after = try rows(database.db, "SELECT id,typeof(nass),hex(nass) FROM source_book ORDER BY id")
                result["source_before_type_hex"] = before
                result["source_after_type_hex"] = after
                result["copied_rows_after_failure"] = actual
                result["audit_rows_after_failure"] = audit
                try require(rejected, "Undecodable original non-NULL text was silently accepted")
                try require(actual.isEmpty && audit.isEmpty, "Conversion committed NULL or a partial compressed copy")
                try require(before == after, "Invalid source bytes were modified")
                try require(sqlite3_get_autocommit(database.db) == 1, "Failed transaction remained open")
                try require(sqlite3_next_stmt(database.db, nil) == nil, "Invalid text leaked an original statement")
            }
        }

        for (name, value) in [
            ("compressed_text_bind_range_is_not_discarded", textLiteral("text שלום")),
            ("sql_null_bind_range_is_not_discarded", "NULL"),
            ("empty_text_bind_range_is_not_discarded", "''")
        ] {
            check(name) { result in
                let database = try OwnedDatabase(owned.appendingPathComponent(name + ".sqlite").path)
                var select: OpaquePointer?
                var insert: OpaquePointer?
                try require(sqlite3_prepare_v2(database.db, "SELECT \(value)", -1, &select, nil) == SQLITE_OK, "Range source prepare")
                defer { sqlite3_finalize(select) }
                try require(sqlite3_prepare_v2(database.db, "SELECT 1", -1, &insert, nil) == SQLITE_OK, "Range target prepare")
                defer { sqlite3_finalize(insert) }
                guard let select, let insert else { throw CheckFailure(description: "Range statement absent") }
                try require(sqlite3_step(select) == SQLITE_ROW, "Range source absent")
                var rejected = false
                do { try manager.hqBindNass(from: select, to: insert, column: 0) } catch {
                    let failure = error as NSError
                    result["thrown_domain"] = failure.domain
                    result["thrown_code"] = failure.code
                    rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_RANGE)
                }
                result["actual_sqlite_error"] = sqlite3_errcode(database.db)
                try require(rejected, "The real original nass binding failure was discarded")
            }
        }

        check("actual_compressed_bind_toobig_rolls_back_original_transaction") { result in
            let source = try OwnedDatabase(owned.appendingPathComponent("limit-source.sqlite").path)
            let target = try OwnedDatabase(owned.appendingPathComponent("limit-target.sqlite").path)
            let text = (0..<400).map { String($0 * 7919, radix: 16) }.joined(separator: "/")
            guard let realCompressed = ZstdDecompressor.compressData(text) else {
                throw CheckFailure(description: "Authentic compression setup failed")
            }
            try require(realCompressed.count > 32, "Compression fixture does not exceed the actual SQLite limit")
            result["input_utf8_bytes"] = text.utf8.count
            result["actual_zstd_bytes"] = realCompressed.count
            var select: OpaquePointer?
            var insert: OpaquePointer?
            try require(sqlite3_prepare_v2(source.db, "SELECT \(textLiteral(text))", -1, &select, nil) == SQLITE_OK, "Limit source prepare")
            defer { sqlite3_finalize(select) }
            try require(sqlite3_step(select) == SQLITE_ROW, "Limit source absent")
            try manager.exec(target.db, "CREATE TABLE copied(nass BLOB); CREATE TABLE audit(marker INTEGER)")
            try require(sqlite3_prepare_v2(target.db, "INSERT INTO copied(nass) VALUES (?)", -1, &insert, nil) == SQLITE_OK, "Limit target prepare")
            defer { sqlite3_finalize(insert) }
            guard let select, let insert else { throw CheckFailure(description: "Limit statements absent") }
            var rejected = false
            do {
                try ArchiveDatabaseTools.withTransaction(db: target.db) {
                    try manager.exec(target.db, "INSERT INTO audit VALUES (1)")
                    let previous = sqlite3_limit(target.db, SQLITE_LIMIT_LENGTH, 32)
                    defer { _ = sqlite3_limit(target.db, SQLITE_LIMIT_LENGTH, previous) }
                    try manager.hqBindNass(from: select, to: insert, column: 0)
                    if sqlite3_step(insert) != SQLITE_DONE {
                        throw manager.sqliteError(target.db, message: "Owned compressed limit insert failed.")
                    }
                }
            } catch {
                let failure = error as NSError
                result["thrown_domain"] = failure.domain
                result["thrown_code"] = failure.code
                rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_TOOBIG)
            }
            let copied = try rows(target.db, "SELECT typeof(nass),hex(nass) FROM copied")
            let audit = try rows(target.db, "SELECT marker FROM audit")
            result["copied_rows_after_failure"] = copied
            result["audit_rows_after_failure"] = audit
            try require(rejected, "Actual SQLITE_TOOBIG was discarded by compressed binder")
            try require(copied.isEmpty && audit.isEmpty, "Failed compressed binding committed NULL or partial data")
        }

        check("authentic_compressed_copy_survives_wal_close_and_readonly_reopen") { result in
            let path = owned.appendingPathComponent("wal-reopen.sqlite").path
            do {
                let writer = try OwnedDatabase(path)
                let mode = try rows(writer.db, "PRAGMA journal_mode=WAL")
                try require(mode == [["wal"]], "WAL unavailable")
                try prepare(manager, writer.db, validSQL)
                try copy(manager, writer.db)
            }
            let reader = try OwnedDatabase(path, readOnly: true)
            let actual = try decoded(reader.db)
            result["expected_id_storage_utf8hex"] = expected
            result["actual_reopened_id_storage_utf8hex"] = actual
            try require(actual == expected, "Committed compressed text changed after original WAL reopen")
        }

        let failed = cases.filter { $0["status"] as? String == "FAIL" }.count
        let report: [String: Any] = [
            "suite": "original-book-update-compressed-nass",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "sqlite_source_id": String(cString: sqlite3_sourceid()),
            "cases": cases, "passed": cases.count - failed, "failed": failed, "skipped": 0,
            "sqlite_is_real": true, "original_copy_and_transaction_executed": true,
            "whole_original_zstd_wrappers_executed": true, "original_pinned_native_zstd_reused": true,
            "production_database_opened": false, "provider_authentication_executed": false,
            "native_app_ui_executed": false, "allocation_failure_injected": false
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: owned.appendingPathComponent("RESULT.json"), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        if failed != 0 { exit(1) }
    }
}
