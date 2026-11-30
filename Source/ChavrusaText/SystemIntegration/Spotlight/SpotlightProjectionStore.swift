import Foundation
import SQLite3

/// A small derived projection with cross-process SQLite transactions. The main
/// app writes; Quick Look opens a separate read-only connection. Corpus files
/// and the original application databases are never modified here.
actor SpotlightProjectionStore {
    private final class Connection: @unchecked Sendable {
        let handle: OpaquePointer
        init(url: URL, readOnly: Bool) throws {
            var value: OpaquePointer?
            let flags = (readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE) | SQLITE_OPEN_FULLMUTEX
            let code = sqlite3_open_v2(url.path, &value, flags, nil)
            guard code == SQLITE_OK, let value else {
                if let value { sqlite3_close(value) }
                throw SpotlightLibraryError.storage(code)
            }
            handle = value
            sqlite3_busy_timeout(value, 1_000)
        }
        deinit { sqlite3_close(handle) }
    }

    private let connection: Connection
    private let readOnly: Bool
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL, readOnly: Bool = false) throws {
        if !readOnly { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true) }
        let connection = try Connection(url: url, readOnly: readOnly)
        self.connection = connection
        self.readOnly = readOnly
        var versionStatement: OpaquePointer?
        guard sqlite3_prepare_v2(connection.handle, "PRAGMA user_version", -1, &versionStatement, nil) == SQLITE_OK else {
            throw SpotlightLibraryError.cacheUnavailable
        }
        let versionCode = sqlite3_step(versionStatement)
        let version = sqlite3_column_int(versionStatement, 0)
        sqlite3_finalize(versionStatement)
        guard versionCode == SQLITE_ROW, version == 1 || (!readOnly && version == 0) else {
            throw SpotlightLibraryError.cacheVersionUnsupported
        }
        if !readOnly {
            for sql in [
                "PRAGMA journal_mode=WAL", "PRAGMA synchronous=NORMAL",
                "CREATE TABLE IF NOT EXISTS library_projection (id TEXT PRIMARY KEY NOT NULL, backend TEXT NOT NULL, payload BLOB NOT NULL, desired_fingerprint TEXT NOT NULL, indexed_fingerprint TEXT)",
                "CREATE INDEX IF NOT EXISTS library_projection_backend ON library_projection(backend)",
                "PRAGMA user_version=1"
            ] {
                let code = sqlite3_exec(connection.handle, sql, nil, nil, nil)
                guard code == SQLITE_OK else { throw SpotlightLibraryError.storage(code) }
            }
        }
    }

    /// Includes unacknowledged rows, so an interrupted/failed batch is retried.
    func indexedFingerprints(backend: BackendID) throws -> [String: String] {
        let statement = try prepare("SELECT id, indexed_fingerprint FROM library_projection WHERE backend=?")
        defer { sqlite3_finalize(statement) }
        try bind(backend.rawValue, to: statement, at: 1)
        var result: [String: String] = [:]
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return result }
            guard code == SQLITE_ROW else { throw SpotlightLibraryError.storage(code) }
            result[text(statement, 0)] = sqlite3_column_type(statement, 1) == SQLITE_NULL ? "" : text(statement, 1)
        }
    }

    func item(identifier: String) throws -> SpotlightLibraryItem? {
        guard SpotlightLibraryIdentity(searchableIdentifier: identifier) != nil else { throw SpotlightLibraryError.invalidIdentity }
        let statement = try prepare("SELECT payload FROM library_projection WHERE id=?")
        defer { sqlite3_finalize(statement) }
        try bind(identifier, to: statement, at: 1)
        let code = sqlite3_step(statement)
        if code == SQLITE_DONE { return nil }
        guard code == SQLITE_ROW, let bytes = sqlite3_column_blob(statement, 0) else { throw SpotlightLibraryError.storage(code) }
        let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
        let item = try JSONDecoder().decode(SpotlightLibraryItem.self, from: data)
        guard item.id == identifier, item.identity.isValid,
              item.locator.map({ SpotlightLibraryIdentity.work($0) == item.identity }) ?? (item.identity.kind == .category) else {
            throw SpotlightLibraryError.invalidIdentity
        }
        return item
    }

    /// Publish preview records before Spotlight can expose a newly indexed row.
    /// Preserve the acknowledged fingerprint until the OS accepts the batch.
    func stage(_ items: [SpotlightLibraryItem]) throws {
        try transaction {
            let statement = try prepare("INSERT INTO library_projection(id,backend,payload,desired_fingerprint) VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET backend=excluded.backend,payload=excluded.payload,desired_fingerprint=excluded.desired_fingerprint")
            defer { sqlite3_finalize(statement) }
            for item in items {
                try Task.checkCancellation()
                sqlite3_reset(statement); sqlite3_clear_bindings(statement)
                try bind(item.id, to: statement, at: 1)
                try bind(item.identity.backend.rawValue, to: statement, at: 2)
                let data = try item.encoded()
                let code = data.withUnsafeBytes { sqlite3_bind_blob(statement, 3, $0.baseAddress, Int32($0.count), Self.transient) }
                guard code == SQLITE_OK else { throw SpotlightLibraryError.storage(code) }
                try bind(try item.fingerprint(), to: statement, at: 4)
                try step(statement)
            }
        }
    }

    func acknowledge(_ items: [SpotlightLibraryItem]) throws {
        try transaction {
            let statement = try prepare("UPDATE library_projection SET indexed_fingerprint=? WHERE id=? AND desired_fingerprint=?")
            defer { sqlite3_finalize(statement) }
            for item in items {
                let fingerprint = try item.fingerprint()
                sqlite3_reset(statement); sqlite3_clear_bindings(statement)
                try bind(fingerprint, to: statement, at: 1)
                try bind(item.id, to: statement, at: 2)
                try bind(fingerprint, to: statement, at: 3)
                try step(statement)
            }
        }
    }

    /// Persist a system purge/reindex request before loading the source. If the
    /// source is currently offline, the next ordinary refresh must still retry.
    func invalidateAcknowledgements(backend: BackendID) throws {
        try transaction {
            let statement = try prepare("UPDATE library_projection SET indexed_fingerprint=NULL WHERE backend=?")
            defer { sqlite3_finalize(statement) }
            try bind(backend.rawValue, to: statement, at: 1)
            try step(statement)
        }
    }

    /// Call only after Core Spotlight has accepted the corresponding deletion.
    func remove(_ identifiers: [String]) throws {
        try transaction {
            let statement = try prepare("DELETE FROM library_projection WHERE id=?")
            defer { sqlite3_finalize(statement) }
            for identifier in identifiers {
                sqlite3_reset(statement); sqlite3_clear_bindings(statement)
                try bind(identifier, to: statement, at: 1)
                try step(statement)
            }
        }
    }

    private func transaction(_ body: () throws -> Void) throws {
        guard !readOnly else { throw SpotlightLibraryError.cacheUnavailable }
        try execute("BEGIN IMMEDIATE")
        do { try body(); try execute("COMMIT") }
        catch { try? execute("ROLLBACK"); throw error }
    }

    private func execute(_ sql: String) throws {
        let code = sqlite3_exec(connection.handle, sql, nil, nil, nil)
        guard code == SQLITE_OK else { throw SpotlightLibraryError.storage(code) }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(connection.handle, sql, -1, &statement, nil)
        guard code == SQLITE_OK, let statement else { throw SpotlightLibraryError.storage(code) }
        return statement
    }

    private func bind(_ value: String, to statement: OpaquePointer, at index: Int32) throws {
        let code = value.withCString { sqlite3_bind_text(statement, index, $0, -1, Self.transient) }
        guard code == SQLITE_OK else { throw SpotlightLibraryError.storage(code) }
    }

    private func step(_ statement: OpaquePointer) throws {
        let code = sqlite3_step(statement)
        guard code == SQLITE_DONE else { throw SpotlightLibraryError.storage(code) }
    }

    private func text(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let value = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: value)
    }
}
