import Foundation
import SQLite3
import Testing
@testable import Maayanot

struct ImportedCatalogTests {
    @Test func separateLinkSummary() async throws {
        try await check("""
            CREATE TABLE book_has_links(bookId INTEGER PRIMARY KEY, hasSourceLinks INTEGER, hasTargetLinks INTEGER);
            INSERT INTO book_has_links VALUES (1,1,0),(2,0,1),(3,0,0);
            """, expected: [true, true, false, false])
    }

    @Test func mixedLinkFlags() async throws {
        try await check("""
            ALTER TABLE book ADD COLUMN hasCommentaryConnection INTEGER;
            UPDATE book SET hasCommentaryConnection = 1 WHERE id = 1;
            CREATE TABLE book_has_links(bookId INTEGER, hasTargetLinks INTEGER);
            INSERT INTO book_has_links VALUES (2,1),(2,1),(3,0);
            """, expected: [true, true, false, false])
    }

    @Test func noLinkHints() async throws {
        try await check("", expected: [false, false, false, false])
    }

    @Test func originalLinkFlags() async throws {
        try await check("""
            ALTER TABLE book ADD COLUMN hasTargumConnection INTEGER;
            ALTER TABLE book ADD COLUMN hasReferenceConnection INTEGER;
            ALTER TABLE book ADD COLUMN hasSourceConnection INTEGER;
            ALTER TABLE book ADD COLUMN hasCommentaryConnection INTEGER;
            ALTER TABLE book ADD COLUMN hasOtherConnection INTEGER;
            UPDATE book SET hasOtherConnection = 1 WHERE id = 3;
            """, expected: [false, false, true, false])
    }

    private func check(_ flags: String, expected: [Bool]) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        let sql = """
            CREATE TABLE category(id INTEGER, parentId INTEGER, title TEXT, level INTEGER, orderIndex INTEGER);
            INSERT INTO category VALUES (1,NULL,'Synthetic',0,0);
            CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT, categoryId INTEGER, orderIndex INTEGER,
                              totalLines INTEGER, heShortDesc TEXT, fileType TEXT);
            INSERT INTO book VALUES (1,'A',1,1,1,NULL,'txt'),(2,'B',1,2,1,NULL,'txt'),
                (3,'C',1,3,1,NULL,'txt'),(4,'D',1,4,1,NULL,'txt'),(5,'E',1,5,0,NULL,'url');
            \(flags)
            """
        let result = sqlite3_exec(db, sql, nil, nil, nil)
        sqlite3_close(db)
        try #require(result == SQLITE_OK)
        let original = try Data(contentsOf: url)
        let connection = try OtzariaSQLiteConnection.openReadOnly(url: url)
        defer { connection.close() }
        let catalog = try await OtzariaSQLiteLibraryRepository(database: connection).loadLibrary()
        #expect(catalog.books.map(\.id) == [1, 2, 3, 4])
        #expect(catalog.books.map(\.hasLinks) == expected)
        #expect(try Data(contentsOf: url) == original)
    }
}
