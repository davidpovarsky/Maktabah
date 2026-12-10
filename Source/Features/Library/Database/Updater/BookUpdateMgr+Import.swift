//
//  BookUpdateMgr+Import.swift
//  Maktabah
//
//  Created by MacBook on 06/02/26.
//

import Foundation
import OSLog
import SQLite3

extension BookUpdateManager {
    func importOfflineUpdate(
        from url: URL,
        providedMetadata: BookMetadata? = nil,
        authorRow: [String: any Sendable]? = nil
    ) async throws -> BookUpdateResult {
        let safetyContext = try await MaktabahBookUpdateSafety.preflight()
        guard let metadata = try providedMetadata ?? readBookMetadata(from: url, fallbackBookId: 0) else {
            throw NSError(
                domain: "BookUpdate",
                code: -6,
                userInfo: [
                    NSLocalizedDescriptionKey: "Metadata kitab (tabel main_update) tidak ditemukan di file sqlite tersebut.",
                ]
            )
        }

        try MaktabahBookUpdateSafety.validateBookIdentity(expected: metadata.bkid, actual: metadata.bkid, archive: metadata.archive)
        try preCreateArchiveTables(archiveId: metadata.archive, bookId: metadata.bkid)

        let workingDirectory = try makeWorkingDirectory()
        let downloadedBookURL = workingDirectory.appendingPathComponent(
            "book_\(metadata.bkid)_\(UUID().uuidString).sqlite"
        )
        try FileManager.default.copyItem(at: url, to: downloadedBookURL)

        let ftsSourceURL = try prepareFtsSourceAndRename(
            downloadedBookURL: downloadedBookURL,
            bookId: metadata.bkid,
            workingDirectory: workingDirectory
        )

        let entry = BookIndexEntry(
            bkid: metadata.bkid,
            bk: metadata.bk,
            category: metadata.cat ?? 0,
            versionName: Int64(metadata.bVer ?? 0),
            downloadURL: "",
            fileSize: 0
        )

        importAuthorRowIfNeeded(authorRow)

        let stagedUpdate = StagedBookUpdate(
            entry: entry,
            metadata: metadata,
            downloadedBookURL: downloadedBookURL,
            ftsSourceURL: ftsSourceURL,
            authorContext: nil,
            workingDirectory: workingDirectory,
            safetyContext: safetyContext
        )

        return try await applyStagedBookUpdate(stagedUpdate, isOfflineImport: true)
    }

    private func importAuthorRowIfNeeded(_ authorRow: [String: Any]?) {
        guard let authorRow, let specialPath = AppConfig.specialDatabasePath else { return }
        do {
            let specialDb = try openDatabase(path: specialPath)
            defer { sqlite3_close_v2(specialDb) }
            try insertAuthorRow(authorRow, into: specialDb)
        } catch {
            DispatchQueue.main.async {
                ReusableFunc.showAlert(
                    title: "Error",
                    message: "[Offline Import] Failed to insert author row: \(error)"
                )
            }
        }
    }

    func preCreateArchiveTables(archiveId: Int, bookId: Int) throws {
        try MaktabahBookUpdateSafety.requireArchive(archiveId)
        guard let targetPath = AppConfig.archiveDatabasePath(archiveId: archiveId) else {
            throw MaktabahBookUpdateSafety.Failure.invalidArchive
        }

        let db = try openDatabase(path: targetPath, enableWAL: false)
        defer {
            sqlite3_close_v2(db)
        }

        Logger.library.debug("[Import] Pre-creating tables in archive \(archiveId)...")

        let contentSchema = "(nass BLOB, part INTEGER, id INTEGER, page INTEGER)"
        let tocSchema = "(tit TEXT, lvl INTEGER, sub INTEGER, id INTEGER)"
        try exec(db, "CREATE TABLE IF NOT EXISTS \"b\(bookId)\" \(contentSchema);")
        try exec(db, "CREATE TABLE IF NOT EXISTS \"t\(bookId)\" \(tocSchema);")
    }

    #if DEBUG
    func listAllTables(at url: URL) -> [String] {
        guard let db = try? openDatabase(path: url.path) else { return [] }
        defer { sqlite3_close_v2(db) }
        return db.listTableNames(whereCondition: "type IN ('table', 'view')")
    }
    #endif

    func applyStagedBookUpdate(
        _ stagedUpdate: StagedBookUpdate,
        knownExists: Bool? = nil,
        isOfflineImport: Bool = false
    ) async throws -> BookUpdateResult {
        let safetyContext = try await MaktabahBookUpdateSafety.preflight()
        guard stagedUpdate.safetyContext == safetyContext else {
            throw MaktabahBookUpdateSafety.Failure.changedLibrary
        }
        try MaktabahBookUpdateSafety.validateBookIdentity(expected: stagedUpdate.entry.bkid, actual: stagedUpdate.metadata.bkid, archive: stagedUpdate.metadata.archive)
        if !isOfflineImport, stagedUpdate.metadata.bVer.map(Int64.init) != stagedUpdate.entry.versionName {
            throw MaktabahBookUpdateSafety.Failure.incompatibleSchema
        }
        try MaktabahBookUpdateSafety.requireArchive(stagedUpdate.metadata.archive)
        return try await MaktabahBookUpdateSafety.$operationContext.withValue(safetyContext) {
        defer {
            FileManager.default.removeDatabaseAndSidecars(at: stagedUpdate.ftsSourceURL)
            FileManager.default.removeDatabaseAndSidecars(at: stagedUpdate.downloadedBookURL)
        }

        let exists = try knownExists ?? bookExists(id: stagedUpdate.metadata.bkid)

        if !isOfflineImport, try shouldSkipOnlineUpdate(stagedUpdate: stagedUpdate, exists: exists) {
            return BookUpdateResult(
                bookId: stagedUpdate.metadata.bkid,
                catId: stagedUpdate.entry.category,
                action: .skipped
            )
        }

        if let authorContext = stagedUpdate.authorContext {
            try await ensureAuthor(
                authId: authorContext.authId,
                downloadURL: authorContext.downloadURL,
                workingDirectory: stagedUpdate.workingDirectory,
                newVersion: authorContext.versionName
            )
        }

        try await MaktabahBookUpdateSafety.revalidate(safetyContext)

        try convertBookDatabase(at: stagedUpdate.downloadedBookURL, bookId: stagedUpdate.metadata.bkid)
        try await BookArchiveSingleFlight.shared.run(
            archiveId: stagedUpdate.metadata.archive,
            bookId: stagedUpdate.metadata.bkid
        ) { [weak self] in
            guard let self else { return }
            try await MaktabahBookUpdateSafety.revalidate(safetyContext)
            try replaceArchiveDatabase(
                with: stagedUpdate.downloadedBookURL,
                archiveId: stagedUpdate.metadata.archive,
                bookId: stagedUpdate.metadata.bkid,
                ftsSourceURL: stagedUpdate.ftsSourceURL
            )
        }

        try await MaktabahBookUpdateSafety.revalidate(safetyContext)
        try saveBookMetadata(stagedUpdate.metadata, exists: exists, isOfflineImport: isOfflineImport)

        // Hapus cache per-kitab di folder Books jika ada, agar pembaca beralih ke arsip yang diperbarui
        BookDownloadManager.shared.removeCachedBook(bookId: stagedUpdate.metadata.bkid)
        BookPageCache.shared.remove(bookId: stagedUpdate.metadata.bkid)
        BookConnection.invalidateTOC(for: stagedUpdate.metadata.bkid)
        BookConnection.totalPartsCache.removeObject(forKey: NSString(string: String(stagedUpdate.metadata.bkid)))

        return BookUpdateResult(
            bookId: stagedUpdate.metadata.bkid,
            catId: stagedUpdate.entry.category,
            action: exists ? .updated : .inserted
        )
        }
    }

    private func shouldSkipOnlineUpdate(stagedUpdate: StagedBookUpdate, exists: Bool) throws -> Bool {
        let needsUpdate = try bookNeedsUpdate(
            id: stagedUpdate.metadata.bkid,
            newVersion: stagedUpdate.entry.versionName
        )
        return exists && !needsUpdate
    }

    private func saveBookMetadata(_ metadata: BookMetadata, exists: Bool, isOfflineImport: Bool) throws {
        if !exists {
            try insertBookMetadata(metadata)
        } else if isOfflineImport {
            try updateBookMetadata(metadata)
        } else {
            try updateBookVersion(metadata)
        }
    }

    func changeBookId(oldId: Int, newId: Int) throws {
        try MaktabahBookUpdateSafety.requireCurrent()
        LibraryDataManager.shared.closeAllArchiveConnections()
        guard let mainPath = AppConfig.mainDatabasePath else { return }

        let db = try openDatabase(path: mainPath)
        defer { db.truncateAndClose() }

        let archiveId = fetchArchiveId(for: oldId, db: db)
        let archivePath = AppConfig.archiveDatabasePath(archiveId: archiveId)
        let ftsPath = AppConfig.archiveFtsDatabasePath(archiveId: archiveId)

        if let archivePath {
            try renameArchiveTables(archivePath: archivePath, oldId: oldId, newId: newId)
        }

        if let ftsPath {
            try renameFtsTables(ftsPath: ftsPath, archivePath: archivePath, oldId: oldId, newId: newId)
        }

        try updateMainDatabaseBookId(db: db, archivePath: archivePath, ftsPath: ftsPath, oldId: oldId, newId: newId)
    }

    private func fetchArchiveId(for bookId: Int, db: OpaquePointer?) -> Int {
        var archiveId = 20
        let selectSql = "SELECT `Archive` FROM `0bok` WHERE `bkid` = ? LIMIT 1;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, selectSql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_int64(stmt, 1, Int64(bookId))
            if sqlite3_step(stmt) == SQLITE_ROW {
                archiveId = Int(sqlite3_column_int64(stmt, 0))
            }
        }
        sqlite3_finalize(stmt)
        return archiveId
    }

    private func renameArchiveTables(archivePath: String, oldId: Int, newId: Int) throws {
        let archiveDb = try openDatabase(path: archivePath, enableWAL: false)
        defer {
            sqlite3_close_v2(archiveDb)
        }

        _ = sqlite3_exec(archiveDb, "DROP TABLE IF EXISTS \"b\(newId)\";", nil, nil, nil)
        _ = sqlite3_exec(archiveDb, "DROP INDEX IF EXISTS \"b\(newId)\";", nil, nil, nil)
        _ = sqlite3_exec(archiveDb, "DROP TABLE IF EXISTS \"t\(newId)\";", nil, nil, nil)
        _ = sqlite3_exec(archiveDb, "DROP INDEX IF EXISTS \"t\(newId)\";", nil, nil, nil)

        let sqlB = "ALTER TABLE \"b\(oldId)\" RENAME TO \"b\(newId)\";"
        guard sqlite3_exec(archiveDb, sqlB, nil, nil, nil) == SQLITE_OK else {
            throw NSError(
                domain: "BookUpdate", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Gagal rename tabel b\(oldId) di archive."]
            )
        }

        let sqlT = "ALTER TABLE \"t\(oldId)\" RENAME TO \"t\(newId)\";"
        if sqlite3_exec(archiveDb, sqlT, nil, nil, nil) != SQLITE_OK {
            _ = sqlite3_exec(archiveDb, "ALTER TABLE \"b\(newId)\" RENAME TO \"b\(oldId)\";", nil, nil, nil)
            throw NSError(
                domain: "BookUpdate", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Gagal rename tabel t\(oldId) di archive."]
            )
        }
    }

    private func renameFtsTables(ftsPath: String, archivePath: String?, oldId: Int, newId: Int) throws {
        let ftsDb = try openDatabase(path: ftsPath, enableWAL: false)
        defer {
            sqlite3_close_v2(ftsDb)
        }

        let hasUnified = ArchiveDatabaseTools.hasUnifiedFTS(db: ftsDb, schemaName: "main")
        if hasUnified {
            _ = sqlite3_exec(ftsDb, "DELETE FROM archive_fts WHERE rowid IN (SELECT rowid FROM archive_index WHERE book_id = \(oldId));", nil, nil, nil)
            _ = sqlite3_exec(ftsDb, "DELETE FROM archive_index WHERE book_id = \(oldId);", nil, nil, nil)

            if let archivePath {
                let archiveDb = try openDatabase(path: archivePath, enableWAL: false)
                defer {
                    sqlite3_close_v2(archiveDb)
                }
                try archiveDb.safeAttachDatabase(path: ftsPath, schema: "fts_db")
                defer { _ = sqlite3_exec(archiveDb, "DETACH DATABASE fts_db;", nil, nil, nil) }

                try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                    db: archiveDb,
                    ftsSchema: "fts_db",
                    sourceSchema: "main",
                    sourceTable: "b\(newId)",
                    bookId: newId,
                    isNassCompressed: true
                )
            }
        } else {
            _ = sqlite3_exec(ftsDb, "DROP TABLE IF EXISTS \"b\(newId)_fts\";", nil, nil, nil)

            let sqlFTS = "ALTER TABLE \"b\(oldId)_fts\" RENAME TO \"b\(newId)_fts\";"
            if sqlite3_exec(ftsDb, sqlFTS, nil, nil, nil) != SQLITE_OK {
                rollbackBookIdRenames(archivePath: archivePath, ftsPath: nil, oldId: oldId, newId: newId)
                throw NSError(
                    domain: "BookUpdate", code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Gagal rename tabel FTS b\(oldId)_fts."]
                )
            }
        }
    }

    private func updateMainDatabaseBookId(
        db: OpaquePointer?,
        archivePath: String?,
        ftsPath: String?,
        oldId: Int,
        newId: Int
    ) throws {
        let deleteSql = "DELETE FROM `0bok` WHERE `bkid` = ?;"
        var deleteStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, deleteSql, -1, &deleteStmt, nil) == SQLITE_OK {
            sqlite3_bind_int64(deleteStmt, 1, Int64(newId))
            sqlite3_step(deleteStmt)
        }
        sqlite3_finalize(deleteStmt)

        let updateSql = "UPDATE `0bok` SET `bkid` = ? WHERE `bkid` = ?;"
        var updateStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, updateSql, -1, &updateStmt, nil) == SQLITE_OK else {
            rollbackBookIdRenames(archivePath: archivePath, ftsPath: ftsPath, oldId: oldId, newId: newId)
            throw NSError(
                domain: "BookUpdate", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Gagal prepare update bkid di main database."]
            )
        }
        defer { sqlite3_finalize(updateStmt) }

        sqlite3_bind_int64(updateStmt, 1, Int64(newId))
        sqlite3_bind_int64(updateStmt, 2, Int64(oldId))

        guard sqlite3_step(updateStmt) == SQLITE_DONE else {
            rollbackBookIdRenames(archivePath: archivePath, ftsPath: ftsPath, oldId: oldId, newId: newId)
            throw NSError(
                domain: "BookUpdate", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Gagal update bkid di main database."]
            )
        }
    }

    private func rollbackBookIdRenames(
        archivePath: String?,
        ftsPath: String?,
        oldId: Int,
        newId: Int
    ) {
        if let archivePath, let archiveDb = try? openDatabase(path: archivePath, enableWAL: false) {
            defer {
                sqlite3_close_v2(archiveDb)
            }
            _ = sqlite3_exec(archiveDb,
                             "ALTER TABLE \"b\(newId)\" RENAME TO \"b\(oldId)\";", nil, nil, nil)
            _ = sqlite3_exec(archiveDb,
                             "ALTER TABLE \"t\(newId)\" RENAME TO \"t\(oldId)\";", nil, nil, nil)
        }
        if let ftsPath, let ftsDb = try? openDatabase(path: ftsPath, enableWAL: false) {
            defer {
                sqlite3_close_v2(ftsDb)
            }
            let hasUnified = ArchiveDatabaseTools.hasUnifiedFTS(db: ftsDb, schemaName: "main")
            if hasUnified {
                _ = sqlite3_exec(ftsDb, "DELETE FROM archive_fts WHERE rowid IN (SELECT rowid FROM archive_index WHERE book_id = \(newId));", nil, nil, nil)
                _ = sqlite3_exec(ftsDb, "DELETE FROM archive_index WHERE book_id = \(newId);", nil, nil, nil)
                if let archivePath, let archiveDb = try? openDatabase(path: archivePath, enableWAL: false) {
                    try? archiveDb.safeAttachDatabase(path: ftsPath, schema: "fts_db")
                    try? ArchiveDatabaseTools.appendBookToUnifiedFTS(
                        db: archiveDb,
                        ftsSchema: "fts_db",
                        sourceSchema: "main",
                        sourceTable: "b\(oldId)",
                        bookId: oldId,
                        isNassCompressed: true
                    )
                    _ = sqlite3_exec(archiveDb, "DETACH DATABASE fts_db;", nil, nil, nil)
                    sqlite3_close_v2(archiveDb)
                }
            } else {
                _ = sqlite3_exec(ftsDb,
                                 "ALTER TABLE \"b\(newId)_fts\" RENAME TO \"b\(oldId)_fts\";", nil, nil, nil)
            }
        }
    }

    func convertBookDatabase(at url: URL, bookId: Int) throws {
        let db = try openDatabase(path: url.path)
        defer { sqlite3_close_v2(db) }

        let tableName = "b\(bookId)"
        let tempTable = "\(tableName)_zstd"
        let columns = try ArchiveDatabaseTools.loadTableColumns(tableName: tableName, db: db)

        if columns.isEmpty {
            throw sqliteError(db, message: "Tabel \(tableName) tidak ditemukan di file sumber.")
        }

        try ArchiveDatabaseTools.withTransaction(db: db) {
            try exec(db, "DROP TABLE IF EXISTS \(tempTable);")
            let createSQL = ArchiveDatabaseTools.makeCreateTableSQL(tableName: tempTable, columns: columns)
            try exec(db, createSQL)

            try copyRowsCompressingNass(db: db, sourceTable: tableName, targetTable: tempTable, columns: columns)

            try exec(db, "DROP TABLE \(tableName);")
            try exec(db, "ALTER TABLE \(tempTable) RENAME TO \(tableName);")
        }
    }

    private func copyRowsCompressingNass(
        db: OpaquePointer,
        sourceTable: String,
        targetTable: String,
        columns: [ArchiveDatabaseTools.TableColumnInfo]
    ) throws {
        let columnNames = columns.map(\.name)
        let selectSQL = "SELECT \(columnNames.joined(separator: ", ")) FROM \(sourceTable);"
        let insertSQL = "INSERT INTO \(targetTable) (\(columnNames.joined(separator: ", "))) VALUES (\(String(repeating: "?, ", count: columnNames.count).dropLast(2)));"

        var selectStmt: OpaquePointer?
        var insertStmt: OpaquePointer?

        guard sqlite3_prepare_v2(db, selectSQL, -1, &selectStmt, nil) == SQLITE_OK else {
            throw sqliteError(db, message: "Gagal prepare SELECT konversi.")
        }
        defer { sqlite3_finalize(selectStmt) }

        guard sqlite3_prepare_v2(db, insertSQL, -1, &insertStmt, nil) == SQLITE_OK else {
            throw sqliteError(db, message: "Gagal prepare INSERT konversi.")
        }
        defer { sqlite3_finalize(insertStmt) }

        var selectResult = sqlite3_step(selectStmt)
        while selectResult == SQLITE_ROW {
            sqlite3_reset(insertStmt)
            for (index, column) in columns.enumerated() {
                let colIndex = Int32(index)
                if column.name.lowercased() == "nass" {
                    try bindCompressedNass(from: selectStmt, to: insertStmt, colIndex: colIndex)
                } else if let selectStmt, let insertStmt {
                    try bindColumnValue(from: selectStmt, to: insertStmt, columnIndex: colIndex)
                }
            }

            if sqlite3_step(insertStmt) != SQLITE_DONE {
                throw sqliteError(db, message: "Gagal insert konversi.")
            }
            selectResult = sqlite3_step(selectStmt)
        }
        guard selectResult == SQLITE_DONE else {
            throw sqliteError(db, message: "Unable to read all rows for book conversion.")
        }
    }

    private func bindCompressedNass(from selectStmt: OpaquePointer?, to insertStmt: OpaquePointer?, colIndex: Int32) throws {
        guard let selectStmt, let insertStmt else {
            throw NSError(domain: "BookUpdate", code: Int(SQLITE_MISUSE),
                          userInfo: [NSLocalizedDescriptionKey: "Missing statement for book text conversion."])
        }

        let result: Int32
        if sqlite3_column_type(selectStmt, colIndex) == SQLITE_NULL {
            result = sqlite3_bind_null(insertStmt, colIndex + 1)
        } else {
            guard let text = selectStmt.columnString(colIndex) else {
                throw NSError(domain: "BookUpdate", code: Int(SQLITE_MISMATCH),
                              userInfo: [NSLocalizedDescriptionKey: "Unable to decode book text for conversion."])
            }
            guard let compressed = ZstdDecompressor.compressData(text) else {
                throw NSError(domain: "BookUpdate", code: Int(SQLITE_ERROR),
                              userInfo: [NSLocalizedDescriptionKey: "Unable to compress book text for conversion."])
            }
            guard let count = Int32(exactly: compressed.count) else {
                throw NSError(domain: "BookUpdate", code: Int(SQLITE_TOOBIG),
                              userInfo: [NSLocalizedDescriptionKey: "Compressed book text exceeds the SQLite binding size."])
            }
            if compressed.isEmpty {
                result = sqlite3_bind_zeroblob(insertStmt, colIndex + 1, 0)
            } else {
                result = compressed.withUnsafeBytes { bytes in
                    sqlite3_bind_blob(insertStmt, colIndex + 1, bytes.baseAddress, count, sqliteTransient)
                }
            }
        }
        guard result == SQLITE_OK else {
            throw sqliteError(sqlite3_db_handle(insertStmt), message: "Unable to bind compressed book text.")
        }
    }

    func renameTablesIfNeeded(at url: URL, to targetId: Int) throws {
        let db = try openDatabase(path: url.path)
        defer { sqlite3_close_v2(db) }

        let targetBTable = "b\(targetId)"
        let targetTTable = "t\(targetId)"

        let sql = "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE '%_fts%' AND name NOT LIKE '%_zstd%';"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }

        var bCandidates: [String] = []
        var tCandidates: [String] = []

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let tableName = stmt.columnString(0) else { continue }
            if tableName.hasPrefix("b") {
                bCandidates.append(tableName)
            } else if tableName.hasPrefix("t") {
                tCandidates.append(tableName)
            }
        }

        let existingB = bCandidates.first(where: { $0.dropFirst().allSatisfy(\.isNumber) && !$0.dropFirst().isEmpty })
            ?? bCandidates.first(where: { $0 == "b" }) ?? bCandidates.first

        let existingT = tCandidates.first(where: { $0.dropFirst().allSatisfy(\.isNumber) && !$0.dropFirst().isEmpty })
            ?? tCandidates.first(where: { $0 == "t" }) ?? tCandidates.first

        if let existingB, existingB != targetBTable {
            try exec(db, "ALTER TABLE \"\(existingB)\" RENAME TO \"\(targetBTable)\";")
        }

        if let existingT, existingT != targetTTable {
            try exec(db, "ALTER TABLE \"\(existingT)\" RENAME TO \"\(targetTTable)\";")
        }
    }

    func replaceArchiveDatabase(
        with sourceURL: URL,
        archiveId: Int,
        bookId: Int,
        ftsSourceURL: URL
    ) throws {
        guard let targetPath = AppConfig.archiveDatabasePath(archiveId: archiveId),
              let ftsDBPath = AppConfig.archiveFtsDatabasePath(archiveId: archiveId)
        else { throw MaktabahBookUpdateSafety.Failure.invalidArchive }

        try MaktabahBookUpdateSafety.requireArchive(archiveId)
        for source in [sourceURL, ftsSourceURL] {
            let sourceDB = try MaktabahBookUpdateSafety.openReadOnly(path: source.path)
            sqlite3_close_v2(sourceDB)
        }

        LibraryDataManager.shared.closeArchiveConnection(archiveId: archiveId)

        var dbPtr: OpaquePointer? = try openDatabase(path: targetPath)
        guard let db = dbPtr else { return }
        defer {
            if let db = dbPtr {
                try? checkpoint(db: db)
            }
        }

        try db.safeAttachDatabase(path: MaktabahBookUpdateSafety.existingDatabaseURI(path: sourceURL.path, readOnly: true), schema: "source_db")
        try db.safeAttachDatabase(path: MaktabahBookUpdateSafety.existingDatabaseURI(path: ftsSourceURL.path, readOnly: true), schema: "fts_source_db")
        try db.safeAttachDatabase(path: MaktabahBookUpdateSafety.existingDatabaseURI(path: ftsDBPath), schema: "fts_db")

        let tableName = "b\(bookId)"
        let tocTable = "t\(bookId)"

        // 1. Copy tabel data dan TOC ke main dalam transaksi atomik
        try ArchiveDatabaseTools.withTransaction(db: db) {
            try ArchiveDatabaseTools.copyTable(db: db, sourceSchema: "source_db", tableName: tableName)
            try ArchiveDatabaseTools.copyTable(db: db, sourceSchema: "source_db", tableName: tocTable)
        }

        // 2. Build FTS terpisah di luar transaksi main
        try appendOrBuildFTS(db: db, tableName: tableName, bookId: bookId)

        dbPtr = nil
        try checkpoint(db: db)

        IntegrationCache.shared.markIntegrated(bookId: bookId, archiveId: archiveId)
        DatabaseManager.shared.invalidateArchiveCache(archiveId: archiveId)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .bookIntegrated, object: bookId)
        }
    }

    private func appendOrBuildFTS(db: OpaquePointer, tableName: String, bookId: Int) throws {
        let ftsTable = "\(tableName)_fts"
        let hasUnified = ArchiveDatabaseTools.hasUnifiedFTS(db: db)
        let hasLegacyFts = ArchiveDatabaseTools.tableExists(db: db, schemaName: "fts_db", tableName: ftsTable)

        if hasUnified || !hasLegacyFts {
            try ArchiveDatabaseTools.appendBookToUnifiedFTS(
                db: db,
                ftsSchema: "fts_db",
                sourceSchema: "fts_source_db",
                sourceTable: tableName,
                bookId: bookId,
                isNassCompressed: false
            )
        } else {
            try ArchiveDatabaseTools.buildFTS(
                db: db,
                ftsSchema: "fts_db",
                ftsTable: ftsTable,
                sourceSchema: "fts_source_db",
                sourceTable: tableName
            )
        }
    }

    private func checkpoint(db: OpaquePointer) throws {
        try MaktabahBookUpdateSafety.checkpointAndClose(db)
    }
}
