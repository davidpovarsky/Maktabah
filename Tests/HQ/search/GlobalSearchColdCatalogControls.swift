import Foundation
@main @MainActor enum GlobalSearchColdCatalogControls {
    static var checks: [[String: Any]] = []
    static func record(_ name: String, _ pass: Bool, _ details: [String: Any] = [:]) {
        checks.append(["case": name, "status": pass ? "PASS" : "FAIL"].merging(details) { _, right in right })
    }
    static func book(_ backend: BackendID, work: String, id: Int, filter: String? = "Tanakh/Torah/Genesis") -> BooksData {
        BooksData(id: id, book: work, archive: 0, muallif: 0,
            backendLocator: TextLocator(backend: backend, workKey: work, position: .canonicalRef(work)),
            backendSearchPath: filter)
    }
    static func item(_ backend: BackendID, work: String = "Genesis") throws -> SearchResultItem {
        try MaktabahBackendAdapter.searchItem(from: LibrarySearchHit(
            locator: TextLocator(backend: backend, workKey: work, position: .canonicalRef(work + " 1:2")),
            displayRef: work + " 1:2", heRef: nil, snippet: "explicit input", score: 1))
    }
    static func setup(_ backend: BackendID, canonical: Bool = false) throws
        -> (UnifiedSearchSessionController, SearchViewModel, SearchResultItem, Int, [BackendID: RecordingProvider]) {
        let providers = BackendCoordinator.shared.reset(backend)
        LibraryDataManager.shared.reset()
        CrossBackendBookIdentityIndex.shared.prepare(otzariaBooks: [])
        let locator = TextLocator(backend: backend, workKey: "Genesis", position: .canonicalRef("Genesis"))
        let id: Int
        if canonical {
            id = 701
            CrossBackendBookIdentityIndex.shared.register(
                LibraryWork(locator: locator, title: "Genesis", heTitle: nil, categories: [], description: nil),
                canonicalID: id)
        } else { id = try LegacyIdentityRegistry.shared.id(for: locator, title: "Genesis") }
        let selected = try item(backend)
        let model = SearchViewModel(engine: ControlledPrecheckEngine())
        let session = UnifiedSearchSessionController(model: model)
        session.query = "cold request"; session.scope = .exact
        session.results = [selected]; session.fixtureSeal()
        return (session, model, selected, id, providers)
    }
    static func cold(_ name: String, backend: BackendID = .sefaria,
                     canonical: Bool = false, expected: String = "success",
                     loaded: Bool = true, omitBook: Bool = false,
                     catalogBackend: BackendID? = nil, generationOffset: UInt64 = 0,
                     action: (UnifiedSearchSessionController, SearchViewModel) -> Void = { _, _ in }) async throws {
        let (session, model, selected, id, providers) = try setup(backend, canonical: canonical)
        defer { withExtendedLifetime(model) {} }
        let generation = BackendCoordinator.shared.generation
        session.searchInBook(selected)
        guard let task = session.fixtureColdTask() else {
            record(name, false, ["failure": "No cold catalog owner created"]); return
        }
        await LibraryDataManager.shared.awaitLoad()
        action(session, model)
        LibraryDataManager.shared.finishLoad(
            books: omitBook ? [:] : [id: book(backend, work: "Genesis", id: id)],
            backend: catalogBackend ?? backend, generation: generation + generationOffset, loaded: loaded)
        await task.value
        if let submitted = session.fixtureSearchTask() { await submitted.value }
        let calls = await providers[backend]!.snapshot()
        let success = calls.count == 1 && calls[0].request.scopeWorkKeys == ["Genesis"]
            && calls[0].request.query == "cold request" && session.selectedBookIds == [id]
            && session.submissionRevision == 1 && !session.isSearching && !session.fixtureBusy()
        let refusal = calls.isEmpty && session.submissionRevision == 0
            && !session.isSearching && session.fixtureColdTask() == nil
        let expectedError = expected == "error" ? session.errorMessage != nil : true
        record(name, (expected == "success" ? success : refusal) && expectedError,
               ["dispatchCount": calls.count, "scopeWorkKeys": calls.map(\.request.scopeWorkKeys),
                "submissionRevision": session.submissionRevision, "isSearching": session.isSearching,
                "hadError": session.errorMessage != nil, "cancelledTask": task.isCancelled])
    }
    static func replacement() async throws {
        let backend = BackendID.sefariaEmbedded
        let (session, model, first, firstID, providers) = try setup(backend)
        defer { withExtendedLifetime(model) {} }
        let second = try item(backend, work: "Exodus")
        let secondLocator = TextLocator(backend: backend, workKey: "Exodus", position: .canonicalRef("Exodus"))
        let secondID = try LegacyIdentityRegistry.shared.id(for: secondLocator, title: "Exodus")
        let gen = BackendCoordinator.shared.generation
        session.searchInBook(first)
        guard let firstTask = session.fixtureColdTask() else { record("replacement_late_first", false); return }
        await LibraryDataManager.shared.awaitLoad()
        session.searchInBook(second)
        guard let secondTask = session.fixtureColdTask() else { record("replacement_late_first", false); return }
        await LibraryDataManager.shared.awaitLoad(2)
        LibraryDataManager.shared.finishLoad(books: [firstID: book(backend, work: "Genesis", id: firstID)],
            backend: backend, generation: gen)
        await firstTask.value
        let before = await providers[backend]!.snapshot()
        let newerStillOwns = session.fixtureColdTask() != nil && session.isSearching
            && before.isEmpty && firstTask.isCancelled
        LibraryDataManager.shared.finishLoad(books: [secondID: book(backend, work: "Exodus", id: secondID, filter: "Tanakh/Torah/Exodus")],
            backend: backend, generation: gen)
        await secondTask.value
        if let submitted = session.fixtureSearchTask() { await submitted.value }
        let calls = await providers[backend]!.snapshot()
        record("replacement_late_first", newerStillOwns && calls.count == 1
               && calls[0].request.scopeWorkKeys == ["Exodus"] && session.selectedBookIds == [secondID]
               && !session.isSearching, ["dispatchCount": calls.count, "newerOwnerPreserved": newerStillOwns])
    }
    static func canonicalAfterLoad() async throws {
        let backend = BackendID.sefaria
        let (session, model, selected, _, providers) = try setup(backend)
        defer { withExtendedLifetime(model) {} }
        session.searchInBook(selected)
        guard let task = session.fixtureColdTask() else { record("canonical_identity_after_load", false); return }
        await LibraryDataManager.shared.awaitLoad()
        let locator = TextLocator(backend: backend, workKey: "Genesis", position: .canonicalRef("Genesis"))
        CrossBackendBookIdentityIndex.shared.register(
            LibraryWork(locator: locator, title: "Genesis", heTitle: nil, categories: [], description: nil), canonicalID: 701)
        LibraryDataManager.shared.finishLoad(books: [701: book(backend, work: "Genesis", id: 701)],
            backend: backend, generation: BackendCoordinator.shared.generation)
        await task.value
        if let submitted = session.fixtureSearchTask() { await submitted.value }
        let calls = await providers[backend]!.snapshot()
        record("canonical_identity_after_load", calls.count == 1 && calls[0].request.scopeWorkKeys == ["Genesis"]
               && session.selectedBookIds == [701])
    }
    static func genericScope() async throws {
        let backend = BackendID.sefariaEmbedded
        let (_, model, _, _, providers) = try setup(backend)
        let library = LibraryDataManager.shared
        library.isDataLoaded = true; library.loadedBackendID = backend
        library.loadedBackendGeneration = BackendCoordinator.shared.generation
        library.booksById = [
            1: book(backend, work: "Genesis", id: 1),
            2: book(backend, work: "Exodus", id: 2, filter: nil),
            3: book(.sefaria, work: "Genesis", id: 3)
        ]
        let scope = try MaktabahBackendAdapter.genericSearchScope(bookIDs: [1,2], in: library)
        record("partial_filters_retain_complete_work_set", scope.workKeys == ["Genesis","Exodus"] && scope.filters.isEmpty)
        for (name, ids) in [("unknown_selection_refuses_whole_scope", Set([1,99])),
                            ("foreign_selection_refuses_whole_scope", Set([1,3]))] {
            do { _ = try MaktabahBackendAdapter.genericSearchScope(bookIDs: ids, in: library); record(name,false) }
            catch { record(name,true) }
        }
        library.isDataLoaded = false
        let empty = try MaktabahBackendAdapter.genericSearchScope(bookIDs: [], in: library)
        record("unscoped_search_does_not_require_catalog", empty.workKeys.isEmpty && empty.filters.isEmpty)
        model.query = "initial refusal"; model.selectedBookIds = [1]
        model.isLoadingMoreBackendResults = true
        model.paginationState.applyInitialPage(pageTotal: 100, nextOffset: 50, count: 50)
        let prior = Task<Void, Never> { await Task.yield() }
        model.loadMoreBackendWork.withLock { $0 = prior }
        let before = model.backendSearchGeneration
        await model.startSearch()
        let calls = await providers[backend]!.snapshot()
        let hasError: Bool
        if case .error = model.state { hasError = true } else { hasError = false }
        record("initial_refusal_retires_previous_page_owner",
            calls.isEmpty && prior.isCancelled && !model.isSearching && !model.isLoadingMoreBackendResults
            && !model.paginationState.hasMore && model.backendSearchGeneration > before && hasError,
            ["dispatchCount": calls.count,"oldTaskCancelled": prior.isCancelled])
        model.paginationState.applyInitialPage(pageTotal: 100, nextOffset: 50, count: 50)
        model.loadNextBackendPage()
        record("page_refusal_clears_busy_preserves_cursor",
               !model.isLoadingMoreBackendResults && model.backendPaginationErrorMessage != nil
               && model.paginationState.nextOffset == 50)
        library.isDataLoaded = true; library.loadedBackendGeneration = BackendCoordinator.shared.generation + 1
        do { _ = try MaktabahBackendAdapter.genericSearchScope(bookIDs: [1], in: library);record("stale_catalog_generation_refused",false) }
        catch { record("stale_catalog_generation_refused",true) }
    }
    static func embedded() async throws {
        await SefariaRuntimeManager.shared.setFailure(false)
        for (name, keys, offset) in [
            ("embedded_first_page_scope_rpc", ["Genesis"], 0),
            ("embedded_next_page_scope_rpc", ["Genesis","Exodus"], 50),
            ("embedded_global_scope_rpc", [], 0)
        ] {
            await SefariaJSRPCBridge.shared.reset()
            _ = try await SefariaEmbeddedSearchAdapter.shared.search(LibrarySearchRequest(
                query: "rpc query", offset: offset, limit: 50, filters: ["old/browse/path"], scopeWorkKeys: keys))
            let calls = await SefariaJSRPCBridge.shared.snapshot()
            let payload = try JSONSerialization.jsonObject(with: Data(calls[0].json!.utf8)) as! [String:Any]
            record(name, calls.count == 1 && calls[0].method == "search.query" && calls[0].timeout == 15000
                && payload["scopeWorkKeys"] as? [String] == keys && payload["offset"] as? Int == offset)
        }
        await SefariaJSRPCBridge.shared.reset(failure: true)
        do {
            _ = try await SefariaEmbeddedSearchAdapter.shared.search(LibrarySearchRequest(query:"rpc fail", offset:0, limit:20))
            record("embedded_rpc_failure_propagates",false)
        } catch let error as SefariaRPCError { record("embedded_rpc_failure_propagates",error.code=="EXPLICIT_RPC_FAILURE") }
        await SefariaJSRPCBridge.shared.reset()
        await SefariaRuntimeManager.shared.setFailure(true)
        do {
            _ = try await SefariaEmbeddedSearchAdapter.shared.search(LibrarySearchRequest(query:"not ready", offset:0, limit:20))
            record("embedded_readiness_failure_no_rpc",false)
        } catch {
            let calls = await SefariaJSRPCBridge.shared.snapshot()
            record("embedded_readiness_failure_no_rpc",calls.isEmpty)
        }
        await SefariaRuntimeManager.shared.setFailure(false)
    }
    static func main() async throws {
        defer {
            LegacyIdentityRegistry.shared.flush()
            ScopeFixtureDefaults.make().removePersistentDomain(forName: ScopeFixtureDefaults.suite)
        }
        try await cold("legacy_cold_catalog_resumes_exact_scope")
        try await cold("embedded_cold_catalog_resumes_exact_scope",backend:.sefariaEmbedded)
        try await cold("canonical_cold_catalog_resumes_exact_scope",canonical:true)
        try await cold("cancel_pending_catalog",expected:"refuse") { session, _ in session.cancelSearch() }
        try await cold("query_change_retires_pending",expected:"refuse") { session, _ in session.query="changed" }
        try await cold("query_aba_retires_pending",expected:"refuse") { session, _ in session.query="changed";session.query="cold request" }
        try await cold("selected_ids_change_retires_pending",expected:"refuse") { session, _ in session.selectedBookIds=[99] }
        try await cold("scope_change_retires_pending",expected:"refuse") { session, _ in session.scope = .advanced }
        try await cold("options_change_retires_pending",expected:"refuse") { session, _ in session.sefariaReverseSort=true }
        try await cold("presentation_change_retires_pending",expected:"refuse") { session, _ in session.resultKitabFilter="new filter" }
        try await cold("backend_generation_change_refuses_late_ready",expected:"refuse") { _, _ in BackendCoordinator.shared.generation += 1 }
        try await cold("backend_change_refuses_late_ready",expected:"refuse") { _, _ in BackendCoordinator.shared.activeBackendID = .sefariaEmbedded }
        try await cold("model_replacement_retires_pending",expected:"refuse") { session, _ in session.searchViewModel=nil }
        try await cold("clear_results_retires_pending",expected:"refuse") { session, _ in session.clearResults() }
        try await cold("missing_book_after_catalog_ready_reports_error",expected:"error",omitBook:true)
        try await cold("failed_catalog_load_reports_error",expected:"error",loaded:false)
        try await cold("wrong_backend_catalog_reports_error",expected:"error",catalogBackend:.sefariaEmbedded)
        try await cold("wrong_generation_catalog_reports_error",expected:"error",generationOffset:1)
        try await replacement()
        try await canonicalAfterLoad()
        try await genericScope()
        try await embedded()
        let pass=checks.filter { $0["status"] as? String == "PASS" }.count
        let result:[String:Any]=["PASS":pass,"FAIL":checks.count-pass,"NOT_RUN":0,"SKIP":0,
            "cases":checks,"appUIEngineOrSQLAcceptance":false,
            "scope":"Original controller state/methods, full generic SearchViewModel execution/stop/page methods, adapter request mapping and original Embedded adapter; explicit catalog/provider/RPC ports"]
        print(String(decoding:try JSONSerialization.data(withJSONObject:result,options:[.sortedKeys,.prettyPrinted]),as:UTF8.self))
    }
}
