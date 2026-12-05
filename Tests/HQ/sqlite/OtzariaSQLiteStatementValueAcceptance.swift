import Foundation
import SQLite3

// Runs the actual statement adapter against an isolated in-memory SQLite database.
@main
enum OtzariaSQLiteStatementValueAcceptance {
    struct Failure: Error { let message: String }
    struct CaseResult: Codable { let name: String; let passed: Bool; let error: String? }
    struct Report: Codable {
        let sqliteVersion: String
        let passed: Int
        let failed: Int
        let cases: [CaseResult]
    }

    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message: message) }
    }

    static func withRow(
        _ database: OpaquePointer,
        _ sql: String,
        _ body: (OtzariaSQLiteStatement) throws -> Void
    ) throws {
        let statement = try OtzariaSQLiteStatement(database: database, sql: sql)
        try require(try statement.step(), "Expected one SQLite row")
        try body(statement)
        try require(!(try statement.step()), "Expected SQLITE_DONE after one row")
    }

    static func main() throws {
        var opened: OpaquePointer?
        let code = sqlite3_open_v2(
            ":memory:", &opened, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil
        )
        guard code == SQLITE_OK, let database = opened else {
            if let opened { sqlite3_close(opened) }
            throw Failure(message: "Could not open isolated SQLite database: \(code)")
        }
        defer { sqlite3_close(database) }

        var results: [CaseResult] = []
        func test(_ name: String, _ body: () throws -> Void) {
            do {
                try body()
                results.append(CaseResult(name: name, passed: true, error: nil))
            } catch {
                results.append(CaseResult(name: name, passed: false, error: String(describing: error)))
            }
        }

        let samples: [(String, String)] = [
            ("bind_empty_text", ""),
            ("bind_ascii_text", "Otzaria"),
            ("bind_unicode_text", "שָׁלוֹם 📖"),
            ("bind_leading_nul", "\0ספר"),
            ("bind_middle_nul", "אב\0גד"),
            ("bind_trailing_nul", "text\0"),
            ("bind_multiple_nuls", "\0a\0📖\0")
        ]
        for (name, value) in samples {
            test(name) {
                let statement = try OtzariaSQLiteStatement(
                    database: database, sql: "SELECT hex(CAST(?1 AS BLOB)), typeof(?1)"
                )
                try statement.bind(value, at: 1)
                try require(try statement.step(), "Bound SELECT produced no row")
                let expected = value.utf8.map { String(format: "%02X", $0) }.joined()
                try require(statement.columnString(0) == expected, "Bound UTF-8 bytes changed")
                try require(statement.columnString(1) == "text", "Empty/string value became SQL NULL")
            }
        }

        test("read_text_with_embedded_nul") {
            try withRow(database, "SELECT CAST(X'6162006364' AS TEXT)") { row in
                try require(row.columnString(0) == "ab\0cd", "Stored text was truncated at NUL")
            }
        }
        test("read_blob_as_text_with_embedded_nul") {
            try withRow(database, "SELECT X'610062'") { row in
                try require(row.columnString(0) == "a\0b", "BLOB-to-text conversion lost bytes")
            }
        }
        test("empty_text_is_not_null") {
            try withRow(database, "SELECT ''") { row in
                try require(row.columnString(0) == "", "Empty TEXT was not preserved")
            }
        }
        test("null_text_remains_nil") {
            try withRow(database, "SELECT NULL") { row in
                try require(row.columnString(0) == nil, "SQL NULL became text")
            }
        }
        test("empty_blob_is_not_null") {
            try withRow(database, "SELECT X''") { row in
                try require(row.columnType(0) == SQLITE_BLOB, "Fixture is not BLOB")
                try require(row.columnData(0) == Data(), "Zero-length BLOB became nil")
            }
        }
        test("null_blob_remains_nil") {
            try withRow(database, "SELECT NULL") { row in
                try require(row.columnData(0) == nil, "SQL NULL became an empty BLOB")
            }
        }
        test("binary_blob_preserves_all_bytes") {
            try withRow(database, "SELECT X'00017F80FF00'") { row in
                try require(row.columnData(0) == Data([0, 1, 127, 128, 255, 0]), "BLOB bytes changed")
            }
        }
        test("invalid_utf8_keeps_replacement_semantics") {
            try withRow(database, "SELECT CAST(X'61FF62' AS TEXT)") { row in
                try require(row.columnString(0) == "a\u{FFFD}b", "Invalid UTF-8 replacement changed")
            }
        }
        test("integer_and_boolean_reading_unchanged") {
            try withRow(database, "SELECT -42, 0, 1") { row in
                try require(row.columnInt(0) == -42, "Integer read changed")
                try require(!row.columnBool(1) && row.columnBool(2), "Boolean read changed")
            }
        }
        test("text_bind_error_remains_typed") {
            let statement = try OtzariaSQLiteStatement(database: database, sql: "SELECT ?1")
            do {
                try statement.bind("text", at: 2)
                throw Failure(message: "Out-of-range binding unexpectedly succeeded")
            } catch OtzariaSQLiteError.bindFailed(_, let code) {
                try require(code == SQLITE_RANGE, "Bind failure lost SQLite error code")
            }
        }

        let failed = results.filter { !$0.passed }.count
        let report = Report(
            sqliteVersion: String(cString: sqlite3_libversion()),
            passed: results.count - failed, failed: failed, cases: results
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(report), as: UTF8.self))
        if failed != 0 { exit(1) }
    }
}
