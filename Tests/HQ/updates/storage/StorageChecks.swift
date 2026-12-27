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
        let bundle = BundleEntry()
        let main = root.appendingPathComponent("main.sqlite")
        let special = root.appendingPathComponent("special.sqlite")
        create(main, "CREATE TABLE '0bok'(bkid, bver); INSERT INTO '0bok' VALUES(7,1)")
        create(special, "CREATE TABLE Auth(authid, oVer); INSERT INTO Auth VALUES(1,1)")
        let catalog = CatalogSQLiteWriter()
        var bypasses = [String]()
        for active in BackendID.allCases {
            BackendCoordinator.shared.activeBackendID = active
            fixturePersistedBackend = active.rawValue
            if (try? await DownloadEntry().ensureBookDownloaded(bookId: 7)) != nil { bypasses.append("cache") }
            let book = BooksData(id: 7, archive: 1, backendLocator: nil)
            if (try? await bundle.writeBundleBookToArchive(book, callbacks: .init())) != nil { bypasses.append("bundle") }
            if (try? catalog.fetchAllBookVersions()) != nil { bypasses.append("catalog") }
            if (try? catalog.authorNeedsUpdate(authId: 1, newVersion: 2)) != nil { bypasses.append("author") }
            if (try? catalog.bookNeedsUpdate(id: 7, newVersion: 2)) != nil { bypasses.append("version") }
        }
        let completed = [BooksData(id: 7, archive: 1, backendLocator: nil)]
        let isolated = BundleEntry(configProvider: LiveConfigurationProvider().current)
        await isolated.finalizeBatchBundleIntegrations(completed)
        precondition(fixtureInvalidated && fixtureMarkedCurrent)
        fixtureInvalidated = false
        fixtureMarkedCurrent = false
        BackendCoordinator.shared.activeBackendID = .otzaria
        fixturePersistedBackend = BackendID.otzaria.rawValue
        await bundle.finalizeBatchBundleIntegrations(completed)
        precondition(!fixtureInvalidated && !fixtureMarkedCurrent, "Stale bundle updated caches or published integration")
        let stale = StagedOnlineApplyReceipt(result: .init(bookId: 7, catId: 1, action: .updated),
                                             oldArchiveId: 1, newArchiveId: 1)
        BackendCoordinator.shared.activeBackendID = .otzaria
        try? await bundle.finalizeBatchOnlineUpdates([stale])
        if fixtureMarkedCurrent { bypasses.append("published stale receipt") }
        bundle.archiveEngine.markPendingVacuum(archiveId: 1)
        await bundle.vacuumPendingArchives()
        if bundle.archiveEngine.pendingVacuumArchiveIdsSnapshot().isEmpty { bypasses.append("lost pending vacuum") }
        let missing = root.appendingPathComponent("2.sqlite")
        do {
            try await ArchiveWriteCoordinator.shared.withWriteLease(archiveIds: [2], bookIds: [7]) { lease in
                try await bundle.archiveEngine.integrateDownloadedBook(bookId: 7, archiveId: 2, sourceURL: source, lease: lease)
            }
        } catch MaayanotBookUpdateSafety.Failure.unsupportedBackend { }
        if FileManager.default.fileExists(atPath: missing.path) { bypasses.append("created archive") }
        let files = [archive, fts, main, special]
        let baseline = try files.map { try Data(contentsOf: $0) }
        if (try? catalog.deleteBook(id: 7)) != nil { bypasses.append("delete") }
        try await ArchiveWriteCoordinator.shared.withWriteLease(archiveIds: [1], bookIds: [7]) { lease in
            bundle.archiveEngine.vacuumArchive(archiveId: 1, lease: lease)
            try? bundle.archiveEngine.removeBookTables(bookId: 7, archiveId: 1, markVacuum: false, lease: lease)
        }
        for (url, data) in zip(files, baseline) where (try? Data(contentsOf: url)) != data {
            bypasses.append(url.lastPathComponent)
        }
        precondition(bypasses.isEmpty, "Foreign paths reached: \(bypasses)")
        print("PASS stale cache, bundle integration, missing archive and version reads blocked on all sources")
        let writer = CatalogSQLiteWriter(configProvider: LiveConfigurationProvider().current)
        let metadata = root.appendingPathComponent("metadata.sqlite")
        create(metadata, """
            CREATE TABLE main_update(bkid,bk,cat,betaka,inf,authno,archive,TafseerNam,bVer,link);
            INSERT INTO main_update VALUES(7,'book',1,'','',1,1,'',2,'a'),
              (8,'bad',1,'','',1,1,'','2junk','a'), (9,'bad',1,'','',1,1,'',NULL,'a'),
              (10,'bad',1,'','',1,99,'',2,'a');
            """)
        let valid = try writer.readBookMetadata(from: metadata, fallbackBookId: 7)
        precondition(valid?.bVer == 2)
        var unsafe = [String]()
        create(metadata, """
            CREATE TABLE Auth(authid,auth,inf,Lng,HigriD,oVer);
            INSERT INTO Auth VALUES(1,'name','','','',7);
            """)
        let correct = try writer.fetchAuthorRow(from: metadata, authId: 1, expectedVersion: 7)
        precondition(correct?.oVer == 7)
        if (try? writer.fetchAuthorRow(from: metadata, authId: 1, expectedVersion: 2)) != nil {
            unsafe.append("wrong author release")
        }
        for id in 8...10 {
            if let row = try? writer.readBookMetadata(from: metadata, fallbackBookId: id),
               row.bVer == (id == 9 ? 0 : 2), row.archive > 0 {
                unsafe.append("coerced metadata \(id)")
            }
        }
        let matches = try writer.bookNeedsUpdate(id: 7, newVersion: 1)
        let missingBook = try writer.bookNeedsUpdate(id: 9, newVersion: 1)
        let newer = try writer.authorNeedsUpdate(authId: 1, newVersion: 2)
        precondition(!matches && missingBook && newer)
        create(main, "UPDATE '0bok' SET bver='2junk'")
        create(special, "DROP TABLE Auth")
        let corrupt = try [main, special, metadata].map { try Data(contentsOf: $0) }
        if (try? writer.fetchAllBookVersions()) != nil { unsafe.append("bad catalog") }
        if (try? writer.bookNeedsUpdate(id: 7, newVersion: 2)) != nil { unsafe.append("bad version") }
        if (try? writer.authorNeedsUpdate(authId: 1, newVersion: 2)) != nil { unsafe.append("missing Auth") }
        let unchanged = try [main, special, metadata].map { try Data(contentsOf: $0) }
        precondition(unsafe.isEmpty && unchanged == corrupt, "Accepted invalid versions: \(unsafe)")
        print("PASS malformed and absent versions, invalid archive and missing Auth fail closed")
        create(main, "UPDATE '0bok' SET bver=NULL")
        let unknown = try writer.fetchAllBookVersions()
        let eligible = try writer.bookNeedsUpdate(id: 7, newVersion: 2)
        precondition(unknown[7] == .some(nil) && eligible)
        create(main, "INSERT INTO '0bok' VALUES(7,2)")
        create(special, "CREATE TABLE Auth(authid, oVer); INSERT INTO Auth VALUES(1,1),(1,2)")
        create(metadata, """
            INSERT INTO main_update VALUES(7,'other',1,'','',1,1,'',3,'b');
            INSERT INTO Auth VALUES(1,'other','','','',8);
            """)
        let duplicates = try [main, special, metadata].map { try Data(contentsOf: $0) }
        var ambiguous = [String]()
        if (try? writer.fetchAllBookVersions()) != nil { ambiguous.append("list") }
        if (try? writer.bookNeedsUpdate(id: 7, newVersion: 2)) != nil { ambiguous.append("book") }
        if (try? writer.authorNeedsUpdate(authId: 1, newVersion: 2)) != nil { ambiguous.append("author") }
        if (try? writer.readBookMetadata(from: metadata, fallbackBookId: 7)) != nil { ambiguous.append("downloaded book") }
        if (try? writer.fetchAuthorRow(from: metadata, authId: 1, expectedVersion: 7)) != nil { ambiguous.append("downloaded author") }
        let afterDuplicates = try [main, special, metadata].map { try Data(contentsOf: $0) }
        precondition(ambiguous.isEmpty && duplicates == afterDuplicates, "Accepted duplicate IDs: \(ambiguous)")
        print("PASS duplicate installed and downloaded revisions are rejected without changing files")
        let content = "(id, nass, page, part)"
        var accepted = [String]()
        for (name, sql) in [
            ("foreign", "CREATE TABLE book(id, title); CREATE TABLE text(id, content)"),
            ("missing", "CREATE TABLE line(id)"),
            ("columns", "CREATE TABLE b1(id, title)"),
            ("mismatch", "CREATE TABLE b1\(content); CREATE TABLE t2(id, tit, lvl, sub)"),
            ("ambiguous", "CREATE TABLE b1\(content); CREATE TABLE b2\(content)"),
            ("collision", "CREATE TABLE b1\(content); CREATE TABLE t1(id, tit, lvl, sub); CREATE VIEW t7 AS SELECT 1")
        ] {
            let url = root.appendingPathComponent(name)
            create(url, sql)
            let before = try Data(contentsOf: url)
            do {
                try engine.renameTablesIfNeeded(at: url, to: 7)
                accepted.append(name)
            } catch {}
            let after = try Data(contentsOf: url)
            if before != after { accepted.append("changed \(name)") }
        }
        precondition(accepted.isEmpty, "Unsafe staging: \(accepted)")
        let generic = root.appendingPathComponent("generic")
        create(generic, "CREATE TABLE b\(content); CREATE TABLE t(id,tit,lvl,sub)")
        try engine.renameTablesIfNeeded(at: generic, to: 7)
        try verify(generic, "SELECT 1 FROM sqlite_master WHERE name='b7'")
        try verify(generic, "SELECT 1 FROM sqlite_master WHERE name='t7'")
        try engine.renameTablesIfNeeded(at: source, to: 7)
        print("PASS staging rejects unrelated or ambiguous tables and rolls back a second rename failure")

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
