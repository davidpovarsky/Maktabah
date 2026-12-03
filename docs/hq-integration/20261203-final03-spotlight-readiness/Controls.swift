import Foundation
import CryptoKit
import SQLite3
import Darwin

enum HarnessFailure: Error { case failed(String) }

@main
struct SpotlightReadinessControls {
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func expect(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !condition() { throw HarnessFailure.failed(message) }
    }
    static func execute(_ db: OpaquePointer, _ sql: String) throws {
        let code = sqlite3_exec(db, sql, nil, nil, nil)
        if code != SQLITE_OK { throw HarnessFailure.failed("Fixture SQL \(code)") }
    }
    static func database(_ path: URL, schema: Int32 = 1, wal: Bool = false) throws -> OpaquePointer {
        var value: OpaquePointer?
        let code = sqlite3_open_v2(path.path, &value, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard code == SQLITE_OK, let value else { throw HarnessFailure.failed("Fixture open") }
        if wal { try execute(value, "PRAGMA journal_mode=WAL"); try execute(value, "PRAGMA wal_autocheckpoint=0") }
        try execute(value, """
          CREATE TABLE library_projection(id TEXT PRIMARY KEY NOT NULL,backend TEXT NOT NULL,
             payload BLOB NOT NULL,desired_fingerprint TEXT NOT NULL,indexed_fingerprint TEXT);
          PRAGMA user_version=\(schema);
          """)
        return value
    }
    static func row(_ db: OpaquePointer, id: String, backend: String = "otzaria", payload: Data,
                    desired: String? = nil, indexed: String? = nil, accepted: Bool = true) throws {
        var value: OpaquePointer?
        let code = sqlite3_prepare_v2(db, "INSERT INTO library_projection VALUES(?,?,?,?,?)", -1, &value, nil)
        guard code == SQLITE_OK, let value else { throw HarnessFailure.failed("Fixture insert prepare") }
        defer { sqlite3_finalize(value) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let expected = desired ?? digest(payload)
        let text = [1: id, 2: backend, 4: expected]
        for (index, string) in text {
            let bound = string.withCString { sqlite3_bind_text(value, Int32(index), $0, -1, transient) }
            try expect(bound == SQLITE_OK, "Fixture bind")
        }
        let bound = payload.withUnsafeBytes { sqlite3_bind_blob(value, 3, $0.baseAddress, Int32($0.count), transient) }
        try expect(bound == SQLITE_OK, "Fixture payload bind")
        if accepted {
            let ack = indexed ?? expected
            let bound = ack.withCString { sqlite3_bind_text(value, 5, $0, -1, transient) }
            try expect(bound == SQLITE_OK, "Fixture ack bind")
        }
        try expect(sqlite3_step(value) == SQLITE_DONE, "Fixture insert")
    }
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let book = Data(#"{"identity":{"backend":"otzaria","kind":"work","workKey":"exact-source"},"title":"ספר"}"#.utf8)
        let category = Data(#"{"identity":{"backend":"otzaria","kind":"category","categoryIDs":["root","child"]}}"#.utf8)
        var cases: [[String: Any]] = []
        func run(_ name: String, _ body: () throws -> Void) {
            do { try body(); cases.append(["name": name, "status": "PASS"]) }
            catch { cases.append(["name": name, "status": "FAIL", "error": String(describing: error)]) }
        }
        func witness(_ name: String) -> SystemSpotlightIndexReadiness {
            .init(databaseURL: root.appendingPathComponent(name + ".sqlite"),
                  backend: "otzaria", identifiers: ["book-id", "category-id"])
        }

        run("missing_database_does_not_create") {
            let probe = witness("missing")
            try expect(try probe.acknowledgements() == nil, "Missing DB must wait")
            try expect(!FileManager.default.fileExists(atPath: probe.databaseURL.path), "Readiness created a DB")
        }
        run("pending_or_partial_rows_cannot_authorize_cold_termination") {
            let probe = witness("pending")
            let db = try database(probe.databaseURL); defer { sqlite3_close(db) }
            try row(db, id: "book-id", payload: book, accepted: false)
            try expect(try probe.acknowledgements() == nil, "Missing category passed")
            try row(db, id: "category-id", payload: category)
            try expect(try probe.acknowledgements() == nil, "Unacknowledged book passed")
        }
        run("previous_payload_acknowledgement_is_not_current") {
            let probe = witness("stale")
            let db = try database(probe.databaseURL); defer { sqlite3_close(db) }
            try row(db, id: "book-id", payload: book, indexed: digest(Data("old payload".utf8)))
            try row(db, id: "category-id", payload: category)
            try expect(try probe.acknowledgements() == nil, "Stale fingerprint passed")
        }
        run("different_backend_cannot_supply_requested_rows") {
            let probe = witness("foreign")
            let db = try database(probe.databaseURL); defer { sqlite3_close(db) }
            try row(db, id: "book-id", backend: "sefaria", payload: book)
            try row(db, id: "category-id", payload: category)
            try expect(try probe.acknowledgements() == nil, "Foreign backend passed")
        }
        run("acknowledged_corrupt_payload_is_rejected") {
            let probe = witness("corrupt")
            let db = try database(probe.databaseURL); defer { sqlite3_close(db) }
            try row(db, id: "book-id", payload: book, desired: digest(Data("other bytes".utf8)))
            try row(db, id: "category-id", payload: category)
            do {
                _ = try probe.acknowledgements()
                throw HarnessFailure.failed("Corrupt bytes were accepted")
            } catch SystemSpotlightIndexReadiness.Failure.invalidAcknowledgement {}
        }
        run("unsupported_schema_is_rejected") {
            let probe = witness("version")
            let db = try database(probe.databaseURL, schema: 2); defer { sqlite3_close(db) }
            do {
                _ = try probe.acknowledgements()
                throw HarnessFailure.failed("Unsupported schema passed")
            } catch SystemSpotlightIndexReadiness.Failure.schema(2) {}
        }
        run("two_exact_acknowledgements_read_without_database_changes") {
            let probe = witness("complete")
            let db = try database(probe.databaseURL)
            try row(db, id: "book-id", payload: book)
            try row(db, id: "category-id", payload: category)
            sqlite3_close(db)
            let before = try Data(contentsOf: probe.databaseURL)
            let rows = try probe.acknowledgements()
            try expect(rows == ["book-id": digest(book), "category-id": digest(category)], "Wrong receipt")
            try expect(try Data(contentsOf: probe.databaseURL) == before, "Read witness changed database")
        }
        run("real_wal_publication_waits_for_original_committed_acknowledgement") {
            let probe = witness("wal")
            let db = try database(probe.databaseURL, wal: true); defer { sqlite3_close(db) }
            try row(db, id: "book-id", payload: book, accepted: false)
            try row(db, id: "category-id", payload: category)
            try expect(FileManager.default.fileExists(atPath: probe.databaseURL.path + "-wal"), "Fixture lacks real WAL")
            try expect(try probe.acknowledgements() == nil, "Pending WAL row passed")
            try execute(db, "BEGIN IMMEDIATE; UPDATE library_projection SET indexed_fingerprint=desired_fingerprint WHERE id='book-id'")
            try expect(try probe.acknowledgements() == nil, "Uncommitted WAL ack passed")
            try execute(db, "COMMIT")
            try expect(try probe.acknowledgements() == ["book-id": digest(book), "category-id": digest(category)],
                       "Committed original WAL ack not visible")
        }

        let passed = cases.filter { $0["status"] as? String == "PASS" }.count
        let report: [String: Any] = ["scope": "Exact new test-only SQLite readiness witness; no app or system UI",
            "passed": passed, "failed": cases.count - passed, "cases": cases]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
        try bytes.write(to: root.deletingLastPathComponent().appendingPathComponent("CONTROLS.json"), options: .atomic)
        print(String(decoding: bytes, as: UTF8.self))
        if passed != cases.count { exit(1) }
    }
}
