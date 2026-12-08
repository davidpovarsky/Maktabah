import Foundation
import SQLite3

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    if !value() { throw CheckFailure(description: message) }
}

private func hex(_ value: String) -> String {
    value.utf8.map { String(format: "%02X", $0) }.joined()
}

private func fixture(_ directory: URL, _ name: String) throws -> SQLiteDatabase {
    let path = directory.appendingPathComponent(name + ".sqlite").path
    try require(!FileManager.default.fileExists(atPath: path), "Refusing an existing fixture")
    let database = try SQLiteDatabase(path: path)
    try database.execute(query: "CREATE TABLE text_values(id INTEGER PRIMARY KEY, value TEXT)")
    return database
}

private func verifyValue(_ database: SQLiteDatabase, _ value: String, id: Int = 1) throws {
    let rows = try database.fetch(
        query: "SELECT typeof(value), hex(value), value FROM text_values WHERE id = ?",
        parameters: [id]
    ) { ($0.string(at: 0), $0.string(at: 1), $0.string(at: 2)) }
    try require(rows.count == 1, "The original write did not leave one row")
    try require(rows[0].0 == "text", "A Swift String must remain SQLite TEXT")
    try require(rows[0].1 == hex(value), "Stored UTF-8 bytes differ from the complete bound String")
    try require(rows[0].2 == value, "The original row reader did not return the complete String")
}

private func writeCommittedFixture(_ path: String, value: String) throws {
    let database = try SQLiteDatabase(path: path)
    try database.execute(query: "CREATE TABLE text_values(id INTEGER PRIMARY KEY, value TEXT)")
    database.enableWALMode()
    let mode = try database.fetch(query: "PRAGMA journal_mode") { $0.string(at: 0) }
    try require(mode == ["wal"], "This persistence case requires actual WAL")
    try database.transaction {
        try database.execute(query: "INSERT INTO text_values(id,value) VALUES (?,?)", parameters: [1, value])
    }
}

@main
private enum SQLiteDatabaseTextBindingAcceptance {
    static func main() throws {
        try require(CommandLine.arguments.count == 3, "Expected owned fixture directory and original oracle path")
        let owned = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let oracles = try JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
        ) as? [Any]
        try require(oracles?.isEmpty == true, "This focused suite never opens a production corpus")
        var results: [[String: String]] = []

        func check(_ name: String, _ body: () throws -> Void) {
            do {
                try body()
                results.append(["name": name, "status": "PASS"])
            } catch {
                results.append(["name": name, "status": "FAIL", "error": String(describing: error)])
            }
        }

        for (name, value) in [
            ("embedded_nul_unicode", "שלום\u{0000}📚 סוף"),
            ("leading_nul", "\u{0000}source"),
            ("trailing_nul", "source\u{0000}"),
            ("multiple_nul", "\u{0000}א\u{0000}é\u{0000}")
        ] {
            check(name) {
                let database = try fixture(owned, name)
                try database.execute(query: "INSERT INTO text_values(id,value) VALUES (?,?)", parameters: [1, value])
                try verifyValue(database, value)
            }
        }

        check("cached_statement_rebinding") {
            let database = try fixture(owned, "cached")
            for value in ["first\u{0000}tail", "", "ש\u{0000}📖", "plain"] {
                try database.execute(
                    query: "INSERT OR REPLACE INTO text_values(id,value) VALUES (?,?)", parameters: [1, value])
                try verifyValue(database, value)
            }
        }

        check("exact_predicate_keeps_nul_suffix_identity") {
            let database = try fixture(owned, "predicate")
            let prefix = "book"
            let wanted = "book\u{0000}section"
            // SQLite's hex literal is an independent input path, avoiding the binder under test.
            try database.execute(
                query: "INSERT INTO text_values(id,value) VALUES (1,CAST(X'\(hex(prefix))' AS TEXT)),(2,CAST(X'\(hex(wanted))' AS TEXT))")
            let rows = try database.fetch(
                query: "SELECT id FROM text_values WHERE value = ? COLLATE BINARY", parameters: [wanted]
            ) { $0.int(at: 0) }
            try require(rows == [2], "A bound exact query matched the prefix instead of the full value")
        }

        check("committed_wal_value_survives_connection_reopen") {
            let path = owned.appendingPathComponent("committed.sqlite").path
            try require(!FileManager.default.fileExists(atPath: path), "Refusing an existing committed fixture")
            let value = "note\u{0000}hebrew-עברית\u{0000}tail"
            try writeCommittedFixture(path, value: value)
            let reader = try SQLiteDatabase(path: path, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
            try verifyValue(reader, value)
        }

        check("complete_length_limit_failure_and_cache_recovery") {
            let database = try fixture(owned, "length-limit")
            _ = try database.fetch(query: "SELECT ?", parameters: ["warm"]) { $0.string(at: 0) }
            let previous = sqlite3_limit(database.dbPointer, SQLITE_LIMIT_LENGTH, 32)
            defer { _ = sqlite3_limit(database.dbPointer, SQLITE_LIMIT_LENGTH, previous) }
            var rejected = false
            do {
                _ = try database.fetch(
                    query: "SELECT ?", parameters: ["a\u{0000}" + String(repeating: "b", count: 64)]
                ) { $0.string(at: 0) }
            } catch SQLiteError.bindFailed {
                rejected = true
                try require(sqlite3_errcode(database.dbPointer) == SQLITE_TOOBIG,
                            "Expected SQLite's real complete-value size refusal")
            }
            try require(rejected, "Truncation silently bypassed SQLite's complete-value length limit")
            _ = sqlite3_limit(database.dbPointer, SQLITE_LIMIT_LENGTH, previous)
            let recovered = try database.fetch(query: "SELECT ?", parameters: ["ok\u{0000}tail"]) { $0.string(at: 0) }
            try require(recovered == ["ok\u{0000}tail"], "The failed bind poisoned the cached statement")
        }

        check("legacy_empty_and_plain_unicode") {
            let database = try fixture(owned, "legacy")
            for value in ["", "ordinary", "שלום 'quoted' 📚 e\u{301}"] {
                try database.execute(
                    query: "INSERT OR REPLACE INTO text_values(id,value) VALUES (?,?)", parameters: [1, value])
                try verifyValue(database, value)
            }
        }

        check("sql_null_remains_distinct_from_empty_text") {
            let database = try fixture(owned, "null")
            try database.execute(query: "INSERT INTO text_values(id,value) VALUES (?,?)", parameters: [1, NSNull()])
            let rows = try database.fetch(query: "SELECT value,typeof(value) FROM text_values") {
                ($0.isNull(at: 0), $0.string(at: 0), $0.string(at: 1))
            }
            try require(rows.count == 1 && rows[0].0 && rows[0].1 == nil && rows[0].2 == "null",
                        "The existing NSNull binding changed")
        }

        let failed = results.filter { $0["status"] == "FAIL" }.count
        let result: [String: Any] = [
            "suite": "sqlite-database-text-binding",
            "sqlite_version": String(cString: sqlite3_libversion()),
            "sqlite_source_id": String(cString: sqlite3_sourceid()),
            "sqlite_is_real": true,
            "cases": results,
            "passed": results.count - failed,
            "failed": failed,
            "skipped": 0,
            "production_database_opened": false,
            "native_app_ui_executed": false
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: owned.appendingPathComponent("RESULT.json"), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        if failed != 0 { exit(1) }
    }
}
