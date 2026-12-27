import Foundation
import SQLite3

// Run from the repository root with Swift and SQLite3. Use the bridge's actual
// query so the fixture needs neither a selected library nor an app process.
@main
enum ImportedHeadingTests {
    static func main() throws {
        let source = try String(contentsOfFile: "Source/Otzaria/Reading/OtzariaMaayanotBridge+LineAnchors.swift", encoding: .utf8)
        let start = source.range(of: "WITH RECURSIVE path(")!.lowerBound
        let query = String(source[start...].components(separatedBy: "\"\"\"")[0])
        var handle: OpaquePointer?
        precondition(sqlite3_open(":memory:", &handle) == SQLITE_OK)
        defer { sqlite3_close(handle) }
        let setup = """
            CREATE TABLE line(id INTEGER PRIMARY KEY, bookId, lineIndex);
            CREATE TABLE line_toc(lineId, tocEntryId);
            CREATE TABLE tocEntry(id INTEGER PRIMARY KEY, bookId, parentId, textId, level);
            CREATE TABLE tocText(id INTEGER PRIMARY KEY, text);
            INSERT INTO line VALUES (1,7,1),(2,7,2),(3,7,3),(4,7,4);
            INSERT INTO line_toc VALUES (1,11),(2,21),(3,31),(4,40);
            INSERT INTO tocEntry VALUES (10,7,NULL,1,1),(11,7,10,2,2),
                (20,7,21,1,1),(21,7,20,2,2),(31,7,40,2,2),(40,8,NULL,3,1);
            INSERT INTO tocText VALUES (1,'פרק'),(2,'סעיף'),(3,'ספר אחר');
            """
        precondition(sqlite3_exec(handle, setup, nil, nil, nil) == SQLITE_OK)
        var failures = 0
        for (line, expected) in [(1, ["פרק", "סעיף"]), (2, ["פרק", "סעיף"]), (3, ["סעיף"]), (4, [])] {
            var stmt: OpaquePointer?
            precondition(sqlite3_prepare_v2(handle, query, -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, 7)
            sqlite3_bind_int(stmt, 2, Int32(line))
            // A cycle must fail the test promptly even when ORDER BY precedes LIMIT.
            sqlite3_progress_handler(handle, 50_000, { _ in 1 }, nil)
            var headings: [String] = []
            var result = sqlite3_step(stmt)
            while result == SQLITE_ROW {
                headings.append(String(cString: sqlite3_column_text(stmt, 0)))
                result = sqlite3_step(stmt)
            }
            if result != SQLITE_DONE || headings != expected {
                print("FAIL line \(line), SQLite \(result), headings \(headings)")
                failures += 1
            }
        }
        if failures > 0 { exit(1) }
        print("PASS ordinary, cyclic, foreign parent and foreign heading")
    }
}
