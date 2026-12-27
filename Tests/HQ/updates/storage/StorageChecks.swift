import Foundation
import SQLite3

@main enum StorageChecks {
    static func create(_ url: URL, _ sql: String) {
        var handle: OpaquePointer?
        precondition(sqlite3_open(url.path, &handle) == SQLITE_OK)
        defer { sqlite3_close(handle) }
        precondition(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK)
    }

    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        fixtureCorePath = root.path
        let archive = root.appendingPathComponent("1.sqlite")
        let fts = root.appendingPathComponent("1_fts.sqlite")
        let source = root.appendingPathComponent("source.sqlite")
        create(source, "CREATE TABLE b7(id, nass, page, part); INSERT INTO b7 VALUES(1,'replacement',1,1)")
        create(archive, "CREATE TABLE b7(id, nass, page, part); INSERT INTO b7 VALUES(1,'original',1,1); CREATE VIEW t7 AS SELECT 1")
        create(fts, "CREATE VIRTUAL TABLE b7_fts USING fts5(nass_clean); INSERT INTO b7_fts VALUES('original')")
        let originals = try [archive, fts, source].map { try Data(contentsOf: $0) }
        let engine = ArchiveSQLiteEngine(configProvider: LiveConfigurationProvider().current, persistVacuumState: false)
        do {
            try await ArchiveWriteCoordinator.shared.withWriteLease(archiveIds: [1], bookIds: [7]) { lease in
                try engine.upsertStagedBook(.init(bookId: 7, archiveId: 1, oldArchiveId: 1,
                    downloadedBookURL: source, ftsSourceURL: source), lease: lease)
            }
            fatalError("A view must block the TOC replacement")
        } catch {
            precondition(error.localizedDescription.contains("t7"), error.localizedDescription)
        }
        let after = try [archive, fts, source].map { try Data(contentsOf: $0) }
        precondition(after == originals, "Failed copy changed the old book or its search index")
        print("PASS copy failure restores archive, existing FTS and source byte for byte")
        create(archive, "DROP VIEW t7")
        try await ArchiveWriteCoordinator.shared.withWriteLease(archiveIds: [1], bookIds: [7]) { lease in
            try engine.upsertStagedBook(.init(bookId: 7, archiveId: 1, oldArchiveId: 1,
                downloadedBookURL: source, ftsSourceURL: source), lease: lease)
        }
        try verify(fts, "SELECT 1 FROM b7_fts WHERE b7_fts MATCH 'replacement'")
        try verify(archive, "SELECT 1 FROM b7 WHERE typeof(nass)='blob'")
        print("PASS retry replaces both book and search index")

        let values = root.appendingPathComponent("values.sqlite")
        create(values, """
            CREATE TABLE b7(id, nass, a, b, c);
            INSERT INTO b7 VALUES(1,'ok',CAST(x'410042' AS TEXT),CAST(x'ff' AS TEXT),x'');
            INSERT INTO b7 VALUES(2,NULL,NULL,NULL,NULL);
            """)
        try engine.convertBookDatabase(at: values, bookId: 7)
        try verify(values, """
            SELECT 1 FROM b7 WHERE id=1 AND typeof(nass)='blob' AND typeof(a)='text' AND hex(a)='410042'
            AND typeof(b)='text' AND hex(b)='FF' AND typeof(c)='blob' AND length(c)=0
            """)
        try verify(values, "SELECT 1 FROM b7 WHERE id=2 AND nass IS NULL")
        print("PASS NUL, invalid text, empty blob and NULL retain their SQLite values")

        for (name, sql, reason) in [
            ("decode", "CREATE TABLE b7(id,nass); INSERT INTO b7 VALUES(1,'ok'),(2,CAST(x'ff' AS TEXT))", "decode book text"),
            ("read", "CREATE VIEW b7 AS SELECT 1 id,'ok' nass UNION ALL SELECT 2,abs(-9223372036854775808)", "read all rows")
        ] {
            let bad = root.appendingPathComponent(name)
            create(bad, sql)
            let before = try Data(contentsOf: bad)
            do {
                try engine.convertBookDatabase(at: bad, bookId: 7)
                fatalError("Partial conversion accepted")
            } catch {
                precondition(error.localizedDescription.contains(reason), error.localizedDescription)
            }
            let restored = try Data(contentsOf: bad)
            precondition(restored == before)
        }
        print("PASS conversion rolls back on invalid nass and mid-read SQLite error")
        for fault in [SQLITE_FULL, SQLITE_INTERRUPT] {
            try rollback(root.appendingPathComponent("fault-\(fault)"), fault: fault)
        }
    }

    static func verify(_ url: URL, _ sql: String) throws {
        let db = try MaayanotBookUpdateSafety.openReadOnly(path: url.path)
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        precondition(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        precondition(sqlite3_step(stmt) == SQLITE_ROW, sql)
    }

    // Limit only this disposable connection. Never fill the host disk.
    static func rollback(_ url: URL, fault: Int32) throws {
        create(url, "CREATE TABLE books(x); INSERT INTO books VALUES('old'); CREATE TABLE state(updated); INSERT INTO state VALUES(0)")
        let before = try Data(contentsOf: url)
        var handle: OpaquePointer?
        precondition(sqlite3_open(url.path, &handle) == SQLITE_OK)
        let db = handle!
        do {
            try ArchiveDatabaseTools.withTransaction(db: db) {
                precondition(sqlite3_exec(db, "UPDATE state SET updated=1; DELETE FROM books", nil, nil, nil) == SQLITE_OK)
                if fault == SQLITE_FULL {
                    precondition(sqlite3_exec(db, "PRAGMA max_page_count=3", nil, nil, nil) == SQLITE_OK)
                } else {
                    sqlite3_progress_handler(db, 500, { _ in 1 }, nil)
                }
                let rc = sqlite3_exec(db, """
                    WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<1000)
                    INSERT INTO books SELECT zeroblob(100) FROM n
                    """, nil, nil, nil)
                sqlite3_progress_handler(db, 0, nil, nil)
                precondition(rc == fault)
                throw NSError(domain: "SQLite", code: Int(rc))
            }
        } catch { precondition((error as NSError).code == Int(fault)) }
        precondition(sqlite3_close(db) == SQLITE_OK)
        let after = try Data(contentsOf: url)
        precondition(before == after)
        try verify(url, "SELECT 1 FROM state WHERE updated=0")
        print("PASS SQLite fault \(fault) restores data and marker in the archive transaction")
    }
}
