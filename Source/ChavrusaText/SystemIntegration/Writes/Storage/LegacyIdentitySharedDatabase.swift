import Foundation
import SQLite3

/// Backing storage for the ORIGINAL LegacyIdentityRegistry, after activation.
/// Existing surrogate IDs are imported unchanged. SQLite's unique constraint
/// and immediate transaction are the cross-process allocation authority.
final class LegacyIdentitySharedDatabase: @unchecked Sendable {
    private let database: SQLiteDatabase

    init(url: URL, mayMigrate: Bool, map: [String: Int], reverse: [Int: TextLocator],
         titles: [String: String]) throws {
        let manager = FileManager.default
        guard mayMigrate || manager.fileExists(atPath: url.path) else {
            throw MaayanotUserDataStorageError.notPrepared
        }
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX | (mayMigrate ? SQLITE_OPEN_CREATE : 0)
        database = try SQLiteDatabase(path: url.path, flags: flags)
        database.enableWALMode()
        if mayMigrate {
            try transaction {
                try database.execute(query: "CREATE TABLE IF NOT EXISTS registry_meta (version INTEGER NOT NULL);")
                try database.execute(query: """
                CREATE TABLE IF NOT EXISTS qualified_identities (
                    identity_key TEXT PRIMARY KEY NOT NULL,
                    surrogate INTEGER UNIQUE CHECK(surrogate IS NULL OR surrogate < 0),
                    locator TEXT,
                    title TEXT
                );
                """)
                let versions = try database.fetch(query: "SELECT version FROM registry_meta;", mapping: { $0.int(at: 0) })
                guard versions.isEmpty || versions == [1] else { throw MaayanotUserDataStorageError.invalidState }
                if versions.isEmpty {
                    try importOriginal(map: map, reverse: reverse, titles: titles)
                    try database.execute(query: "INSERT INTO registry_meta(version) VALUES (1);")
                }
            }
        } else {
            let versions = try database.fetch(query: "SELECT version FROM registry_meta;", mapping: { $0.int(at: 0) })
            guard versions == [1] else { throw MaayanotUserDataStorageError.notPrepared }
        }
    }

    func id(for locator: TextLocator, title: String?) throws -> Int {
        let current = try database.fetch(query: "SELECT surrogate, locator IS NOT NULL, title FROM qualified_identities WHERE identity_key = ?;",
            parameters: [locator.persistenceKey], mapping: { row in
                (id: row.isNull(at: 0) ? nil : row.int64(at: 0), hasLocator: row.int(at: 1) != 0, title: row.string(at: 2))
            }).first
        if let current, let id = current.id, current.hasLocator, title == nil || title == current.title {
            return Int(id)
        }
        return try transaction {
            let key = locator.persistenceKey
            let values = try database.fetch(query: "SELECT surrogate FROM qualified_identities WHERE identity_key = ?;",
                parameters: [key], mapping: { $0.isNull(at: 0) ? nil : $0.int64(at: 0) })
            if let existing = values.first ?? nil {
                if let title { try updateTitle(title, for: key) }
                // An older original defaults entry may not have a reverse
                // locator. Repair that exact mapping without changing its ID.
                try database.execute(query: "UPDATE qualified_identities SET locator = ? WHERE identity_key = ? AND locator IS NULL;",
                    parameters: [try encode(locator), key])
                return Int(existing)
            }
            let lowest = try database.fetch(query: "SELECT MIN(surrogate) FROM qualified_identities;",
                mapping: { $0.isNull(at: 0) ? 0 : $0.int64(at: 0) }).first ?? 0
            guard lowest > Int64.min else { throw MaayanotUserDataStorageError.invalidState }
            let next = lowest - 1
            try database.execute(query: """
                INSERT INTO qualified_identities(identity_key, surrogate, locator, title) VALUES (?, ?, ?, ?)
                ON CONFLICT(identity_key) DO UPDATE SET surrogate = excluded.surrogate, locator = excluded.locator,
                    title = COALESCE(excluded.title, qualified_identities.title);
                """, parameters: [key, next, try encode(locator), title as Any? ?? NSNull()])
            return Int(next)
        }
    }

    func register(title: String, for locator: TextLocator) throws {
        // The whole catalogue is registered at each launch; almost nothing changes.
        if try self.title(for: locator) == title { return }
        try transaction {
            try database.execute(query: """
                INSERT INTO qualified_identities(identity_key, locator, title) VALUES (?, ?, ?)
                ON CONFLICT(identity_key) DO UPDATE SET title = excluded.title;
                """, parameters: [locator.persistenceKey, try encode(locator), title])
        }
    }

    func locator(for id: Int) throws -> TextLocator? {
        let values = try database.fetch(query: "SELECT locator FROM qualified_identities WHERE surrogate = ?;",
            parameters: [id], mapping: { $0.string(at: 0) })
        guard let data = values.first ?? nil else { return nil }
        return try JSONDecoder().decode(TextLocator.self, from: Data(data.utf8))
    }

    func title(for locator: TextLocator) throws -> String? {
        try database.fetch(query: "SELECT title FROM qualified_identities WHERE identity_key = ?;",
            parameters: [locator.persistenceKey], mapping: { $0.string(at: 0) }).first ?? nil
    }

    func title(for id: Int) throws -> String? {
        try database.fetch(query: "SELECT title FROM qualified_identities WHERE surrogate = ?;",
            parameters: [id], mapping: { $0.string(at: 0) }).first ?? nil
    }

    private func encode(_ locator: TextLocator) throws -> String {
        String(decoding: try JSONEncoder().encode(locator), as: UTF8.self)
    }

    private func updateTitle(_ title: String, for key: String) throws {
        try database.execute(query: "UPDATE qualified_identities SET title = ? WHERE identity_key = ? AND (title IS NULL OR title != ?);",
            parameters: [title, key, title])
    }

    private func importOriginal(map: [String: Int], reverse: [Int: TextLocator], titles: [String: String]) throws {
        guard map.values.allSatisfy({ $0 < 0 }), Set(map.values).count == map.count else {
            throw MaayanotUserDataStorageError.conflict
        }
        for (id, locator) in reverse {
            guard map[locator.persistenceKey] == id else { throw MaayanotUserDataStorageError.conflict }
        }
        for (key, id) in map {
            let locatorData = try reverse[id].map { try encode($0) }
            try database.execute(query: "INSERT INTO qualified_identities(identity_key, surrogate, locator, title) VALUES (?, ?, ?, ?);",
                parameters: [key, id, locatorData as Any? ?? NSNull(), titles[key] as Any? ?? NSNull()])
        }
        for (key, title) in titles where map[key] == nil {
            try database.execute(query: "INSERT INTO qualified_identities(identity_key, title) VALUES (?, ?);", parameters: [key, title])
        }
    }

    private func transaction<Value>(_ body: () throws -> Value) throws -> Value {
        try database.withSerializedAccess {
            try database.execute(query: "BEGIN IMMEDIATE;")
            do {
                let result = try body()
                try database.execute(query: "COMMIT;")
                return result
            } catch {
                try? database.execute(query: "ROLLBACK;")
                throw error
            }
        }
    }
}
