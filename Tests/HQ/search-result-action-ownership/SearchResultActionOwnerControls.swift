import Foundation
import SwiftUI

// Production searchResultsView is inserted exactly. SwiftUI View construction
// and accessibility modifier are real; rendering, row data, session publication,
// provider dispatch and Reader navigation are explicit boundary ports.
struct SearchResultItem: Equatable { let stableID: String }
enum SearchMode: String { case phrase, near }
@MainActor final class ContinuationBoundary {}

@MainActor
final class iOSNavigationManager {
    var opened: [String] = []
}

@MainActor
final class UnifiedSearchSessionController {
    struct Call: Equatable {
        let action: String
        let item: String?
        let query: String
        let generation: Int
    }
    private var searchGeneration = 1
/*__ORIGINAL_GENERATION_GETTER__*/
    var filteredResults = [SearchResultItem(stableID: "origin-1"), SearchResultItem(stableID: "origin-2")]
    var isLoadingMore = false
    var hasMore = true
    var allowsAutomaticPaging = true
    var resultKitabFilter = ""
    let nativeSearchContinuation = ContinuationBoundary()
    var query = "original query"
    var searchModeForReader = SearchMode.near
    var nearDistanceForReader = 7
    var calls: [Call] = []

    // This is the declared publication boundary, not an implementation of an
    // engine or of the production runSearch/cancel/backend methods.
    func replacePublication(query: String, sameItems: Bool = false, increments: Int = 1) {
        searchGeneration += increments
        self.query = query
        if !sameItems { filteredResults = [.init(stableID: "replacement-1")] }
    }

    func loadNextPage() {
        calls.append(.init(action: "page", item: nil, query: query, generation: searchGeneration))
    }
    func searchInBook(_ item: SearchResultItem) {
        calls.append(.init(action: "book", item: item.stableID, query: query, generation: searchGeneration))
    }
    func openResult(_ item: SearchResultItem, using manager: iOSNavigationManager) {
        calls.append(.init(action: "open", item: item.stableID, query: query, generation: searchGeneration))
        manager.opened.append(item.stableID)
    }
}

@MainActor
final class PublishedRowsBoundary {
    static var latest: PublishedRowsBoundary?
    let results: [SearchResultItem]
    let query: String
    let mode: SearchMode
    let distance: Int
    let hasMore: Bool
    let isLoadingMore: Bool
    let automaticallyLoadsMore: Bool
    let continuation: ContinuationBoundary
    let loadMore: @MainActor () -> Void
    let searchInBook: @MainActor (SearchResultItem) -> Void
    let select: @MainActor (SearchResultItem) -> Void
    init(results: [SearchResultItem], query: String, mode: SearchMode, distance: Int,
         hasMore: Bool, isLoadingMore: Bool, automaticallyLoadsMore: Bool,
         continuation: ContinuationBoundary,
         loadMore: @escaping @MainActor () -> Void,
         searchInBook: @escaping @MainActor (SearchResultItem) -> Void,
         select: @escaping @MainActor (SearchResultItem) -> Void) {
        self.results = results
        self.query = query
        self.mode = mode
        self.distance = distance
        self.hasMore = hasMore
        self.isLoadingMore = isLoadingMore
        self.automaticallyLoadsMore = automaticallyLoadsMore
        self.continuation = continuation
        self.loadMore = loadMore
        self.searchInBook = searchInBook
        self.select = select
    }
}

@MainActor
struct SearchResultsListView: View {
    init(results: [SearchResultItem], isLoadingMore: Bool, hasMore: Bool,
         automaticallyLoadsMore: Bool, nativeContinuation: ContinuationBoundary,
         onLoadMore: @escaping @MainActor () -> Void,
         onSearchInBook: @escaping @MainActor (SearchResultItem) -> Void,
         query: String, mode: SearchMode, nearDistance: Int,
         onSelect: @escaping @MainActor (SearchResultItem) -> Void) {
        PublishedRowsBoundary.latest = PublishedRowsBoundary(results: results, query: query,
            mode: mode, distance: nearDistance, hasMore: hasMore, isLoadingMore: isLoadingMore,
            automaticallyLoadsMore: automaticallyLoadsMore, continuation: nativeContinuation,
            loadMore: onLoadMore, searchInBook: onSearchInBook, select: onSelect)
    }
    var body: some View { EmptyView() }
}

@MainActor
struct OriginalResultsMountProbe {
    let navigationManager: iOSNavigationManager
/*__ORIGINAL_RESULTS_MOUNT__*/

    func publish(_ session: UnifiedSearchSessionController) -> PublishedRowsBoundary {
        PublishedRowsBoundary.latest = nil
        _ = searchResultsView(session: session)
        guard let value = PublishedRowsBoundary.latest else {
            fatalError("Original mount did not construct its results receiver")
        }
        return value
    }
}

@main
struct SearchResultActionOwnerControls {
    @MainActor static func main() throws {
        let scenarios = ["current", "replacement", "same_query_replacement", "reset_and_replace",
                         "backend_replacement", "next_page_same_search", "local_filter",
                         "independent_session", "fresh_after_replacement"]
        var cases: [[String: Any]] = []
        for kind in ["page", "book", "open"] {
            for scenario in scenarios {
                let session = UnifiedSearchSessionController()
                let independent = UnifiedSearchSessionController()
                let manager = iOSNavigationManager()
                let probe = OriginalResultsMountProbe(navigationManager: manager)
                var publication = probe.publish(session)
                var accepted = true
                switch scenario {
                case "current": break
                case "replacement":
                    session.replacePublication(query: "replacement query")
                    accepted = false
                case "same_query_replacement":
                    session.replacePublication(query: session.query, sameItems: true)
                    accepted = false
                case "reset_and_replace":
                    session.replacePublication(query: "after reset", increments: 2)
                    accepted = false
                case "backend_replacement":
                    session.replacePublication(query: "same expression, replacement backend")
                    accepted = false
                case "next_page_same_search":
                    session.filteredResults.append(.init(stableID: "page2-101"))
                case "local_filter":
                    session.resultKitabFilter = "another loaded title"
                    session.allowsAutomaticPaging = false
                    session.filteredResults = []
                case "independent_session":
                    independent.replacePublication(query: "other window's request")
                case "fresh_after_replacement":
                    session.replacePublication(query: "replacement query")
                    publication = probe.publish(session)
                default: fatalError("Unimplemented case")
                }
                let selected = publication.results[0]
                let expectedQuery = session.query
                let expectedGeneration = session.nativeContinuationGeneration
                let resultsBefore = session.filteredResults
                switch kind {
                case "page": publication.loadMore()
                case "book": publication.searchInBook(selected)
                case "open": publication.select(selected)
                default: fatalError("Unknown action")
                }
                var assertions = 0
                var failures: [String] = []
                func check(_ condition: Bool, _ detail: String) {
                    assertions += 1
                    if !condition { failures.append(detail) }
                }
                check(session.filteredResults == resultsBefore, "Callback routing must not rewrite result data")
                check(independent.calls.isEmpty, "An independent session must receive no route")
                check(publication.mode == .near && publication.distance == 7,
                      "Original result query mode and distance must be forwarded")
                check(publication.hasMore && !publication.isLoadingMore && publication.automaticallyLoadsMore,
                      "Original published paging attributes must be retained")
                check(publication.continuation === session.nativeSearchContinuation,
                      "Original continuation object must be retained")
                if accepted {
                    check(session.calls.count == 1, "Current callback must dispatch exactly once")
                    check(session.calls.first?.action == kind, "Original route must be preserved")
                    check(session.calls.first?.item == (kind == "page" ? nil : selected.stableID),
                          "Original selected result identity must be forwarded")
                    check(session.calls.first?.query == expectedQuery && session.calls.first?.generation == expectedGeneration,
                          "Current callback must enter its own session publication")
                    check(manager.opened == (kind == "open" ? [selected.stableID] : []),
                          "Only Open may invoke its captured navigation receiver")
                } else {
                    check(session.calls.isEmpty, "Retired list callback must not enter the replacement search")
                    check(manager.opened.isEmpty, "Retired selection must not reach Reader navigation")
                }
                cases.append(["case": kind + "_" + scenario,
                              "status": failures.isEmpty ? "PASS" : "FAIL",
                              "assertions": assertions, "failures": failures,
                              "accepted": accepted, "observed_dispatches": session.calls.count])
            }
        }
        let passed = cases.filter { $0["status"] as? String == "PASS" }.count
        let result: [String: Any] = [
            "status": passed == cases.count ? "PASS" : "FAIL",
            "passed": passed, "failed": cases.count - passed, "total": cases.count,
            "assertions": cases.reduce(0) { $0 + ($1["assertions"] as? Int ?? 0) }, "cases": cases,
            "scope": "EXACT_RESULTS_MOUNT_AND_GENERATION_GETTER_EXPLICIT_SESSION_ROW_NAVIGATION_BOUNDARIES",
            "swiftui_view_construction": true, "rendered_ui": false, "engine_execution": false
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        if passed != cases.count { exit(1) }
    }
}
