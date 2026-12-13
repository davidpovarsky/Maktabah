import Foundation
import SQLite3

// Deterministic component boundaries, not native UI or production-database evidence.
enum BackendID { case otzaria, sefaria, sefariaEmbedded }
enum TextPosition { case legacyLine(Int), canonicalRef(String) }
struct TextLocator { let backend: BackendID; let workKey: String; let position: TextPosition }
struct LibraryReaderDestination { let sectionLocator: TextLocator }
struct OtzariaLinkedSource { let linkedBookId: Int; let linkedLineId: Int; let linkedLineIndex: Int }
enum OtzariaBackendActivation { static let isActive = true }
final class BackendCoordinator { static let shared = BackendCoordinator(); var activeBackendID = BackendID.otzaria }
final class OtzariaFileLogger { static let shared = OtzariaFileLogger(); func log(_ text: String) {} }
struct FixtureError: Error { let message: String }

struct Row {
    let statement: OpaquePointer
    func int(at index: Int) -> Int { Int(sqlite3_column_int64(statement, Int32(index))) }
    func string(at index: Int) -> String? {
        sqlite3_column_text(statement, Int32(index)).map { String(cString: $0) }
    }
    func isNull(at index: Int) -> Bool { sqlite3_column_type(statement, Int32(index)) == SQLITE_NULL }
}

final class FixtureDatabase {
    let handle: OpaquePointer
    init() throws {
        var db: OpaquePointer?
        guard sqlite3_open(":memory:", &db) == SQLITE_OK, let db else {
            throw FixtureError(message: "Cannot open in-memory SQLite")
        }
        handle = db
        try execute("""
            CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT, categoryId INTEGER,
              heShortDesc TEXT, orderIndex INTEGER, totalLines INTEGER, filePath TEXT);
            CREATE TABLE book_author(bookId INTEGER, authorId INTEGER);
            INSERT INTO book VALUES(7,'Canonical',1,'',0,50,'/ספריה/בראשית.txt');
            INSERT INTO book VALUES(8,'Legacy',1,'',1,50,'ספריה/שמות.txt');
            INSERT INTO book VALUES(9,'Duplicate A',1,'',2,50,'ספריה/duplicate.txt');
            INSERT INTO book VALUES(10,'Duplicate B',1,'',3,50,'/ספריה/duplicate.txt');
            INSERT INTO book VALUES(11,'Conflicting path',1,'',4,50,'book:8');
            """)
    }
    deinit { sqlite3_close(handle) }
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
            throw FixtureError(message: String(cString: sqlite3_errmsg(handle)))
        }
    }
    func fetch<T>(query: String, parameters: [Any], _ transform: (Row) throws -> T) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, query, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw FixtureError(message: String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        for (index, parameter) in parameters.enumerated() {
            let status: Int32
            if let value = parameter as? Int {
                status = sqlite3_bind_int64(statement, Int32(index + 1), Int64(value))
            } else if let value = parameter as? String {
                status = sqlite3_bind_text(statement, Int32(index + 1), value, -1,
                    unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else { throw FixtureError(message: "Unsupported SQL parameter") }
            guard status == SQLITE_OK else { throw FixtureError(message: "SQL bind failed") }
        }
        var result: [T] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return result }
            guard status == SQLITE_ROW else { throw FixtureError(message: String(cString: sqlite3_errmsg(handle))) }
            result.append(try transform(Row(statement: statement)))
        }
    }
}

enum OtzariaBookSchemaCompatibility {
    struct Projection { let filePath = "b.filePath" }
    static func projection(in database: FixtureDatabase) throws -> Projection { Projection() }
}
final class BooksData {
    let id: Int; let book: String; let backendLocator: TextLocator?
    var catId = 0; var orderIndex: Int?; var totalLines: Int?; var pdfCs = 0
    init(id: Int, book: String, archive: Int, muallif: Int, bithoqoh: String,
         info: String, backendLocator: TextLocator, backendSearchPath: String?) {
        self.id = id; self.book = book; self.backendLocator = backendLocator
    }
}
final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    let lock = NSLock()
    var database: FixtureDatabase!
    func requireDatabase() throws -> FixtureDatabase { database }
    func withDatabase<T>(_ body: (FixtureDatabase) throws -> T) throws -> T { try body(database) }
    // ORIGINAL_BOOK_RESOLVER
}
final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var booksById: [Int: BooksData] { [:] }
    func getBook(_ ids: [Int]) -> [BooksData] { ids.compactMap { try? OtzariaMaktabahBridge.shared.fetchBook(byId: $0) } }
}
enum SefariaRef { static func workKey(from: String, knownTitles: [String]) -> String? { nil } }
enum ReaderDestinationResolver {
    struct Result { let sectionLocator: TextLocator; let destination: LibraryReaderDestination }
    static func resolve(locator: TextLocator) -> Result {
        .init(sectionLocator: locator, destination: .init(sectionLocator: locator))
    }
}
enum MaktabahBackendAdapter {
    static func resolveBook(for locator: TextLocator, in library: LibraryDataManager) -> BooksData? { nil }
}
final class LegacyIdentityRegistry {
    static let shared = LegacyIdentityRegistry()
    func id(for locator: TextLocator) throws -> Int { 1 }
}
final class ReaderViewModel {
    let currentBook: BooksData
    init(book: BooksData) { currentBook = book }
    func saveCurrentState() {}
    func loadInitialContent(initialContentId: Int?) {}
    func loadBackendContent(_ destination: LibraryReaderDestination) {}
}
struct ReaderTab { let id: UUID; let book: BooksData; let initialContentId: Int?; let viewModel: ReaderViewModel }
final class iOSNavigationManager {
    enum Mode { case viewer }
    struct Alert { let title: String; let message: String }
    var alertMessage: Alert?
    var openTabs: [ReaderTab] = []; var activeTabId: UUID?; var selectedContentId: Int?; var selectedBook: BooksData?
    func switchToMode(_ mode: Mode) {}
}
#if os(Linux)
extension String { init(localized: String) { self = localized } }
#endif

// ORIGINAL_LINKED_SOURCE_EXTENSION

@main struct LinkedSourceChecks {
    static func main() throws {
        OtzariaMaktabahBridge.shared.database = try FixtureDatabase()
        var passed = 0; var failed = 0
        func check(_ name: String, _ result: @autoclosure () -> Bool) {
            if result() { passed += 1; print("PASS \(name)") }
            else { failed += 1; print("FAIL \(name)") }
        }
        func route(_ name: String, _ key: String, _ position: TextPosition = .legacyLine(23),
                   backend: BackendID = .otzaria, expected: Int?) {
            let navigation = iOSNavigationManager()
            navigation.openTorahInspectorLocationInNewTab(.init(backend: backend, workKey: key, position: position))
            if let expected {
                check(name, navigation.openTabs.count == 1 && navigation.selectedBook?.id == expected
                    && navigation.selectedContentId == 23 && navigation.activeTabId == navigation.openTabs.first?.id)
            } else { check(name, navigation.openTabs.isEmpty && navigation.activeTabId == nil && navigation.selectedBook == nil) }
        }
        route("canonical filePath opens correct book and line", "/ספריה/בראשית.txt", expected: 7)
        route("normalized filePath opens correct book", "  ספריה/בראשית.txt \n", expected: 7)
        route("legacy book:id retained", "book:7", expected: 7)
        route("legacy numeric id retained", "7", expected: 7)
        route("unknown path opens nothing", "missing/file.txt", expected: nil)
        route("ambiguous filePath opens nothing", "ספריה/duplicate.txt", expected: nil)
        route("id and filePath collision opens nothing", "book:8", expected: nil)
        route("negative line opens nothing", "book:7", .legacyLine(-1), expected: nil)
        route("wrong backend opens nothing", "book:7", backend: .sefaria, expected: nil)
        route("wrong position kind opens nothing", "book:7", .canonicalRef("Genesis 1:1"), expected: nil)
        let mismatch = try OtzariaMaktabahBridge.shared.resolveBook(stableKey: "/ספריה/בראשית.txt", expectedBookId: 8)
        check("original resolver rejects expected-id mismatch", mismatch == nil)
        print("SUMMARY passed=\(passed) failed=\(failed)")
        if failed > 0 { exit(1) }
    }
}
