import Combine
import Foundation

@MainActor
final class OtzariaTextSearchViewModel: ObservableObject, @unchecked Sendable {
    typealias ResultRecord = OtzariaSearchResultStore<SearchResultItem>.Record
    @Published private(set) var searchRecords: [ResultRecord] = []
    @Published var query = ""
    @Published var negativeQuery = ""
    @Published var results: [SearchResultItem] = []
    @Published var enginePage: OtzariaSearchPage?
    @Published var mode: OtzariaSearchMode = .advanced
    @Published var order: OtzariaSearchOrder = .catalogue
    @Published var scope: OtzariaSearchScope = .wordDistance
    @Published var negativeScope: OtzariaSearchScope = .wordDistance
    @Published var wordMatchMode: OtzariaWordMatchMode = .all
    @Published var wordMatchCount = 1
    @Published var grouping: OtzariaResultGrouping?
    @Published var distance = 0
    @Published var negativeDistance = 0
    @Published var customSpacing: [String: String] = [:]
    @Published var negativeCustomSpacing: [String: String] = [:]
    @Published var alternativeWords: [String: [String]] = [:]
    @Published var negativeAlternativeWords: [String: [String]] = [:]
    @Published var searchOptions: [String: [String: Bool]] = [:]
    @Published var negativeSearchOptions: [String: [String: Bool]] = [:]
    @Published var matchNikud = false
    @Published var matchTaamim = false
    @Published var isSearching = false
    @Published var isIndexing = false
    @Published var isInstallingArtifact = false
    @Published var selectedBookIds: Set<Int> = []
    @Published var hasMore = false
    @Published var isLoadingMore = false
    @Published var status: OtzariaSearchIndexStatus = .unavailable
    @Published var errorMessage: String?
    @Published var indexStatusDetail: String?

    var resultsTruncated: Bool { enginePage?.truncated == true }
    var totalCount: UInt32 { enginePage?.totalCount ?? 0 }
    var groupCount: UInt32? { enginePage?.groupCount }
    var isReady: Bool {
        if case .ready = status { return true }
        return false
    }

    #if DEBUG
    /// Observes the original engine and retained metadata after a real commit.
    var nativePageObserver: ((OtzariaSearchRequest, OtzariaSearchPage, [ResultRecord], Int) -> Void)?
    #endif

    private let repository = OtzariaTantivySearchRepository.shared
    private let indexingService = OtzariaSearchIndexingService.shared
    private let artifactService = OtzariaSearchArtifactService.shared
    private var currentTask: Task<Void, Never>?
    // An index owner must never cancel or clear a later search task. The task
    // also scopes service cancellation to this caller, including awaited installs.
    private var indexTask: Task<Bool, Never>?
    private var indexOperationID: UUID?
    private var searchGeneration: Int = 0
    let originalPageLedger = OriginalSearchPageLedger()
    private var paginationTask: Task<Void, Never>?
    private var resultStore = OtzariaSearchResultStore<SearchResultItem>()
    private var executedRequest: OtzariaSearchRequest?
    private var executedDatabasePath: String?
    private var executedBackendGeneration: UInt64?
    private var executedProfileID: String?
    // Every continuation belongs to the first page actually accepted by this
    // store. A fresh per-page witness would permit mixed index generations.
    private var executedSource: (revision: UInt64, fingerprint: Data)?

    private func store(
        page: OtzariaSearchPage, items: [SearchResultItem], replacing: Bool,
        source: (revision: UInt64, fingerprint: Data)
    ) throws {
        try resultStore.apply(page: page, items: items, replacing: replacing)
        if replacing { executedSource = source }
        searchRecords = resultStore.records
        results = searchRecords.map(\.item)
        enginePage = page
        hasMore = page.hasNextPage(consumed: resultStore.consumedCount)
    }

    private var statusGeneration = 0

    private struct IndexOperation: Sendable {
        let id: UUID
        let statusGeneration: Int
        let searchGeneration: Int
        let selection: OtzariaDatabaseAccessController.SelectionObservation
        let profileID: String
        let databasePath: String

        func matchesSource() -> Bool {
            selection == OtzariaDatabaseAccessController.shared.selectionObservation()
                && profileID == OtzariaDataProfileRegistry.activeProfileID
                && databasePath == OtzariaMaktabahBridge.shared.databasePath
        }
    }

    private func beginIndexOperation(path: String) -> IndexOperation {
        let operation = IndexOperation(
            id: UUID(), statusGeneration: statusGeneration,
            searchGeneration: searchGeneration,
            selection: OtzariaDatabaseAccessController.shared.selectionObservation(),
            profileID: OtzariaDataProfileRegistry.activeProfileID, databasePath: path
        )
        indexOperationID = operation.id
        return operation
    }

    private func acceptsIndexPublication(_ operation: IndexOperation) -> Bool {
        indexOperationID == operation.id
            && statusGeneration == operation.statusGeneration
            && searchGeneration == operation.searchGeneration
            && operation.matchesSource()
    }

    private func finishIndexOperation(_ operation: IndexOperation) {
        // A superseded owner cannot clear the replacement's task or busy flags.
        guard indexOperationID == operation.id else { return }
        indexOperationID = nil
        indexTask = nil
        isInstallingArtifact = false
        isIndexing = false
        // Source invalidation revokes publication, but the same owner must still
        // release its flags even when the status generation has advanced.
        if statusGeneration == operation.statusGeneration && !operation.matchesSource() {
            invalidateSourceReadiness()
            errorMessage = nil
        }
    }

    /// A replaced library invalidates old readiness and all pending status
    /// publications. Clearing result rows alone does not revoke that authority.
    func invalidateSourceReadiness() {
        originalPageLedger.invalidate(generation: UInt64(searchGeneration))
        statusGeneration += 1
        status = .unavailable
        indexStatusDetail = nil
    }

    private func applyReadFailureToReadiness(_ error: Error) {
        guard let artifactError = error as? OtzariaSearchArtifactError,
              case .incompatible = artifactError else { return }
        invalidateSourceReadiness()
        status = .repairRequired(error.localizedDescription)
        indexStatusDetail = error.localizedDescription
    }

    func refreshStatus() {
        guard !isIndexing, !isInstallingArtifact else { return }
        statusGeneration += 1
        let generation = statusGeneration
        let profile = OtzariaDataProfileRegistry.activeProfileID
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            status = .unavailable
            indexStatusDetail = nil
            return
        }
        Task.detached(priority: .utility) { [repository] in
            do {
                if try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded() {
                    repository.invalidate(databasePath: path)
                    OtzariaIndexFileLogger.log("validated lexical.db release installed; search engine cache refreshed")
                }
            } catch {
                // A prior validated lexical.db remains in place. Morphology is
                // optional; lexical search/indexing must not be blocked.
                OtzariaIndexFileLogger.logError("lexical.db background refresh failed; retaining fallback", error: error)
            }
        }
        let manager = OtzariaSearchIndexManager.shared
        if OtzariaDatabaseAccessController.shared.source == .managedInternal,
           let storage = try? OtzariaSearchArtifactStorage() {
            let fileManager = FileManager.default
            let interrupted = fileManager.fileExists(
                atPath: storage.stagingURL(databasePath: path).path
            ) || (
                !fileManager.fileExists(atPath: manager.indexURL(for: path).path)
                && fileManager.fileExists(atPath: manager.previousIndexURL(for: path).path)
            )
            if interrupted {
                status = .checkingPackage
                Task.detached(priority: .utility) { [artifactService] in
                    let recovery: Result<Void, Error>
                    do {
                        try await artifactService.recoverInterruptedInstallation(databasePath: path, profileID: profile)
                        recovery = .success(())
                    } catch {
                        OtzariaIndexFileLogger.logError("interrupted search installation recovery failed", error: error)
                        recovery = .failure(error)
                    }
                    await MainActor.run {
                        guard self.statusGeneration == generation,
                              path == OtzariaMaktabahBridge.shared.databasePath,
                              profile == OtzariaDataProfileRegistry.activeProfileID,
                              !self.isIndexing, !self.isInstallingArtifact else { return }
                        switch recovery {
                        case .success:
                            self.errorMessage = nil
                            self.refreshStatus()
                        case .failure(let error):
                            self.applyReadinessFailure(error)
                        }
                    }
                }
                return
            }
        }
        status = .checkingPackage
        Task.detached(priority: .utility) { [repository] in
            let validation: Result<UInt64, Error>
            do {
                let count = try manager.validateCurrentIndex(databasePath: path)
                repository.invalidate(databasePath: path)
                guard try repository.documentCount(databasePath: path) == count else {
                    throw OtzariaSearchError.invalidEngineResponse("ספירת המסמכים השתנתה בעת פתיחת האינדקס.")
                }
                validation = .success(count)
            } catch {
                repository.invalidate(databasePath: path)
                OtzariaIndexFileLogger.logError("fresh index readiness validation failed", error: error)
                validation = .failure(error)
            }
            await MainActor.run {
                guard self.statusGeneration == generation,
                      path == OtzariaMaktabahBridge.shared.databasePath,
                      profile == OtzariaDataProfileRegistry.activeProfileID,
                      !self.isIndexing, !self.isInstallingArtifact else { return }
                self.applyIndexValidation(validation, path: path, profile: profile, generation: generation)
            }
        }
    }

    private func isStorageLockAcquisitionFailure(_ error: Error) -> Bool {
        var current: Error? = error
        var visited = Set<ObjectIdentifier>()
        while let cause = current {
            if cause is ITorahStorageLock.AcquisitionError { return true }
            let value = cause as NSError
            guard visited.insert(ObjectIdentifier(value)).inserted else { return false }
            if value.domain == ITorahStorageLock.AcquisitionError.errorDomain { return true }
            current = value.userInfo[NSUnderlyingErrorKey] as? Error
        }
        return false
    }

    private func applyReadinessFailure(_ error: Error) {
        errorMessage = error.localizedDescription
        indexStatusDetail = error.localizedDescription
        status = .failed(error.localizedDescription)
    }

    private func applyIndexValidation(_ validation: Result<UInt64, Error>, path: String, profile: String, generation: Int) {
        let manager = OtzariaSearchIndexManager.shared
        switch validation {
        case .success(let count):
            errorMessage = nil
            status = .ready(documentCount: count)
            indexStatusDetail = buildInfoDetail()
            return
        case .failure(let error):
            if isStorageLockAcquisitionFailure(error) {
                applyReadinessFailure(error)
                return
            }
            if FileManager.default.fileExists(atPath: manager.indexURL(for: path).path) {
                status = .repairRequired(error.localizedDescription)
                indexStatusDetail = error.localizedDescription
                return
            }
        }
        if OtzariaDatabaseAccessController.shared.source == .managedInternal {
            status = .checkingPackage
            indexStatusDetail = buildInfoDetail()
            let trustedIdentity = manager.trustedManagedArtifactIdentity(databasePath: path)
            Task.detached(priority: .utility) { [artifactService] in
                do {
                    let availability = try await artifactService.checkAvailability(databasePath: path)
                    await MainActor.run {
                        guard self.statusGeneration == generation,
                              path == OtzariaMaktabahBridge.shared.databasePath,
                              profile == OtzariaDataProfileRegistry.activeProfileID,
                              !self.isIndexing, !self.isInstallingArtifact else { return }
                        self.errorMessage = nil
                        let availableIdentity = availability.artifact.manifest.artifactIdentity
                        switch OtzariaSearchArtifactPolicy.managedDiscoveryDisposition(
                            trustedArtifactIdentity: trustedIdentity,
                            availableArtifactIdentity: availableIdentity
                        ) {
                        case .repairRequired:
                            self.status = .repairRequired(
                                "החבילה המותקנת זוהתה, אך פתיחת האינדקס או metadata משני דורשים תיקון."
                            )
                        case .updateAvailable:
                            self.status = .updateAvailable(
                                downloadBytes: availability.artifact.manifest.lexicalArtifact.packagedBytes,
                                artifactIdentity: availableIdentity
                            )
                        case .available:
                            self.status = .packageAvailable(
                                downloadBytes: availability.artifact.manifest.lexicalArtifact.packagedBytes,
                                requiredBytes: availability.requiredFreeBytes,
                                availableBytes: availability.availableFreeBytes
                            )
                        }
                    }
                } catch {
                    await MainActor.run {
                        guard self.statusGeneration == generation,
                              path == OtzariaMaktabahBridge.shared.databasePath,
                              profile == OtzariaDataProfileRegistry.activeProfileID,
                              !self.isIndexing, !self.isInstallingArtifact else { return }
                        if self.isStorageLockAcquisitionFailure(error) {
                            self.applyReadinessFailure(error)
                        } else if trustedIdentity != nil {
                            self.status = .repairRequired(error.localizedDescription)
                        } else {
                            self.status = .packageUnavailable(error.localizedDescription)
                        }
                    }
                }
            }
            return
        }
        if let compatibility = manager.compatibility(databasePath: path), compatibility.requiresRebuild {
            status = .rebuildRequired(compatibility.reason ?? compatibility.status)
            return
        }
        if let checkpoint = manager.checkpoint(indexURL: manager.buildingIndexURL(for: path)) {
            status = .paused(processedBooks: checkpoint.committedBooks, totalBooks: max(checkpoint.totalBooks, 1))
            indexStatusDetail = "קיימת בנייה חלקית מחויבת; לחיצה על המשך אינדוקס תמשיך מה־checkpoint."
        } else {
            status = .notBuilt
            indexStatusDetail = buildInfoDetail()
        }
    }

    func rebuildIndex() {
        statusGeneration += 1
        if OtzariaDatabaseAccessController.shared.source == .managedInternal {
            installPrebuiltIndex()
            return
        }
        OtzariaIndexFileLogger.clearLog()
        currentTask?.cancel()
        indexTask?.cancel()
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            status = .unavailable
            return
        }

        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = false
        isIndexing = true
        status = .building(processedBooks: 0, totalBooks: 0, processedLines: 0)
        errorMessage = nil
        indexStatusDetail = nil

        indexTask = Task { [indexingService] in
            let finish = MaayanotDiagnostics.begin(.database)
            defer {
                if !self.acceptsIndexPublication(operation) || Task.isCancelled { finish(.cancel) }
                else if case .ready = self.status { finish(.success) }
                else if case .failed = self.status { finish(.failure) }
                else { finish(.cancel) }
                self.finishIndexOperation(operation)
            }
            do {
                let count = try await indexingService.rebuildIndex(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        self.status = progress.totalBooks > 0 && progress.processedBooks >= progress.totalBooks
                            ? .finalizing
                            : .building(
                                processedBooks: progress.processedBooks,
                                totalBooks: progress.totalBooks,
                                processedLines: progress.processedLines
                            )
                    }
                }
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch is CancellationError {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.finishPaused(path: path)
            } catch OtzariaSearchError.indexingCancelled {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.finishPaused(path: path)
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                OtzariaIndexFileLogger.logError("indexing failed", error: error)
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
            }
            return false
        }
    }

    func cancelIndexing() {
        indexTask?.cancel()
        if isInstallingArtifact { return }
        indexStatusDetail = "עוצר לאחר rollback לנקודת ה־checkpoint המחויבת האחרונה…"
    }

    private func installPrebuiltIndex() {
        statusGeneration += 1
        currentTask?.cancel()
        indexTask?.cancel()
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            status = .unavailable
            return
        }
        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = true
        isIndexing = true
        errorMessage = nil
        indexTask = Task { [artifactService, repository] in
            let finish = MaayanotDiagnostics.begin(.database)
            defer {
                if !self.acceptsIndexPublication(operation) || Task.isCancelled { finish(.cancel) }
                else if case .ready = self.status { finish(.success) }
                else if case .failed = self.status { finish(.failure) }
                else { finish(.cancel) }
                self.finishIndexOperation(operation)
            }
            do {
                let count = try await artifactService.install(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        switch progress.stage {
                        case .downloading, .verifying:
                            self.status = .downloadingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .extracting, .installing:
                            self.status = .installingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .ready:
                            break
                        }
                    }
                }
                repository.invalidate(databasePath: path)
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
                return false
            }
        }
    }

    @discardableResult
    func installManagedArtifactAndWait() async -> Bool {
        guard !isInstallingArtifact, !isIndexing else { return false }
        statusGeneration += 1
        guard !isReady else { return true }
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard let path = OtzariaMaktabahBridge.shared.databasePath,
              path == selection.url?.path else {
            status = .unavailable
            return false
        }
        let operation = beginIndexOperation(path: path)
        isInstallingArtifact = true
        isIndexing = true
        errorMessage = nil
        let cancelledBeforeStart = Task.isCancelled
        let task = Task { [artifactService, repository] in
            let finish = MaayanotDiagnostics.begin(.database)
            defer {
                if !self.acceptsIndexPublication(operation) || Task.isCancelled { finish(.cancel) }
                else if case .ready = self.status { finish(.success) }
                else if case .failed = self.status { finish(.failure) }
                else { finish(.cancel) }
                self.finishIndexOperation(operation)
            }
            do {
                if cancelledBeforeStart { throw CancellationError() }
                let count = try await artifactService.install(databasePath: path) { progress in
                    Task { @MainActor in
                        guard self.acceptsIndexPublication(operation),
                              self.indexTask?.isCancelled == false else { return }
                        switch progress.stage {
                        case .downloading, .verifying:
                            self.status = .downloadingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .extracting, .installing:
                            self.status = .installingPackage(
                                completedBytes: progress.completedBytes,
                                totalBytes: progress.totalBytes
                            )
                        case .ready: break
                        }
                    }
                }
                repository.invalidate(databasePath: path)
                try Task.checkCancellation()
                guard self.acceptsIndexPublication(operation) else { return false }
                self.status = .ready(documentCount: count)
                self.indexStatusDetail = self.buildInfoDetail()
                return true
            } catch {
                guard self.acceptsIndexPublication(operation) else { return false }
                self.errorMessage = error.localizedDescription
                self.status = .failed(error.localizedDescription)
                return false
            }
        }
        indexTask = task
        return await withTaskCancellationHandler(
            operation: { await task.value },
            onCancel: { task.cancel() }
        )
    }

    func removeManagedIndex(selection: OtzariaDatabaseAccessController.SelectionObservation) async {
        guard !isInstallingArtifact, !isIndexing, !Task.isCancelled,
              selection == OtzariaDatabaseAccessController.shared.selectionObservation() else { return }
        statusGeneration += 1
        let generation = statusGeneration
        let profile = OtzariaDataProfileRegistry.activeProfileID
        guard let path = OtzariaMaktabahBridge.shared.databasePath,
              path == selection.url?.path else { return }
        let matchesSource: @Sendable () -> Bool = {
            selection == OtzariaDatabaseAccessController.shared.selectionObservation()
                && profile == OtzariaDataProfileRegistry.activeProfileID
                && path == OtzariaMaktabahBridge.shared.databasePath
        }
        do {
            try await artifactService.removeManagedIndex(databasePath: path) {
                guard self.statusGeneration == generation,
                      !self.isInstallingArtifact, !self.isIndexing,
                      matchesSource() else { throw CancellationError() }
            }
            repository.invalidate(databasePath: path)
            guard statusGeneration == generation, matchesSource() else { return }
            status = .notBuilt
        } catch {
            guard statusGeneration == generation, matchesSource() else { return }
            status = .failed(error.localizedDescription)
        }
    }

    private func makeSearchRequest(query: String, offset: Int = 0, limit: Int = 100) -> OtzariaSearchRequest {
        let sortedIds = selectedBookIds.sorted()
        let facets = sortedIds.isEmpty ? ["/"] : sortedIds.map { "/book/\($0)" }
        let bookIds = sortedIds.isEmpty ? nil : sortedIds
        return OtzariaSearchRequest(
            query: query,
            mode: mode,
            facets: facets,
            limit: limit,
            offset: offset,
            order: order,
            distance: distance,
            negativeQuery: negativeQuery,
            negativeDistance: negativeDistance,
            scope: scope,
            negativeScope: negativeScope,
            wordMatchMode: wordMatchMode,
            wordMatchCount: wordMatchMode == .atLeast ? wordMatchCount : nil,
            customSpacing: customSpacing,
            negativeCustomSpacing: negativeCustomSpacing,
            alternativeWords: alternativeWords,
            negativeAlternativeWords: negativeAlternativeWords,
            searchOptions: searchOptions,
            negativeSearchOptions: negativeSearchOptions,
            matchNikud: matchNikud,
            matchTaamim: matchTaamim,
            grouping: grouping,
            bookIds: bookIds
        )
    }

    func search() {
        searchGeneration += 1
        originalPageLedger.invalidate(generation: UInt64(searchGeneration))
        let generation = searchGeneration
        currentTask?.cancel()
        indexTask?.cancel()
        paginationTask?.cancel()
        executedSource = nil
        resultStore.clear()
        searchRecords = []
        results = []
        enginePage = nil
        executedRequest = nil
        executedDatabasePath = nil
        executedProfileID = nil
        isSearching = false
        isLoadingMore = false
        hasMore = false

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { clear(); return }
        guard let path = OtzariaMaktabahBridge.shared.databasePath else {
            errorMessage = OtzariaSearchError.databaseNotSelected.localizedDescription
            status = .unavailable
            return
        }

        let finalURL = OtzariaSearchIndexManager.shared.indexURL(for: path)
        guard FileManager.default.fileExists(atPath: finalURL.path) else {
            status = .notBuilt
            errorMessage = OtzariaDatabaseAccessController.shared.source == .managedInternal
                ? "האינדקס אינו מוכן. הורד והתקן חבילת חיפוש תואמת לפני החיפוש."
                : "האינדקס אינו מוכן. בנה או המשך את אינדקס אוצריא לפני החיפוש."
            return
        }

        isSearching = true
        errorMessage = nil
        hasMore = false
        let request = makeSearchRequest(query: trimmed, offset: 0, limit: 100)
        executedRequest = request
        executedDatabasePath = path
        let backendGeneration = BackendCoordinator.shared.generation
        let profile = OtzariaDataProfileRegistry.activeProfileID
        executedBackendGeneration = backendGeneration
        executedProfileID = profile
        let attempt = originalPageLedger.begin(
            generation: UInt64(generation),
            request: .encode(request, configuration: request, offset: request.offset, limit: request.limit),
            replacing: true, consumedBefore: resultStore.consumedCount, cursorBefore: request.offset
        )

        let finish = MaayanotDiagnostics.begin(.database)
        currentTask = Task.detached(priority: .userInitiated) { [repository] in
            do {
                let source = repository.resourceObservation(databasePath: path)
                let page = try repository.search(databasePath: path, request: request)
                let items = repository.navigationItems(from: page)
                try await MainActor.run {
                    guard self.searchGeneration == generation else { finish(.cancel); return }
                    let currentSource = repository.resourceObservation(databasePath: path)
                    guard path == OtzariaMaktabahBridge.shared.databasePath,
                          profile == OtzariaDataProfileRegistry.activeProfileID,
                          backendGeneration == BackendCoordinator.shared.generation,
                          let fingerprint = source.fingerprint,
                          source.revision == currentSource.revision,
                          source.fingerprint == currentSource.fingerprint else {
                        finish(.cancel)
                        self.clear()
                        self.invalidateSourceReadiness()
                        return
                    }
                    try self.store(
                        page: page, items: items, replacing: true,
                        source: (revision: source.revision, fingerprint: fingerprint)
                    )
                    self.originalPageLedger.accept(
                        attempt, rawCount: page.results.count, mappedCount: items.count,
                        consumedAfter: self.resultStore.consumedCount,
                        cursorAfter: self.hasMore ? self.resultStore.consumedCount : nil,
                        hasMore: self.hasMore, rawNextOffset: self.resultStore.consumedCount,
                        sourceEvidence: nil
                    )
                    #if DEBUG
                    self.nativePageObserver?(request, page, self.searchRecords, self.resultStore.consumedCount)
                    #endif
                    finish(.success)
                    self.isSearching = false
                }
            } catch {
                if Task.isCancelled {
                    await MainActor.run { finish(.cancel); self.originalPageLedger.fail(attempt, cancelled: true) }
                    return
                }
                await MainActor.run {
                    guard self.searchGeneration == generation else { finish(.cancel); return }
                    finish(error is CancellationError ? .cancel : .failure)
                    self.originalPageLedger.fail(attempt, cancelled: error is CancellationError)
                    self.errorMessage = error.localizedDescription
                    self.applyReadFailureToReadiness(error)
                    self.enginePage = nil
                    self.results = []
                    self.searchRecords = []
                    self.resultStore.clear()
                    self.hasMore = false
                    self.isSearching = false
                }
            }
        }
    }

    func loadNextPage() {
        guard hasMore, !isLoadingMore else { return }
        guard var request = executedRequest, let path = executedDatabasePath,
              let source = executedSource,
              path == OtzariaMaktabahBridge.shared.databasePath,
              executedProfileID == OtzariaDataProfileRegistry.activeProfileID,
              executedBackendGeneration == BackendCoordinator.shared.generation else { return }

        errorMessage = nil
        isLoadingMore = true
        let generation = searchGeneration
        request.offset = resultStore.consumedCount
        let nextRequest = request
        let backendGeneration = executedBackendGeneration
        let profile = executedProfileID
        var configuration = nextRequest
        configuration.offset = 0
        let attempt = originalPageLedger.begin(
            generation: UInt64(generation),
            request: .encode(nextRequest, configuration: configuration, offset: nextRequest.offset, limit: nextRequest.limit),
            replacing: false, consumedBefore: resultStore.consumedCount, cursorBefore: nextRequest.offset
        )

        paginationTask = Task.detached(priority: .userInitiated) { [repository] in
            do {
                let currentSource = repository.resourceObservation(databasePath: path)
                guard source.revision == currentSource.revision,
                      source.fingerprint == currentSource.fingerprint else {
                    await MainActor.run {
                        guard self.searchGeneration == generation else { return }
                        self.clear()
                        self.invalidateSourceReadiness()
                    }
                    return
                }
                let page = try repository.search(databasePath: path, request: nextRequest)
                let items = repository.navigationItems(from: page)
                try await MainActor.run {
                    guard self.searchGeneration == generation else { return }
                    let currentSource = repository.resourceObservation(databasePath: path)
                    guard path == OtzariaMaktabahBridge.shared.databasePath,
                          profile == OtzariaDataProfileRegistry.activeProfileID,
                          backendGeneration == BackendCoordinator.shared.generation,
                          source.revision == currentSource.revision,
                          source.fingerprint == currentSource.fingerprint else {
                        self.clear()
                        self.invalidateSourceReadiness()
                        return
                    }
                    try self.store(page: page, items: items, replacing: false, source: source)
                    self.originalPageLedger.accept(
                        attempt, rawCount: page.results.count, mappedCount: items.count,
                        consumedAfter: self.resultStore.consumedCount,
                        cursorAfter: self.hasMore ? self.resultStore.consumedCount : nil,
                        hasMore: self.hasMore, rawNextOffset: self.resultStore.consumedCount,
                        sourceEvidence: nil
                    )
                    #if DEBUG
                    self.nativePageObserver?(nextRequest, page, self.searchRecords, self.resultStore.consumedCount)
                    #endif
                    self.errorMessage = nil
                    self.isLoadingMore = false
                }
            } catch {
                if Task.isCancelled {
                    await MainActor.run { self.originalPageLedger.fail(attempt, cancelled: true) }
                    return
                }
                await MainActor.run {
                    guard self.searchGeneration == generation else { return }
                    self.originalPageLedger.fail(attempt, cancelled: error is CancellationError)
                    self.isLoadingMore = false
                    self.errorMessage = error.localizedDescription
                    self.applyReadFailureToReadiness(error)
                }
            }
        }
    }

    func clear() {
        searchGeneration += 1
        originalPageLedger.invalidate(generation: UInt64(searchGeneration))
        currentTask?.cancel()
        indexTask?.cancel()
        paginationTask?.cancel()
        executedSource = nil
        query = ""
        results = []
        searchRecords = []
        resultStore.clear()
        executedRequest = nil
        executedDatabasePath = nil
        executedBackendGeneration = nil
        executedProfileID = nil
        enginePage = nil
        errorMessage = nil
        hasMore = false
        isLoadingMore = false
        isSearching = false
    }

    func indexLogCopyText() -> String {
        let databasePath = OtzariaMaktabahBridge.shared.databasePath
        let manager = OtzariaSearchIndexManager.shared
        let finalURL = databasePath.map { manager.indexURL(for: $0) }
        let buildingURL = databasePath.map { manager.buildingIndexURL(for: $0) }
        let build = try? OtzariaSearchEngineBridge.buildInfo()
        return """
        Log file: \(OtzariaIndexFileLogger.logFileURL()?.path ?? "unavailable")
        Database path: \(databasePath ?? "unavailable")
        Final index: \(finalURL?.path ?? "unavailable")
        Building index: \(buildingURL?.path ?? "unavailable")
        Upstream: \(build?.upstreamCommit ?? "unavailable")
        Engine/schema: \(build?.engineVersion ?? "unavailable") / \(build.map { String($0.indexSchemaVersion) } ?? "unavailable")

        \(OtzariaIndexFileLogger.readLogText())
        """
    }

    private func finishPaused(path: String) {
        errorMessage = OtzariaSearchError.indexingCancelled.localizedDescription
        setPausedStatus(path: path)
    }

    private func setPausedStatus(path: String) {
        let manager = OtzariaSearchIndexManager.shared
        if let checkpoint = manager.checkpoint(indexURL: manager.buildingIndexURL(for: path)) {
            status = .paused(processedBooks: checkpoint.committedBooks, totalBooks: max(checkpoint.totalBooks, 1))
        } else {
            status = .notBuilt
        }
        indexStatusDetail = "הבנייה החלקית לא נמחקה. ניתן להמשיך מן ה־checkpoint האחרון."
    }

    private func buildInfoDetail() -> String? {
        guard let build = try? OtzariaSearchEngineBridge.buildInfo() else { return nil }
        return "Otzaria \(build.upstreamCommit.prefix(12)) · schema \(build.indexSchemaVersion) · semantic \(build.semanticEnabled ? "enabled" : "disabled")"
    }
}
