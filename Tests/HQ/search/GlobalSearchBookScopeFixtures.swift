import Foundation

// Explicit non-search boundaries. No SQLite, network, service or app UI is executed.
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
extension String {
    func convertToArabicDigits() -> String { self }
    func normalizeArabic(_ flag: Bool) -> String { self }
}
final class StringInterner: @unchecked Sendable {
    static let shared = StringInterner()
    func intern(_ value: String) -> String { value }
}
enum ScopeFixtureDefaults {
    static let suite = "org.otzaria.owned-search-book-scope." + UUID().uuidString
    static func make() -> UserDefaults { UserDefaults(suiteName: suite)! }
}
// Shared SQLite activation is deliberately unavailable. Any accidental call fails the process.
final class LegacyIdentitySharedDatabase: @unchecked Sendable {
    init(url: URL, mayMigrate: Bool, map: [String: Int],
         reverse: [Int: TextLocator], titles: [String: String]) throws {
        fatalError("Shared SQLite activation is outside this private-UserDefaults regression")
    }
    func id(for locator: TextLocator, title: String?) throws -> Int { fatalError("Unexpected shared SQLite call") }
    func register(title: String, for locator: TextLocator) throws { fatalError("Unexpected shared SQLite call") }
    func title(for locator: TextLocator) throws -> String? { fatalError("Unexpected shared SQLite call") }
    func title(for id: Int) throws -> String? { fatalError("Unexpected shared SQLite call") }
    func locator(for id: Int) throws -> TextLocator? { fatalError("Unexpected shared SQLite call") }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 10
    var activeCapabilities: BackendCapabilities = [.search]
    var usesNativeMaktabahDataPath: Bool { activeBackendID == .otzaria }
}
final class LibraryDataManager: @unchecked Sendable {
    static let shared = LibraryDataManager()
    var booksById: [Int: BooksData] = [:]
    var requested: [[Int]] = []
    func getBook(_ ids: [Int]) -> [BooksData] {
        requested.append(ids)
        return ids.compactMap { booksById[$0] }
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData {
        guard let book = LibraryDataManager.shared.booksById[expectedBookId] else {
            throw LibraryBackendError.invalidLocator
        }
        return book
    }
}
enum MaktabahSearchSnippetFormatter {
    static func formatSnippet(_ snippet: String) -> (NSAttributedString, [String]) {
        (NSAttributedString(string: snippet), [])
    }
}
@MainActor enum MaktabahBackendAdapter {
__ORIGINAL_ADAPTER_DECLARATIONS__
}
enum ScopeSearchState { case idle, loading }
@MainActor final class SearchViewModel {
    var query = ""
    var selectedBookIds: Set<Int> = []
    var backendSearchOptions = LibrarySearchOptions()
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
    var state: ScopeSearchState = .idle
    let ldm = LibraryDataManager.shared
    var requests: [LibrarySearchRequest] = []
__ORIGINAL_VIEWMODEL_DECLARATIONS__

    // The original request mapping is inserted verbatim. Engine and pagination
    // execution are outside this boundary; no backend response is fabricated.
    func startSearch() async {
__ORIGINAL_INITIAL_SCOPE_BLOCK__
        let request = LibrarySearchRequest(
            query: requestQuery, offset: 0, limit: 50,
            filters: backendFilters, scopeWorkKeys: scopeWorkKeys, options: options
        )
        requests.append(request)
    }
}
struct ScopeMatchBoundary { var rawValue = "flexible" }
struct ScopeZayitModelBoundary { var matchMode = ScopeMatchBoundary() }
struct ScopeZayitSessionBoundary { var model = ScopeZayitModelBoundary() }

@MainActor final class UnifiedSearchSessionController {
    var query = "original query"
    var scope: UnifiedSearchScope = .exact
    var selectedBookIds: Set<Int> = [999_001]
    var hasSubmitted = true
    var submittedConfiguration: [String]?
    var configurationInvalidated = false
    var wasCancelled = false
    var searchGeneration = 20
    var errorMessage: String?
    var resultKitabFilter = "existing title filter"
    var zayitSession = ScopeZayitSessionBoundary()
    var otzariaOrder: OtzariaSearchOrder = .catalogue
    var otzariaNegativeQuery = ""
    var otzariaScope: OtzariaSearchScope = .wordDistance
    var otzariaNegativeScope: OtzariaSearchScope = .wordDistance
    var otzariaWordMatchMode: OtzariaWordMatchMode = .all
    var otzariaWordMatchCount = 1
    var otzariaGrouping: OtzariaResultGrouping?
    var otzariaDistance = 7
    var otzariaNegativeDistance = 0
    var otzariaMatchNikud = false
    var otzariaMatchTaamim = false
    var otzariaEnablesPrefixes = false
    var otzariaEnablesSuffixes = false
    var otzariaEnablesSpellingVariants = false
    var otzariaEnablesAramaic = false
    var otzariaIgnoresQuotes = false
    var otzariaCustomSpacingText = ""
    var otzariaAlternativeWordsText = ""
    var sefariaMatchMode: LibrarySearchMatchMode = .exact
    var sefariaWordDistance = 0
    var sefariaSortOrder: LibrarySearchSortOrder = .relevance
    var sefariaReverseSort = false
    var isSearching = false
    var hasMore = false
    var isLoadingMore = false
    var submissionRevision = 0
    var acceptsEngineUpdates = false
    var allowsAutomaticPaging = true
    var results: [SearchResultItem] = []
    var searchViewModel: SearchViewModel? = SearchViewModel()
    var sefariaSearchTask: Task<Void, Never>?
    var nativeRequests: [[Int]] = []
    var nativeRequestQueries: [String] = []
    func stopEngineWork() {
        sefariaSearchTask?.cancel()
        sefariaSearchTask = nil
        searchGeneration += 1
        isSearching = false
    }
    func clearResults() { results = [] }
    func observeSefariaState(generation: Int) {
        if generation == searchGeneration { isSearching = false }
    }
    func runOtzariaSearch(query: String) {
        nativeRequests.append(selectedBookIds.sorted())
        nativeRequestQueries.append(query)
    }
    func runZayitSearch(query: String) {
        nativeRequests.append(selectedBookIds.sorted())
        nativeRequestQueries.append(query)
    }
__ORIGINAL_CONTROLLER_DECLARATIONS__
}
