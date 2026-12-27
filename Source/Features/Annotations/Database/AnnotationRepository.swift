//
//  AnnotationRepository.swift
//  Maktabah
//

import Foundation
import OSLog
import SQLite3
import Synchronization

struct AnnotationMigrationRollback: Sendable {
    struct PreviousAnnotationState: Sendable {
        let id: Int64
        let bkId: Int
        let lastModified: Int64?
    }

    let oldId: Int
    let newId: Int
    let previousStates: [PreviousAnnotationState]
    let migratedAnnotations: [Annotation]

    var didMutate: Bool {
        !previousStates.isEmpty
    }
}

final class AnnotationRepository: SyncPendingManaging, Sendable {
    // MARK: - Table & Column Names

    let annotationsTable = "annotations"
    let colAnnId = "id"
    let colAnnBkId = "bkId"
    let colAnnContentId = "contentId"
    let colAnnStart = "startIndex"
    let colAnnStartDiac = "startIndexDiac"
    let colAnnLength = "length"
    let colAnnLengthDiac = "lengthDiac"
    let colAnnColor = "color"
    let colAnnType = "type"
    let colAnnNote = "note"
    let colAnnCreatedAt = "createdAt"
    let colAnnContext = "context"
    let colAnnPage = "page"
    let colAnnPart = "part"
    let colAnnCkRecordId = "ckRecordId"
    let colAnnLastModified = "lastModified"
    let colAnnBackendLocator = "backendLocator"

    let tagsTable = "tags"
    let colTagId = "id"
    let colTagName = "name"
    let colTagNormalizedName = "normalizedName"

    let annotationTagsTable = "annotation_tags"
    let colAnnotationTagAnnotationId = "annotationId"
    let colAnnotationTagTagId = "tagId"

    // MARK: - Singleton & Database

    static let shared = AnnotationRepository(onOpenError: defaultOpenErrorHandler)

    private struct State: Sendable {
        var db: SQLiteDatabase?
        var syncPendingStore: SyncPendingStore?
        var dbURL: URL?
        var localEditorLifetime = AnnotationLocalEditorLifetime()
    }

    private let state = Mutex(State())
    private let onOpenError: (@Sendable (Error) -> Void)?
    /// The guard on the user's data folder. Only a test that keeps its notes in
    /// its own folder passes another one, with that folder's own guard.
    private let connectionLifetime: @Sendable (URL) throws -> (any Sendable)?

    var _db: SQLiteDatabase? {
        state.withLock { $0.db }
    }

    var db: SQLiteDatabase? {
        _db
    }

    var syncPendingStore: SyncPendingStore? {
        state.withLock { $0.syncPendingStore }
    }

    var dbURL: URL? {
        state.withLock { $0.dbURL }
    }

    var now: Int64 {
        Int64(Date().timeIntervalSince1970)
    }

    init(onOpenError: (@Sendable (Error) -> Void)? = nil,
         connectionLifetime: @escaping @Sendable (URL) throws -> (any Sendable)?
            = { try MaayanotUserDataEnvironment.connectionLifetime(for: $0) }) {
        self.onOpenError = onOpenError
        self.connectionLifetime = connectionLifetime
    }

    private static func defaultOpenErrorHandler(_ error: Error) {
        #if MAKTABAH_EXTENSION
        Logger.annotations.error("Failed to open annotations database: \(error.localizedDescription, privacy: .public)")
        #else
        ReusableFunc.showAlert(
            title: "Error",
            message: "Failed to open annotations database: \(error.localizedDescription)"
        )
        #endif
    }

    // MARK: - Setup & Connection

    func setupAnnotationsDatabase(at folderURL: URL?) throws -> Bool {
        guard let folderURL else { throw NSError(domain: "maktabah", code: 404) }

        // FileManager.ensuredDatabase is app-only; the extensions also compile this file.
        let fm = FileManager.default
        if !fm.fileExists(atPath: folderURL.path) {
            try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }

        let url = folderURL.appendingPathComponent("Annotations.sqlite")
        let isNewDatabase = !fm.fileExists(atPath: url.path)
        state.withLock { s in
            s.localEditorLifetime.retire()
            s.localEditorLifetime = AnnotationLocalEditorLifetime()
            s.dbURL = url
        }

        Logger.annotations.debug("AnnotationRepository: setupAnnotationsDatabase at \(url.path, privacy: .public), isNewDatabase: \(isNewDatabase)")

        try connectThrowing()
        try createAnnotationsTableAndSchemaIfNeeded()
        try createTagsTablesIfNeeded()
        try createSyncPendingTableIfNeeded()
        // The extension and the app must install the same notes-only triggers.
        if let db { try AnnotationSyncQueue(db: db).install() }

        return isNewDatabase
    }

    func connect() {
        do {
            try connectThrowing()
        } catch {
            onOpenError?(error)
        }
    }

    /// Extension callers need a real failure, never an apparently connected
    /// empty store after an alert-only legacy connection failure.
    func connectThrowing() throws {
        guard let dbURL else { throw AnnotationLocalEditorError.noConnection }
        let lifetime = try connectionLifetime(dbURL)
        let db = try SQLiteDatabase(path: dbURL.path, fileLifetime: lifetime)
        db.enableWALMode()
        let store = SyncPendingStore(database: db)
        state.withLock { s in
            s.localEditorLifetime.retire()
            s.localEditorLifetime = AnnotationLocalEditorLifetime()
            s.db = db
            s.syncPendingStore = store
        }
    }

    func disconnect() {
        // Capture once, then release state before waiting for this database.
        // An existing transaction may need repository state to finish its
        // original writes; holding state while checkpoint waits would deadlock.
        let captured = state.withLock { (database: $0.db, lifetime: $0.localEditorLifetime) }
        guard let database = captured.database else {
            state.withLock { s in
                guard s.db == nil, s.localEditorLifetime === captured.lifetime else { return }
                s.localEditorLifetime.retire()
                s.syncPendingStore = nil
            }
            return
        }
        disconnect(database: database, lifetime: captured.lifetime)
    }

    // Retire only the captured generation. If another connection replaces it
    // while this call waits, that new connection is not this teardown's owner.
    // The original no-argument path always enters through this implementation.
    func disconnect(database: SQLiteDatabase, lifetime: AnnotationLocalEditorLifetime) {
        database.withSerializedAccess {
            state.withLock { s in
                guard s.db === database, s.localEditorLifetime === lifetime else { return }
                lifetime.retire()
                database.checkpoint()
                s.db = nil
                s.syncPendingStore = nil
            }
        }
    }

    func checkpoint() {
        _db?.checkpoint()
    }

    // Captures an existing handle only; no setup, UUID backfill, or migration.
    func captureLocalEditorConnection() throws -> AnnotationLocalEditorConnection {
        try state.withLock { s in
            guard let db = s.db, let pending = s.syncPendingStore, let url = s.dbURL else {
                throw AnnotationLocalEditorError.noConnection
            }
            try s.localEditorLifetime.requireCurrent()
            return .init(database: db, syncPending: pending, databaseURL: url,
                         lifetime: s.localEditorLifetime,
                         mapRow: { [self] row, tags in makeAnnotation(from: row, tags: tags) })
        }
    }

    // MARK: - Schema

    private func createAnnotationsTableAndSchemaIfNeeded() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS \(annotationsTable) (
            \(colAnnId) INTEGER PRIMARY KEY AUTOINCREMENT,
            \(colAnnBkId) INTEGER,
            \(colAnnContentId) INTEGER,
            \(colAnnStart) INTEGER,
            \(colAnnLength) INTEGER,
            \(colAnnStartDiac) INTEGER,
            \(colAnnLengthDiac) INTEGER,
            \(colAnnColor) TEXT,
            \(colAnnType) INTEGER,
            \(colAnnNote) TEXT,
            \(colAnnCreatedAt) INTEGER,
            \(colAnnContext) TEXT,
            \(colAnnPart) INTEGER,
            \(colAnnPage) INTEGER
        );
        """)

        let columns = try listTableColumns(tableName: annotationsTable)
        if !columns.contains(colAnnCkRecordId) {
            try exec("ALTER TABLE \(annotationsTable) ADD COLUMN \(colAnnCkRecordId) TEXT;")
        }
        if !columns.contains(colAnnLastModified) {
            try exec("ALTER TABLE \(annotationsTable) ADD COLUMN \(colAnnLastModified) INTEGER;")
        }
        if !columns.contains(colAnnBackendLocator) {
            try exec("ALTER TABLE \(annotationsTable) ADD COLUMN \(colAnnBackendLocator) TEXT;")
        }

        try exec("CREATE INDEX IF NOT EXISTS idx_ann_bk_content ON \(annotationsTable) (\(colAnnBkId), \(colAnnContentId));")
        try exec("CREATE INDEX IF NOT EXISTS idx_ann_ck_record_id ON \(annotationsTable) (\(colAnnCkRecordId));")
    }

    private func createTagsTablesIfNeeded() throws {
        try exec("""
        CREATE TABLE IF NOT EXISTS \(tagsTable) (
            \(colTagId) INTEGER PRIMARY KEY AUTOINCREMENT,
            \(colTagName) TEXT,
            \(colTagNormalizedName) TEXT UNIQUE
        );
        """)

        try exec("""
        CREATE TABLE IF NOT EXISTS \(annotationTagsTable) (
            \(colAnnotationTagAnnotationId) INTEGER,
            \(colAnnotationTagTagId) INTEGER
        );
        """)

        try exec("CREATE UNIQUE INDEX IF NOT EXISTS idx_ann_tag_ids ON \(annotationTagsTable) (\(colAnnotationTagAnnotationId), \(colAnnotationTagTagId));")
    }

    private func createSyncPendingTableIfNeeded() throws {
        try syncPendingStore?.createTable()
    }

    // MARK: - SQLite Helpers

    func exec(_ sql: String, parameters: [Any] = []) throws {
        guard let _db else { return }
        try _db.execute(query: sql, parameters: parameters)
    }

    func transaction(cleanupTags: Bool = false, _ block: () throws -> Void) throws {
        guard let _db else { return }
        try _db.transaction {
            try block()
            if cleanupTags {
                try self.deleteUnusedTags()
            }
        }
    }

    func listTableColumns(tableName: String) throws -> [String] {
        guard let _db else { return [] }
        return _db.tableColumns(tableName: tableName)
    }

    // MARK: - Row Mapping

    func makeAnnotation(from row: SQLiteRow, tags: [String] = []) -> Annotation {
        let page = row.int(at: 13)
        let part = row.int(at: 12)
        let backendLocator: TextLocator? = if row.columnCount > 16, let str = row.string(at: 16) {
            str.data(using: .utf8).flatMap { try? JSONDecoder().decode(TextLocator.self, from: $0) }
        } else {
            nil
        }
        return Annotation(
            id: row.int64(at: 0),
            bkId: row.int(at: 1),
            contentId: row.int(at: 2),
            range: NSRange(location: row.int(at: 3), length: row.int(at: 4)),
            rangeDiacritics: NSRange(location: row.int(at: 5), length: row.int(at: 6)),
            colorHex: row.string(at: 7) ?? "#FFFF00",
            type: AnnotationMode.from(int: row.int(at: 8)),
            note: row.string(at: 9),
            createdAt: row.int64(at: 10),
            context: row.string(at: 11) ?? "",
            page: page,
            part: part,
            pageArb: String(page).convertToArabicDigits(),
            partArb: String(part).convertToArabicDigits(),
            tags: tags,
            ckRecordId: row.string(at: 14),
            lastModified: row.int64(at: 15),
            backendLocator: backendLocator
        )
    }

    // MARK: - CRUD DB Operations

    func insertAnnotationRow(
        _ ann: Annotation,
        into db: SQLiteDatabase,
        orReplace: Bool = false
    ) throws -> Int64 {
        let insertVerb = orReplace ? "INSERT OR REPLACE INTO" : "INSERT INTO"
        let sql = """
        \(insertVerb) \(annotationsTable) (
            \(colAnnBkId), \(colAnnContentId), \(colAnnStart), \(colAnnLength),
            \(colAnnStartDiac), \(colAnnLengthDiac), \(colAnnColor), \(colAnnType),
            \(colAnnNote), \(colAnnCreatedAt), \(colAnnContext), \(colAnnPart),
            \(colAnnPage), \(colAnnCkRecordId), \(colAnnLastModified), \(colAnnBackendLocator)
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """

        let params: [Any] = [
            ann.bkId,
            ann.contentId,
            ann.range.location,
            ann.range.length,
            ann.rangeDiacritics.location,
            ann.rangeDiacritics.length,
            ann.colorHex,
            ann.type.rawValue,
            ann.note ?? NSNull(),
            ann.createdAt,
            ann.context,
            ann.part,
            ann.page,
            ann.ckRecordId ?? NSNull(),
            ann.lastModified ?? 0,
            ann.backendLocator.flatMap { try? JSONEncoder().encode($0) }
                .flatMap { String(data: $0, encoding: .utf8) } ?? NSNull()
        ]

        try db.execute(query: sql, parameters: params)
        return db.lastInsertRowId()
    }

    /// Reserves the original CloudKit/document identity in memory only. Both
    /// ordinary insertion and an explicitly saved native draft use this rule.
    func assigningAnnotationIdentityForInsertion(_ annotation: Annotation) -> Annotation {
        var annotationToSave = annotation
        if annotationToSave.ckRecordId == nil {
            annotationToSave.ckRecordId = UUID().uuidString
        }
        return annotationToSave
    }

    @discardableResult
    func addAnnotation(_ annotation: Annotation) throws -> (id: Int64, saved: Annotation) {
        let connection = try captureLocalEditorConnection()
        return try connection.database.withSerializedAccess {
            try connection.lifetime.withCurrent {
                try addAnnotation(annotation, using: connection)
            }
        }
    }

    /// Same original insertion, tags and sync queue, on the captured owner.
    /// The caller holds this connection's SQLite serialization and lifetime.
    /// Do not read repository state or reenter its lifetime from this body.
    @discardableResult
    func addAnnotation(_ annotation: Annotation, using connection: AnnotationLocalEditorConnection)
        throws -> (id: Int64, saved: Annotation) {
        let database = connection.database
        var rowId: Int64 = 0

        var annotationToSave = assigningAnnotationIdentityForInsertion(annotation)
        annotationToSave.lastModified = now

        let sanitizedTags = sanitizeTagNames(annotationToSave.tags)

        try database.transaction {
            rowId = try self.insertAnnotationRow(annotationToSave, into: database)
            if rowId > 0 {
                try self.replaceTags(sanitizedTags, for: rowId, database: database)
                if let ckId = annotationToSave.ckRecordId {
                    try connection.syncPending.addPendingSync(ckRecordId: ckId, operation: "upload")
                }
            } else {
                throw NSError(domain: "InsertError", code: -1)
            }
        }

        var saved = annotationToSave
        saved.id = rowId
        saved.pageArb = String(saved.page).convertToArabicDigits()
        saved.partArb = String(saved.part).convertToArabicDigits()
        saved.tags = sanitizedTags

        return (rowId, saved)
    }

    func updateAnnotationRow(_ annotation: Annotation) throws -> Annotation {
        guard let _db else { throw NSError(domain: "DBNil", code: 1) }
        guard let id = annotation.id else { throw NSError(domain: "NoID", code: 2) }
        let normalizedTags = sanitizeTagNames(annotation.tags)

        var updatedAnnotation = annotation
        updatedAnnotation.lastModified = now

        try transaction(cleanupTags: true) {
            // Recheck the actual current body inside this original transaction.
            // A prior sheet inspection cannot authorize overwriting a rich note.
            #if MAKTABAH_EXTENSION
            try AnnotationLocalEditorStoragePolicy.requirePlainWrite(
                database: _db, annotationID: id, originalRecordID: annotation.ckRecordId
            )
            #else
            try AnnotationLocalEditorPersistence.requirePlainWrite(
                database: _db, annotationID: id, originalRecordID: annotation.ckRecordId
            )
            #endif
            let sql = "UPDATE \(annotationsTable) SET \(colAnnColor) = ?, \(colAnnType) = ?, \(colAnnNote) = ?, \(colAnnLastModified) = ? WHERE \(colAnnId) = ?;"
            let params: [Any] = [
                updatedAnnotation.colorHex,
                updatedAnnotation.type.rawValue,
                updatedAnnotation.note ?? NSNull(),
                updatedAnnotation.lastModified ?? 0,
                id,
            ]
            try _db.execute(query: sql, parameters: params)
            try self.replaceTags(normalizedTags, for: id)

            if let ckId = updatedAnnotation.ckRecordId {
                try self.addPendingSync(ckRecordId: ckId, operation: "upload")
            }
        }

        updatedAnnotation.tags = normalizedTags
        return updatedAnnotation
    }

    func deleteAnnotationRow(id: Int64) throws -> Annotation? {
        guard _db != nil else { throw NSError(domain: "DBNil", code: 1) }
        let deletedAnnotation = try loadAnnotationById(id)

        try transaction(cleanupTags: true) {
            try exec("DELETE FROM \(annotationTagsTable) WHERE \(colAnnotationTagAnnotationId) = ?;", parameters: [id])
            try exec("DELETE FROM \(annotationsTable) WHERE \(colAnnId) = ?;", parameters: [id])

            if let ckId = deletedAnnotation?.ckRecordId {
                try self.addPendingSync(ckRecordId: ckId, operation: "delete")
            }
        }

        return deletedAnnotation
    }

    func getAnnotations(bkId: Int, contentId: Int) throws -> [Annotation] {
        try loadAnnotations(bkId: bkId, contentId: contentId)
    }

    func getAnnotations(bkId: Int) throws -> [Annotation] {
        try loadAnnotations(bkId: bkId)
    }

    func deleteAnnotationRows(ids: [Int64]) throws -> [Annotation] {
        guard !ids.isEmpty else { return [] }
        guard _db != nil else { throw NSError(domain: "DBNil", code: 1) }
        let deleted = try loadAnnotationsByIds(ids)
        guard !deleted.isEmpty else { return [] }

        try transaction(cleanupTags: true) {
            for chunk in ids.chunked(into: 500) {
                let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
                try exec("DELETE FROM \(annotationTagsTable) WHERE \(colAnnotationTagAnnotationId) IN (\(placeholders));", parameters: chunk)
                try exec("DELETE FROM \(annotationsTable) WHERE \(colAnnId) IN (\(placeholders));", parameters: chunk)
            }

            for ann in deleted {
                if let ckId = ann.ckRecordId {
                    try self.addPendingSync(ckRecordId: ckId, operation: "delete")
                }
            }
        }

        return deleted
    }

    func loadAnnotations(bkId: Int, contentId: Int) throws -> [Annotation] {
        guard let _db else { return [] }
        let sql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnBkId) = ? AND \(colAnnContentId) = ? ORDER BY \(colAnnStart) ASC;"
        let rows = try _db.fetch(query: sql, parameters: [bkId, contentId]) { self.makeAnnotation(from: $0) }
        return try populateTags(for: rows)
    }

    func loadAnnotations(bkId: Int) throws -> [Annotation] {
        guard let _db else { return [] }
        let sql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnBkId) = ? ORDER BY \(colAnnStart) ASC;"
        let rows = try _db.fetch(query: sql, parameters: [bkId]) { self.makeAnnotation(from: $0) }
        return try populateTags(for: rows)
    }

    func loadAllAnnotations() throws -> [Annotation] {
        guard let _db else { return [] }
        let sql = "SELECT * FROM \(annotationsTable) ORDER BY \(colAnnStart) ASC;"
        let rows = try _db.fetch(query: sql) { self.makeAnnotation(from: $0) }
        return try populateTags(for: rows)
    }

    func loadAnnotationById(_ id: Int64) throws -> Annotation? {
        guard let _db else { return nil }
        let sql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnId) = ? LIMIT 1;"
        guard var ann = try _db.fetch(query: sql, parameters: [id], mapping: { self.makeAnnotation(from: $0) }).first else {
            return nil
        }
        ann.tags = try fetchTags(for: id)
        return ann
    }

    func loadAnnotationsByIds(_ ids: [Int64]) throws -> [Annotation] {
        guard let _db, !ids.isEmpty else { return [] }
        var result: [Annotation] = []

        for chunk in ids.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let sql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnId) IN (\(placeholders));"
            let rows = try _db.fetch(query: sql, parameters: chunk) { self.makeAnnotation(from: $0) }
            result.append(contentsOf: rows)
        }

        return try populateTags(for: result)
    }

    func fetchAnnotations(byCkRecordIds ckRecordIds: [String]) -> [Annotation] {
        guard let _db, !ckRecordIds.isEmpty else { return [] }
        var result: [Annotation] = []

        for chunk in ckRecordIds.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let sql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnCkRecordId) IN (\(placeholders));"
            if let rows = try? _db.fetch(query: sql, parameters: chunk, mapping: { self.makeAnnotation(from: $0) }) {
                result.append(contentsOf: rows)
            }
        }

        return (try? populateTags(for: result)) ?? result
    }

    private func populateTags(for annotations: [Annotation]) throws -> [Annotation] {
        guard !annotations.isEmpty else { return [] }
        let ids = annotations.compactMap(\.id)
        let tagsMap = try fetchTagsForAnnotations(ids: ids)
        return annotations.map { ann in
            var copy = ann
            if let id = ann.id {
                copy.tags = tagsMap[id] ?? []
            }
            return copy
        }
    }

    func updateAnnotationsBookId(oldId: Int, newId: Int) throws -> [Annotation] {
        let token = try migrateBookIdLocally(from: oldId, to: newId)
        recordPostCommitPendingSync(for: token)
        return token.migratedAnnotations
    }

    func migrateBookIdLocally(from oldId: Int, to newId: Int) throws -> AnnotationMigrationRollback {
        guard let _db, oldId != newId else {
            return AnnotationMigrationRollback(
                oldId: oldId,
                newId: newId,
                previousStates: [],
                migratedAnnotations: []
            )
        }
        var affectedAnnotations: [Annotation] = []
        var previousStates: [AnnotationMigrationRollback.PreviousAnnotationState] = []
        let updatedAt = now

        try transaction {
            let fetchSql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnBkId) = ?;"
            affectedAnnotations = try _db.fetch(query: fetchSql, parameters: [oldId]) { self.makeAnnotation(from: $0) }

            guard !affectedAnnotations.isEmpty else { return }

            previousStates = affectedAnnotations.compactMap { ann in
                guard let id = ann.id else { return nil }
                return AnnotationMigrationRollback.PreviousAnnotationState(
                    id: id,
                    bkId: ann.bkId,
                    lastModified: ann.lastModified
                )
            }

            let updateSql = "UPDATE \(annotationsTable) SET \(colAnnBkId) = ?, \(colAnnLastModified) = ? WHERE \(colAnnBkId) = ?;"
            try _db.execute(query: updateSql, parameters: [newId, updatedAt, oldId])

            let ids = affectedAnnotations.compactMap(\.id)
            let tagsMap = try self.fetchTagsForAnnotations(ids: ids)

            for i in 0 ..< affectedAnnotations.count {
                var ann = affectedAnnotations[i]
                ann.bkId = newId
                ann.tags = tagsMap[ann.id ?? -1] ?? []
                ann.lastModified = updatedAt
                affectedAnnotations[i] = ann
            }
        }

        return AnnotationMigrationRollback(
            oldId: oldId,
            newId: newId,
            previousStates: previousStates,
            migratedAnnotations: affectedAnnotations
        )
    }

    func rollbackBookIdMigration(_ token: AnnotationMigrationRollback) throws {
        guard token.didMutate, let _db else { return }
        try transaction {
            let sql = "UPDATE \(annotationsTable) SET \(colAnnBkId) = ?, \(colAnnLastModified) = ? WHERE \(colAnnId) = ?;"
            for prev in token.previousStates {
                try _db.execute(
                    query: sql,
                    parameters: [prev.bkId, prev.lastModified ?? NSNull(), prev.id]
                )
            }
        }
    }

    func recordPostCommitPendingSync(for token: AnnotationMigrationRollback) {
        guard token.didMutate else { return }
        for ann in token.migratedAnnotations {
            if let ckId = ann.ckRecordId {
                try? addPendingSync(ckRecordId: ckId, operation: "upload")
            }
        }
    }

    func nukeDatabase() throws {
        // Clearing local storage must never publish deletions.
        guard let db else { return }
        try AnnotationSyncQueue(db: db).purge {
            try db.execute(query: "DELETE FROM \(annotationTagsTable);")
            try db.execute(query: "DELETE FROM \(annotationsTable);")
            try db.execute(query: "DELETE FROM \(tagsTable);")
        }
    }

    // MARK: - Tag Management Operations

    func fetchAllTagNames() throws -> [String] {
        guard let _db else { return [] }
        let sql = "SELECT \(colTagName) FROM \(tagsTable) ORDER BY \(colTagName) COLLATE NOCASE ASC;"
        return try _db.fetch(query: sql) { $0.string(at: 0) ?? "" }.filter { !$0.isEmpty }
    }

    func fetchTags(for annotationId: Int64) throws -> [String] {
        guard let _db else { return [] }
        let sql = """
        SELECT t.\(colTagName) FROM \(tagsTable) t
        INNER JOIN \(annotationTagsTable) at ON t.\(colTagId) = at.\(colAnnotationTagTagId)
        WHERE at.\(colAnnotationTagAnnotationId) = ?
        ORDER BY t.\(colTagName) COLLATE NOCASE ASC;
        """
        return try _db.fetch(query: sql, parameters: [annotationId]) { $0.string(at: 0) ?? "" }
    }

    func fetchTagsForAnnotations(ids: [Int64]) throws -> [Int64: [String]] {
        guard let _db, !ids.isEmpty else { return [:] }
        var result: [Int64: [String]] = [:]

        for chunk in ids.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let sql = """
            SELECT at.\(colAnnotationTagAnnotationId), t.\(colTagName)
            FROM \(tagsTable) t
            INNER JOIN \(annotationTagsTable) at ON t.\(colTagId) = at.\(colAnnotationTagTagId)
            WHERE at.\(colAnnotationTagAnnotationId) IN (\(placeholders))
            ORDER BY t.\(colTagName) COLLATE NOCASE ASC;
            """
            let rows = try _db.fetch(query: sql, parameters: chunk) { ($0.int64(at: 0), $0.string(at: 1) ?? "") }
            for (annId, tagName) in rows where !tagName.isEmpty {
                result[annId, default: []].append(tagName)
            }
        }

        return result
    }

    func replaceTags(_ tags: [String], for annotationId: Int64, database: SQLiteDatabase? = nil) throws {
        guard let _db = database ?? self._db else { return }
        try _db.execute(query: "DELETE FROM \(annotationTagsTable) WHERE \(colAnnotationTagAnnotationId) = ?;", parameters: [annotationId])

        let sanitized = sanitizeTagNames(tags)
        guard !sanitized.isEmpty else { return }

        for chunk in sanitized.chunked(into: 400) {
            let normalizedNames = chunk.map { normalizedTagName($0) }
            let insertParams = chunk.flatMap { [$0, normalizedTagName($0)] }
            let insertPlaceholders = String(repeating: "(?, ?),", count: chunk.count).dropLast()
            try _db.execute(query: "INSERT OR IGNORE INTO \(tagsTable) (\(colTagName), \(colTagNormalizedName)) VALUES \(insertPlaceholders);", parameters: insertParams)

            let selectPlaceholders = String(repeating: "?,", count: normalizedNames.count).dropLast()
            let selectTagIdSql = "SELECT \(colTagId) FROM \(tagsTable) WHERE \(colTagNormalizedName) IN (\(selectPlaceholders));"
            let tagIds = try _db.fetch(query: selectTagIdSql, parameters: normalizedNames, mapping: { $0.int64(at: 0) })

            guard !tagIds.isEmpty else { continue }
            let linkParams = tagIds.flatMap { [annotationId, $0] }
            let linkPlaceholders = String(repeating: "(?, ?),", count: tagIds.count).dropLast()
            try _db.execute(query: "INSERT OR IGNORE INTO \(annotationTagsTable) (\(colAnnotationTagAnnotationId), \(colAnnotationTagTagId)) VALUES \(linkPlaceholders);", parameters: linkParams)
        }
    }

    func deleteUnusedTags(database: SQLiteDatabase? = nil) throws {
        let sql = """
        DELETE FROM \(tagsTable)
        WHERE \(colTagId) NOT IN (SELECT DISTINCT \(colAnnotationTagTagId) FROM \(annotationTagsTable));
        """
        guard let db = database ?? self._db else { return }
        try db.execute(query: sql)
    }

    func sanitizeTagNames(_ tags: [String]) -> [String] {
        var seenNormalized = Set<String>()
        var result: [String] = []

        for tag in tags {
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let normalized = normalizedTagName(trimmed)
            if seenNormalized.insert(normalized).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    func normalizedTagName(_ tag: String) -> String {
        tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func tagsEqual(_ lhs: [String], _ rhs: [String]) -> Bool {
        if lhs.isEmpty, rhs.isEmpty { return true }
        return Set(sanitizeTagNames(lhs).map(normalizedTagName)) == Set(sanitizeTagNames(rhs).map(normalizedTagName))
    }

    private func saveAndQueueAnnotationChanges(
        _ annotation: Annotation,
        updatedTags: [String]? = nil,
        modifiedTimestamp: Int64
    ) throws -> Annotation {
        var copy = annotation
        if let updatedTags {
            copy.tags = updatedTags
        }
        copy.lastModified = modifiedTimestamp

        if let id = copy.id {
            if let updatedTags {
                try replaceTags(updatedTags, for: id)
            }
            try exec("UPDATE \(annotationsTable) SET \(colAnnLastModified) = ? WHERE \(colAnnId) = ?;", parameters: [modifiedTimestamp, id])
            if let database = _db {
                try AnnotationOriginalTagBodyProjection.refresh(database: database,
                    annotationID: id, recordID: copy.ckRecordId, digest: AnnotationExchangePlatformDigest())
            }
            if let ckId = copy.ckRecordId {
                try addPendingSync(ckRecordId: ckId, operation: "upload")
            }
        }

        return copy
    }

    func renameTag(from oldName: String, to newName: String) throws -> [Annotation] {
        guard let _db else { throw NSError(domain: "DBNil", code: 1) }

        let trimmedNew = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let oldNormalized = normalizedTagName(oldName)
        let newNormalized = normalizedTagName(trimmedNew)

        guard !newNormalized.isEmpty else {
            throw NSError(domain: "EmptyTagName", code: 3, userInfo: [NSLocalizedDescriptionKey: "Tag name cannot be empty."])
        }
        if oldNormalized == newNormalized, oldName == trimmedNew {
            return []
        }

        let oldTagId = try _db.fetch(
            query: "SELECT \(colTagId) FROM \(tagsTable) WHERE \(colTagNormalizedName) = ? LIMIT 1",
            parameters: [oldNormalized],
            mapping: { $0.int64(at: 0) }
        ).first ?? -1

        guard oldTagId != -1 else { return [] }

        let affectedIds = try _db.fetch(
            query: "SELECT \(colAnnotationTagAnnotationId) FROM \(annotationTagsTable) WHERE \(colAnnotationTagTagId) = ?",
            parameters: [oldTagId],
            mapping: { $0.int64(at: 0) }
        )

        let existingNewTagId = try _db.fetch(
            query: "SELECT \(colTagId) FROM \(tagsTable) WHERE \(colTagNormalizedName) = ? LIMIT 1",
            parameters: [newNormalized],
            mapping: { $0.int64(at: 0) }
        ).first ?? -1

        let annotations = try loadAnnotationsByIds(affectedIds)
        var updatedAnnotations: [Annotation] = []

        try transaction(cleanupTags: true) {
            if existingNewTagId != -1 {
                updatedAnnotations = try self.mergeTags(
                    annotations: annotations,
                    oldTagId: oldTagId,
                    oldNormalized: oldNormalized,
                    newNormalized: newNormalized,
                    trimmedNew: trimmedNew
                )
            } else {
                updatedAnnotations = try self.renameTagRow(
                    annotations: annotations,
                    oldTagId: oldTagId,
                    oldNormalized: oldNormalized,
                    newNormalized: newNormalized,
                    trimmedNew: trimmedNew
                )
            }
        }

        return updatedAnnotations
    }

    private func mergeTags(
        annotations: [Annotation],
        oldTagId: Int64,
        oldNormalized: String,
        newNormalized: String,
        trimmedNew: String
    ) throws -> [Annotation] {
        var updated: [Annotation] = []
        let currentNow = now
        for ann in annotations {
            var tags = ann.tags.filter { self.normalizedTagName($0) != oldNormalized }
            if !tags.contains(where: { self.normalizedTagName($0) == newNormalized }) {
                tags.append(trimmedNew)
            }
            let updatedAnn = try saveAndQueueAnnotationChanges(ann, updatedTags: tags, modifiedTimestamp: currentNow)
            updated.append(updatedAnn)
        }
        try exec("DELETE FROM \(tagsTable) WHERE \(colTagId) = ?;", parameters: [oldTagId])
        return updated
    }

    private func renameTagRow(
        annotations: [Annotation],
        oldTagId: Int64,
        oldNormalized: String,
        newNormalized: String,
        trimmedNew: String
    ) throws -> [Annotation] {
        var updated: [Annotation] = []
        let currentNow = now
        let sql = "UPDATE \(tagsTable) SET \(colTagName) = ?, \(colTagNormalizedName) = ? WHERE \(colTagId) = ?;"
        try exec(sql, parameters: [trimmedNew, newNormalized, oldTagId])
        for ann in annotations {
            var tags = ann.tags.filter { self.normalizedTagName($0) != oldNormalized }
            tags.append(trimmedNew)
            let updatedAnn = try saveAndQueueAnnotationChanges(ann, updatedTags: tags, modifiedTimestamp: currentNow)
            updated.append(updatedAnn)
        }
        return updated
    }

    func deleteTag(named tagName: String) throws -> (deletedTagName: String, updatedAnnotations: [Annotation]) {
        guard let _db else { throw NSError(domain: "DBNil", code: 1) }

        let normalized = normalizedTagName(tagName)
        guard let tagId = try _db.fetch(
            query: "SELECT \(colTagId) FROM \(tagsTable) WHERE \(colTagNormalizedName) = ? LIMIT 1;",
            parameters: [normalized],
            mapping: { $0.int64(at: 0) }
        ).first else {
            return (tagName, [])
        }

        let affectedAnnotationIds = try _db.fetch(
            query: "SELECT \(colAnnotationTagAnnotationId) FROM \(annotationTagsTable) WHERE \(colAnnotationTagTagId) = ?;",
            parameters: [tagId],
            mapping: { $0.int64(at: 0) }
        )

        var updatedAnnotations: [Annotation] = []
        let currentNow = now

        try transaction(cleanupTags: true) {
            try self.exec("DELETE FROM \(self.annotationTagsTable) WHERE \(self.colAnnotationTagTagId) = ?;", parameters: [tagId])
            try self.exec("DELETE FROM \(self.tagsTable) WHERE \(self.colTagId) = ?;", parameters: [tagId])

            let annotations = try self.loadAnnotationsByIds(affectedAnnotationIds)
            for ann in annotations {
                var tags = ann.tags
                tags.removeAll { self.normalizedTagName($0) == normalized }
                let updated = try self.saveAndQueueAnnotationChanges(ann, updatedTags: tags, modifiedTimestamp: currentNow)
                updatedAnnotations.append(updated)
            }
        }

        return (tagName, updatedAnnotations)
    }

    private func mutateTags(
        forAnnotationIDs annotationIDs: [Int64],
        tags inputTags: [String],
        cleanupTags: Bool = false,
        mutation: (inout [String], String, String) -> Bool
    ) throws -> [Annotation] {
        guard !annotationIDs.isEmpty else { return [] }
        var seen = Set<String>()
        let tagPairs: [(trimmed: String, normalized: String)] = inputTags.compactMap {
            let trimmed = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = normalizedTagName(trimmed)
            guard !trimmed.isEmpty, seen.insert(normalized).inserted else { return nil }
            return (trimmed, normalized)
        }
        guard !tagPairs.isEmpty else { return [] }

        var updated: [Annotation] = []
        let annotations = try loadAnnotationsByIds(annotationIDs)
        let currentNow = now

        try transaction {
            for ann in annotations where ann.id != nil {
                var tags = ann.tags
                var changed = false
                for pair in tagPairs where mutation(&tags, pair.trimmed, pair.normalized) {
                    changed = true
                }
                if changed {
                    let updatedAnn = try self.saveAndQueueAnnotationChanges(ann, updatedTags: tags, modifiedTimestamp: currentNow)
                    updated.append(updatedAnn)
                }
            }
            if cleanupTags, !updated.isEmpty {
                try self.deleteUnusedTags()
            }
        }

        return updated
    }

    func addTags(_ tags: [String], toAnnotationIDs annotationIDs: [Int64]) throws -> [Annotation] {
        try mutateTags(forAnnotationIDs: annotationIDs, tags: tags) { tags, trimmed, normalized in
            if !tags.contains(where: { self.normalizedTagName($0) == normalized }) {
                tags.append(trimmed)
                return true
            }
            return false
        }
    }

    func removeTags(_ tags: [String], fromAnnotationIDs annotationIDs: [Int64]) throws -> [Annotation] {
        try mutateTags(
            forAnnotationIDs: annotationIDs,
            tags: tags,
            cleanupTags: true,
            mutation: { tags, _, normalized in
                if tags.contains(where: { self.normalizedTagName($0) == normalized }) {
                    tags.removeAll { self.normalizedTagName($0) == normalized }
                    return true
                }
                return false
            }
        )
    }

    // MARK: - CloudKit Sync DB Operations

    func backfillCloudKitFieldsIfNeeded() throws -> [Annotation] {
        guard let _db else { return [] }

        let sql = "SELECT \(colAnnId), \(colAnnBkId), \(colAnnContentId), \(colAnnStart), \(colAnnCreatedAt) FROM \(annotationsTable) WHERE \(colAnnCkRecordId) IS NULL"
        var backfilledAnnotations: [Annotation] = []

        try transaction {
            struct BackfillRow {
                let id: Int64
                let bkId: Int
                let contentId: Int
                let start: Int
                let createdAt: Int64
            }

            let results = try _db.fetch(query: sql) { row -> BackfillRow in
                BackfillRow(
                    id: row.int64(at: 0),
                    bkId: row.int(at: 1),
                    contentId: row.int(at: 2),
                    start: row.int(at: 3),
                    createdAt: row.int64(at: 4)
                )
            }

            for res in results {
                let deterministicID = "legacy_\(res.bkId)_\(res.contentId)_\(res.start)_\(res.createdAt)"
                try self.exec("UPDATE \(self.annotationsTable) SET \(self.colAnnCkRecordId) = ?, \(self.colAnnLastModified) = ? WHERE \(self.colAnnId) = ?;", parameters: [deterministicID, self.now, res.id])

                if var annotation = try self.loadAnnotationById(res.id) {
                    annotation.ckRecordId = deterministicID
                    annotation.lastModified = self.now
                    backfilledAnnotations.append(annotation)
                }
            }
        }

        return backfilledAnnotations
    }

    func applyCloudKitDeletions(recordIdsToDelete: [String], database: SQLiteDatabase? = nil, accountTime: Int64? = nil) throws -> [Annotation] {
        guard let _db = database ?? self._db, !recordIdsToDelete.isEmpty else { return [] }
        var deletedAnnotations: [Annotation] = []

        for chunk in recordIdsToDelete.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let findSql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnCkRecordId) IN (\(placeholders))"
            let rows = try _db.fetch(query: findSql, parameters: chunk, mapping: { ($0.int64(at: 0), self.makeAnnotation(from: $0)) })

            if !rows.isEmpty {
                let localIds = rows.map(\.0)
                let anns = rows.map(\.1)
                deletedAnnotations.append(contentsOf: anns)

                let idPlaceholders = String(repeating: "?,", count: localIds.count).dropLast()
                try _db.execute(query: "DELETE FROM \(annotationTagsTable) WHERE \(colAnnotationTagAnnotationId) IN (\(idPlaceholders));", parameters: localIds)
                // Forward the deletion with the pre-delete version, inside the import transaction.
                try AnnotationSyncQueue(db: _db).remove(anns, accountTime: accountTime) {
                    try _db.execute(query: "DELETE FROM \(annotationsTable) WHERE \(colAnnId) IN (\(idPlaceholders));", parameters: localIds)
                }
            }
        }

        return deletedAnnotations
    }

    func applyCloudKitSaves(annotationsToSave: [Annotation], database: SQLiteDatabase? = nil,
                            fromAccount: Bool = false, rich: Bool = false) throws -> (added: [Annotation], updated: [Annotation]) {
        guard let _db = database ?? self._db, !annotationsToSave.isEmpty else { return ([], []) }

        var addedAnnotations: [Annotation] = []
        var updatedAnnotations: [Annotation] = []

        let ckIdsToSave = annotationsToSave.compactMap(\.ckRecordId)
        let existingAnnotations = try fetchExistingAnnotations(db: _db, ckIds: ckIdsToSave)

        for ann in annotationsToSave {
            guard let ckId = ann.ckRecordId else { continue }
            let existing = existingAnnotations[ckId]
            // Use this repository’s tag normalization for forwarding and rich metadata.
            let result = try AnnotationSyncQueue(db: _db).save(ann, existing: existing, repository: self,
                fromAccount: fromAccount, rich: rich) {
                try processCloudKitSave(db: _db, ann: $0, existing: existing)
            }
            if let added = result.added {
                addedAnnotations.append(added)
            }
            if let updated = result.updated {
                updatedAnnotations.append(updated)
            }
        }

        return (addedAnnotations, updatedAnnotations)
    }

    private func fetchExistingAnnotations(
        db: SQLiteDatabase,
        ckIds: [String]
    ) throws -> [String: Annotation] {
        var existingAnnotations: [String: Annotation] = [:]
        guard !ckIds.isEmpty else { return existingAnnotations }

        var rows: [Annotation] = []
        for chunk in ckIds.chunked(into: 500) {
            let placeholders = String(repeating: "?,", count: chunk.count).dropLast()
            let findSql = "SELECT * FROM \(annotationsTable) WHERE \(colAnnCkRecordId) IN (\(placeholders))"
            let chunkRows = try db.fetch(query: findSql, parameters: chunk) { self.makeAnnotation(from: $0) }
            rows.append(contentsOf: chunkRows)
        }

        let populated = try populateTags(for: rows)
        for ann in populated {
            if let ckId = ann.ckRecordId {
                existingAnnotations[ckId] = ann
            }
        }
        return existingAnnotations
    }

    private func hasCloudKitContentChanged(local: Annotation, remote: Annotation) -> Bool {
        local.bkId != remote.bkId
            || local.contentId != remote.contentId
            || local.range != remote.range
            || local.rangeDiacritics != remote.rangeDiacritics
            || local.colorHex != remote.colorHex
            || local.type != remote.type
            || local.note != remote.note
            || local.part != remote.part
            || local.page != remote.page
            || local.context != remote.context
            || local.backendLocator != remote.backendLocator
            || !tagsEqual(local.tags, remote.tags)
    }

    private func processCloudKitSave(
        db: SQLiteDatabase,
        ann: Annotation,
        existing: Annotation?
    ) throws -> (added: Annotation?, updated: Annotation?) {
        guard ann.ckRecordId != nil else { return (nil, nil) }

        if let existing, let existingId = existing.id {
            let remoteLastMod = ann.lastModified ?? 0
            let localLastMod = existing.lastModified ?? 0
            // An identical newer version still fences out older deletions.
            if remoteLastMod > localLastMod || remoteLastMod == localLastMod && hasCloudKitContentChanged(local: existing, remote: ann)
            {
                let updated = try updateCloudKitAnnotation(db: db, ann: ann, existingId: existingId)
                return (nil, updated)
            }
            return (nil, nil)
        } else {
            let checkSql = "SELECT \(colAnnId), \(colAnnLastModified), \(colAnnBackendLocator) FROM \(annotationsTable) WHERE \(colAnnCkRecordId) IS NULL AND \(colAnnBkId) = ? AND \(colAnnContentId) = ? AND \(colAnnStart) = ? AND \(colAnnLength) = ?;"
            let existingByPos = try db.fetch(
                query: checkSql,
                parameters: [ann.bkId, ann.contentId, ann.range.location, ann.range.length],
                mapping: { ($0.int64(at: 0), $0.int64(at: 1), $0.string(at: 2)) }
            ).first {
                AnnotationCloudImportIdentity.matchesLegacy(storedLocatorJSON: $0.2, incoming: ann)
            }

            if let existingByPos {
                let updated = try updateCloudKitAnnotation(db: db, ann: ann, existingId: existingByPos.0)
                return (nil, updated)
            } else {
                let added = try insertCloudKitAnnotation(db: db, ann: ann)
                return (added, nil)
            }
        }
    }

    // Also used by the downstream explicit CloudKit review after its retained
    // receipt/current-source/head/account compare-and-swap, in the same DB transaction.
    func updateCloudKitAnnotation(
        db: SQLiteDatabase,
        ann: Annotation,
        existingId: Int64
    ) throws -> Annotation {
        var annCopy = ann
        annCopy.id = existingId
        let updateSql = "UPDATE \(annotationsTable) SET \(colAnnBkId) = ?, \(colAnnContentId) = ?, \(colAnnStart) = ?, \(colAnnLength) = ?, \(colAnnStartDiac) = ?, \(colAnnLengthDiac) = ?, \(colAnnColor) = ?, \(colAnnType) = ?, \(colAnnNote) = ?, \(colAnnLastModified) = ?, \(colAnnPart) = ?, \(colAnnPage) = ?, \(colAnnCkRecordId) = ?, \(colAnnContext) = ?, \(colAnnBackendLocator) = ? WHERE \(colAnnId) = ?;"

        let params: [Any] = [
            annCopy.bkId,
            annCopy.contentId,
            annCopy.range.location,
            annCopy.range.length,
            annCopy.rangeDiacritics.location,
            annCopy.rangeDiacritics.length,
            annCopy.colorHex,
            annCopy.type.rawValue,
            annCopy.note ?? NSNull(),
            annCopy.lastModified ?? 0,
            annCopy.part,
            annCopy.page,
            annCopy.ckRecordId ?? NSNull(),
            annCopy.context,
            annCopy.backendLocator.flatMap { try? JSONEncoder().encode($0) }
                .flatMap { String(data: $0, encoding: .utf8) } ?? NSNull(),
            existingId,
        ]

        try db.execute(query: updateSql, parameters: params)
        try replaceTags(sanitizeTagNames(annCopy.tags), for: existingId, database: db)
        return annCopy
    }

    private func insertCloudKitAnnotation(
        db: SQLiteDatabase,
        ann: Annotation
    ) throws -> Annotation? {
        var annCopy = ann
        let rowId = try insertAnnotationRow(annCopy, into: db, orReplace: true)
        guard rowId > 0 else { return nil }
        annCopy.id = rowId
        try replaceTags(sanitizeTagNames(annCopy.tags), for: rowId, database: db)
        return annCopy
    }

    // MARK: - Import Operations

    func importAnnotations(_ annotations: [Annotation], overwrite: Bool = true) throws -> (count: Int, modified: [Annotation]) {
        guard let _db else { throw NSError(domain: "DBNil", code: 1) }
        guard !annotations.isEmpty else { return (0, []) }

        var importedCount = 0
        var updatedOrInsertedAnnotations: [Annotation] = []
        let currentTimestamp = now

        try transaction(cleanupTags: true) {
            for ann in annotations {
                let existingId = try self.findExistingAnnotationId(db: _db, ann: ann)
                if let existingId {
                    guard overwrite else { continue }
                    let updated = try self.overwriteExistingAnnotation(
                        db: _db,
                        ann: ann,
                        existingId: existingId,
                        currentTimestamp: currentTimestamp
                    )
                    updatedOrInsertedAnnotations.append(updated)
                    importedCount += 1
                } else if let saved = try self.insertNewImportedAnnotation(
                    db: _db,
                    ann: ann,
                    currentTimestamp: currentTimestamp
                ) {
                    updatedOrInsertedAnnotations.append(saved)
                    importedCount += 1
                }
            }
        }

        return (importedCount, updatedOrInsertedAnnotations)
    }

    private func findExistingAnnotationId(db: SQLiteDatabase, ann: Annotation) throws -> Int64? {
        if let ckId = ann.ckRecordId, !ckId.isEmpty {
            let sql = "SELECT \(colAnnId) FROM \(annotationsTable) WHERE \(colAnnCkRecordId) = ? LIMIT 1;"
            if let row = try db.fetch(query: sql, parameters: [ckId], mapping: { $0.int64(at: 0) }).first {
                return row
            }
        }

        let sql = "SELECT \(colAnnId) FROM \(annotationsTable) WHERE \(colAnnBkId) = ? AND \(colAnnContentId) = ? AND \(colAnnStart) = ? AND \(colAnnLength) = ? LIMIT 1;"
        return try db.fetch(
            query: sql,
            parameters: [ann.bkId, ann.contentId, ann.range.location, ann.range.length],
            mapping: { $0.int64(at: 0) }
        ).first
    }

    private func overwriteExistingAnnotation(
        db: SQLiteDatabase,
        ann: Annotation,
        existingId: Int64,
        currentTimestamp: Int64
    ) throws -> Annotation {
        var resolvedCkRecordId = ann.ckRecordId
        if resolvedCkRecordId == nil || resolvedCkRecordId?.isEmpty == true {
            let fetchSql = "SELECT \(colAnnCkRecordId) FROM \(annotationsTable) WHERE \(colAnnId) = ? LIMIT 1;"
            resolvedCkRecordId = try db.fetch(query: fetchSql, parameters: [existingId]) { $0.string(at: 0) }.first ?? nil
            if resolvedCkRecordId == nil || resolvedCkRecordId?.isEmpty == true {
                resolvedCkRecordId = UUID().uuidString
            }
        }

        let updateSql = """
        UPDATE \(annotationsTable) SET
            \(colAnnCkRecordId) = ?,
            \(colAnnColor) = ?,
            \(colAnnType) = ?,
            \(colAnnNote) = ?,
            \(colAnnLastModified) = ?,
            \(colAnnStartDiac) = ?,
            \(colAnnLengthDiac) = ?,
            \(colAnnContext) = ?,
            \(colAnnPart) = ?,
            \(colAnnPage) = ?
        WHERE \(colAnnId) = ?;
        """

        let params: [Any] = [
            resolvedCkRecordId ?? NSNull(),
            ann.colorHex,
            ann.type.rawValue,
            ann.note ?? NSNull(),
            currentTimestamp,
            ann.rangeDiacritics.location,
            ann.rangeDiacritics.length,
            ann.context,
            ann.part,
            ann.page,
            existingId,
        ]

        try db.execute(query: updateSql, parameters: params)
        try replaceTags(sanitizeTagNames(ann.tags), for: existingId)

        var saved = ann
        saved.id = existingId
        saved.ckRecordId = resolvedCkRecordId
        saved.lastModified = currentTimestamp
        saved.tags = sanitizeTagNames(ann.tags)
        return saved
    }

    private func insertNewImportedAnnotation(
        db: SQLiteDatabase,
        ann: Annotation,
        currentTimestamp: Int64
    ) throws -> Annotation? {
        var toInsert = ann
        if toInsert.ckRecordId == nil || toInsert.ckRecordId?.isEmpty == true {
            toInsert.ckRecordId = UUID().uuidString
        }
        toInsert.lastModified = currentTimestamp

        let rowId = try insertAnnotationRow(toInsert, into: db)
        guard rowId > 0 else { return nil }

        try replaceTags(sanitizeTagNames(toInsert.tags), for: rowId)

        var saved = toInsert
        saved.id = rowId
        saved.tags = sanitizeTagNames(toInsert.tags)
        return saved
    }
}
