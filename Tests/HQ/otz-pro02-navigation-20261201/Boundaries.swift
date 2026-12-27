import Foundation
import Observation

// Explicit boundaries for the exact original methods compiled beside this file.
// No UIKit, real content corpus, renderer or application acceptance is claimed.
enum LibrarySearchMode { case phrase, contains, or, near }
protocol CopyableResult {
    var bookTitle: String { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}
extension NSAttributedString {
    func archivedData() throws -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        String(data: data, encoding: .utf8).map(NSAttributedString.init(string:))
    }
}
extension String { func convertToArabicDigits() -> String { self } }
extension UserDefaults { var recordSearchHistory: Bool { false } }

enum RegressionStorage {
    static let suite = "otz-pro02-navigation-" + String(ProcessInfo.processInfo.processIdentifier)
}
@MainActor final class BooksData {
    let id: Int
    let book: String
    let archive = "Regression"
    let backendLocator: TextLocator?
    init(id: Int = 1, locator: TextLocator) {
        self.id = id; book = locator.workKey; backendLocator = locator
    }
}
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var books: [BooksData] = []
    func getBook(_ ids: [Int]) -> [BooksData] { books.filter { ids.contains($0.id) } }
}
struct LibraryTextSection: Sendable {
    var segments: [QualifiedEntry] {
        guard case .canonicalRef(let ref) = locator.position, locator.archiveSelection == nil else {
            return [QualifiedEntry(locator: locator)]
        }
        return (1...10).map { index in
            QualifiedEntry(locator: TextLocator(backend: locator.backend, workKey: locator.workKey,
                                                position: .canonicalRef(ref + ":" + String(index))))
        }
    }
    let locator: TextLocator
    let body: String
}
struct LibraryReaderRenderModel: Sendable { let body: String }
struct BookContent: Sendable {
    let id: Int
    let nash: String
    let backendLocator: TextLocator
}
actor HeldSectionBoundary {
    private var holdNext = false
    private var held: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?
    private(set) var requests: [TextLocator] = []
    private(set) var cancellationObserved: [Bool] = []
    func reset() {
        precondition(held == nil && arrival == nil)
        holdNext = false; requests = []; cancellationObserved = []
    }
    func holdNextSection() { holdNext = true }
    func fetch(_ locator: TextLocator) async -> LibraryTextSection {
        requests.append(locator)
        let body = "body#" + String(requests.count) + ":" + locator.persistenceKey
        if holdNext {
            holdNext = false
            await withCheckedContinuation { continuation in
                precondition(held == nil)
                held = continuation; arrival?.resume(); arrival = nil
            }
        }
        // Deliberately return even if cancelled, so original rejection is tested.
        cancellationObserved.append(Task.isCancelled)
        return LibraryTextSection(locator: locator, body: body)
    }
    func waitUntilHeld() async {
        if held != nil { return }
        await withCheckedContinuation { arrival = $0 }
    }
    func releaseHeld() { let pending = held; held = nil; pending?.resume() }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .sefaria
    var generation: UInt64 = 1
    let boundary = HeldSectionBoundary()
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        await boundary.fetch(locator)
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        [LibraryNavigationItem(locator: work.locator, title: work.title, index: 0)]
    }
}
@MainActor enum MaayanotBackendAdapter {
    static func resolveBook(for locator: TextLocator, in manager: LibraryDataManager) -> BooksData? {
        manager.books.first { $0.backendLocator?.backend == locator.backend && $0.backendLocator?.workKey == locator.workKey }
    }
    static func preparedRenderModel(from section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        LibraryReaderRenderModel(body: section.body)
    }
    static func content(from section: LibraryTextSection, renderModel: LibraryReaderRenderModel) throws -> BookContent {
        BookContent(id: try LegacyIdentityRegistry.shared.id(for: section.locator), nash: renderModel.body, backendLocator: section.locator)
    }
}
@MainActor final class BookPageCache {
    static let shared = BookPageCache()
    func set(bookId: Int, content: BookContent) {}
}
struct QualifiedEntry: Sendable { let locator: TextLocator }
actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()
    func entries() -> [QualifiedEntry] { [] }
}
enum ViewModelState: Equatable { case idle, loading, loaded, error(String) }
enum DatabaseError: LocalizedError {
    case bookNotFound(String)
    var errorDescription: String? { "Unused legacy boundary" }
}
struct LegacyConnectionBoundary {
    func connect(archive: String) throws {}
}
@MainActor @Observable final class ReaderViewModel {
    var currentBook: BooksData?
    var selectedTextVersion: String?
    let tocViewModel = TOCBoundary()
    var currentDestination: LibraryReaderDestination?
    var selectedSegmentLocator: TextLocator?
    var navigationItems: [LibraryNavigationItem] = []
    var backendSection: LibraryTextSection?
    var backendRenderModel: LibraryReaderRenderModel?
    var backendLoadTask: Task<Void, Never>?
    var pendingReaderScrollTarget: ReaderScrollTarget?
    var state: ViewModelState = .idle
    var contentText = ""
    var currentContentId = 0
    var publishedBodies: [String] = []
    let contentLoadCoordinator = ReaderContentLoadCoordinator()
    let bookConnection = LegacyConnectionBoundary()
    init(book: BooksData) {
        currentBook = book
        if let locator = book.backendLocator {
            navigationItems = [LibraryNavigationItem(locator: locator, title: book.book, index: 0)]
        }
    }
    func loadTOC(book: BooksData) {}
    func loadFromHistory(for book: BooksData, validating isCurrent: (() -> Bool)?) {}
    func getContent(bkId: Int, contentId: Int) -> BookContent? { nil }
    func updateContentState(with content: BookContent, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        contentText = content.nash; currentContentId = content.id
        publishedBodies.append(content.nash)
    }
}

@MainActor final class iOSNavigationManager {
    struct OpenCall {
        let book: BooksData
        let contentID: Int?
        let searchText: String?
        let searchMode: SearchMode?
        let nearDistance: Int
        let highlightTerms: [String]?
    }
    var readerSourceRow: String?
    var calls: [OpenCall] = []
    func openBook(_ book: BooksData, initialContentId: Int? = nil, searchText: String? = nil,
                  searchMode: SearchMode? = nil, nearDistance: Int = 10,
                  recordHistory: Bool = true, highlightTerms: [String]? = nil,
                  searchPassage: String?, textVersionIntent: LibraryTextVersionIntent, presentingMode: Presentation) {
        calls.append(OpenCall(book: book, contentID: initialContentId, searchText: searchText,
                              searchMode: searchMode, nearDistance: nearDistance, highlightTerms: highlightTerms))
    }
}
struct ZayitHit: Sendable {}
@MainActor enum ZayitSearchReaderNavigationAdapter {
    static func open(_ hit: ZayitHit, query: String, passage: String?, using manager: iOSNavigationManager, presentingMode: Presentation) { fatalError() }
}
@MainActor enum OtzariaSearchResultResolver {
    static func resolveBook(from item: SearchResultItem, libraryDataManager: LibraryDataManager) -> BooksData? {
        libraryDataManager.getBook([item.bookId]).first
    }
}
@MainActor final class UnifiedSearchSessionController {
    enum Scope { case advanced, zayit }
    let searchGeneration = 1, requestConfiguration = 1
    var resultsAreDirty = false
    var wasCancelled = false
    var scope: Scope = .advanced
    var zayitHits: [String: ZayitHit] = [:]
    var errorMessage: String?
    var query = "original-query"
    var searchModeForReader: SearchMode = .phrase
    var nearDistanceForReader = 7
}

// This harness deliberately uses the isolated UserDefaults registry.
final class LegacyIdentitySharedDatabase {
    init(url: URL, mayMigrate: Bool, map: [String: Int], reverse: [Int: TextLocator],
         titles: [String: String]) throws { fatalError() }
    func id(for locator: TextLocator, title: String?) throws -> Int { fatalError() }
    func register(title: String, for locator: TextLocator) throws { fatalError() }
    func title(for locator: TextLocator) throws -> String? { fatalError() }
    func title(for id: Int) throws -> String? { fatalError() }
    func locator(for id: Int) throws -> TextLocator? { fatalError() }
}

typealias LibraryCatalogStore = LibraryDataManager
enum Presentation { case search }
struct OtzariaReaderSourceAnchor {}
enum OtzariaReaderSourceAnchorError: Error { case unresolved }
enum OtzariaDataProfileRegistry { static let activeProfileID = 1 }
struct LibraryTextVersionIntent {
    init(searchBackend: BackendID?, title: String?, language: String?) {}
}
enum MaayanotName {
    case zayit
    var hebrew: String { fatalError() }
}
extension SearchResultItem {
    func foundPassage(query: String) -> String? { nil }
}
struct TOCBoundary {
    func ensureTOC(book: BooksData) {}
    func hasCurrentNavigationStructure(for book: BooksData) -> Bool { true }
}
extension BackendCoordinator {
    func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator { work.locator }
    func section(at locator: TextLocator, version: String) async throws -> LibraryTextSection { fatalError() }
}
extension LibraryReaderRenderModel {
    var renderedSegments: [QualifiedEntry] { [] }
    func renderedSegment(for locator: TextLocator) -> QualifiedEntry? { nil }
}
extension ReaderViewModel {
    func retainBackendContent(_ content: BookContent, version: String?, token: ReaderContentRequestToken) -> Bool {
        contentLoadCoordinator.isTokenActive(token)
    }
}
