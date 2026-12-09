//
//  BookUpdateMgr+SQLite.swift
//  Maktabah
//
//  Created by MacBook on 06/02/26.
//

import Foundation
import OSLog
import SQLite3

extension BookUpdateManager {
    func openDatabase(path: String, enableWAL: Bool = true) throws -> OpaquePointer {
        try MaktabahBookUpdateSafety.requireExistingWritableFile(path)
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX | SQLITE_OPEN_URI
        if sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK, let validDb = db {
            sqlite3_busy_timeout(validDb, 30000)
            if enableWAL {
                _ = sqlite3_exec(validDb, "PRAGMA journal_mode=WAL;", nil, nil, nil)
                _ = sqlite3_exec(validDb, "PRAGMA synchronous=NORMAL;", nil, nil, nil)
            }
            return validDb
        } else {
            let error = sqliteError(db, message: "Unable to open the existing book update database.")
            if let db { sqlite3_close_v2(db) }
            throw error
        }
    }

    func withMainDatabase<T>(_ work: (OpaquePointer) throws -> T) throws -> T {
        guard let mainPath = AppConfig.mainDatabasePath else {
            throw NSError(
                domain: "BookUpdate",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Base path main.sqlite tidak tersedia."]
            )
        }
        let db = try openDatabase(path: mainPath)
        defer { db.truncateAndClose() }
        return try work(db)
    }

    func withSpecialDatabase<T>(_ work: (OpaquePointer) throws -> T) throws -> T {
        guard let specialPath = AppConfig.specialDatabasePath else {
            throw NSError(
                domain: "BookUpdate",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Base path special.sqlite tidak tersedia."]
            )
        }
        let db = try openDatabase(path: specialPath)
        defer { db.truncateAndClose() }
        return try work(db)
    }

    func executeStatement(
        in db: OpaquePointer,
        sql: String,
        bind: (OpaquePointer) throws -> Void
    ) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw sqliteError(db, message: "Unable to prepare book update SQL.")
        }
        defer { sqlite3_finalize(stmt) }
        try bind(stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw sqliteError(db, message: "Unable to apply book update SQL.")
        }
    }

    func exec(_ db: OpaquePointer, _ sql: String) throws {
        if sqlite3_exec(db, sql, nil, nil, nil) != SQLITE_OK {
            throw sqliteError(db, message: "Book update SQL failed.")
        }
    }

    func withTransaction(
        _ db: OpaquePointer,
        _ work: () throws -> Void
    ) throws {
        try ArchiveDatabaseTools.withTransaction(db: db, work)
    }

    func bindColumnValue(
        from selectStmt: OpaquePointer,
        to insertStmt: OpaquePointer,
        columnIndex: Int32
    ) throws {
        // Keep the original SQLite storage class and bytes, including NUL text and empty blobs.
        let result = sqlite3_bind_value(
            insertStmt,
            columnIndex + 1,
            sqlite3_column_value(selectStmt, columnIndex)
        )
        guard result == SQLITE_OK else {
            throw sqliteError(sqlite3_db_handle(insertStmt), message: "Unable to bind book conversion value.")
        }
    }

    func sqliteError(_ db: OpaquePointer?, message: String) -> NSError {
        let detail =
            db.flatMap { String(cString: sqlite3_errmsg($0)) }
                ?? "Unknown error"
        return NSError(
            domain: "BookUpdate",
            code: db.map { Int(sqlite3_extended_errcode($0)) } ?? Int(SQLITE_ERROR),
            userInfo: [NSLocalizedDescriptionKey: "\(message) (\(detail))"]
        )
    }

    func columnText(_ stmt: OpaquePointer?, index: Int32) -> String {
        stmt?.columnString(index) ?? ""
    }

    func resolveVersionColumn(in db: OpaquePointer) -> String? {
        if let cached = cachedVersionColumn.withLock({ $0 }) {
            Logger.library.debug("📦 [Version] Using cached version column: \(cached, privacy: .public)")
            return cached
        }

        let columns = fetchPragmaColumns(in: db, table: "0bok")
        Logger.library.debug("📋 [Version] Available columns: \(columns, privacy: .public)")

        let lowered = columns.map { $0.lowercased() }
        if let index = lowered.firstIndex(where: { versionColumnCandidates.contains($0) }) {
            let matched = columns[index]
            cachedVersionColumn.withLock { $0 = matched }
            Logger.library.debug("✅ [Version] Resolved version column: \(matched, privacy: .public)")
            return matched
        }

        Logger.library.debug("❌ [Version] No version column found among candidates: \(self.versionColumnCandidates, privacy: .public)")
        return nil
    }

    private func fetchPragmaColumns(in db: OpaquePointer, table: String) -> [String] {
        let sql = "PRAGMA table_info('\(table)');"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            Logger.library.error("⚠️ [Version] Failed to prepare PRAGMA statement")
            return []
        }
        defer { sqlite3_finalize(stmt) }

        var columns: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let col = stmt?.columnString(1) {
                columns.append(col)
            }
        }
        return columns
    }
}
