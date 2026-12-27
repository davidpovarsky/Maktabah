import Foundation
import SQLite3

// Run from the repository root. Use the single-book query with inline line
// content and the same 32-bit column read as SQLiteRow.int(at:).
@main
enum ImportedSearchPageTests {
    static func main() throws {
        let source = try String(contentsOfFile: "Source/Otzaria/Reading/OtzariaMaayanotBridge+LineAnchors.swift", encoding: .utf8)
        let start = source.range(of: "SELECT l.lineIndex, COALESCE(l.heRef")!.lowerBound
        let query = source[start...].components(separatedBy: "\"\"\"")[0]
            .replacingOccurrences(of: #"\(content.expression)"#, with: "l.content")
            .replacingOccurrences(of: #"\(content.join)"#, with: "")
        var db: OpaquePointer?
        precondition(sqlite3_open(":memory:", &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let setup = """
            CREATE TABLE line(bookId INTEGER, lineIndex INTEGER, heRef TEXT, content TEXT);
            WITH RECURSIVE n(x) AS (VALUES(0) UNION ALL SELECT x+1 FROM n WHERE x < 500)
            INSERT INTO line SELECT 7,x,NULL,'דבר' FROM n;
            INSERT INTO line VALUES (7,2147483647,NULL,'סוף'),(7,2147483648,NULL,'חריג'),
                                    (8,0,NULL,'אחר'),(8,'bad',NULL,'שגוי');
            """
        precondition(sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK)
        var failed = false
        for (book, expected) in [(7, Array(0...500) + [Int(Int32.max)]), (8, [0])] {
            var indexes: [Int] = []
            var next = 0
            // Allow two data pages and a final empty read. Never spin on a regression.
            for _ in 0..<3 {
                var stmt: OpaquePointer?
                precondition(sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK)
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_int(stmt, 1, Int32(book))
                sqlite3_bind_int64(stmt, 2, Int64(next))
                var result = sqlite3_step(stmt)
                if result == SQLITE_DONE { break }
                while result == SQLITE_ROW {
                    indexes.append(Int(sqlite3_column_int(stmt, 0)))
                    result = sqlite3_step(stmt)
                }
                precondition(result == SQLITE_DONE)
                let cursor = indexes.last! + 1
                if cursor <= next {
                    print("FAIL book \(book), cursor \(next) -> \(cursor)")
                    failed = true
                    break
                }
                next = cursor
            }
            if indexes != expected { failed = true }
        }
        if failed { exit(1) }
        print("PASS paging across gaps, 32-bit limit, oversized and nonnumeric indexes")
    }
}
