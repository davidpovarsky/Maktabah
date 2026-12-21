//
//  Search+Execution.swift
//  Maktabah
//

import Foundation

extension SearchViewModel {
    func effectiveBackendSearchOptions() -> LibrarySearchOptions {
        var options = backendSearchOptions
        options.searchMode = searchMode.librarySearchMode
        switch searchMode {
        case .phrase:
            options.matchMode = .exact
            options.wordDistance = 0
        case .near:
            options.wordDistance = max(1, nearDistance)
        case .contains, .or:
            options.matchMode = .hebrewLemmatized
        }
        return options
    }

    /// The original book-search sheet binds these inputs directly. Retire its
    /// generic request owner before a different query/scope can reuse the cursor.
    /// Keep already displayed rows and their source counts until a new submission.
    func backendSearchInputDidChange() {
        guard MaktabahBackendAdapter.usesGenericModels else { return }
        stopSearch()
        paginationState = BackendPaginationState(
            nextOffset: nil, totalResults: paginationState.totalResults,
            loadedCount: paginationState.loadedCount,
            lastCommittedOffset: paginationState.lastCommittedOffset
        )
        backendPaginationErrorMessage = nil
    }

    func loadNextBackendPage() {
        guard !isSearching,
              !isLoadingMoreBackendResults,
              paginationState.hasMore,
              let offset = paginationState.nextOffset else { return }

        isLoadingMoreBackendResults = true
        backendPaginationErrorMessage = nil
        let generation = backendSearchGeneration
        let requestQuery = query
        let resolvedScope: (workKeys: [String], filters: [String])
        do {
            resolvedScope = try MaktabahBackendAdapter.genericSearchScope(bookIDs: selectedBookIds, in: ldm)
        } catch {
            isLoadingMoreBackendResults = false
            backendPaginationErrorMessage = error.localizedDescription
            return
        }
        let options = effectiveBackendSearchOptions()
        let request = LibrarySearchRequest(
            query: requestQuery, offset: offset, limit: backendPageSize,
            filters: resolvedScope.filters, scopeWorkKeys: resolvedScope.workKeys, options: options
        )
        let configuration = LibrarySearchRequest(
            query: requestQuery, offset: 0, limit: backendPageSize,
            filters: resolvedScope.filters, scopeWorkKeys: resolvedScope.workKeys, options: options
        )

        loadMoreBackendWork.withLock {
            $0?.cancel()
            $0 = nil
        }
        let attempt = originalPageLedger.begin(
            generation: generation,
            request: .encode(request, configuration: configuration, offset: request.offset, limit: request.limit),
            replacing: false, consumedBefore: paginationState.loadedCount, cursorBefore: paginationState.nextOffset
        )
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.backendSearchGeneration == generation {
                    self.isLoadingMoreBackendResults = false
                    self.loadMoreBackendWork.withLock { $0 = nil }
                }
            }
            do {
                let page = try await BackendCoordinator.shared.search(request)
                try Task.checkCancellation()
                guard self.backendSearchGeneration == generation else { return }

                let newResults = try page.hits.map(MaktabahBackendAdapter.searchItem)
                self.results.append(contentsOf: newResults)
                #if os(macOS)
                self.searchDidReceiveResult.send()
                #endif
                self.paginationState.applyNextPage(requestedOffset: offset, pageTotal: page.total, nextOffset: page.nextOffset, count: newResults.count)
                self.completedTables = self.results.count
                self.recordOriginalBackendPage(page, attempt: attempt, mappedCount: newResults.count)
            } catch is CancellationError {
                self.originalPageLedger.fail(attempt, cancelled: true)
                return
            } catch {
                guard self.backendSearchGeneration == generation else { return }
                self.originalPageLedger.fail(attempt, cancelled: false)
                self.backendPaginationErrorMessage = error.localizedDescription
                #if DEBUG
                print("Error loading next page: \(error)")
                #endif
            }
        }
        loadMoreBackendWork.withLock { $0 = task }
    }

    /// Observe only the existing committed pagination and original source
    /// evidence. Missing API evidence is not promoted to a completeness claim.
    private func recordOriginalBackendPage(
        _ page: LibrarySearchPage,
        attempt: OriginalSearchPageLedger.Attempt?,
        mappedCount: Int
    ) {
        let sourceEvidence: Data?
        if let evidence = page.sourceEvidence {
            guard let encoded = OriginalSearchPageLedger.encodeEvidence(evidence) else {
                if let attempt, originalPageLedger.snapshot.active == attempt {
                    originalPageLedger.observationFailed(generation: attempt.generation)
                }
                return
            }
            sourceEvidence = encoded
        } else {
            sourceEvidence = nil
        }
        originalPageLedger.accept(
            attempt, rawCount: page.sourceEvidence?.rawHitCount ?? page.hits.count,
            mappedCount: mappedCount, consumedAfter: paginationState.loadedCount,
            cursorAfter: paginationState.nextOffset, hasMore: paginationState.hasMore,
            rawNextOffset: page.nextOffset, sourceEvidence: sourceEvidence
        )
    }

    // MARK: - Search Execution

    func setSelectedBooks(_ bookIds: Set<Int>) {
        selectedBookIds = bookIds
    }

    func resetAndUpdateQuery() {
        results = []
        SearchHitResolver.shared.clearCache()
        totalTables = 0
        completedTables = 0
        completedRowsInTable = 0
        totalRowsInTable = 0
        #if os(iOS)
        activeQuery = query
        activeSearchMode = searchMode
        activeNearDistance = nearDistance
        #endif
    }

    func startSearch() async {
        guard !Task.isCancelled else { return }
        if query.isEmpty { return }

        // Actor prechecks may return after stopSearch or a source replacement.
        // That retired starter must not acquire a new search generation.
        let startGeneration = backendSearchGeneration
        let startBackend = BackendCoordinator.shared.activeBackendID
        let startBackendGeneration = BackendCoordinator.shared.generation
        func isCurrentStart() -> Bool {
            !Task.isCancelled
                && backendSearchGeneration == startGeneration
                && BackendCoordinator.shared.activeBackendID == startBackend
                && BackendCoordinator.shared.generation == startBackendGeneration
        }

        let enginePaused = await searchEngine.currentlyPaused()
        guard isCurrentStart() else { return }
        if enginePaused || isPaused {
            await searchEngine.resume()
            guard isCurrentStart() else { return }
            isPaused = false
            return
        }

        let engineRunning = await searchEngine.isRunning()
        guard isCurrentStart() else { return }
        if engineRunning || isSearching {
            await searchEngine.pause()
            guard isCurrentStart() else { return }
            isPaused = true
            return
        }

        isSearching = true
        if case .error = state { state = .loaded }
        backendPaginationErrorMessage = nil
        isPaused = false
        cancelCompletionDismiss()
        resetAndUpdateQuery()

        if MaktabahBackendAdapter.usesGenericModels {
            #if os(macOS)
            // Generic pages replace `results` directly; the table projects them on reload.
            searchNeedsReload.send(())
            #endif
            let requestQuery = query
            let resolvedScope: (workKeys: [String], filters: [String])
            do {
                resolvedScope = try MaktabahBackendAdapter.genericSearchScope(bookIDs: selectedBookIds, in: ldm)
            } catch {
                // Retire any original page/search owner before publishing the refusal.
                stopSearch()
                paginationState.reset()
                state = .error(error.localizedDescription)
                return
            }
            let options = effectiveBackendSearchOptions()

            // A fresh submission owns a new first page, even when its inputs
            // equal the previous search. Its old page task/cursor cannot survive.
            loadMoreBackendWork.withLock { $0?.cancel(); $0 = nil }
            isLoadingMoreBackendResults = false
            paginationState.reset()
            backendSearchGeneration &+= 1
            let generation = backendSearchGeneration
            originalPageLedger.invalidate(generation: generation)
            let request = LibrarySearchRequest(
                query: requestQuery, offset: 0, limit: backendPageSize,
                filters: resolvedScope.filters, scopeWorkKeys: resolvedScope.workKeys, options: options
            )
            let attempt = originalPageLedger.begin(
                generation: generation,
                request: .encode(request, configuration: request, offset: request.offset, limit: request.limit),
                replacing: true, consumedBefore: paginationState.loadedCount, cursorBefore: paginationState.nextOffset
            )

            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let page = try await BackendCoordinator.shared.search(request)
                    try Task.checkCancellation()
                    guard self.backendSearchGeneration == generation else { return }

                    results = try page.hits.map(MaktabahBackendAdapter.searchItem)
                    paginationState.applyInitialPage(pageTotal: page.total, nextOffset: page.nextOffset, count: results.count)
                    totalTables = max(paginationState.totalResults, 1)
                    completedTables = results.count
                    recordOriginalBackendPage(page, attempt: attempt, mappedCount: results.count)
                    isSearching = false
                    #if os(macOS)
                    searchNeedsReload.send(())
                    searchDidComplete.send()
                    #endif
                } catch is CancellationError {
                    originalPageLedger.fail(attempt, cancelled: true)
                    if self.backendSearchGeneration == generation {
                        isSearching = false
                    }
                } catch LibraryBackendError.staleRequest {
                    originalPageLedger.fail(attempt, cancelled: false)
                    if self.backendSearchGeneration == generation {
                        results = []
                        isSearching = false
                    }
                } catch {
                    originalPageLedger.fail(attempt, cancelled: false)
                    if self.backendSearchGeneration == generation {
                        isSearching = false
                        state = .error(error.localizedDescription)
                    }
                }
                if self.backendSearchGeneration == generation {
                    searchWork.withLock { $0 = nil }
                }
            }
            searchWork.withLock { $0 = task }
            await task.value
            return
        }

        // The legacy table scanner has no generic-backend page commitment.
        originalPageLedger.invalidate(generation: backendSearchGeneration)
        let tablesToScan = resolveTablesToScan()
        if tablesToScan.isEmpty {
            stopSearch()
            #if os(macOS)
            searchDidComplete.send()
            #endif
            return
        }

        let task = Task.detached(priority: .userInitiated) { [weak self, tablesToScan] in
            guard let self else { return }

            let searchParams = await LibrarySearchParams(
                tableToScan: tablesToScan,
                searchEngine: searchEngine,
                query: query.replacing("،", with: ","),
                mode: searchMode,
                nearDistance: nearDistance
            )
            let searchCallbacks = await makeLibrarySearchCallbacks()

            await LibrarySearchCoordinator.shared.performSearch(
                params: searchParams,
                callbacks: searchCallbacks
            )
        }

        searchWork.withLock { $0 = task }
    }

    func handleSearchCompletion() {
        emitComplete()
        var delay = 0.5
        #if os(macOS)
        delay = 1
        #endif

        let dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled, isSearching else { return }
            stopSearch()
            #if os(macOS)
            searchDidComplete.send()
            #endif
        }
        completionDismissTask.withLock { $0 = dismissTask }
    }

    func stopSearch() {
        cancelCompletionDismiss()
        Task { [searchEngine] in
            await searchEngine.stop()
        }
        clearSearchWork()
        loadMoreBackendWork.withLock {
            $0?.cancel()
            $0 = nil
        }
        backendSearchGeneration &+= 1
        originalPageLedger.invalidate(generation: backendSearchGeneration)
        isSearching = false
        isLoadingMoreBackendResults = false
        isPaused = false
    }

    func clearResults() {
        stopSearch()
        results.removeAll()
        SearchHitResolver.shared.clearCache()
        paginationState.reset()
        #if os(iOS)
        resultKitabFilter = ""
        activeQuery = ""
        #endif
    }

    func removeResults(withIds ids: Set<String>) {
        guard !ids.isEmpty else { return }
        results.removeAll { ids.contains($0.id) }
    }

    func sortResults(by key: SearchSortKey, ascending: Bool) {
        SearchResultsSorter.sort(&results, by: key, ascending: ascending)
    }

    // MARK: - Helpers

    func resolveTablesToScan() -> Set<String> {
        if !selectedBookIds.isEmpty {
            return Set(selectedBookIds.map { "b\($0)" })
        }
        #if os(iOS)
        return LibrarySearchCoordinator.shared.getCheckedTables(displayedCategories)
        #else
        if !targetBookId.isEmpty {
            return [targetBookId]
        }
        return []
        #endif
    }

    func makeLibrarySearchCallbacks() -> LibrarySearchCallbacks {
        LibrarySearchCallbacks(
            onInitialize: { [weak self] total in self?.emitInitialize(total: total) },
            onTableProgress: { [weak self] completed in self?.emitTableProgress(completed: completed) },
            onRowProgress: { [weak self] _, tableName, current, total in
                self?.emitRowProgress(tableName: tableName, current: current, total: total)
            },
            completion: { [weak self] items in self?.emitResults(items: items) },
            onFailure: { [weak self] message in self?.state = .error(message) },
            onComplete: { [weak self] in self?.handleSearchCompletion() }
        )
    }

    // MARK: - Emits

    func emitInitialize(total: Int) {
        totalTables = total
        completedTables = 0
        #if os(macOS)
        searchDidInitialize.send(total)
        #endif
    }

    func emitTableProgress(completed: Int) {
        completedTables = completed
        #if os(macOS)
        searchProgressDidUpdate.send((completed: completed, totalTables))
        #endif
    }

    func emitRowProgress(tableName: String, current: Int, total: Int) {
        currentTable = tableName
        completedRowsInTable = current
        totalRowsInTable = total
        #if os(macOS)
        rowProgressDidUpdate.send((completed: current, total: total))
        #endif
    }

    func emitResults(items: [SearchResultItem]) {
        guard isSearching, !items.isEmpty else { return }
        results.append(contentsOf: items)
        #if os(macOS)
        searchDidReceiveResult.send()
        #endif
    }

    func emitComplete() {
        completedTables = totalTables
        if totalRowsInTable > 0 {
            completedRowsInTable = totalRowsInTable
        }
        #if os(macOS)
        searchProgressDidUpdate.send((completed: totalTables, total: totalTables))
        #endif
    }
}
