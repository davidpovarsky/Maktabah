//
//  HistoryDatabaseManager.swift
//  Maktabah
//
//  Created by MacBook on 05/12/25.
//

import Foundation
import OSLog
import Synchronization

final class HistoryDatabaseManager: SyncPendingManaging, Sendable {
    static let shared = HistoryDatabaseManager()

    private struct State: Sendable {
        var db: SQLiteDatabase?
        var syncPendingStore: SyncPendingStore?
        var orderMigrationEpoch: UInt64 = 0
    }

    private let configProvider: any ConfigurationProviding

    /// Outermost lock: serializes writers, handle replacement and book-ID migration.
    /// Lock order is always `dbLock` -> `SQLiteDatabase` lock -> `state`; never take `dbLock` while
    /// holding either of the other two.
    private let dbLock = NSRecursiveLock()
    private let state = Mutex(State())

    private var _db: SQLiteDatabase? {
        state.withLock { $0.db }
    }

    var database: SQLiteDatabase? { _db }

    var syncPendingStore: SyncPendingStore? {
        state.withLock { $0.syncPendingStore }
    }

    // Initialized once; Dispatch only compares this immutable key identity.
    nonisolated(unsafe) private let writeQueueKey = DispatchSpecificKey<Bool>()
    /// Serial queue for fire-and-forget writes. Its jobs take `dbLock`, so only `disconnect()` may
    /// `.sync` on it, and never while holding `dbLock`.
    private let writeQueue = DispatchQueue(label: "org.maktabah.history.writeQueue", qos: .utility)

    /// Legacy UserDefaults keys — used only for migration
    private let legacyStorageKey = "CloudReadingEntries"
    private let legacyPendingUploadsKey = "HistoryPendingUploads"
    private let legacyPendingDeletesKey = "HistoryPendingDeletes"
    private let migrationFlag = "HistoryVM_SQLiteMigrated"

    init(configProvider: any ConfigurationProviding = LiveConfigurationProvider()) {
        self.configProvider = configProvider
        writeQueue.setSpecific(key: writeQueueKey, value: true)
        setupDatabase()
    }

    func withDatabaseLock<T>(_ work: () throws -> T) rethrows -> T {
        dbLock.lock()
        defer { dbLock.unlock() }
        return try work()
    }

    /// Pins one connection for the whole operation; every row and pending record goes to it.
    private func withPinnedDatabase(_ operation: String, _ work: (SQLiteDatabase) throws -> Void) rethrows {
        try withDatabaseLock {
            guard let database = _db else {
                Logger.history.warning("HistoryDatabaseManager: \(operation, privacy: .public) skipped because database is disconnected")
                return
            }
            try work(database)
        }
    }

    func setupDatabase(at folder: URL? = nil) {
        do { try setupDatabaseThrowing(at: folder) }
        catch { Logger.history.error("HistoryDatabaseManager: Failed to setup database: \(error.localizedDescription, privacy: .public)") }
    }

    /// Shared-folder publication requires the original setup failure to reach
    /// its caller; the normal app entry above retains its existing logging.
    func setupDatabaseThrowing(at folder: URL? = nil) throws {
        guard let folderURL = folder ?? configProvider.current.userDataFolderURL else {
            throw MaayanotUserDataStorageError.notPrepared
        }
        let fm = FileManager.default
        if !fm.fileExists(atPath: folderURL.path) {
            try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
        let url = folderURL.appendingPathComponent("History.sqlite")
        // Acquire the shared-folder lease before `dbLock`: a folder change holds that lease's lock
        // while it reopens this manager.
        // An injected configuration is not the shared folder and takes no lease.
        let lifetime = try configProvider is LiveConfigurationProvider
            ? MaktabahUserDataEnvironment.connectionLifetime(for: url)
            : nil
        let db = try SQLiteDatabase(path: url.path, fileLifetime: lifetime)
        db.enableWALMode()
        db.checkpoint() // Ensure WAL is committed and truncated
        let store = SyncPendingStore(database: db)
        try withDatabaseLock {
            state.withLock { s in s.db = db; s.syncPendingStore = store }
            try createTables()
        }
    }

    /// Drain queued original writes, then retire this exact handle. The file
    /// lease remains alive if a previously captured transaction still owns it.
    func disconnect() {
        let close = { [self] in
            withDatabaseLock {
                guard let captured = _db else { return }
                captured.withSerializedAccess {
                    state.withLock { s in
                        guard s.db === captured else { return }
                        captured.checkpoint()
                        s.db = nil; s.syncPendingStore = nil
                    }
                }
            }
        }
        if DispatchQueue.getSpecific(key: writeQueueKey) == true { close() }
        else { writeQueue.sync(execute: close) }
    }

    private func createTables() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS reading_entries (
            book_id INTEGER PRIMARY KEY,
            last_content_id INTEGER,
            last_opened_at REAL,
            favorited_at REAL,
            position_updated_at REAL,
            updated_at REAL NOT NULL,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            ck_record_id TEXT
        );
        """)

        try exec("""
        CREATE TABLE IF NOT EXISTS history_order (
            position INTEGER PRIMARY KEY,
            book_id INTEGER NOT NULL
        );
        """)

        try syncPendingStore?.createTable()

        try exec("CREATE INDEX IF NOT EXISTS idx_re_favorite ON reading_entries (is_favorite, favorited_at);")
        try exec("CREATE INDEX IF NOT EXISTS idx_re_ck_record_id ON reading_entries (ck_record_id);")
    }

    // MARK: - SQLite Helpers

    private func exec(_ sql: String, parameters: [Any] = []) throws {
        guard let _db else {
            Logger.history.warning("HistoryDatabaseManager: exec skipped because database is disconnected")
            return
        }
        try _db.execute(query: sql, parameters: parameters)
    }

    func replaceHistoryOrder(_ order: [Int]) throws {
        try withPinnedDatabase("replaceHistoryOrder") { database in
            try replaceHistoryOrder(order, database: database)
        }
    }

    private func replaceHistoryOrder(_ order: [Int], database: SQLiteDatabase) throws {
        try database.execute(query: "DELETE FROM history_order;")
        for (position, bookId) in order.enumerated() {
            try database.execute(query: "INSERT INTO history_order (position, book_id) VALUES (?, ?);", parameters: [position, bookId])
        }
    }

    func transaction(_ block: () throws -> Void) throws {
        try withPinnedDatabase("transaction") { database in
            try database.transaction(block)
        }
    }

    // MARK: - Core CRUD

    func upsertEntryAsync(_ entry: ReadingEntry) {
        writeQueue.async { [weak self] in
            guard let self else { return }
            try? upsertEntries([entry])
        }
    }

    func upsertEntry(_ entry: ReadingEntry) {
        try? upsertEntries([entry])
    }

    func upsertEntries(_ entries: [ReadingEntry], trackPending: Bool = true) throws {
        guard !entries.isEmpty else { return }
        try withPinnedDatabase("upsertEntries") { database in
            try upsertEntries(entries, trackPending: trackPending, database: database)
        }
    }

    private func upsertEntries(_ entries: [ReadingEntry], trackPending: Bool, database: SQLiteDatabase) throws {
        guard !entries.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
        try database.transaction {
            try writeEntries(entries, database: database) { entry in
                if trackPending, let ckId = entry.ckRecordId {
                    try pendingStore.addPendingSync(ckRecordId: ckId, operation: "upload")
                }
            }
        }
    }

    /// The caller owns the transaction and the pending-sync connection. Keep
    /// every row and pending record on that same captured handle.
    private func writeEntries(
        _ entries: [ReadingEntry],
        database: SQLiteDatabase,
        trackPending: (ReadingEntry) throws -> Void
    ) throws {
        let chunkSize = 50 // SQLite max params is 999. We have 8 params per entry. 50 * 8 = 400.
        for chunk in entries.chunked(into: chunkSize) {
            let placeholders = String(repeating: "(?, ?, ?, ?, ?, ?, ?, ?),", count: chunk.count).dropLast()
            let sql = "INSERT OR REPLACE INTO reading_entries (book_id, last_content_id, last_opened_at, favorited_at, position_updated_at, updated_at, is_favorite, ck_record_id) VALUES " + String(placeholders) + ";"

            var params = [Any]()
            for entry in chunk {
                params.append(contentsOf: entryParams(entry))
            }
            try database.execute(query: sql, parameters: params)
            for entry in chunk {
                try trackPending(entry)
            }
        }
    }

    func deleteEntry(bookId: Int) {
        try? deleteEntries(bookIds: [bookId])
    }

    func deleteEntries(bookIds: [Int], trackPending: Bool = true) throws {
        guard !bookIds.isEmpty else { return }
        try withPinnedDatabase("deleteEntries") { database in
            try deleteEntries(bookIds: bookIds, trackPending: trackPending, database: database)
        }
    }

    /// A local removal keeps its pending delete and final order on the same
    /// captured connection, even if another store is published during the write.
    func deleteEntries(bookIds: [Int], replacingHistoryOrder order: [Int]) throws {
        try withPinnedDatabase("deleteEntries") { database in
            try database.transaction {
                try deleteEntries(bookIds: bookIds, trackPending: true, database: database)
                try replaceHistoryOrder(order, database: database)
            }
        }
    }

    private func deleteEntries(bookIds: [Int], trackPending: Bool, database: SQLiteDatabase) throws {
        guard !bookIds.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
        try database.transaction {
            for chunk in bookIds.chunked(into: 500) {
                let placeholders = String(repeating: "?,", count: chunk.count).dropLast()

                // Fetch ckRecordIds first
                var ckIds: [String] = []
                if trackPending {
                    let ckIdSql = "SELECT ck_record_id FROM reading_entries WHERE book_id IN (" + String(placeholders) + ");"
                    ckIds = try database.fetch(query: ckIdSql, parameters: chunk, mapping: { $0.string(at: 0) }).compactMap(\.self)
                }

                try database.execute(
                    query: "DELETE FROM reading_entries WHERE book_id IN (" + String(placeholders) + ");",
                    parameters: chunk
                )

                if trackPending {
                    for ckId in ckIds {
                        try pendingStore.addPendingSync(ckRecordId: ckId, operation: "delete")
                    }
                }
            }
        }
    }

    func entryParams(_ entry: ReadingEntry) -> [Any] {
        [
            entry.bookId,
            entry.lastContentId as Any? ?? NSNull(),
            entry.lastOpenedAt?.timeIntervalSince1970 as Any? ?? NSNull(),
            entry.favoritedAt?.timeIntervalSince1970 as Any? ?? NSNull(),
            entry.positionUpdatedAt?.timeIntervalSince1970 as Any? ?? NSNull(),
            entry.updatedAt.timeIntervalSince1970,
            entry.isFavorite ? 1 : 0,
            entry.ckRecordId as Any? ?? NSNull(),
        ]
    }

    /// Caller holds `dbLock`. Discards queued order snapshots taken before a book-ID migration.
    func bumpOrderMigrationEpochLocked() {
        state.withLock { $0.orderMigrationEpoch &+= 1 }
    }

    func saveHistoryOrder(_ order: [Int]) {
        do {
            try withPinnedDatabase("saveHistoryOrder") { database in
                try database.transaction {
                    try replaceHistoryOrder(order, database: database)
                }
            }
        } catch {
            Logger.history.error("HistoryDatabaseManager: saveHistoryOrder failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func saveHistoryOrderAsync(_ order: [Int]) {
        let capturedEpoch = state.withLock { $0.orderMigrationEpoch }
        writeQueue.async { [weak self] in
            guard let self else { return }
            withDatabaseLock {
                guard state.withLock({ $0.orderMigrationEpoch }) == capturedEpoch else { return }
                saveHistoryOrder(order)
            }
        }
    }

    func saveCloudKitChanges(deletedIds: [Int], upsertedEntries: [ReadingEntry], finalOrder: [Int]) throws {
        try withPinnedDatabase("saveCloudKitChanges") { database in
            try database.transaction {
                try deleteEntries(bookIds: deletedIds, trackPending: false, database: database)
                try upsertEntries(upsertedEntries, trackPending: false, database: database)
                try replaceHistoryOrder(finalOrder, database: database)
            }
        }
    }

    func saveMigrationChanges(newEntries: [ReadingEntry], finalOrder: [Int]) throws {
        try withPinnedDatabase("saveMigrationChanges") { database in
            try database.transaction {
                try upsertEntries(newEntries, trackPending: true, database: database)
                try replaceHistoryOrder(finalOrder, database: database)
            }
        }
    }

    func saveUpsertedEntries(_ entries: [ReadingEntry]) throws {
        try withPinnedDatabase("saveUpsertedEntries") { database in
            try database.transaction {
                try upsertEntries(entries, trackPending: true, database: database)
            }
        }
    }

    // MARK: - Load from Database

    func fetchEntries(byCkRecordIds ids: [String]) -> [ReadingEntry] {
        guard let _db, !ids.isEmpty else { return [] }
        var entries: [ReadingEntry] = []
        for chunk in ids.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let sql = "SELECT book_id, last_content_id, last_opened_at, favorited_at, position_updated_at, updated_at, is_favorite, ck_record_id FROM reading_entries WHERE ck_record_id IN (\(placeholders));"
            if let rows = try? _db.fetch(query: sql, parameters: chunk, mapping: ReadingEntry.init(row:)) {
                entries.append(contentsOf: rows)
            }
        }
        return entries
    }

    func loadFromDatabase() -> (entries: [ReadingEntry], historyOrder: [Int]) {
        guard let _db else { return ([], []) }

        let sql = "SELECT book_id, last_content_id, last_opened_at, favorited_at, position_updated_at, updated_at, is_favorite, ck_record_id FROM reading_entries;"
        let entries = (try? _db.fetch(query: sql, mapping: ReadingEntry.init(row:))) ?? []

        let order = (try? _db.fetch(query: "SELECT book_id FROM history_order ORDER BY position;") { row -> Int in
            row.int(at: 0)
        }) ?? []

        return (entries, order)
    }

    // MARK: - Migration: UserDefaults → SQLite

    func migrateFromUserDefaultsIfNeeded() {
        withDatabaseLock { migrateFromUserDefaultsLocked() }
    }

    private func migrateFromUserDefaultsLocked() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: migrationFlag), let database = _db else { return }

        do {
            // A missing key has nothing to migrate. Existing malformed values
            // must stop the migration before any of the original data is lost.
            let stored: StoredReadingEntries? = try legacyMigrationValue(forKey: legacyStorageKey, defaults: defaults)
            let uploads: [String]? = try legacyMigrationValue(forKey: legacyPendingUploadsKey, defaults: defaults)
            let deletes: [String]? = try legacyMigrationValue(forKey: legacyPendingDeletesKey, defaults: defaults)
            let pendingStore = SyncPendingStore(database: database)

            // Pin all writes and pending-sync work to this exact connection.
            // A failure in any phase, including COMMIT, keeps every source key
            // and leaves the migration flag unset for a later retry.
            try database.transaction(commitGuard: { commit in
                // SQLite owns its serialization lock before taking State, the
                // same order as disconnect. Keep the handle check and COMMIT
                // together so a replacement cannot publish between them. The
                // original commitGuard API also refuses nested SAVEPOINTs.
                try self.state.withLock { state in
                    guard state.db === database else {
                        throw SQLiteError.executionFailed("History database changed during legacy migration.")
                    }
                    try commit()
                }
            }) {
                // Decoding can outlive a retired connection. Refuse it before
                // writing; the commit guard covers replacement during writes.
                guard self.state.withLock({ $0.db === database }) else {
                    throw SQLiteError.executionFailed("History database changed before legacy migration.")
                }
                if let stored {
                    try writeEntries(stored.entries, database: database) { entry in
                        if let ckId = entry.ckRecordId {
                            try pendingStore.addPendingSync(ckRecordId: ckId, operation: "upload")
                        }
                    }
                    for (position, bookId) in stored.historyOrder.enumerated() {
                        try database.execute(
                            query: "INSERT OR REPLACE INTO history_order (position, book_id) VALUES (?, ?);",
                            parameters: [position, bookId]
                        )
                    }
                }
                try migratePendingSyncList(uploads ?? [], operation: "upload", database: database)
                try migratePendingSyncList(deletes ?? [], operation: "delete", database: database)
            }

            defaults.set(true, forKey: migrationFlag)
            defaults.removeObject(forKey: legacyStorageKey)
            defaults.removeObject(forKey: legacyPendingUploadsKey)
            defaults.removeObject(forKey: legacyPendingDeletesKey)
            Logger.history.debug("HistoryDatabaseManager: Successfully migrated from UserDefaults to SQLite")
        } catch {
            Logger.history.error("HistoryDatabaseManager: Migration failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func legacyMigrationValue<Value: Decodable>(forKey key: String, defaults: UserDefaults) throws -> Value? {
        guard let value = defaults.object(forKey: key) else { return nil }
        guard let data = value as? Data else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Legacy migration value \(key) is not JSON data"))
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private func migratePendingSyncList(_ list: [String], operation: String, database: SQLiteDatabase) throws {
        guard !list.isEmpty else { return }
        let now = Int64(Date().timeIntervalSince1970)
        for chunk in list.chunked(into: 300) {
            let placeholders = String(repeating: "(?, '\(operation)', ?),", count: chunk.count).dropLast()
            var params = [Any]()
            for ckId in chunk {
                params.append(contentsOf: [ckId, now])
            }
            try database.execute(
                query: "INSERT OR REPLACE INTO sync_pending (ck_record_id, operation, queued_at) VALUES " + String(placeholders) + ";",
                parameters: params
            )
        }
    }
}

/// Legacy struct — used only for migration from UserDefaults
struct StoredReadingEntries: Codable {
    let historyOrder: [Int]
    let entries: [ReadingEntry]
}

extension ReadingEntry {
    init(row: SQLiteRow) {
        self.init(
            bookId: row.int(at: 0),
            lastContentId: row.isNull(at: 1) ? nil : row.int(at: 1),
            lastOpenedAt: row.isNull(at: 2) ? nil : Date(timeIntervalSince1970: row.double(at: 2)),
            favoritedAt: row.isNull(at: 3) ? nil : Date(timeIntervalSince1970: row.double(at: 3)),
            positionUpdatedAt: row.isNull(at: 4) ? nil : Date(timeIntervalSince1970: row.double(at: 4)),
            updatedAt: Date(timeIntervalSince1970: row.double(at: 5)),
            isFavorite: row.int(at: 6) != 0,
            ckRecordId: row.string(at: 7)
        )
    }
}
