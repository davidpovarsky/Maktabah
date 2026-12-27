import Combine
import Foundation
import Observation
#if DEBUG
import CryptoKit
#endif
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

#if os(macOS)
extension UnifiedSearchSessionController: ObservableObject {}
#endif

#if os(iOS)
@Observable
#endif
@MainActor
final class UnifiedSearchSessionController {
    // MARK: - Search State

    var query: String = "" { didSet { nativeContinuationInputChanged() } }
    var scope: UnifiedSearchScope = .advanced { didSet { nativeContinuationInputChanged() } }
    var selectedBookIds: Set<Int> = [] { didSet { nativeContinuationInputChanged() } }
    var results: [SearchResultItem] = [] { didSet {
        #if os(iOS)
        nativeSearchContinuation.originalResultsDidPublish()
        #endif
    } }
    var isSearching: Bool = false {
        // A finished, failed or stopped search shows its own outcome.
        didSet { if !isSearching, !heldScreenIsLeaving { releaseHeldResults() } }
    }
    /// The results shown before this search, kept on screen for its first
    /// 300 ms so that a quick answer replaces them without a flash (owner-
    /// approved demo, 2026-12-22). Released when the placeholders appear or
    /// the search ends.
    private(set) var heldResults: [SearchResultItem]?
    private(set) var heldResultsSummary: String?
    /// Whatever was on screen at submit (results, no results, an error, the
    /// history…), kept the same way.
    private(set) var heldScreen: SearchPlaceholderTiming.Kept?
    /// The words those results were found with, so that a new search does not
    /// mark or load them anew.
    private(set) var heldResultsQuery: String?
    /// While the old screen fades out, an answer must not take it away.
    private var heldScreenIsLeaving = false
    var errorMessage: String? = nil
    var hasMore: Bool = false
    var isLoadingMore: Bool = false
    var hasSubmitted: Bool = false
    private(set) var submittedConfiguration: [String]?
    private(set) var configurationInvalidated = false
    private(set) var wasCancelled = false
    /// Counts accepted engine submissions, never keystrokes or local result filtering.
    private(set) var submissionRevision = 0
    private(set) var cancellationRevision = 0
    private(set) var paginationRevision = 0

    // MARK: - Presentation State

    var resultKitabFilter: String = "" {
        didSet {
            nativeContinuationInputChanged()
            // Clearing a loaded filter also remounts rows; it must not initiate a provider page.
            if oldValue != resultKitabFilter { allowsAutomaticPaging = false }
        }
    }
    private(set) var allowsAutomaticPaging = true

    // MARK: - Sheet / Disclosure Toggles

    var showsBookFilterSheet: Bool = false { didSet { nativeContinuationInputChanged() } }
    var showsAdvancedOptions: Bool = false { didSet { nativeContinuationInputChanged() } }
    var showsSearchDataSheet: Bool = false { didSet { nativeContinuationInputChanged() } }

    // MARK: - Engines

    let otzaria = OtzariaTextSearchViewModel()
    let zayitSession = ZayitSearchSessionController()
    weak var searchViewModel: SearchViewModel? { didSet { nativeContinuationInputChanged() } }

    // MARK: - Otzaria Advanced Options

    var otzariaOrder: OtzariaSearchOrder = .catalogue { didSet { nativeContinuationInputChanged() } }
    var otzariaNegativeQuery: String = "" { didSet { nativeContinuationInputChanged() } }
    var otzariaScope: OtzariaSearchScope = .wordDistance { didSet { nativeContinuationInputChanged() } }
    var otzariaNegativeScope: OtzariaSearchScope = .wordDistance { didSet { nativeContinuationInputChanged() } }
    var otzariaWordMatchMode: OtzariaWordMatchMode = .all { didSet { nativeContinuationInputChanged() } }
    var otzariaWordMatchCount: Int = 1 { didSet { nativeContinuationInputChanged() } }
    var otzariaGrouping: OtzariaResultGrouping? = nil { didSet { nativeContinuationInputChanged() } }
    var otzariaDistance: Int = 0 { didSet { nativeContinuationInputChanged() } }
    var otzariaNegativeDistance: Int = 0 { didSet { nativeContinuationInputChanged() } }
    var otzariaMatchNikud: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaMatchTaamim: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaEnablesPrefixes: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaEnablesSuffixes: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaEnablesSpellingVariants: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaEnablesAramaic: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaIgnoresQuotes: Bool = false { didSet { nativeContinuationInputChanged() } }
    var otzariaCustomSpacingText: String = "" { didSet { nativeContinuationInputChanged() } }
    var otzariaAlternativeWordsText: String = "" { didSet { nativeContinuationInputChanged() } }

    // MARK: - Sefaria Advanced Options

    var sefariaMatchMode: LibrarySearchMatchMode = .exact { didSet { nativeContinuationInputChanged() } }
    var sefariaWordDistance: Int = 0 { didSet { nativeContinuationInputChanged() } }
    var sefariaSortOrder: LibrarySearchSortOrder = .relevance { didSet { nativeContinuationInputChanged() } }
    var sefariaReverseSort: Bool = false { didSet { nativeContinuationInputChanged() } }

    // MARK: - Private State

    private var cancellables: Set<AnyCancellable> = []
    private var zayitHits: [String: ZayitSearchHit] = [:]
    private var zayitSearchTask: Task<Void, Never>?
    private var sefariaSearchTask: Task<Void, Never>?
    private var acceptsEngineUpdates = false
    /// Rows the user deleted from this submission. Every engine republishes its
    /// whole list with each page, so a removal must outlive the next publication.
    private var removedResultIDs: Set<String> = []
    private var searchGeneration = 0
    private var isPreparingZayitSearch = false
    private var searchBookResolutionTask: Task<Void, Never>?
    private var searchBookResolutionID: UUID?
    private var settingsSearchTask: Task<Void, Never>?
    /// A changed setting stopped the search before its answer: there is no outcome to show.
    private(set) var stoppedUnanswered = false

    init() {
        #if os(iOS)
        nativeSearchContinuation.attach(self)
        #endif
        setupObservers()
        #if DEBUG
        installNativeSearchPageObservation()
        #endif
    }

    private func setupObservers() {
        otzaria.objectWillChange.sink { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.acceptsEngineUpdates && !self.resultsAreDirty && self.hasSubmitted && !self.isSefaria && self.scope != .zayit {
                    self.results = self.withoutRemovedResults(self.otzaria.results)
                    self.isSearching = self.otzaria.isSearching
                    self.errorMessage = self.otzaria.errorMessage
                    self.hasMore = self.otzaria.hasMore
                    self.isLoadingMore = self.otzaria.isLoadingMore
                    #if DEBUG
                    self.recordNativePublishedSearchResults()
                    #endif
                }
            }
        }.store(in: &cancellables)

        zayitSession.objectWillChange.sink { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.acceptsEngineUpdates && !self.resultsAreDirty && self.hasSubmitted && !self.isSefaria && self.scope == .zayit {
                    let hits = self.zayitSession.model.hits
                    self.cacheZayitHits(hits)
                    self.results = self.withoutRemovedResults(self.mapZayitHits(hits))
                    self.isSearching = self.isPreparingZayitSearch || self.zayitSession.model.isLoading || self.zayitSession.state == .restoring
                    if let modelError = self.zayitSession.model.errorMessage, !modelError.isEmpty {
                        self.errorMessage = modelError
                    } else if case .failed(let sessionError) = self.zayitSession.state {
                        self.errorMessage = sessionError
                    } else {
                        self.errorMessage = nil
                    }
                    self.hasMore = self.zayitSession.model.hasMore
                    self.isLoadingMore = self.zayitSession.model.isLoadingMore
                    #if DEBUG
                    self.recordNativePublishedSearchResults()
                    #endif
                }
            }
        }.store(in: &cancellables)
    }

    #if DEBUG
    private let nativeSearchObservationID = UUID()
    // A let reference is excluded from Observation on every build. A
    // conditionally attached @ObservationIgnored conflicted with @Observable
    // expansion in the actual Apple Swift6.4 Debug build.
    @MainActor private final class NativePublicationObservation {
        var bytes: Data?
    }
    private let nativePublicationObservation = NativePublicationObservation()

    /// Explicit diagnostics for owned native acceptance runs. Release builds
    /// contain no hook. The production observation UUID is separate from the
    /// workspace namespace, so observing a real installation does not replace
    /// its normal workspace or results. No observer can supply a response.
    private var nativeSearchObservationNamespace: String? {
        guard UserDefaults.standard.bool(forKey: "GlobalSearchNativeTraceEnabled") else { return nil }
        let key: String
        switch OtzariaDataProfileRegistry.activeProfileID {
        case "miniTest10": key = "studyWorkspaceTestingNamespace"
        case "production": key = "GlobalSearchNativeTraceNamespace"
        default: return nil
        }
        guard let value = UserDefaults.standard.string(forKey: key), UUID(uuidString: value) != nil else { return nil }
        return value
    }

    private func nativeJSONObject<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }

    private func nativeResultObservation(_ item: SearchResultItem) -> [String: Any] {
        ["id": item.id, "bookID": item.bookId, "bookTitle": item.bookTitle,
         "lineIndex": item.page, "locator": item.backendLocator?.persistenceKey ?? "",
         "reference": item.locationDisplayText ?? "",
         "highlightTerms": item.highlightTerms ?? [],
         "snippetSHA256": SHA256.hash(data: Data(item.attributedText.string.utf8))
            .map { String(format: "%02x", $0) }.joined()]
    }

    private func nativeRequestObservation<T: Encodable>(_ request: T, query: String) throws -> [String: Any] {
        guard var object = try nativeJSONObject(request) as? [String: Any] else {
            throw CocoaError(.coderInvalidValue)
        }
        object.removeValue(forKey: "query")
        object["querySHA256"] = SHA256.hash(data: Data(query.utf8)).map { String(format: "%02x", $0) }.joined()
        return object
    }

    private func installNativeSearchPageObservation() {
        zayitSession.model.nativePageObserver = { [weak self] request, page, accumulated, nextOffset in
            guard let self, self.nativeSearchObservationNamespace != nil else { return }
            do {
                try self.writeNativeSearchObservation([
                    "event": "provider", "engine": "zayit",
                    "request": self.nativeRequestObservation(request, query: request.query),
                    "page": self.nativeJSONObject(page),
                    "accumulatedSource": self.nativeJSONObject(accumulated),
                    "nextOffset": nextOffset
                ])
            } catch { NSLog("[GlobalSearchNativeObservation] page observation failed: %@", String(describing: error)) }
        }
        otzaria.nativePageObserver = { [weak self] request, page, records, consumed in
            guard let self, self.nativeSearchObservationNamespace != nil else { return }
            do {
                let retained = try records.map { record in
                    ["metadata": try self.nativeJSONObject(record.metadata),
                     "item": self.nativeResultObservation(record.item)] as [String: Any]
                }
                try self.writeNativeSearchObservation([
                    "event": "provider", "engine": "otzaria",
                    "request": self.nativeRequestObservation(request, query: request.query),
                    "page": self.nativeJSONObject(page), "retainedRecords": retained,
                    "nextOffset": consumed
                ])
            } catch { NSLog("[GlobalSearchNativeObservation] page observation failed: %@", String(describing: error)) }
        }
    }

    private func recordNativePublishedSearchResults() {
        guard nativeSearchObservationNamespace != nil, acceptsEngineUpdates, !resultsAreDirty,
              !isSearching, !isLoadingMore, !results.isEmpty else { return }
        let event: [String: Any] = [
            "event": "published", "engine": scope == .zayit ? "zayit" : "otzaria",
            "items": results.map(nativeResultObservation),
            "hasMore": hasMore, "submissionRevision": submissionRevision,
            "searchGeneration": searchGeneration
        ]
        do {
            let bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            guard nativePublicationObservation.bytes != bytes else { return }
            try writeNativeSearchObservation(event)
            nativePublicationObservation.bytes = bytes
        } catch { NSLog("[GlobalSearchNativeObservation] UI observation failed: %@", String(describing: error)) }
    }

    private func writeNativeSearchObservation(_ event: [String: Any]) throws {
        guard let namespace = nativeSearchObservationNamespace else { return }
        var record = event
        record["schemaVersion"] = 1
        record["namespace"] = namespace
        record["sessionID"] = nativeSearchObservationID.uuidString
        record["processID"] = ProcessInfo.processInfo.processIdentifier
        record["submissionRevision"] = submissionRevision
        record["searchGeneration"] = searchGeneration
        record["backendGeneration"] = BackendCoordinator.shared.generation
        record["profileID"] = OtzariaDataProfileRegistry.activeProfileID
        let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true)
            .appendingPathComponent("OtzariaLogs", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("search-native-" + namespace + ".jsonl")
        if !FileManager.default.fileExists(atPath: file.path) { try Data().write(to: file, options: .atomic) }
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size < 8 * 1024 * 1024 else { throw CocoaError(.fileWriteOutOfSpace) }
        var bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        bytes.append(10)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: bytes)
    }
    #endif

    // MARK: - Backend Awareness

    var isSefaria: Bool {
        !BackendCoordinator.shared.usesNativeMaayanotDataPath
    }

    var availableScopes: [UnifiedSearchScope] {
        return isSefaria ? [.exact, .advanced] : UnifiedSearchScope.allCases
    }

    var hasConfigurableOptions: Bool {
        scope == .advanced && (!isSefaria || supportsSefariaOptions)
    }

    var showsSearchFeedback: Bool { !isSefaria && hasSubmitted }

    var feedbackState: UnifiedSearchPresentationState {
        UnifiedSearchPresentationPolicy.resolve(resultCount: results.count, isLoading: isSearching,
            errorMessage: errorMessage, hasSubmitted: hasSubmitted, indexReady: !packageMissing)
    }

    func refreshSearchData() {
        guard !isSefaria else { return }
        otzaria.refreshStatus()
        Task { await zayitSession.restoreIfNeeded(existingSeforimDB: ZayitSearchExistingDatabaseProvider.currentURL) }
    }

    var packageMissing: Bool {
        if isSefaria { return false }
        if scope == .zayit { return zayitSession.state != .ready }
        return switch otzaria.status {
        case .ready: false
        case .checkingPackage, .building, .finalizing, .downloadingPackage, .installingPackage: false
        default: true
        }
    }

    /// The header line after 5 s of searching: the same text, still searching.
    var stillSearchingText: String {
        let text = StudyWorkspaceText.appLanguage
        let name = isSefaria ? text(BackendCoordinator.shared.activeBackendID.maayanotName)
            : scope == .zayit ? text(.zayit) : text(.otzaria)
        return isSefaria ? text("Still searching \(name)…", "עדיין מחפש ב־\(name)…")
            : text("Still searching \(name)…", "עדיין מחפש ב\(name)…")
    }

    var statusText: String {
        let text = StudyWorkspaceText.appLanguage
        if isSefaria {
            let backendName = text(BackendCoordinator.shared.activeBackendID.maayanotName)
            if isSearching { return text("Searching \(backendName)…", "מחפש ב־\(backendName)…") }
            if !results.isEmpty {
                let total = searchViewModel?.totalTables ?? results.count
                return text("\(results.count) of \(total) results", "\(results.count) מתוך \(total) תוצאות")
            }
            return selectedBookIds.isEmpty ? backendName
                : text("Filtered to \(selectedBookIds.count) books", "סינון ל־\(selectedBookIds.count) ספרים")
        }
        if scope == .zayit {
            if case .failed(let error) = zayitSession.state { return error }
            if zayitSession.state == .restoring { return text("Restoring the \(text(.zayit)) engine…", "משחזר את מנוע \(text(.zayit))…") }
            if zayitSession.state == .notConfigured {
                return text("The \(text(.zayit)) index package is not installed.", "חבילת אינדקס \(text(.zayit)) אינה מותקנת.")
            }
            if let error = zayitSession.model.errorMessage { return error }
            return zayitSession.model.hits.isEmpty ? text(.zayit)
                : text("\(text(.zayit)) results (\(results.count))", "תוצאות \(text(.zayit)) (\(results.count))")
        }
        if isSearching { return text("Searching \(text(.otzaria))…", "מחפש ב\(text(.otzaria))…") }
        if !results.isEmpty { return text("\(results.count) results", "\(results.count) תוצאות") }
        return otzaria.status.label
    }

    // MARK: - Search Execution

    func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearResults()
            return
        }
        guard !(isSearching && submittedConfiguration == requestConfiguration) else { return }
        // What is on screen now stays for the first 300 ms. A search replaced
        // while it runs keeps what its own start kept.
        let wasRunning = isSearching
        let kept = wasRunning ? heldScreen : currentScreen
        let keptResults = wasRunning ? heldResults : kept == .results || kept == .outdatedResults ? filteredResults : nil
        let keptQuery = wasRunning ? heldResultsQuery : keptResults == nil ? nil : resultsQuery
        let keptSummary = wasRunning ? heldResultsSummary : keptResults == nil ? nil : loadedResultsSummary
        stopEngineWork()
        removedResultIDs.removeAll()
        submittedConfiguration = requestConfiguration
        configurationInvalidated = false
        stoppedUnanswered = false
        hasSubmitted = true
        wasCancelled = false
        errorMessage = nil
        hasMore = false
        guard availableScopes.contains(scope) else {
            results = []
            errorMessage = StudyWorkspaceText.appLanguage("The active source does not support this search mode. Choose an available one.",
                                                          "שיטת חיפוש זו אינה נתמכת במקור הפעיל. בחרו שיטה זמינה.")
            return
        }
        if let message = optionsValidationMessage {
            results = []
            errorMessage = message
            return
        }
        submissionRevision += 1
        // Set after stopEngineWork, whose isSearching = false releases them.
        heldScreen = kept
        heldResults = keptResults
        heldResultsSummary = keptSummary
        heldResultsQuery = keptQuery
        acceptsEngineUpdates = true
        resultKitabFilter = ""
        allowsAutomaticPaging = true
        #if os(iOS)
        searchViewModel?.addToHistory(trimmed)
        #endif
        #if DEBUG
        NSLog("[GlobalSearch] submit revision=%d generation=%d backend=%@ scope=%@", submissionRevision, searchGeneration,
              BackendCoordinator.shared.activeBackendID.rawValue, scope.rawValue)
        #endif

        if isSefaria {
            runSefariaSearch(query: trimmed)
        } else if scope == .zayit {
            runZayitSearch(query: trimmed)
        } else {
            runOtzariaSearch(query: trimmed)
        }
    }

    private func runSefariaSearch(query: String) {
        guard let searchViewModel else { return }
        isSearching = true
        results = []
        hasMore = false
        isLoadingMore = false

        searchViewModel.query = query
        searchViewModel.state = .loading
        searchViewModel.setSelectedBooks(selectedBookIds)
        if scope == .exact {
            searchViewModel.backendSearchOptions.matchMode = .exact
            searchViewModel.backendSearchOptions.wordDistance = 0
            searchViewModel.backendSearchOptions.sortOrder = sefariaSortOrder
            searchViewModel.backendSearchOptions.reverseSort = sefariaReverseSort
        } else {
            searchViewModel.backendSearchOptions.matchMode = sefariaMatchMode
            searchViewModel.backendSearchOptions.wordDistance = sefariaWordDistance
            searchViewModel.backendSearchOptions.sortOrder = sefariaSortOrder
            searchViewModel.backendSearchOptions.reverseSort = sefariaReverseSort
        }
        // Preserve provider fidelity through SearchViewModel.effectiveBackendSearchOptions().
        // Phrase enforces exact; contains enforces Hebrew lemmatization; near preserves match mode.
        if !supportsSefariaOptions || scope == .exact {
            searchViewModel.searchMode = .phrase
        } else if sefariaWordDistance > 0 {
            searchViewModel.searchMode = .near
            searchViewModel.nearDistance = sefariaWordDistance
        } else {
            searchViewModel.searchMode = sefariaMatchMode == .exact ? .phrase : .contains
        }
        if !supportsSefariaOptions {
            searchViewModel.backendSearchOptions.matchMode = .exact
            searchViewModel.backendSearchOptions.wordDistance = 0
            searchViewModel.backendSearchOptions.sortOrder = .relevance
            searchViewModel.backendSearchOptions.reverseSort = false
        }

        let generation = searchGeneration
        sefariaSearchTask = Task {
            await searchViewModel.startSearch()
            guard !Task.isCancelled else { return }
            self.observeSefariaState(generation: generation)
        }
    }

    private func observeSefariaState(generation: Int) {
        guard generation == searchGeneration, acceptsEngineUpdates, !resultsAreDirty,
              isSefaria, let model = searchViewModel else { return }
        withObservationTracking {
            results = withoutRemovedResults(model.results)
            isSearching = model.isSearching
            hasMore = model.hasMoreBackendResults
            isLoadingMore = model.isLoadingMoreBackendResults
            if case .error(let message) = model.state { errorMessage = message }
            else { errorMessage = model.backendPaginationErrorMessage }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeSefariaState(generation: generation) }
        }
    }

    private func runZayitSearch(query: String) {
        isPreparingZayitSearch = true
        isSearching = true
        results = []
        hasMore = false
        isLoadingMore = false

        let generation = searchGeneration
        let backendGeneration = BackendCoordinator.shared.generation
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let database = ZayitSearchExistingDatabaseProvider.currentURL
        let filters = ZayitSearchFilters(bookIds: selectedBookIds.sorted().map { Int64($0) })
        zayitSearchTask = Task {
            await zayitSession.restoreIfNeeded(existingSeforimDB: ZayitSearchExistingDatabaseProvider.currentURL)
            guard !Task.isCancelled, generation == self.searchGeneration else { return }
            guard !self.isSefaria, self.scope == .zayit,
                  backendGeneration == BackendCoordinator.shared.generation,
                  profile == OtzariaDataProfileRegistry.activeProfileID,
                  database == ZayitSearchExistingDatabaseProvider.currentURL else {
                self.clearResults()
                return
            }
            if case .failed(let error) = zayitSession.state {
                self.isPreparingZayitSearch = false
                await MainActor.run {
                    self.isSearching = false
                    self.errorMessage = error
                }
                return
            }
            guard zayitSession.state == .ready else {
                self.isPreparingZayitSearch = false
                await MainActor.run {
                    self.isSearching = false
                    if self.packageMissing {
                        self.errorMessage = String(localized: "Zayit index package is not installed.", defaultValue: "חבילת אינדקס \(MaayanotName.zayit.hebrew) אינה מותקנת.")
                    }
                }
                return
            }
            zayitSession.model.query = query
            self.isPreparingZayitSearch = false
            zayitSession.model.runSearch(filters: filters)
        }
    }

    private func runOtzariaSearch(query: String) {
        isSearching = true
        results = []
        hasMore = false
        isLoadingMore = false

        otzaria.query = query
        otzaria.mode = {
            switch scope {
            case .exact: .exact
            case .advanced: .advanced
            case .fuzzy: .fuzzy
            case .zayit: .advanced
            }
        }()
        otzaria.order = otzariaOrder
        let advanced = scope == .advanced
        otzaria.negativeQuery = advanced ? otzariaNegativeQuery : ""
        otzaria.scope = advanced ? otzariaScope : .wordDistance
        otzaria.negativeScope = advanced ? otzariaNegativeScope : .wordDistance
        otzaria.wordMatchMode = advanced ? otzariaWordMatchMode : .all
        otzaria.wordMatchCount = advanced ? otzariaWordMatchCount : 1
        otzaria.grouping = advanced ? otzariaGrouping : nil
        otzaria.distance = advanced ? otzariaDistance : 0
        otzaria.negativeDistance = advanced ? otzariaNegativeDistance : 0
        otzaria.matchNikud = advanced && otzariaMatchNikud
        otzaria.matchTaamim = advanced && otzariaMatchTaamim
        otzaria.selectedBookIds = selectedBookIds

        if scope == .advanced {
            applyOtzariaAdvancedWordOptions(to: query)
        } else {
            otzaria.searchOptions = [:]
            otzaria.customSpacing = [:]
            otzaria.alternativeWords = [:]
        }

        otzaria.search()
    }

    private func applyOtzariaAdvancedWordOptions(to text: String) {
        let words = (try? OtzariaSearchEngineBridge.splitQueryWords(text))
            ?? text.split(whereSeparator: \.isWhitespace).map(String.init)
        var options: [String: [String: Bool]] = [:]
        for (index, word) in words.enumerated() {
            options["\(word)_\(index)"] = [
                "קידומות": otzariaEnablesPrefixes,
                "סיומות": otzariaEnablesSuffixes,
                "קידומות דקדוקיות": otzariaEnablesPrefixes,
                "סיומות דקדוקיות": otzariaEnablesSuffixes,
                "כתיב מלא/חסר": otzariaEnablesSpellingVariants,
                "קידומות ארמיות": otzariaEnablesAramaic,
                "סיומות ארמיות": otzariaEnablesAramaic,
                "תרגום ארמי": otzariaEnablesAramaic,
                "ראשי תיבות": otzariaIgnoresQuotes,
                "התעלם מגרשיים": otzariaIgnoresQuotes,
            ]
        }
        otzaria.searchOptions = options
        otzaria.customSpacing = otzariaCustomSpacingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? [:] : Dictionary(uniqueKeysWithValues: otzariaCustomSpacingText
            .split(separator: ",", omittingEmptySubsequences: false)
            .enumerated()
            .map { ("\($0.offset)-\($0.offset + 1)", String($0.element).trimmingCharacters(in: .whitespaces)) })
        otzaria.alternativeWords = Dictionary(uniqueKeysWithValues: otzariaAlternativeWordsText
            .split(separator: ";", omittingEmptySubsequences: false)
            .enumerated()
            .map {
                (String($0.offset), $0.element.split(separator: ",")
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty })
            })
    }

    // MARK: - Pagination

    func loadNextPage() {
        #if os(iOS)
        nativeSearchContinuation.originalPageWillDispatch()
        #endif
        guard acceptsEngineUpdates, !resultsAreDirty, !isSearching, hasMore, !isLoadingMore else { return }
        paginationRevision += 1
        #if DEBUG
        NSLog("[GlobalSearch] page revision=%d generation=%d backend=%@ scope=%@", paginationRevision, searchGeneration,
              BackendCoordinator.shared.activeBackendID.rawValue, scope.rawValue)
        #endif
        if isSefaria {
            guard let searchViewModel, hasMore, !isLoadingMore else { return }
            isLoadingMore = true
            searchViewModel.loadNextBackendPage()
        } else if scope == .zayit {
            zayitSession.model.loadNextPage()
        } else {
            otzaria.loadNextPage()
        }
    }

    // MARK: - Actions

    /// Removes rows from the displayed results only. The engine, its cursor and
    /// its committed pages are untouched, so loading more keeps working.
    func removeResults(withIds ids: Set<String>) {
        guard !ids.isEmpty, !resultsAreDirty else { return }
        nativeContinuationInputChanged()
        removedResultIDs.formUnion(ids)
        results.removeAll { ids.contains($0.id) }
    }

    private func withoutRemovedResults(_ items: [SearchResultItem]) -> [SearchResultItem] {
        removedResultIDs.isEmpty ? items : items.filter { !removedResultIDs.contains($0.id) }
    }

    func searchInBook(_ item: SearchResultItem) {
        guard !resultsAreDirty, !wasCancelled else { return }
        let backend = BackendCoordinator.shared.activeBackendID
        if let locator = item.backendLocator, locator.backend != backend { return }
        guard let book = resolveBook(from: item) else { return }

        if isSefaria {
            guard item.backendLocator != nil else { return }
            if catalogSearchBook(from: item, backend: backend) == nil {
                prepareCatalogSearchBook(item, backend: backend)
                return
            }
        } else {
            guard book.id > 0 else { return }
        }

        let bookId = book.id
        selectedBookIds = [bookId]
        resultKitabFilter = ""
        searchViewModel?.setSelectedBooks([bookId])
        runSearch()
    }

    /// A cold search result keeps its original locator while the existing
    /// coalesced library loader prepares the canonical catalog and server filter.
    /// Canceling this caller never cancels another consumer of that shared load.
    private func prepareCatalogSearchBook(_ item: SearchResultItem, backend: BackendID) {
        guard let model = searchViewModel else { return }
        stopEngineWork()
        let operation = UUID()
        let generation = searchGeneration
        let backendGeneration = BackendCoordinator.shared.generation
        let configuration = requestConfiguration
        let manager = LibraryCatalogStore.shared
        isSearching = true
        errorMessage = nil
        searchBookResolutionID = operation
        searchBookResolutionTask = Task { @MainActor [weak self, weak model] in
            guard !Task.isCancelled else { return }
            await manager.loadData()
            guard let self, self.searchBookResolutionID == operation else { return }
            defer {
                if self.searchBookResolutionID == operation {
                    self.searchBookResolutionID = nil
                    self.searchBookResolutionTask = nil
                    self.isSearching = false
                }
            }
            guard !Task.isCancelled, let model, self.searchViewModel === model,
                  self.searchGeneration == generation,
                  BackendCoordinator.shared.activeBackendID == backend,
                  BackendCoordinator.shared.generation == backendGeneration,
                  self.requestConfiguration == configuration,
                  !self.resultsAreDirty, !self.wasCancelled else { return }
            guard self.catalogSearchBook(from: item, backend: backend) != nil else {
                self.errorMessage = String(
                    localized: "Search in this book is not available until its library catalog is ready.",
                    defaultValue: "לא ניתן להכין חיפוש בספר זה. יש להמתין לטעינת הספרייה ולנסות שוב."
                )
                return
            }
            // The original action owns submission. Clear only this preparation
            // before its synchronous selection changes invalidate input owners.
            self.searchBookResolutionID = nil
            self.searchBookResolutionTask = nil
            self.isSearching = false
            self.searchInBook(item)
        }
    }

    private func catalogSearchBook(from item: SearchResultItem, backend: BackendID) -> BooksData? {
        let manager = LibraryCatalogStore.shared
        guard manager.isDataLoaded, manager.loadedBackendID == backend,
              manager.loadedBackendGeneration == BackendCoordinator.shared.generation,
              let locator = item.backendLocator, locator.backend == backend,
              let book = resolveBook(from: item),
              let catalogBook = manager.booksById[book.id],
              let scopedLocator = catalogBook.backendLocator,
              scopedLocator.backend == backend,
              scopedLocator.workKey == locator.workKey else { return nil }
        return catalogBook
    }

    func openResult(_ item: SearchResultItem, from row: String? = nil, using manager: iOSNavigationManager) {
        guard !resultsAreDirty, !wasCancelled else { return }
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif

        manager.readerSourceRow = row
        if item.archive == "Zayit" {
            guard scope == .zayit, let hitID = item.backendHitID,
                  let hit = zayitHits[hitID] else {
                errorMessage = "תוצאת \(MaayanotName.zayit.hebrew) אינה שייכת לחיפוש הנוכחי. יש לחפש שוב."
                return
            }
            ZayitSearchReaderNavigationAdapter.open(hit, query: query, passage: item.foundPassage(query: query),
                                                    using: manager, presentingMode: .search)
            return
        }

        @MainActor
        func textVersionIntent(for book: BooksData) -> LibraryTextVersionIntent {
            // Navigation reuses a numeric ID. The reader also checks the work and backend before preserving a choice.
            if let tab = manager.openTabs.first(where: { $0.book.id == book.id }) {
                return tab.viewModel.searchTextVersion(for: item.backendLocator, title: item.versionTitle, language: item.resultLanguage)
            }
            return .init(searchBackend: item.backendLocator?.backend, title: item.versionTitle,
                         language: item.resultLanguage, workKey: item.backendLocator?.workKey)
        }
        if let book = resolveBook(from: item) {
            let shouldRecord = UserDefaults.standard.recordSearchHistory
            let targetContentId: Int
            if let backendLocator = item.backendLocator {
                // The original Reader resolves this exact hit into its section
                // and focused segment when consuming the registered content ID.
                do { targetContentId = try LegacyIdentityRegistry.shared.id(for: backendLocator) }
                catch { errorMessage = error.localizedDescription; return }
            } else {
                // Numeric archives address a passage by its row id, not its printed page.
                targetContentId = item.usesLegacyStore ? item.bookId : item.page
            }
            let mode = searchModeForReader
            let dist = nearDistanceForReader
            manager.openBook(
                book,
                initialContentId: targetContentId,
                searchText: query,
                searchMode: mode,
                nearDistance: dist,
                recordHistory: shouldRecord,
                highlightTerms: item.highlightTerms,
                searchPassage: item.foundPassage(query: query),
                textVersionIntent: textVersionIntent(for: book),
                presentingMode: .search
            )
            return
        }

        // A deferred library lookup belongs to the selection's original search/source.
        let selectedGeneration = searchGeneration
        let selectedConfiguration = requestConfiguration
        let selectedProfileID = OtzariaDataProfileRegistry.activeProfileID
        let selectedQuery = query
        let selectedMode = searchModeForReader
        let selectedDistance = nearDistanceForReader
        Task {
            guard self.searchGeneration == selectedGeneration,
                  self.requestConfiguration == selectedConfiguration,
                  OtzariaDataProfileRegistry.activeProfileID == selectedProfileID,
                  !self.resultsAreDirty, !self.wasCancelled else { return }
            let table: String
            let contentId: Int
            if item.tableName.hasPrefix("otzaria:") {
                table = String(item.tableName.dropFirst("otzaria:".count))
                contentId = item.page
            } else if item.tableName.hasPrefix("b") {
                table = String(item.tableName.dropFirst())
                contentId = item.bookId
            } else {
                table = item.tableName
                contentId = item.bookId
            }

            if let tableInt = Int(table), let bookData = LibraryCatalogStore.shared.getBook([tableInt]).first {
                let shouldRecord = UserDefaults.standard.recordSearchHistory
                await MainActor.run {
                    guard self.searchGeneration == selectedGeneration,
                          self.requestConfiguration == selectedConfiguration,
                          OtzariaDataProfileRegistry.activeProfileID == selectedProfileID,
                          !self.resultsAreDirty, !self.wasCancelled else { return }
                    manager.openBook(
                        bookData,
                        initialContentId: contentId,
                        searchText: selectedQuery,
                        searchMode: selectedMode,
                        nearDistance: selectedDistance,
                        recordHistory: shouldRecord,
                        highlightTerms: item.highlightTerms,
                        searchPassage: item.foundPassage(query: selectedQuery),
                        textVersionIntent: textVersionIntent(for: bookData),
                        presentingMode: .search
                    )
                }
            }
        }
    }

    func resolveBook(from item: SearchResultItem) -> BooksData? {
        if let locator = item.backendLocator {
            let resolved = ReaderDestinationResolver.resolve(locator: locator)
            return MaayanotBackendAdapter.resolveBook(for: resolved.sectionLocator, in: LibraryCatalogStore.shared)
        }
        return OtzariaSearchResultResolver.resolveBook(
            from: item,
            libraryDataManager: LibraryCatalogStore.shared
        )
    }

    /// Displays a stored set as the current results. No engine runs, so there is
    /// no next page; editing the query or options marks it outdated as usual.
    func showSavedResults(_ items: [SearchResultItem], query: String, mode: SearchMode, distance: Int) {
        clearResults()
        self.query = query
        selectedBookIds = []
        searchViewModel?.setSelectedBooks([])
        // The inverse of the mode stored by SearchModeView.
        let preferred: UnifiedSearchScope = switch mode {
        case .phrase: .exact
        case .contains: .fuzzy
        case .or, .near: .advanced
        }
        scope = availableScopes.contains(preferred) ? preferred : .advanced
        // nearDistanceForReader reports an unset distance as 10.
        let gap = mode == .near && distance != 10 ? max(0, distance) : 0
        if isSefaria { sefariaWordDistance = gap } else { otzariaDistance = gap }
        results = items
        hasSubmitted = true
        submittedConfiguration = requestConfiguration
    }

    func keepUntilReleased() { heldScreenIsLeaving = true }

    func releaseHeldResults() {
        heldScreenIsLeaving = false
        guard heldResults != nil || heldResultsSummary != nil || heldScreen != nil else { return }
        heldResultsQuery = nil
        heldResults = nil
        heldResultsSummary = nil
        heldScreen = nil
    }

    func clearResults() {
        releaseHeldResults()
        stopEngineWork()
        removedResultIDs.removeAll()
        results = []
        errorMessage = nil
        hasMore = false
        isLoadingMore = false
        hasSubmitted = false
        submittedConfiguration = nil
        configurationInvalidated = false
        stoppedUnanswered = false
        wasCancelled = false
        resultKitabFilter = ""
        allowsAutomaticPaging = true
        searchViewModel?.clearResults()
    }

    private func stopEngineWork() {
        settingsSearchTask?.cancel()
        settingsSearchTask = nil
        nativeContinuationInputChanged()
        acceptsEngineUpdates = false
        searchGeneration += 1
        isPreparingZayitSearch = false
        sefariaSearchTask?.cancel()
        sefariaSearchTask = nil
        zayitSearchTask?.cancel()
        zayitSearchTask = nil
        zayitSession.model.cancelSearch()
        otzaria.clear()
        searchViewModel?.stopSearch()
        zayitHits.removeAll()
        isSearching = false
        isLoadingMore = false
    }

    func cancelSearch() {
        guard isSearching || isLoadingMore || originalBackendIsBusy else { return }
        cancellationRevision += 1
        if !stopLoadingMoreOnly() {
            // Stopping resets the engines, but rows already shown stay and still open.
            let shownZayitHits = zayitHits
            stopEngineWork()
            if !results.isEmpty { zayitHits = shownZayitHits }
            hasMore = false
            wasCancelled = results.isEmpty
        }
        errorMessage = nil
        #if DEBUG
        NSLog("[GlobalSearch] cancel revision=%d generation=%d", cancellationRevision, searchGeneration)
        #endif
    }

    /// Stops a running next page and keeps its cursor, so it can be asked for again.
    /// The Zayit engine only offers a full stop; its loaded rows are kept without a next page.
    private func stopLoadingMoreOnly() -> Bool {
        guard acceptsEngineUpdates, !isSearching, !results.isEmpty,
              searchBookResolutionTask == nil, isSefaria || scope != .zayit else { return false }
        nativeContinuationInputChanged()
        if isSefaria { searchViewModel?.stopSearch() } else { otzaria.cancelNextPage() }
        isLoadingMore = false
        // The visible last rows would otherwise start the same page again.
        allowsAutomaticPaging = false
        return true
    }

    func configurationDidChange() {
        guard resultsAreDirty else { return }
        configurationInvalidated = true
        // A choice that was put back in time still has its search to finish.
        let searchesAgain = !wordsChanged && (!onlyWordsChanged || settingsSearchTask != nil)
        // The running search already shows its own waiting screen, which goes on.
        if searchesAgain, isSearching, !isChoosingSettings { return runSearch() }
        if isSearching { stoppedUnanswered = true }
        if isSearching || isLoadingMore || originalBackendIsBusy { stopEngineWork() }
        if searchesAgain { searchAgainForSettings() }
    }

    /// Other books, engine or options search again by themselves, a moment
    /// after the last choice and not while their sheet is still open. Edited
    /// words wait for the learner to submit them, and a stopped search stays
    /// stopped.
    func searchAgainForSettings() {
        settingsSearchTask?.cancel()
        settingsSearchTask = nil
        guard resultsAreDirty, !wordsChanged, !wasCancelled, !isChoosingSettings else { return }
        settingsSearchTask = Task { [weak self] in
            try? await Task.sleep(for: SearchPlaceholderTiming.settingsPause)
            guard !Task.isCancelled, let self else { return }
            self.settingsSearchTask = nil
            guard self.resultsAreDirty, !self.wordsChanged, !self.wasCancelled, !self.isChoosingSettings else { return }
            self.runSearch()
        }
    }

    func clearFilter() {
        selectedBookIds.removeAll()
        searchViewModel?.setSelectedBooks([])
    }

    func handleBackendChanged() {
        scope = BackendCoordinator.shared.activeBackendID == .sefariaEmbedded ? .exact : .advanced
        clearFilter()
        clearResults()
        otzaria.invalidateSourceReadiness()
        zayitSession.invalidateSourceReadiness()
        query = ""
        resultKitabFilter = ""
    }

    // MARK: - Original continuation observation (no provider/cache replacement)

    private var originalBackendIsBusy: Bool {
        if searchBookResolutionTask != nil { return true }
        if isSefaria { return searchViewModel.map { $0.isSearching || $0.isLoadingMoreBackendResults } ?? false }
        if scope == .zayit { return isPreparingZayitSearch || zayitSession.model.isLoading || zayitSession.model.isLoadingMore }
        return otzaria.isSearching || otzaria.isLoadingMore
    }

    private func nativeContinuationInputChanged() {
        if let task = searchBookResolutionTask {
            task.cancel()
            searchBookResolutionTask = nil
            searchBookResolutionID = nil
            isSearching = false
        }
        #if os(iOS)
        nativeSearchContinuation.originalInputDidChange()
        #endif
    }

    #if os(iOS)
    let nativeSearchContinuation = MaayanotNativeSearchContinuationSource()
    var nativeContinuationGeneration: Int { searchGeneration }
    var nativeContinuationAcceptsUpdates: Bool { acceptsEngineUpdates }
    var nativeContinuationIsBusy: Bool { originalBackendIsBusy }
    var nativeContinuationHasMore: Bool {
        if isSefaria { return searchViewModel?.hasMoreBackendResults == true }
        return scope == .zayit ? zayitSession.model.hasMore : otzaria.hasMore
    }
    var nativeContinuationPageLedger: OriginalSearchPageLedger? {
        if isSefaria { return searchViewModel?.originalPageLedger }
        return scope == .zayit ? zayitSession.model.originalPageLedger : otzaria.originalPageLedger
    }
    var nativeContinuationPageSnapshot: OriginalSearchPageLedger.Snapshot? { nativeContinuationPageLedger?.snapshot }
    var nativeContinuationOriginalResults: [SearchResultItem] {
        if isSefaria { return withoutRemovedResults(searchViewModel?.results ?? []) }
        return withoutRemovedResults(scope == .zayit ? mapZayitHits(zayitSession.model.hits) : otzaria.results)
    }
    func cancelNativeContinuationPageIfOwned(_ attempt: OriginalSearchPageLedger.Attempt) {
        guard nativeContinuationPageSnapshot?.active == attempt else { return }
        // The leaf's synchronous loading state closes the queued mirror gap.
        // cancelSearch remains the original cancellation path and advances its
        // original generation; a replacement or accepted page is never stopped.
        cancelSearch()
    }
    #endif

    // MARK: - Zayit Mapping Helpers

    private func cacheZayitHits(_ hits: [ZayitSearchHit]) {
        zayitHits.removeAll(keepingCapacity: true)
        for hit in hits {
            zayitHits[zayitHitID(hit)] = hit
        }
    }

    private func mapZayitHits(_ hits: [ZayitSearchHit]) -> [SearchResultItem] {
        hits.map { hit in
            let segments = SearchInlineMarkupSanitizer.segments(from: hit.snippetHtml)
            let attr = NSMutableAttributedString()
            for segment in segments {
                var attrs: [NSAttributedString.Key: Any] = [:]
                #if canImport(UIKit)
                if segment.highlighted {
                    attrs.merge(SearchMatchStyle.attributes) { _, new in new }
                    attrs[.font] = UIFont.boldSystemFont(ofSize: 17)
                }
                #endif
                attr.append(NSAttributedString(string: segment.text, attributes: attrs))
            }
            let locator = TextLocator(
                backend: .otzaria,
                workKey: "book:\(hit.bookId)",
                position: .legacyLine(hit.lineIndex)
            )
            return SearchResultItem(
                archive: "Zayit",
                tableName: "zayit:\(hit.stableBookKey)",
                bookId: Int(hit.bookId),
                bookTitle: hit.bookTitle,
                page: hit.lineIndex,
                part: 1,
                attributedText: attr,
                backendLocator: locator,
                locationDisplayText: OtzariaMaayanotBridge.shared.readableReference(hit.reference,
                    title: hit.bookTitle, bookID: Int(hit.bookId), lineIndex: hit.lineIndex),
                highlightTerms: hit.matchedTerms,
                backendHitID: zayitHitID(hit)
            )
        }
    }

    private func zayitHitID(_ hit: ZayitSearchHit) -> String {
        "zayit:\(OtzariaDataProfileRegistry.activeProfileID):\(hit.id)"
    }

    // MARK: - Reader Parameter Helpers

    var searchModeForReader: SearchMode {
        switch scope {
        case .exact: return .phrase
        case .fuzzy: return .contains
        case .advanced: return .near
        case .zayit: return .near
        }
    }

    var nearDistanceForReader: Int {
        if isSefaria {
            return sefariaWordDistance > 0 ? sefariaWordDistance : 10
        }
        return otzariaDistance > 0 ? otzariaDistance : 10
    }
}

// MARK: - Option Enum Extensions

extension OtzariaWordMatchMode: Identifiable {
    public var id: String { rawValue }
    var label: String {
        let text = StudyWorkspaceText.appLanguage
        switch self {
        case .all: return text("All words", "כל המילים")
        case .anyWord: return text("Any word", "כל מילה שהיא")
        case .mostWords: return text("Most words", "רוב המילים")
        case .atLeast: return text("At least X words", "לפחות X מילים")
        }
    }
}

