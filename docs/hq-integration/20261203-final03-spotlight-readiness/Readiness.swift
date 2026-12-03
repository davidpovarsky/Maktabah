import Foundation
import CryptoKit
import SQLite3

struct SystemSpotlightIndexReadiness {
    enum Failure: Error { case storage(Int32), schema(Int32), invalidAcknowledgement }

    let databaseURL: URL
    let backend: String
    let identifiers: [String]

    func acknowledgements() throws -> [String: String]? {
        guard identifiers.count == 2, Set(identifiers).count == 2 else {
            throw Failure.invalidAcknowledgement
        }
        guard FileManager.default.fileExists(atPath: databaseURL.path) else { return nil }
        guard databaseURL.resolvingSymlinksInPath().path == databaseURL.path else {
            throw Failure.invalidAcknowledgement
        }
        var connection: OpaquePointer?
        let opened = sqlite3_open_v2(databaseURL.path, &connection,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard opened == SQLITE_OK, let connection else {
            if let connection { sqlite3_close(connection) }
            if opened == SQLITE_BUSY || opened == SQLITE_LOCKED { return nil }
            throw Failure.storage(opened)
        }
        defer { sqlite3_close(connection) }
        sqlite3_busy_timeout(connection, 100)
        let begun = sqlite3_exec(connection, "BEGIN", nil, nil, nil)
        if begun == SQLITE_BUSY || begun == SQLITE_LOCKED { return nil }
        guard begun == SQLITE_OK else { throw Failure.storage(begun) }
        defer { sqlite3_exec(connection, "ROLLBACK", nil, nil, nil) }

        var version: OpaquePointer?
        let preparedVersion = sqlite3_prepare_v2(connection, "PRAGMA user_version", -1, &version, nil)
        guard preparedVersion == SQLITE_OK, let version else {
            if let version { sqlite3_finalize(version) }
            if preparedVersion == SQLITE_BUSY || preparedVersion == SQLITE_LOCKED { return nil }
            throw Failure.storage(preparedVersion)
        }
        let versionCode = sqlite3_step(version)
        let schema = sqlite3_column_int(version, 0)
        sqlite3_finalize(version)
        if versionCode == SQLITE_BUSY || versionCode == SQLITE_LOCKED { return nil }
        guard versionCode == SQLITE_ROW else { throw Failure.storage(versionCode) }
        if schema == 0 { return nil } // Original first creation has not committed its schema.
        guard schema == 1 else { throw Failure.schema(schema) }

        let sql = """
            SELECT id,payload,desired_fingerprint,indexed_fingerprint
            FROM library_projection WHERE backend=? AND (id=? OR id=?)
            """
        var prepared: OpaquePointer?
        let preparation = sqlite3_prepare_v2(connection, sql, -1, &prepared, nil)
        guard preparation == SQLITE_OK, let statement = prepared else {
            if let prepared { sqlite3_finalize(prepared) }
            if preparation == SQLITE_BUSY || preparation == SQLITE_LOCKED { return nil }
            throw Failure.storage(preparation)
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in ([backend] + identifiers).enumerated() {
            let code = value.withCString { sqlite3_bind_text(statement, Int32(index + 1), $0, -1, transient) }
            guard code == SQLITE_OK else { throw Failure.storage(code) }
        }
        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        var result: [String: String] = [:]
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return Set(result.keys) == Set(identifiers) ? result : nil }
            if code == SQLITE_BUSY || code == SQLITE_LOCKED { return nil }
            guard code == SQLITE_ROW else { throw Failure.storage(code) }
            guard let identifier = text(0), identifiers.contains(identifier),
                  let payload = sqlite3_column_blob(statement, 1),
                  let desired = text(2), !desired.isEmpty else { throw Failure.invalidAcknowledgement }
            let data = Data(bytes: payload, count: Int(sqlite3_column_bytes(statement, 1)))
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == desired else { throw Failure.invalidAcknowledgement }
            guard let indexed = text(3), indexed == desired else { return nil }
            guard result.updateValue(indexed, forKey: identifier) == nil else {
                throw Failure.invalidAcknowledgement
            }
        }
    }
}
