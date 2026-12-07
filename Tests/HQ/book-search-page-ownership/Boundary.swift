import Foundation
import Combine
import Synchronization

// Boundary-only ports. The two complete product SearchViewModel/Execution
// files, original ledger, search mode, request/options/pagination declarations,
// scope resolver and coordinator cancellation methods compile unchanged.
// No SQLite, network provider or SwiftUI rendering acceptance is claimed.
enum BackendID: String, Codable, Hashable, Sendable { case otzaria, sefaria, sefariaEmbedded }
struct TextLocator: Codable, Hashable, Sendable {
    let backend: BackendID
    let workKey: String
    let position: String
    var persistenceKey: String { "\(backend.rawValue)|\(workKey)|\(position)" }
}
struct SearchResultItem: Equatable, Sendable {
    let archive: Int
    let tableName: String
    let bookId: Int
    let bookTitle: String
    let page: Int
    let part: Int
    let attributedText: String
}
struct BooksData: Sendable {
    let backendLocator: TextLocator?
    let backendSearchPath: String?
}
struct BookConnection: Sendable {}
enum ViewModelState { case loading, loaded, error(String) }
enum SearchSortKey { case bookTitle }
@MainActor class ViewModelBase {
    init() {}
    func migrateBookId(from oldId: Int, to newId: Int) {}
}
extension UserDefaults {
    // Isolated test preference, never the user's native preference key.
    var searchNearDistance: Int {
        get { 10 }
        set {}
    }
}
actor SearchEngine {
    func currentlyPaused() -> Bool { false }
    func isRunning() -> Bool { false }
    func stop() {}
    func pause() {}
    func resume() {}
}
struct LibrarySearchParams: Sendable {
    let tableToScan: Set<String>
    let searchEngine: SearchEngine
    let query: String
    let mode: SearchMode
    let nearDistance: Int
}
struct LibrarySearchCallbacks: Sendable {
    let onInitialize: @MainActor @Sendable (Int) -> Void
    let onTableProgress: @MainActor @Sendable (Int) -> Void
    let onRowProgress: @MainActor @Sendable (Int, String, Int, Int) -> Void
    let completion: @MainActor @Sendable ([SearchResultItem]) -> Void
    let onComplete: @MainActor @Sendable () -> Void
}
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var isDataLoaded = true
    var loadedBackendID: BackendID = .otzaria
    var loadedBackendGeneration: UInt64 = 1
    var booksById: [Int: BooksData] = [:]
    func performSearch(params: LibrarySearchParams, callbacks: LibrarySearchCallbacks) async {
        preconditionFailure("Original native table scanner is outside these controls")
    }
}
@MainActor extension SearchViewModel {
    func setupObservers() {}
}
@MainActor struct SearchHitResolver {
    static let shared = SearchHitResolver()
    func clearCache() {}
}
enum SearchResultsSorter {
    static func sort(_ rows: inout [SearchResultItem], by: SearchSortKey, ascending: Bool) {
        preconditionFailure("Sorting is outside these controls")
    }
}
enum FixtureFailure: Error { case provider, timeout(String) }
protocol FixtureSearchProviding: Sendable {
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage
}
struct FixtureRegistration { let search: (any FixtureSearchProviding)? }
enum BackendTransitionError: Error { case transitionSuperseded }
enum FixtureTransitionPhase {
    case idle
    case preparing(from: BackendID, to: BackendID, token: UInt64)
}
@MainActor final class HeldProvider: FixtureSearchProviding {
    static let shared = HeldProvider()
    var requests: [LibrarySearchRequest] = []
    var pending: [Int: CheckedContinuation<LibrarySearchPage, Error>] = [:]
    var cooperative = false
    var observedChildCancellation = false
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        let index = requests.count
        requests.append(request)
        let page: LibrarySearchPage = try await withCheckedThrowingContinuation { pending[index] = $0 }
        if cooperative {
            observedChildCancellation = Task.isCancelled
            try Task.checkCancellation()
        }
        return page
    }
    func succeed(_ index: Int, start: Int = 0, count: Int = 100, next: Int? = 100) {
        let request = requests[index]
        let work = request.scopeWorkKeys.first ?? "controlled-unscoped"
        let rows = (start..<(start + count)).map { number in
            LibrarySearchHit(locator: .init(backend: .otzaria, workKey: work,
                position: "\(request.query):\(number)"), displayRef: "\(number)", heRef: nil,
                snippet: request.query, score: nil)
        }
        pending.removeValue(forKey: index)!.resume(returning: .init(hits: rows, total: 300, nextOffset: next))
    }
    func fail(_ index: Int) {
        pending.removeValue(forKey: index)!.resume(throwing: FixtureFailure.provider)
    }
    func reset() {
        precondition(pending.isEmpty, "Every held source request must be drained")
        requests = []; cooperative = false; observedChildCancellation = false
    }
}

// The generator injects the original coordinator methods into this boundary.
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 1
    var usesNativeMaktabahDataPath = false
    var activeTransitionToken: UInt64 = 0
    var transitionPhase = FixtureTransitionPhase.idle
    var isTransitioning: Bool { if case .idle = transitionPhase { return false }; return true }
    var resourceWitnesses: [BackendID: Int] = [:]
    var registrations: [BackendID: FixtureRegistration] = [.otzaria: .init(search: HeldProvider.shared)]
    var inFlightCancellations: [UUID: @Sendable () -> Void] = [:]
    // ORIGINAL_COORDINATOR_METHODS
}

@MainActor enum MaktabahBackendAdapter {
    // ORIGINAL_SCOPE_AND_MODEL_SWITCH
    static func searchItem(_ hit: LibrarySearchHit) throws -> SearchResultItem {
        let book = hit.locator.workKey == "controlled-book-B" ? 2 : 1
        return SearchResultItem(archive: 0, tableName: hit.locator.persistenceKey,
            bookId: book, bookTitle: hit.locator.workKey, page: Int(hit.displayRef)!,
            part: 1, attributedText: hit.snippet)
    }
}
