import Foundation

// Original embedded controller excerpts and the whole provider page owner run
// with explicit controls for source changes, navigation, and provider delivery.
@MainActor final class OtzariaDatabaseAccessController {
    struct SelectionObservation: Equatable, Sendable { let revision: Int }
    static let shared = OtzariaDatabaseAccessController()
    var revision = 0
    func selectionObservation() -> SelectionObservation { .init(revision: revision) }
}

@MainActor enum ZayitSearchExistingDatabaseProvider {
    static let currentURL = URL(fileURLWithPath: "/controlled/seforim.db")
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
}

enum OtzariaDataProfileRegistry { static let activeProfileID = "fixture-profile" }
enum Scope { case zayit, advanced }
struct SearchResultItem {
    var archive = "Zayit"
    let backendHitID: String?
    var backendLocator: LocatorBoundary? = .init(persistenceKey: "otzaria|book:7|line:1")
    var tableName = "zayit:same-book"
    var bookId = 7
    var page = 1
    var part = 1
    var resultLanguage: String?
    var stableID: String { backendHitID ?? "\(backendLocator?.persistenceKey ?? tableName)|\(resultLanguage ?? "")" }
    struct LocatorBoundary {
        let persistenceKey: String
    }
}

__PRODUCTION_GROUPING__
extension String {
    init(localized: String, defaultValue: String) { self = defaultValue }
}

@MainActor final class ZayitSearchRepository {
    private(set) var requests: [ZayitSearchRequest] = []
    private var deliveries: [Int: CheckedContinuation<ZayitSearchPage, Error>] = [:]
    func configure(paths: ZayitSearchDataPaths) async throws {}
    func reset() async {}
    func search(query: String, near: UInt32, offset: Int, limit: Int,
                filters: ZayitSearchFilters) async throws -> ZayitSearchPage {
        let index = requests.count
        requests.append(.init(query: query, near: near, limit: limit, offset: offset, filters: filters))
        return try await withCheckedThrowingContinuation { deliveries[index] = $0 }
    }
    func finish(_ call: Int, ids: Range<Int>, last: Bool) {
        let hits = ids.map { id in
            ZayitSearchHit(bookId: 7, stableBookKey: "same-book", bookTitle: "Same Book",
                lineId: Int64(id), lineIndex: id < 2 ? 1 : id, reference: "ref",
                snippetHtml: "text", matchedTerms: ["hit \(id)"], score: 1, isBaseBook: true)
        }
        deliveries.removeValue(forKey: call)!.resume(returning: .init(hits: hits, totalHits: 145, isLastPage: last))
    }
}

@MainActor final class ZayitSearchSessionController {
    enum State: Equatable { case ready, restoring, notConfigured, failed(String) }
    var state: State = .ready
    var configuredStamp: String? = "configured"
    var observedStamp = "configured"
    var restoreTask: Task<Void, Never>?
    var operationGeneration = 0
    let repository = ZayitSearchRepository()
    lazy var model = ZayitSearchViewModel(repository: repository)
    func restoreIfNeeded(existingSeforimDB: URL?) async {}
    func configurationStamp(existingSeforimDB: URL?) -> String { observedStamp }
__PRODUCTION_RESULT_SOURCE__
}

@MainActor final class iOSNavigationManager {
    var openedHits: [ZayitSearchHit] = []
}
@MainActor enum ZayitSearchReaderNavigationAdapter {
    static func open(_ hit: ZayitSearchHit, using manager: iOSNavigationManager) { manager.openedHits.append(hit) }
}

@MainActor final class UnifiedSearchSessionController {
    private var zayitHits: [String: ZayitSearchHit] = [:]
__PRODUCTION_RETAINED_SOURCE__
    private var zayitSearchTask: Task<Void, Never>?
    private var isPreparingZayitSearch = false
    private var searchGeneration = 0
    private var results: [SearchResultItem] = []
    private var isSearching = false
    private var isLoadingMore = false
    private var hasMore = false
    private var paginationRevision = 0
    private let acceptsEngineUpdates = true
    private let resultsAreDirty = false
    private let wasCancelled = false
    private let isSefaria = false
    private let packageMissing = false
    private let selectedBookIds = Set([7, 9])
    var scope = Scope.zayit
    private(set) var errorMessage: String?
    let zayitSession = ZayitSearchSessionController()
    private let searchViewModel: OtherSearch? = nil
    private let otzaria = OtherSearch()
    private struct OtherSearch {
        func loadNextBackendPage() {}
        func loadNextPage() {}
    }
    func begin(_ query: String) { runZayitSearch(query: query) }
    func clearResults() { results = []; zayitHits = [:] }
    func stopEngineWork() {
        searchGeneration += 1
        zayitSearchTask?.cancel()
        zayitSession.model.cancelSearch()
        zayitHits.removeAll()
        isSearching = false
        isLoadingMore = false
    }
    var canLoadMore: Bool { hasMore }
    func observeLeafPublication() {
        // Delivery of the existing post-change observation is explicit.
        cacheZayitHits(zayitSession.model.hits)
        hasMore = zayitSession.model.hasMore
        isSearching = zayitSession.model.isLoading
        isLoadingMore = zayitSession.model.isLoadingMore
    }
__PRODUCTION_UNIFIED_METHODS__
}

@main @MainActor struct TestRunner {
    static var passed = 0
    static var failed = 0
    static func check(_ value: @autoclosure () -> Bool, _ name: String) {
        if value() { passed += 1; print("PASS " + name) }
        else { failed += 1; print("FAIL " + name) }
    }
    static func wait(_ predicate: () -> Bool) async {
        for _ in 0..<1_000 {
            if predicate() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        fatalError("Controlled provider did not reach its expected state")
    }

    static func main() async {
        let session = UnifiedSearchSessionController()
        let original = session.zayitSession
        let model = original.model
        let provider = original.repository
        let manager = iOSNavigationManager()
        model.configured = true
        session.begin("ראשית")
        await wait { provider.requests.count == 1 }
        provider.finish(0, ids: 0..<50, last: false)
        await wait { !model.isLoading }
        session.observeLeafPublication()
        check(model.hits.count == 50 && model.hasMore, "first provider page publishes fifty hits")

        session.loadNextPage()
        session.loadNextPage()
        await wait { provider.requests.count == 2 }
        provider.finish(1, ids: 45..<95, last: false)
        await wait { !model.isLoadingMore }
        session.observeLeafPublication()
        check(model.hits.map(\.id) == Array(0..<95).map(Int64.init), "page two removes duplicate display identities")

        session.loadNextPage()
        await wait { provider.requests.count == 3 }
        provider.finish(2, ids: 95..<145, last: true)
        await wait { !model.isLoadingMore }
        session.observeLeafPublication()
        check(provider.requests.map(\.offset) == [0, 50, 100], "duplicate rows still advance the raw provider cursor")
        check(provider.requests.allSatisfy { $0.query == "ראשית" && $0.limit == 50 && $0.filters.bookIds == [7, 9] },
              "all pages retain the submitted query, limit and scope")
        session.loadNextPage()
        check(model.hits.count == 145 && !model.hasMore && provider.requests.count == 3,
              "final provider page leaves all unique rows and exhausts paging")

        func tap(_ id: Int) { session.openResult(.init(backendHitID: "zayit:fixture-profile:\(id)"), using: manager) }
        tap(1)
        tap(7)
        tap(117)
        check(manager.openedHits.map(\.id) == [1, 7, 117],
              "opening keeps exact hit IDs for tied locators, a book-ID collision, and a late page")
        check(manager.openedHits.last?.matchedTerms == ["hit 117"], "opening preserves the chosen provider payload")
        let firstRow = SearchResultItem(backendHitID: "zayit:fixture-profile:0")
        let secondRow = SearchResultItem(backendHitID: "zayit:fixture-profile:1")
        let groups = OriginalListProjection(results: [firstRow, secondRow, firstRow]).groups
        check(groups.count == 2, "distinct Zayit hits with a shared locator have separate list rows")
        check(groups.map(\.primaryItem.stableID) == [firstRow.stableID, secondRow.stableID],
              "distinct source hit IDs remain directly selectable after list projection")
        check(groups.allSatisfy { $0.versions.count == 1 }, "repeated hit ID deduplicates without creating a false edition")
        let ref = SearchResultItem.LocatorBoundary(persistenceKey: "sefaria|Genesis|ref:Genesis 1:1")
        let he = SearchResultItem(archive: "Sefaria", backendHitID: nil, backendLocator: ref, resultLanguage: "he")
        let en = SearchResultItem(archive: "Sefaria", backendHitID: nil, backendLocator: ref, resultLanguage: "en")
        let editions = OriginalListProjection(results: [he, en]).groups
        check(editions.count == 1 && editions.first?.versions.count == 2, "Sefaria editions still group by locator")
        session.openResult(.init(backendHitID: nil), using: manager)
        tap(999)
        check(manager.openedHits.count == 3, "missing or unknown IDs cannot select by book or title")

        func expectRetired(_ name: String) {
            let before = manager.openedHits.count
            tap(117)
            check(manager.openedHits.count == before, name)
        }
        original.state = .notConfigured
        expectRetired("synchronously revoked readiness blocks a still-published hit")
        original.state = .ready
        original.restoreTask = Task {}
        expectRetired("in-progress reconfiguration blocks the old hit")
        original.restoreTask = nil
        original.operationGeneration += 1
        expectRetired("new ready session cannot open the previous session's hit")
        session.begin("ใหม่")
        await wait { provider.requests.count == 4 }
        provider.finish(3, ids: 117..<118, last: true)
        await wait { !model.isLoading }
        session.observeLeafPublication()
        let before = manager.openedHits.count
        tap(117)
        check(manager.openedHits.count == before + 1, "fresh search can open the same stable hit from the new source")
        original.observedStamp = "different installation"
        expectRetired("changed source metadata blocks opening before readiness is reset")
        original.observedStamp = "configured"
        OtzariaDatabaseAccessController.shared.revision += 1
        expectRetired("same-path database reselection retires the published hit")

        session.begin("pagination during source changes")
        await wait { provider.requests.count == 5 }
        provider.finish(4, ids: 0..<50, last: false)
        await wait { !model.isLoading }
        session.observeLeafPublication()
        check(session.canLoadMore, "fresh result set has a continuation")
        original.state = .notConfigured
        session.loadNextPage()
        if model.isLoadingMore {
            await wait { provider.requests.count == 6 }
            provider.finish(5, ids: 50..<100, last: true)
            await wait { !model.isLoadingMore }
        }
        check(provider.requests.count == 5, "retired source cannot dispatch a continuation")
        check(!session.canLoadMore && session.errorMessage != nil, "retired continuation leaves a search-again error")
        print("RESULT passed=\(passed) failed=\(failed)")
        if failed > 0 { exit(1) }
    }
}
