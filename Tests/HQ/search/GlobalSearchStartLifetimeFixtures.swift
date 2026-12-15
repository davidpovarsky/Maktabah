import Foundation
import Observation
import Synchronization

// The only suspended boundary is the original actor precheck API.
// There is no database, scanner, network, simulator, or application UI here.
actor ControlledPrecheckEngine {
    enum Point: String, Codable, Sendable { case currentlyPaused, isRunning, resume, pause }
    struct Snapshot: Codable, Sendable {
        let calls: [String: Int]
        let stops: Int
        let enteredHold: Bool
        let pendingHold: Bool
    }
    let hold: Point?
    private var paused: Bool
    private var running: Bool
    private var calls: [String: Int] = [:]
    private var stops = 0
    private var heldOnce = false
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
    private var stopWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    init(hold: Point? = nil, paused: Bool = false, running: Bool = false) {
        self.hold = hold
        self.paused = paused
        self.running = running
    }
    private func boundary(_ point: Point) async {
        calls[point.rawValue, default: 0] += 1
        guard hold == point, !heldOnce else { return }
        heldOnce = true
        let waiters = arrivalWaiters
        arrivalWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
        await withCheckedContinuation { releaseContinuation = $0 }
    }
    func currentlyPaused() async -> Bool {
        let answer = paused
        await boundary(.currentlyPaused)
        return answer
    }
    func isRunning() async -> Bool {
        let answer = running
        await boundary(.isRunning)
        return answer
    }
    func resume() async {
        await boundary(.resume)
        paused = false
    }
    func pause() async {
        await boundary(.pause)
        paused = true
    }
    func stop() async {
        stops += 1
        paused = false
        running = false
        let ready = stopWaiters.filter { stops >= $0.0 }
        stopWaiters.removeAll { stops >= $0.0 }
        for (_, waiter) in ready { waiter.resume() }
    }
    func awaitHeld() async {
        if heldOnce { return }
        await withCheckedContinuation { arrivalWaiters.append($0) }
    }
    func releaseHeld() {
        guard let continuation = releaseContinuation else {
            preconditionFailure("Expected the owned actor boundary to be suspended")
        }
        releaseContinuation = nil
        continuation.resume()
    }
    func awaitStops(_ minimum: Int) async {
        if stops >= minimum { return }
        await withCheckedContinuation { stopWaiters.append((minimum, $0)) }
    }
    func snapshot() -> Snapshot {
        Snapshot(calls: calls, stops: stops, enteredHold: heldOnce,
                 pendingHold: releaseContinuation != nil)
    }
}
actor RecordingProvider: LibrarySearchProviding {
    struct Call: Codable, Sendable {
        let backend: BackendID
        let request: LibrarySearchRequest
        let wasCancelled: Bool
    }
    let backend: BackendID
    private var calls: [Call] = []
    init(_ backend: BackendID) { self.backend = backend }
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        calls.append(Call(backend: backend, request: request, wasCancelled: Task.isCancelled))
        try Task.checkCancellation()
        let locator = TextLocator(backend: backend, workKey: "owned-work",
                                  position: .canonicalRef("owned-work 1:1"))
        return LibrarySearchPage(hits: [
            LibrarySearchHit(locator: locator, displayRef: request.query, heRef: nil,
                             snippet: request.query, score: 1)
        ], total: 1, nextOffset: nil)
    }
    func snapshot() -> [Call] { calls }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .sefaria
    var generation: UInt64 = 10
    var activeCapabilities: BackendCapabilities = [.search]
    var usesNativeMaktabahDataPath: Bool { activeBackendID == .otzaria }
    private var registrations: [BackendID: LibraryBackendRegistration] = [:]
    private var inFlightCancellations: [UUID: @Sendable () -> Void] = [:]
    func reset(_ backend: BackendID) -> [BackendID: RecordingProvider] {
        precondition(inFlightCancellations.isEmpty)
        activeBackendID = backend
        generation &+= 1
        let providers: [BackendID: RecordingProvider] = [
            .sefaria: RecordingProvider(.sefaria),
            .sefariaEmbedded: RecordingProvider(.sefariaEmbedded)
        ]
        registrations = providers.mapValues {
            LibraryBackendRegistration(id: $0.backend, sourceDescription: "Explicit native test boundary",
                                       capabilities: [.search], search: $0,
                                       usesNativeMaktabahDataPath: false,
                                       invalidateTransientState: {})
        }
        return providers
    }
__ORIGINAL_COORDINATOR_METHODS__

    // Only successful publication's original cancellation/generation/selection
    // statements are reproduced. No preflight/transaction/UI acceptance is claimed.
    func publishFixtureBackend(_ targetBackend: BackendID,
                               navigation: FixtureNavigationOwner) async {
__ORIGINAL_COORDINATOR_PUBLICATION__
        navigation.publishOriginalSearchRetirement()
        await navigation.unifiedSearchSession.searchViewModel!.deliverOriginalBackendNotification().value
    }
}
@MainActor final class FixtureNavigationOwner {
    let unifiedSearchSession: UnifiedSearchSessionController
    init(_ session: UnifiedSearchSessionController) { unifiedSearchSession = session }
    func publishOriginalSearchRetirement() {
__ORIGINAL_NAVIGATION_SEARCH_CALL__
    }
}

struct BooksData: Sendable {
    let backendLocator: TextLocator?
    let backendSearchPath: String?
}
struct SearchResultItem: Sendable {
    let id: String
}
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var booksById: [Int: BooksData] = [:]
    func performSearch(params: LibrarySearchParams, callbacks: LibrarySearchCallbacks) async {
        preconditionFailure("Legacy scanner is outside this generic-backend boundary regression")
    }
}
struct LibrarySearchParams: Sendable {
    let tableToScan: Set<String>
    let searchEngine: ControlledPrecheckEngine
    let query: String
    let mode: SearchMode
    let nearDistance: Int
}
struct LibrarySearchCallbacks: Sendable {}
@MainActor final class SearchHitResolver {
    static let shared = SearchHitResolver()
    private(set) var clears = 0
    func clearCache() { clears += 1 }
}
struct CompletionSignal {
    func send() {}
}
@MainActor enum MaktabahBackendAdapter {
__ORIGINAL_GENERIC_MODEL_PREDICATE__
    // Explicit presentation conversion boundary, not a result/locator acceptance.
    static func searchItem(from hit: LibrarySearchHit) throws -> SearchResultItem {
        SearchResultItem(id: hit.displayRef)
    }
}
enum ViewModelState { case loading, loaded, error(String) }
@MainActor final class SearchViewModel {
    var query = ""
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
    var results: [SearchResultItem] = []
    var isSearching = false
    var isPaused = false
    var totalTables = 0
    var completedTables = 0
    var currentTable = ""
    var totalRowsInTable = 0
    var completedRowsInTable = 0
    var selectedBookIds: Set<Int> = []
    var backendSearchOptions = LibrarySearchOptions()
    var paginationState = BackendPaginationState()
    var isLoadingMoreBackendResults = false
    var backendPaginationErrorMessage: String?
    var hasMoreBackendResults: Bool { paginationState.hasMore }
    var backendSearchGeneration: UInt64 = 0
    let originalPageLedger = OriginalSearchPageLedger()
    nonisolated let loadMoreBackendWork = Mutex<Task<Void, Never>?>(nil)
    let backendPageSize = 100
    var state: ViewModelState = .loading
    var targetBookId = ""
    let searchEngine: ControlledPrecheckEngine
    let ldm = LibraryDataManager.shared
    nonisolated let searchWork = Mutex<Task<Void, Never>?>(nil)
    nonisolated let completionDismissTask = Mutex<Task<Void, Never>?>(nil)
    let searchDidComplete = CompletionSignal()
    init(engine: ControlledPrecheckEngine) { searchEngine = engine }
__ORIGINAL_VIEWMODEL_METHODS__
    func makeLibrarySearchCallbacks() -> LibrarySearchCallbacks {
        preconditionFailure("Legacy scanner is outside this generic-backend boundary regression")
    }
    func deliverOriginalBackendNotification() -> Task<Void, Never> {
        return __ORIGINAL_BACKEND_OBSERVER_TASK__
    }
}
struct MatchBoundary { var rawValue = "flexible" }
@MainActor final class ZayitModelBoundary {
    var matchMode = MatchBoundary()
    var isLoading = false
    var isLoadingMore = false
    func cancelSearch() {}
}
@MainActor final class ZayitSessionBoundary {
    let model = ZayitModelBoundary()
    func invalidateSourceReadiness() {}
}
@MainActor final class OtzariaBoundary {
    var isSearching = false
    var isLoadingMore = false
    func clear() { isSearching = false; isLoadingMore = false }
    func invalidateSourceReadiness() {}
}
@MainActor final class UnifiedSearchSessionController {
    var query = ""
    var scope: UnifiedSearchScope = .exact
    var selectedBookIds: Set<Int> = []
    var hasSubmitted = false
    var submittedConfiguration: [String]?
    var configurationInvalidated = false
    var wasCancelled = false
    var searchGeneration = 20
    var errorMessage: String?
    var resultKitabFilter = ""
    let zayitSession = ZayitSessionBoundary()
    let otzaria = OtzariaBoundary()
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
    var isPreparingZayitSearch = false
    var submissionRevision = 0
    var cancellationRevision = 0
    var acceptsEngineUpdates = false
    var allowsAutomaticPaging = true
    var results: [SearchResultItem] = []
    var searchViewModel: SearchViewModel?
    var sefariaSearchTask: Task<Void, Never>?
    var zayitSearchTask: Task<Void, Never>?
    var zayitResultSource: Int?
    var zayitHits: [String: Int] = [:]
    init(model: SearchViewModel) { searchViewModel = model }
    func runOtzariaSearch(query: String) {
        preconditionFailure("Native Otzaria engine is outside this regression")
    }
    func runZayitSearch(query: String) {
        preconditionFailure("Native Zayit engine is outside this regression")
    }
__ORIGINAL_CONTROLLER_METHODS__
}
