import Foundation
import OtzariaActionCore

private struct Failure: Error { let message: String }
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw Failure(message: message) }
}
private func invalidLocator(_ operation: () throws -> Void) throws {
    do { try operation() }
    catch LibraryBackendError.invalidLocator { return }
    throw Failure(message: "Expected the original invalid-locator refusal")
}
private func invalidProjection(_ operation: () throws -> Void) throws {
    do { try operation() }
    catch ActionPortError.invalidResponse { return }
    throw Failure(message: "Expected the unchanged strict Action projection refusal")
}
private struct Check: Codable {
    let name: String
    let status: String
    let error: String?
}
private final class Checks {
    var rows: [Check] = []
    func run(_ name: String, _ operation: () throws -> Void) {
        do {
            try operation()
            rows.append(.init(name: name, status: "PASS", error: nil))
            print("PASS \(name)")
        } catch {
            rows.append(.init(name: name, status: "FAIL", error: String(describing: error)))
            print("FAIL \(name): \(error)")
        }
    }
}

@main
private struct OriginalRecordIdentityChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else { throw Failure(message: "Expected owned database and result paths") }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let database = try SQLiteDatabase(path: directory.appendingPathComponent("original-records.sqlite").path)
        try database.execute(query: """
            CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT NOT NULL, categoryId INTEGER,
              orderIndex INTEGER, totalLines INTEGER, heShortDesc TEXT, filePath TEXT, fileType TEXT)
            """)
        try database.execute(query: "CREATE TABLE book_author(bookId INTEGER, authorId INTEGER)")
        let stableKey = "מקרא/תורה/בראשית.txt"
        let otherKey = "מקרא/תורה/שמות.txt"
        for row in [(1, "בראשית", stableKey), (2, "ספר ללא נתיב", ""), (3, "שמות", otherKey)] {
            try database.execute(query: """
                INSERT INTO book(id,title,categoryId,orderIndex,totalLines,heShortDesc,filePath,fileType)
                VALUES(?,?,7,?,300,'',?,'txt')
                """, parameters: [row.0, row.1, row.0, row.2])
        }
        let bridge = OtzariaMaktabahBridge(database: database)
        let originalBooks = try bridge.fetchAllBooks()
        let works = try originalBooks.map { book -> LibraryWork in
            guard let locator = book.backendLocator else { throw Failure(message: "Original record omitted its catalog locator") }
            return LibraryWork(locator: locator, title: book.book, heTitle: nil, categories: [], description: nil)
        }
        func raw(_ key: String, line: Int = 147, backend: BackendID = .otzaria) -> TextLocator {
            TextLocator(backend: backend, workKey: key, position: .legacyLine(line))
        }
        func locate(_ book: Int, _ key: String?, line: Int = 147) throws -> TextLocator {
            try OtzariaSearchHitIdentity.locator(bookID: book, lineIndex: line,
                rawLocator: key.map { raw($0, line: line) },
                resolveBook: { try bridge.resolveBook(stableKey: $0, expectedBookId: 0) })
        }
        func page(_ locator: TextLocator) -> LibrarySearchPage {
            .init(hits: [.init(locator: locator, displayRef: "מקור 147", heRef: "מקור 147",
                              snippet: "קטע מקורי שלא משתנה", score: 0.75)], total: 9, nextOffset: 1)
        }
        let global = ActionSearchQuery(backend: .otzaria, text: "מקורי", limit: 25)
        let scoped = ActionSearchQuery(backend: .otzaria, text: "מקורי",
            scopeWorkRefs: [.init(backend: .otzaria, workKey: stableKey)], limit: 25)
        let checks = Checks()

        checks.run("original_numeric_search_key_reproduces_catalog_rejection") {
            try require(originalBooks.first(where: { $0.id == 1 })?.backendLocator?.workKey == stableKey,
                        "The actual original catalog SQL did not choose its nonempty filePath")
            try invalidProjection { _ = try ActionLibraryProjection.searchPage(page(raw("book:1")), query: global, works: works) }
        }
        checks.run("stable_path_and_numeric_alias_keep_original_line") {
            let alias = raw("book:1")
            let normalized = try OtzariaSearchHitIdentity.locator(bookID: 1, lineIndex: 147, rawLocator: alias,
                resolveBook: { try bridge.resolveBook(stableKey: $0, expectedBookId: 0) })
            let direct = try locate(1, stableKey)
            try require(normalized == raw(stableKey) && direct == normalized,
                        "Canonical original record or exact line changed")
            try require(alias == raw("book:1"), "Raw provider locator was mutated")
            let output = try ActionLibraryProjection.searchPage(page(normalized), query: global, works: works)
            try require(output.hits.first?.locator.workKey == stableKey && output.hits.first?.locator.position == .legacyLine(147),
                        "Actual Action projection lost source identity")
        }
        checks.run("empty_file_path_retains_original_numeric_fallback") {
            let locator = try locate(2, nil, line: 93)
            try require(locator == raw("book:2", line: 93), "Original catalog fallback changed")
            let output = try ActionLibraryProjection.searchPage(page(locator), query: global, works: works)
            try require(output.hits.first?.locator.workKey == "book:2", "Fallback record was dropped")
        }
        checks.run("canonical_scoped_hit_preserves_cursor_and_snippet") {
            let source = page(try locate(1, "book:1"))
            let output = try ActionLibraryProjection.searchPage(source, query: scoped, works: works)
            try require(output.hits.count == 1 && output.hits[0].title == "בראשית",
                        "The original scoped record was not admitted")
            try require(output.nextOffset == source.nextOffset && output.total == source.total &&
                        output.hits[0].snippet == source.hits[0].snippet,
                        "Source pagination, total or snippet changed")
        }
        checks.run("wrong_book_unknown_key_and_missing_record_are_rejected") {
            for key in ["book:2", otherKey, "missing/canonical/path", "book:9999"] {
                try invalidLocator { _ = try locate(1, key) }
            }
            try invalidLocator { _ = try locate(9999, nil) }
            // The expected-ID fallback in the original resolver is deliberately
            // not an identity proof for a conflicting supplied raw key.
            let fallback = try bridge.resolveBook(stableKey: "book:2", expectedBookId: 1)
            try require(fallback?.id == 1, "The control no longer exercises the original resolver's fallback")
        }
        checks.run("foreign_backend_wrong_line_and_invalid_numbers_are_rejected") {
            for locator in [raw("book:1", backend: .sefaria), raw("book:1", line: 148),
                            TextLocator(backend: .otzaria, workKey: "book:1", position: .canonicalRef("Genesis 1"))] {
                try invalidLocator {
                    _ = try OtzariaSearchHitIdentity.locator(bookID: 1, lineIndex: 147, rawLocator: locator,
                        resolveBook: { try bridge.resolveBook(stableKey: $0, expectedBookId: 0) })
                }
            }
            try invalidLocator { _ = try locate(0, nil) }
            try invalidLocator { _ = try locate(1, nil, line: -1) }
        }
        checks.run("canonical_collision_is_rejected_by_original_resolver") {
            for id in [4, 5] {
                try database.execute(query: "INSERT INTO book(id,title,categoryId,filePath,fileType) VALUES(?,'duplicate',7,'duplicate/path','txt')",
                                     parameters: [id])
            }
            let exact = try bridge.resolveBook(stableKey: "book:4", expectedBookId: 0)
            try require(exact?.id == 4, "Numeric original record did not exist")
            try invalidLocator { _ = try locate(4, "book:4") }
        }
        checks.run("strict_catalog_and_scope_checks_are_unchanged") {
            try invalidProjection { _ = try ActionLibraryProjection.searchPage(page(raw("unknown")), query: global, works: works) }
            let other = page(try locate(3, "book:3"))
            try invalidProjection { _ = try ActionLibraryProjection.searchPage(other, query: scoped, works: works) }
        }
        checks.run("original_generation_retirement_prevents_result_publication") {
            let generation = bridge.generationSnapshot()
            var changed = false
            do {
                _ = try bridge.withDatabase { _ in
                    guard generation == bridge.generationSnapshot() else { throw CancellationError() }
                    return try OtzariaSearchHitIdentity.locator(bookID: 1, lineIndex: 147, rawLocator: raw("book:1"),
                        resolveBook: { key in
                            let result = try bridge.resolveBook(stableKey: key, expectedBookId: 0)
                            if !changed { changed = true; bridge.retireObservedGeneration() }
                            return result
                        })
                }
            } catch is CancellationError {
                try require(changed, "The source generation did not actually retire")
                return
            }
            throw Failure(message: "A retired original database generation published a result")
        }

        struct Report: Codable {
            let scope: String
            let actualSQLite: Bool
            let originalReadMethods: Bool
            let fullApplicationBootstrap: Bool
            let actualSearchEngine: Bool
            let nativeUI: Bool
            let checks: [Check]
        }
        let report = Report(scope: "ORIGINAL_SQLITE_RECORD_IDENTITY_COMPONENT", actualSQLite: true,
            originalReadMethods: true, fullApplicationBootstrap: false, actualSearchEngine: false,
            nativeUI: false, checks: checks.rows)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
        guard checks.rows.count == 9 && checks.rows.allSatisfy({ $0.status == "PASS" }) else {
            throw Failure(message: "Original record identity controls failed")
        }
    }
}
