import Foundation
import SQLite3

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    if !value() { throw CheckFailure(description: message) }
}

private func utf8Hex(_ value: String) -> String {
    value.utf8.map { String(format: "%02X", $0) }.joined()
}

private final class OwnedDatabase {
    let db: OpaquePointer
    init(_ path: String, readOnly: Bool = false) throws {
        if !readOnly {
            try require(!FileManager.default.fileExists(atPath: path), "Refusing an existing fixture")
        }
        var handle: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        let result = sqlite3_open_v2(path, &handle, flags | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let handle else {
            if let handle { sqlite3_close_v2(handle) }
            throw CheckFailure(description: "Actual SQLite fixture open failed: \(result)")
        }
        db = handle
    }
    deinit { sqlite3_close_v2(db) }
}

private func rows(_ db: OpaquePointer, _ sql: String) throws -> [[String]] {
    var statement: OpaquePointer?
    try require(sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, "Oracle prepare failed")
    guard let statement else { throw CheckFailure(description: "Missing oracle statement") }
    defer { sqlite3_finalize(statement) }
    var result: [[String]] = []
    var status = sqlite3_step(statement)
    while status == SQLITE_ROW {
        result.append((0..<sqlite3_column_count(statement)).map { index in
            guard let pointer = sqlite3_column_text(statement, index) else { return "<SQL-NULL>" }
            return String(cString: pointer)
        })
        status = sqlite3_step(statement)
    }
    try require(status == SQLITE_DONE, "Oracle read did not complete: \(status)")
    return result
}

private func snapshot(_ db: OpaquePointer, _ table: String) throws -> [[String]] {
    try rows(db, "SELECT id,typeof(value),hex(value) FROM \(table) ORDER BY id")
}

private var columns: [ArchiveDatabaseTools.TableColumnInfo] { [
    ArchiveDatabaseTools.TableColumnInfo(name: "id", type: "INTEGER", isPrimaryKey: true),
    ArchiveDatabaseTools.TableColumnInfo(name: "value", type: "BLOB", isPrimaryKey: false)
] }

private func prepareTables(_ manager: BookUpdateManager, _ db: OpaquePointer, values: [String]) throws {
    try manager.exec(db, ArchiveDatabaseTools.makeCreateTableSQL(tableName: "source_values", columns: columns))
    try manager.exec(db, ArchiveDatabaseTools.makeCreateTableSQL(tableName: "copied_values", columns: columns))
    for (index, value) in values.enumerated() {
        // SQL literals are an independent input route, never the binder under test.
        try manager.exec(db, "INSERT INTO source_values(id,value) VALUES (\(index + 1),\(value))")
    }
}

@main
private enum BookUpdateSQLiteCopyAcceptance {
    static func main() throws {
        try require(CommandLine.arguments.count == 3, "Expected owned fixture directory and empty oracle path")
        let owned = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let oracles = try JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
        ) as? [Any]
        try require(oracles?.isEmpty == true, "This suite never opens a production corpus")
        let manager = BookUpdateManager()
        var results: [[String: Any]] = []

        func check(_ name: String, _ body: (inout [String: Any]) throws -> Void) {
            var result: [String: Any] = ["name": name]
            do {
                try body(&result)
                result["status"] = "PASS"
            } catch {
                result["status"] = "FAIL"
                result["error"] = String(describing: error)
            }
            results.append(result)
        }

        func copyCase(_ name: String, _ values: [String]) {
            check(name) { result in
                let database = try OwnedDatabase(owned.appendingPathComponent(name + ".sqlite").path)
                try prepareTables(manager, database.db, values: values)
                let expected = try snapshot(database.db, "source_values")
                result["source_rows_type_hex"] = expected
                try ArchiveDatabaseTools.withTransaction(db: database.db) {
                    try manager.hqCopyRows(db: database.db, sourceTable: "source_values",
                                           targetTable: "copied_values", columns: columns)
                }
                let actual = try snapshot(database.db, "copied_values")
                result["copied_rows_type_hex"] = actual
                try require(actual == expected, "The original copy changed SQLite storage class or complete value bytes")
                try require(sqlite3_get_autocommit(database.db) == 1, "Owned transaction was not closed")
                try require(sqlite3_next_stmt(database.db, nil) == nil, "Copy leaked a prepared statement")
            }
        }

        for (name, value) in [
            ("embedded_nul_unicode", "שלום\u{0000}📚 סוף"),
            ("leading_nul", "\u{0000}source"),
            ("trailing_nul", "source\u{0000}"),
            ("multiple_nul", "\u{0000}א\u{0000}é\u{0000}")
        ] {
            copyCase(name, ["CAST(X'\(utf8Hex(value))' AS TEXT)"])
        }
        copyCase("invalid_utf8_text_is_not_replaced_by_null", ["CAST(X'61FF0062' AS TEXT)"])
        copyCase("zero_length_blob_keeps_blob_storage_class", ["X''"])
        copyCase("unchanged_scalar_classes", [
            "NULL", "''", "'ordinary שלום'", "X'0001FF00'",
            "-9223372036854775808", "9223372036854775807", "1.25", "-4.5e20"
        ])
        copyCase("mixed_rows_rebind_complete_values", [
            "CAST(X'610062' AS TEXT)", "X''", "NULL", "X'0000FF'", "''", "42", "3.125",
            "CAST(X'FF00' AS TEXT)", "'last'"
        ])
        copyCase("empty_source_completes_without_false_error", [])

        check("bind_range_error_is_propagated") { result in
            let database = try OwnedDatabase(owned.appendingPathComponent("bind-range.sqlite").path)
            var select: OpaquePointer?
            var insert: OpaquePointer?
            try require(sqlite3_prepare_v2(database.db, "SELECT 9", -1, &select, nil) == SQLITE_OK,
                        "Range source prepare failed")
            defer { sqlite3_finalize(select) }
            try require(sqlite3_prepare_v2(database.db, "SELECT 1", -1, &insert, nil) == SQLITE_OK,
                        "Range destination prepare failed")
            defer { sqlite3_finalize(insert) }
            guard let select, let insert else { throw CheckFailure(description: "Missing range statements") }
            try require(sqlite3_step(select) == SQLITE_ROW, "Range source row missing")
            var rejected = false
            do {
                try manager.bindColumnValue(from: select, to: insert, columnIndex: 0)
            } catch {
                let failure = error as NSError
                result["thrown_domain"] = failure.domain
                result["thrown_code"] = failure.code
                rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_RANGE)
            }
            result["sqlite_code_after_bind"] = sqlite3_errcode(database.db)
            try require(rejected, "SQLite's actual SQLITE_RANGE binding failure was discarded")
        }

        check("bind_length_failure_rolls_back_original_transaction") { result in
            let source = try OwnedDatabase(owned.appendingPathComponent("limit-source.sqlite").path)
            let target = try OwnedDatabase(owned.appendingPathComponent("limit-target.sqlite").path)
            let value = String(repeating: "v", count: 128)
            var select: OpaquePointer?
            var insert: OpaquePointer?
            try require(sqlite3_prepare_v2(source.db, "SELECT '\(value)'", -1, &select, nil) == SQLITE_OK,
                        "Limit source prepare failed")
            defer { sqlite3_finalize(select) }
            try require(sqlite3_step(select) == SQLITE_ROW, "Limit source row missing")
            try manager.exec(target.db, "CREATE TABLE copied_values(value BLOB); CREATE TABLE audit(marker INTEGER)")
            try require(sqlite3_prepare_v2(target.db, "INSERT INTO copied_values(value) VALUES (?)",
                                          -1, &insert, nil) == SQLITE_OK, "Limit destination prepare failed")
            defer { sqlite3_finalize(insert) }
            guard let select, let insert else { throw CheckFailure(description: "Missing limit statements") }
            var rejected = false
            do {
                try ArchiveDatabaseTools.withTransaction(db: target.db) {
                    try manager.exec(target.db, "INSERT INTO audit VALUES (1)")
                    let previous = sqlite3_limit(target.db, SQLITE_LIMIT_LENGTH, 32)
                    defer { _ = sqlite3_limit(target.db, SQLITE_LIMIT_LENGTH, previous) }
                    try manager.bindColumnValue(from: select, to: insert, columnIndex: 0)
                    if sqlite3_step(insert) != SQLITE_DONE {
                        throw manager.sqliteError(target.db, message: "Owned limit destination did not complete.")
                    }
                }
            } catch {
                let failure = error as NSError
                result["thrown_domain"] = failure.domain
                result["thrown_code"] = failure.code
                rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_TOOBIG)
            }
            let copied = try rows(target.db, "SELECT typeof(value),hex(value) FROM copied_values")
            let audit = try rows(target.db, "SELECT marker FROM audit")
            result["copied_rows_after_failure"] = copied
            result["audit_rows_after_failure"] = audit
            try require(rejected, "SQLite's actual SQLITE_TOOBIG binding failure did not escape the copy")
            try require(copied.isEmpty && audit.isEmpty, "The original transaction committed a partial update")
            try require(sqlite3_get_autocommit(target.db) == 1, "Failed owned transaction remained open")
        }

        check("late_source_read_failure_aborts_original_transaction") { result in
            let database = try OwnedDatabase(owned.appendingPathComponent("late-read.sqlite").path)
            try prepareTables(manager, database.db, values: ["10", "20", "30", "40"])
            try manager.exec(database.db, "CREATE TABLE audit(marker INTEGER)")
            let registered = sqlite3_create_function_v2(database.db, "owned_fail_on_third", 1,
                SQLITE_UTF8, nil, { context, count, arguments in
                    guard count == 1, let arguments else {
                        sqlite3_result_error(context, "owned fixture arguments missing", -1)
                        return
                    }
                    let value = sqlite3_value_int64(arguments[0])
                    if value == 3 {
                        sqlite3_result_error(context, "owned late source read failure", -1)
                    } else {
                        sqlite3_result_int64(context, value * 10)
                    }
                }, nil, nil, nil)
            try require(registered == SQLITE_OK, "Real SQLite scalar failure control registration failed")
            try manager.exec(database.db,
                "CREATE VIEW source_with_late_error AS SELECT id,owned_fail_on_third(id) AS value FROM source_values")
            let before = try snapshot(database.db, "source_values")
            var rejected = false
            do {
                try ArchiveDatabaseTools.withTransaction(db: database.db) {
                    try manager.exec(database.db, "INSERT INTO audit VALUES (1)")
                    try manager.hqCopyRows(db: database.db, sourceTable: "source_with_late_error",
                                           targetTable: "copied_values", columns: columns)
                }
            } catch {
                let failure = error as NSError
                result["thrown_domain"] = failure.domain
                result["thrown_code"] = failure.code
                result["thrown_message"] = failure.localizedDescription
                rejected = failure.domain == "BookUpdate" && failure.code == Int(SQLITE_ERROR)
            }
            let copied = try snapshot(database.db, "copied_values")
            let audit = try rows(database.db, "SELECT marker FROM audit")
            let after = try snapshot(database.db, "source_values")
            result["copied_rows_after_failure"] = copied
            result["audit_rows_after_failure"] = audit
            result["source_rows_unchanged"] = before == after
            try require(rejected, "An actual later SELECT error was mistaken for successful completion")
            try require(copied.isEmpty && audit.isEmpty, "A partial copy escaped the original rollback")
            try require(before == after, "Failure changed source fixture bytes")
            try require(sqlite3_next_stmt(database.db, nil) == nil, "Read failure leaked an owned statement")
        }

        check("committed_wal_copy_survives_reopen_with_exact_types_and_bytes") { result in
            let path = owned.appendingPathComponent("wal-reopen.sqlite").path
            let values = ["CAST(X'\(utf8Hex("note\u{0000}עברית"))' AS TEXT)", "X''", "NULL", "X'00FF'"]
            var expected: [[String]] = []
            do {
                let writer = try OwnedDatabase(path)
                let mode = try rows(writer.db, "PRAGMA journal_mode=WAL")
                try require(mode == [["wal"]], "Actual WAL unavailable")
                try prepareTables(manager, writer.db, values: values)
                expected = try snapshot(writer.db, "source_values")
                try ArchiveDatabaseTools.withTransaction(db: writer.db) {
                    try manager.hqCopyRows(db: writer.db, sourceTable: "source_values",
                                           targetTable: "copied_values", columns: columns)
                }
            }
            let reader = try OwnedDatabase(path, readOnly: true)
            let actual = try snapshot(reader.db, "copied_values")
            result["source_rows_type_hex"] = expected
            result["reopened_rows_type_hex"] = actual
            try require(actual == expected, "Committed original row copy lost fidelity after real WAL reopen")
        }

        let failed = results.filter { $0["status"] as? String == "FAIL" }.count
        let report: [String: Any] = [
            "suite": "original-book-update-sqlite-copy",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "sqlite_source_id": String(cString: sqlite3_sourceid()),
            "cases": results, "passed": results.count - failed, "failed": failed, "skipped": 0,
            "sqlite_is_real": true, "original_copy_and_transaction_executed": true,
            "production_database_opened": false, "provider_authentication_executed": false,
            "compressed_nass_api_executed": false, "native_app_ui_executed": false
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: owned.appendingPathComponent("RESULT.json"), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        if failed != 0 { exit(1) }
    }
}
