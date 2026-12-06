import Foundation

@main @MainActor enum GlobalSearchBookScopeControls {
    enum Expectation { case scoped, refuse, scopedOrRefuse }
    static var checks: [[String: Any]] = []

    static func workLocator(_ backend: BackendID, work: String = "Genesis") -> TextLocator {
        TextLocator(backend: backend, workKey: work,
            position: backend == .otzaria ? .legacyLine(0) : .canonicalRef(work))
    }
    static func item(backend: BackendID, work: String = "Genesis") throws -> SearchResultItem {
        let locator = TextLocator(backend: backend, workKey: work,
            position: backend == .otzaria ? .legacyLine(42) : .canonicalRef(work + " 1:2"))
        return try MaktabahBackendAdapter.searchItem(from: LibrarySearchHit(
            locator: locator, displayRef: work + " 1:2", heRef: nil,
            snippet: "owned fixture", score: 1))
    }
    static func legacyItem(table: String = "otzaria:701", id: Int = 9301) -> SearchResultItem {
        SearchResultItem(archive: "Otzaria", tableName: table, bookId: id,
            bookTitle: "Original book", page: 42, part: 1)
    }
    static func runCase(_ name: String, backend: BackendID,
                        itemBackend: BackendID? = nil, warm: Bool = true,
                        canonical: Bool = false, legacyTable: String? = nil,
                        legacyContentID: Int = 9301,
                        beforeAction: (UnifiedSearchSessionController) -> Void = { _ in },
                        expectation: Expectation) async throws {
        BackendCoordinator.shared.activeBackendID = backend
        BackendCoordinator.shared.generation = 10
        let library = LibraryDataManager.shared
        library.booksById = [:]; library.requested = []
        CrossBackendBookIdentityIndex.shared.prepare(otzariaBooks: [])
        let source = itemBackend ?? backend
        let isNativeTable = legacyTable != nil
        let work = source == .otzaria ? "book:701" : "Genesis"
        let locator = workLocator(source, work: work)
        let bookID: Int
        if canonical || isNativeTable || source == .otzaria {
            bookID = 701
            CrossBackendBookIdentityIndex.shared.register(
                LibraryWork(locator: locator, title: work, heTitle: nil,
                    categories: [], description: nil), canonicalID: bookID)
        } else {
            bookID = try LegacyIdentityRegistry.shared.id(for: locator, title: work)
        }
        if warm {
            library.booksById[bookID] = BooksData(id: bookID, book: work, archive: 0, muallif: 0,
                backendLocator: locator,
                backendSearchPath: source == .otzaria ? nil : "Tanakh/Torah/Genesis")
        }
        let selected: SearchResultItem
        if let legacyTable {
            selected = legacyItem(table: legacyTable, id: legacyContentID)
        } else {
            selected = try item(backend: source, work: work)
        }
        let session = UnifiedSearchSessionController()
        session.results = [selected]
        session.submittedConfiguration = session.requestConfiguration
        let previousIDs = session.selectedBookIds
        let previousFilter = session.resultKitabFilter
        beforeAction(session)
        session.searchInBook(selected)
        if let task = session.sefariaSearchTask { await task.value }
        let requests = session.searchViewModel?.requests ?? []
        let dispatchCount = requests.count + session.nativeRequests.count
        let currentBackend = BackendCoordinator.shared.activeBackendID
        let exactGeneric = requests.count == 1
            && requests[0].scopeWorkKeys == [work]
            && requests[0].query == "original query"
            && currentBackend == source
        let exactNative = session.nativeRequests == [[bookID]]
            && session.nativeRequestQueries == ["original query"]
            && currentBackend == .otzaria && source == .otzaria
        let scoped = dispatchCount == 1 && (exactGeneric || exactNative)
            && session.selectedBookIds == [bookID] && session.resultKitabFilter.isEmpty
        let refused = dispatchCount == 0 && session.selectedBookIds == previousIDs
            && session.resultKitabFilter == previousFilter && session.submissionRevision == 0
        let passed: Bool
        switch expectation {
        case .scoped: passed = scoped
        case .refuse: passed = refused
        case .scopedOrRefuse: passed = scoped || refused
        }
        checks.append([
            "case": name, "status": passed ? "PASS" : "FAIL",
            "expected": String(describing: expectation),
            "backend": backend.rawValue, "currentBackend": currentBackend.rawValue,
            "selectedLocatorBackend": source.rawValue, "warmCatalog": warm,
            "canonicalPositiveBookID": canonical, "resolvedBookID": bookID,
            "resultContentID": selected.bookId, "resultTable": selected.tableName,
            "dispatchCount": dispatchCount,
            "scopeWorkKeys": requests.map(\.scopeWorkKeys),
            "filters": requests.map(\.filters),
            "nativeBookIDs": session.nativeRequests,
            "selectedIDs": session.selectedBookIds.sorted(),
            "submissionRevision": session.submissionRevision,
            "refusalPreservedSelection": refused,
            "lookups": library.requested,
            "exactScopeObserved": scoped,
        ])
    }
    static func main() async throws {
        defer {
            LegacyIdentityRegistry.shared.flush()
            ScopeFixtureDefaults.make().removePersistentDomain(forName: ScopeFixtureDefaults.suite)
        }
        let registry = LegacyIdentityRegistry.shared
        let a = workLocator(.sefaria, work: "Private registry control")
        let b = workLocator(.sefariaEmbedded, work: "Private registry control")
        let aID = try registry.id(for: a, title: "Private title")
        let bID = try registry.id(for: b)
        registry.flush()
        let restored = LegacyIdentityRegistry(defaults: ScopeFixtureDefaults.make(), persistenceDelay: 3600)
        let restoredID = try restored.id(for: a)
        let registryOK = aID < 0 && bID < 0 && aID != bID
            && restoredID == aID
            && restored.locator(for: aID) == a
            && restored.title(for: aID) == "Private title"
            && restored.locator(for: -999_999) == nil
        checks.append(["case": "original_private_registry_negative_stability_and_reverse",
                       "status": registryOK ? "PASS" : "FAIL",
                       "legacyID": aID, "embeddedID": bID,
                       "actualUserDefaults": true, "sharedSQLiteExecuted": false])
        try await runCase("legacy_warm_negative_work_is_scoped",
            backend: .sefaria, expectation: .scoped)
        try await runCase("embedded_warm_negative_work_is_scoped",
            backend: .sefariaEmbedded, expectation: .scoped)
        try await runCase("legacy_cold_negative_never_broadens",
            backend: .sefaria, warm: false, expectation: .scopedOrRefuse)
        try await runCase("embedded_cold_negative_never_broadens",
            backend: .sefariaEmbedded, warm: false, expectation: .scopedOrRefuse)
        try await runCase("legacy_warm_canonical_positive_keeps_scope",
            backend: .sefaria, canonical: true, expectation: .scoped)
        try await runCase("embedded_warm_canonical_positive_keeps_scope",
            backend: .sefariaEmbedded, canonical: true, expectation: .scoped)
        try await runCase("legacy_cold_canonical_positive_never_broadens",
            backend: .sefaria, warm: false, canonical: true, expectation: .scopedOrRefuse)
        try await runCase("embedded_cold_canonical_positive_never_broadens",
            backend: .sefariaEmbedded, warm: false, canonical: true, expectation: .scopedOrRefuse)
        try await runCase("otzaria_current_qualified_positive_keeps_scope",
            backend: .otzaria, expectation: .scoped)
        try await runCase("otzaria_current_native_table_keeps_book_not_content_id",
            backend: .otzaria, legacyTable: "otzaria:701", expectation: .scoped)
        try await runCase("otzaria_current_legacy_table_keeps_scope",
            backend: .otzaria, legacyTable: "b701", expectation: .scoped)
        try await runCase("otzaria_missing_book_must_not_select_content_id",
            backend: .otzaria, warm: false, legacyTable: "otzaria:701", expectation: .refuse)
        try await runCase("foreign_unknown_negative_id_is_refused",
            backend: .sefaria, warm: false, legacyTable: "qualified:-999999",
            legacyContentID: -999999, expectation: .refuse)
        try await runCase("foreign_unresolvable_positive_content_id_is_refused",
            backend: .otzaria, warm: false, legacyTable: "not-a-book",
            expectation: .refuse)
        try await runCase("legacy_result_cannot_dispatch_on_embedded",
            backend: .sefariaEmbedded, itemBackend: .sefaria, canonical: true,
            expectation: .refuse)
        try await runCase("legacy_result_cannot_dispatch_on_otzaria",
            backend: .otzaria, itemBackend: .sefaria, canonical: true,
            expectation: .refuse)
        try await runCase("otzaria_result_cannot_dispatch_on_legacy",
            backend: .sefaria, itemBackend: .otzaria,
            expectation: .refuse)
        try await runCase("changed_backend_generation_before_action_is_refused",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { _ in BackendCoordinator.shared.generation += 1 },
            expectation: .refuse)
        try await runCase("changed_source_before_action_is_refused",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { _ in
                BackendCoordinator.shared.activeBackendID = .sefaria
                BackendCoordinator.shared.generation += 1
            }, expectation: .refuse)
        try await runCase("changed_query_before_action_is_refused",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { $0.query = "replacement query" }, expectation: .refuse)
        try await runCase("cancelled_results_before_action_are_refused",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { $0.wasCancelled = true }, expectation: .refuse)
        try await runCase("invalidated_results_before_action_are_refused",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { $0.configurationInvalidated = true }, expectation: .refuse)
        try await runCase("presentation_only_filter_does_not_retire_selection",
            backend: .otzaria, legacyTable: "otzaria:701",
            beforeAction: { $0.resultKitabFilter = "another title filter" },
            expectation: .scoped)

        let passed = checks.filter { $0["status"] as? String == "PASS" }.count
        let report: [String: Any] = [
            "scope": "Original book-scope controller, adapter, private UserDefaults registry and verbatim request mapping; explicit in-memory catalog/dispatch boundaries",
            "PASS": passed, "FAIL": checks.count - passed, "SKIP": 0, "NOT_RUN": 0,
            "cases": checks, "originalRegistryMethodsExecuted": true,
            "privateUserDefaultsSuite": ScopeFixtureDefaults.suite,
            "catalogEngineNetworkSQLiteUIAcceptance": false,
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: bytes, as: UTF8.self))
        // Return normally so the original registry flush/owned-suite cleanup defer executes.
        // The driver returns nonzero whenever the semantic assertions report FAIL.
    }
}
