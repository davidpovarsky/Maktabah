import Foundation
import SQLite3
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// This fixture compiles the whole original connection, statement and error files.
// Only fixture writers mutate the private databases. Product reads use the real
// OtzariaSQLiteConnection and OtzariaSQLiteStatement; there are no SQLite mocks.
@main
struct WALReadOnlyHarness {
    struct Observation: Codable {
        let name: String
        let expected: String
        let actual: String
        var passed: Bool { expected == actual }
    }
    struct Report: Codable {
        let sqliteVersion: String
        let observations: [Observation]
        let fixtureErrors: [String]
        var passed: Int { observations.filter(\.passed).count }
        var failed: Int { observations.count - passed }
    }
    struct FixtureError: Error, CustomStringConvertible {
        let description: String
    }

    static func execute(_ db: OpaquePointer, _ sql: String) throws {
        let code = sqlite3_exec(db, sql, nil, nil, nil)
        guard code == SQLITE_OK else {
            throw FixtureError(description: "fixture SQL \(code): \(String(cString: sqlite3_errmsg(db)))")
        }
    }

    static func scalar(_ db: OpaquePointer, _ sql: String) throws -> String {
        let statement = try OtzariaSQLiteStatement(database: db, sql: sql)
        guard try statement.step() else { return "<no row>" }
        return statement.columnString(0) ?? "<NULL>"
    }

    static func read(_ connection: OtzariaSQLiteConnection, _ sql: String) async -> String {
        do {
            return try await connection.read { db in try scalar(db, sql) }
        } catch {
            return "ERROR: \(error)"
        }
    }

    static func writer(at url: URL) throws -> OpaquePointer {
        var db: OpaquePointer?
        let result = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw FixtureError(description: "fixture open \(result)")
        }
        return db
    }

    @MainActor
    static func main() async {
        var observations: [Observation] = []
        var fixtureErrors: [String] = []
        func check(_ name: String, _ expected: String, _ actual: String) {
            observations.append(Observation(name: name, expected: expected, actual: actual))
        }
        do {
            guard CommandLine.arguments.count == 2 else {
                throw FixtureError(description: "usage: WALReadOnlyHarness private-new-fixture-directory")
            }
            let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            guard !FileManager.default.fileExists(atPath: root.path) else {
                throw FixtureError(description: "fixture directory must not already exist")
            }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let walURL = root.appendingPathComponent("selected.sqlite")
            let db = try writer(at: walURL)
            defer { sqlite3_close(db) }
            try execute(db, "CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT NOT NULL)")
            try execute(db, "INSERT INTO book VALUES(1, 'checkpointed')")
            guard try scalar(db, "PRAGMA journal_mode=WAL") == "wal" else {
                throw FixtureError(description: "WAL fixture did not enter WAL")
            }
            try execute(db, "PRAGMA wal_autocheckpoint=0")
            try execute(db, "INSERT INTO book VALUES(2, 'committed WAL')")
            let walPath = walURL.path + "-wal"
            let walSize = (try FileManager.default.attributesOfItem(atPath: walPath)[.size] as? NSNumber)?.intValue ?? 0
            guard walSize > 32 else { throw FixtureError(description: "fixture WAL has no frames") }
            let originalMainBytes = try Data(contentsOf: walURL)

            let connection = try OtzariaSQLiteConnection.openReadOnly(url: walURL)
            defer { connection.close() }
            check("committed WAL row is visible", "2", await read(connection, "SELECT count(*) FROM book"))
            check("original WAL text is visible", "committed WAL", await read(connection, "SELECT title FROM book WHERE id=2"))
            check("main database is read-only", "1", try await connection.read { db in String(sqlite3_db_readonly(db, "main")) })
            check("query_only remains enabled", "1", await read(connection, "PRAGMA query_only"))
            check("foreign_keys remains enabled", "1", await read(connection, "PRAGMA foreign_keys"))

            try execute(db, "INSERT INTO book VALUES(3, 'later commit')")
            check("existing reader sees a later committed row", "3", await read(connection, "SELECT count(*) FROM book"))
            try execute(db, "UPDATE book SET title='updated in WAL' WHERE id=1")
            check("existing reader sees a later committed update", "updated in WAL", await read(connection, "SELECT title FROM book WHERE id=1"))
            try execute(db, "CREATE TABLE wal_only(value INTEGER)")
            try execute(db, "INSERT INTO wal_only VALUES(7)")
            check("schema created in WAL is visible", "7", await read(connection, "SELECT value FROM wal_only"))

            try execute(db, "BEGIN")
            try execute(db, "INSERT INTO book VALUES(4, 'uncommitted')")
            check("uncommitted writer row stays invisible", "3", await read(connection, "SELECT count(*) FROM book"))
            try execute(db, "ROLLBACK")
            check("rollback keeps committed rows", "3", await read(connection, "SELECT count(*) FROM book"))
            check("write is rejected", String(SQLITE_READONLY), try await connection.read { db in
                String(sqlite3_exec(db, "INSERT INTO book VALUES(9, 'forbidden')", nil, nil, nil) & 0xff)
            })
            check("handle remains read-only without query_only", String(SQLITE_READONLY), try await connection.read { db in
                let disabled = sqlite3_exec(db, "PRAGMA query_only=OFF", nil, nil, nil)
                guard disabled == SQLITE_OK else { throw FixtureError(description: "fixture query_only toggle failed") }
                defer { sqlite3_exec(db, "PRAGMA query_only=ON", nil, nil, nil) }
                return String(sqlite3_exec(db, "INSERT INTO book VALUES(10, 'forbidden')", nil, nil, nil) & 0xff)
            })
            check("read-only connection does not checkpoint or rewrite main file", "true",
                  String(try Data(contentsOf: walURL) == originalMainBytes))

            connection.close()
            let closedRefused: Bool
            do {
                _ = try await connection.read { _ in 1 }
                closedRefused = false
            } catch OtzariaSQLiteError.databaseClosed {
                closedRefused = true
            } catch {
                closedRefused = false
            }
            check("explicit close still refuses later reads", "true", String(closedRefused))

            // A packaged, closed, rollback-journal snapshot does not require an
            // immutable hint. Exercise a genuinely read-only main file and a
            // decoded Foundation file path containing URI punctuation/Unicode.
            let snapshotURL = root.appendingPathComponent("מקור ?#%.sqlite")
            let snapshotWriter = try writer(at: snapshotURL)
            try execute(snapshotWriter, "CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT)")
            try execute(snapshotWriter, "INSERT INTO book VALUES(1, 'ספר מקור')")
            guard sqlite3_close(snapshotWriter) == SQLITE_OK else {
                throw FixtureError(description: "snapshot writer did not close")
            }
            try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: snapshotURL.path)
            let snapshotBytes = try Data(contentsOf: snapshotURL)
            let snapshot = try OtzariaSQLiteConnection.openReadOnly(url: snapshotURL)
            check("closed read-only snapshot with Unicode and URI punctuation opens", "ספר מקור",
                  await read(snapshot, "SELECT title FROM book WHERE id=1"))
            check("closed snapshot retains rollback-journal mode", "delete", await read(snapshot, "PRAGMA journal_mode"))
            check("closed snapshot remains physically read-only", "1", try await snapshot.read { db in String(sqlite3_db_readonly(db, "main")) })
            snapshot.close()
            check("closed snapshot bytes remain unchanged", "true", String(try Data(contentsOf: snapshotURL) == snapshotBytes))
            check("closed snapshot needs no WAL sidecars", "true",
                  String(!FileManager.default.fileExists(atPath: snapshotURL.path + "-wal") &&
                         !FileManager.default.fileExists(atPath: snapshotURL.path + "-shm")))

            let missingURL = root.appendingPathComponent("missing.sqlite")
            let missingRefused: Bool
            do {
                let unexpected = try OtzariaSQLiteConnection.openReadOnly(url: missingURL)
                unexpected.close()
                missingRefused = false
            } catch OtzariaSQLiteError.openFailed(_, let code) {
                missingRefused = code == SQLITE_CANTOPEN
            } catch {
                missingRefused = false
            }
            check("missing database is refused without creation", "true",
                  String(missingRefused && !FileManager.default.fileExists(atPath: missingURL.path)))
        } catch {
            fixtureErrors.append(String(describing: error))
        }
        let report = Report(sqliteVersion: String(cString: sqlite3_libversion()),
                            observations: observations, fixtureErrors: fixtureErrors)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let encoded = try? encoder.encode(report) {
            print(String(decoding: encoded, as: UTF8.self))
        }
        print("RESULT observations=\(observations.count) passed=\(report.passed) failed=\(report.failed) fixtureErrors=\(fixtureErrors.count)")
        exit(report.failed == 0 && fixtureErrors.isEmpty && observations.count == 20 ? 0 : 1)
    }
}
