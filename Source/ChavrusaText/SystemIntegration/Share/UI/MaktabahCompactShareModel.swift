#if os(iOS)
import Foundation
#if DEBUG
import CryptoKit
#endif
import Observation
import UIKit
import OtzariaActionCore

/// Per-extension state. It neither selects a global backend nor creates an app scene.
@MainActor @Observable
final class MaktabahCompactShareModel {
    enum Surface: String, CaseIterable { case search, library }
    enum SourcePanel: String, Hashable { case contents, related }
    var sourcePanel: SourcePanel?
    private(set) var sourceEntries: [SourceEntry] = []
    private(set) var isLoadingSourceEntries = false
    private(set) var sourceEntriesError: String?
    private(set) var sourceEntriesTruncated = false
    private(set) var sourceEntryLimit = 25
    var surface: Surface = .search
    var query = "" { didSet { if oldValue != query { searchConfigurationDidChange() } } }
    var backend: BackendID
    var searchMode: ActionSearchQuery.Mode = .phrase {
        didSet { if oldValue != searchMode { searchConfigurationDidChange() } }
    }
    private(set) var input: MaktabahSharedInput?
    private(set) var hits: [ActionSearchHit] = []
    private(set) var catalog: [LibraryCatalogNode] = []
    private(set) var nextOffset: Int?
    private(set) var isLoadingInput = true
    private(set) var isSearching = false
    private(set) var isLoadingCatalog = false
    private(set) var isReading = false
    private(set) var hasSearched = false
    private(set) var errorMessage: String?
    private(set) var catalogError: String?
    private(set) var readerError: String?
    private(set) var section: LibraryTextSection?
    private(set) var isTruncated = false
    private(set) var selectedText: String?
    private(set) var selectedLocator: TextLocator?
    private(set) var selectedSourceRange: NSRange?
    private(set) var selectedTextMode: LibraryReaderTextMode?
    var showReader = false

    @ObservationIgnored private let service: MaktabahBackgroundLibraryService
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var catalogTask: Task<Void, Never>?
    @ObservationIgnored private var searchGeneration = UUID()
    @ObservationIgnored private var readGeneration = UUID()
    @ObservationIgnored private var catalogGeneration = UUID()
    @ObservationIgnored private var lastLocator: TextLocator?
    @ObservationIgnored private var sourceEntriesTask: Task<Void, Never>?
    @ObservationIgnored private var sourceEntriesGeneration = UUID()

    init(service: MaktabahBackgroundLibraryService = .shared) {
        self.service = service
        let shared = UserDefaults(suiteName: "group.com.davidpovarsky.chavrusatext")
        backend = shared?.string(forKey: BackendCoordinator.selectionDefaultsKey)
            .flatMap(BackendID.init(rawValue:)) ?? .otzaria
    }

    func receive(_ input: MaktabahSharedInput) {
        self.input = input
        query = input.initialQuery
        isLoadingInput = false
        if !query.isEmpty, query.count <= 512 { search() }
    }

    func receiveInputError(_ error: Error) {
        isLoadingInput = false
        errorMessage = message(error)
    }

    func backendDidChange() {
        cancelAll()
        hits = []
        catalog = []
        nextOffset = nil
        hasSearched = false
        section = nil
        showReader = false
        errorMessage = nil
        catalogError = nil
        if surface == .library { loadCatalog() }
    }

    private func searchConfigurationDidChange() {
        searchTask?.cancel()
        searchGeneration = UUID()
        isSearching = false
        hits = []
        nextOffset = nil
        hasSearched = false
        errorMessage = nil
    }

    func search(loadMore: Bool = false) {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { errorMessage = MaktabahShareCopy.enterQuery; return }
        guard value.count <= 512 else { errorMessage = MaktabahShareCopy.longQuery; return }
        guard !loadMore || nextOffset != nil else { return }
        searchTask?.cancel()
        let generation = UUID()
        searchGeneration = generation
        let request = ActionSearchQuery(
            backend: ActionAppIdentityBridge.actionBackend(backend), text: value,
            searchMode: searchMode, matchMode: .exact,
            wordDistance: searchMode == .near ? 10 : 0,
            offset: loadMore ? (nextOffset ?? 0) : 0, limit: 25)
        if !loadMore { hits = []; nextOffset = nil }
        isSearching = true
        hasSearched = true
        errorMessage = nil
        searchTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await service.search(request)
                try Task.checkCancellation()
                guard searchGeneration == generation else { return }
                var seen = Set(hits.map(\.id))
                for hit in page.hits where seen.insert(hit.id).inserted { hits.append(hit) }
                nextOffset = page.nextOffset
                isSearching = false
            } catch {
                guard searchGeneration == generation else { return }
                isSearching = false
                errorMessage = message(error)
            }
        }
    }

    func stopSearch() {
        searchTask?.cancel()
        searchGeneration = UUID()
        isSearching = false
        errorMessage = MaktabahShareCopy.cancelled
    }

    func loadCatalog() {
        guard !isLoadingCatalog, catalog.isEmpty else { return }
        catalogTask?.cancel()
        let requestedBackend = backend
        let generation = UUID()
        catalogGeneration = generation
        isLoadingCatalog = true
        catalogError = nil
        catalogTask = Task { [weak self] in
            guard let self else { return }
            do {
                let roots = try await service.catalog(for: requestedBackend)
                try Task.checkCancellation()
                guard catalogGeneration == generation else { return }
                catalog = roots
                isLoadingCatalog = false
            } catch {
                guard catalogGeneration == generation else { return }
                isLoadingCatalog = false
                catalogError = message(error)
            }
        }
    }

    func open(_ hit: ActionSearchHit) {
        do { open(try ActionAppIdentityBridge.appLocator(hit.locator)) }
        catch { errorMessage = message(error) }
    }

    func open(_ locator: TextLocator) {
        cancelSourceEntries()
        sourcePanel = nil
        sourceEntries = []
        readTask?.cancel()
        let generation = UUID()
        readGeneration = generation
        lastLocator = locator
        selectedText = nil
        selectedLocator = nil
        selectedSourceRange = nil
        selectedTextMode = nil
        section = nil
        readerError = nil
        isReading = true
        showReader = true
        readTask = Task { [weak self] in
            guard let self else { return }
            do {
                let loaded = try await service.textPreview(at: locator, maximumSegments: 32)
                try Task.checkCancellation()
                guard readGeneration == generation else { return }
                section = loaded.section
                isTruncated = loaded.isTruncated
                isReading = false
            } catch {
                guard readGeneration == generation else { return }
                readerError = message(error)
                isReading = false
            }
        }
    }

    func retryReading() {
        if let lastLocator { open(lastLocator) }
    }

    func dismissReader() {
        cancelSourceEntries()
        sourcePanel = nil
        sourceEntries = []
        readTask?.cancel()
        readGeneration = UUID()
        isReading = false
        selectedText = nil
        selectedLocator = nil
        selectedSourceRange = nil
        selectedTextMode = nil
    }

    func select(sourceText: String, range: NSRange, locator: TextLocator) {
        guard let segment = section?.segments.first(where: { $0.locator == locator }),
              LibraryStudyTextRanges.sameBytes(
                LibraryPresentationPolicy.text(source: segment.sourceText,
                    translation: segment.translation, mode: TextViewState.shared.readerTextMode), sourceText),
              case .success(let mapped) = ReaderSelectionRangeMapper().mapSelection(
                displayedRange: range, sourceText: sourceText, displayedText: sourceText,
                segmentIdentifier: locator.persistenceKey) else { return }
        selectedText = mapped.selectedText
        selectedLocator = locator
        selectedSourceRange = mapped.sourceRange
        selectedTextMode = TextViewState.shared.readerTextMode
    }

    func clearSelection() {
        selectedText = nil
        selectedLocator = nil
        selectedSourceRange = nil
        selectedTextMode = nil
    }

    /// A passive UI witness for real text selection. It never changes the
    /// renderer, selected range, source, or write operation.
    var selectionAccessibilityValue: String {
#if DEBUG
        guard let locator = selectedLocator, let range = selectedSourceRange,
              let mode = selectedTextMode, mode == TextViewState.shared.readerTextMode,
              let selectedText,
              let segment = section?.segments.first(where: { $0.locator == locator }) else { return "" }
        let source = LibraryPresentationPolicy.text(source: segment.sourceText,
                                                    translation: segment.translation, mode: mode)
        guard let actual = LibraryStudyTextRanges.substring(source, range: range),
              LibraryStudyTextRanges.sameBytes(actual, selectedText) else { return "" }
        func digest(_ text: String) -> String {
            SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        let witness: [String: Any] = [
            "version": 1, "locator": locator.persistenceKey, "mode": mode.rawValue,
            "rawRange": ["location": range.location, "length": range.length],
            "sourceSHA256": digest(source), "selectedTextSHA256": digest(selectedText)
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: witness, options: [.sortedKeys]),
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
#else
        return selectedText ?? ""
#endif
    }

    var preferredPassageLocator: TextLocator? {
        guard let section, !isReading else { return nil }
        if let selectedLocator, section.segments.contains(where: { $0.locator == selectedLocator }) {
            return selectedLocator
        }
        if let lastLocator, section.segments.contains(where: { $0.locator == lastLocator }) {
            return lastLocator
        }
        return section.segments.first?.locator
    }

    var returnedText: String? {
        guard let section else { return nil }
        let source: String
        if let selectedLocator,
           let segment = section.segments.first(where: { $0.locator == selectedLocator }),
           let reference = segment.heRef, LibraryPresentationPolicy.prefersHebrew() {
            source = reference
        } else {
            source = LibraryPresentationPolicy.prefersHebrew()
                ? (section.heRef ?? section.displayRef) : section.displayRef
        }
        let text = selectedText ?? section.segments.map {
            LibraryPresentationPolicy.text(source: $0.sourceText,
                translation: $0.translation, mode: TextViewState.shared.readerTextMode)
        }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return [text, source].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    func resultItem(_ hit: ActionSearchHit) -> SearchResultItem? {
        guard let locator = try? ActionAppIdentityBridge.appLocator(hit.locator) else { return nil }
        return SearchResultItem(
            archive: locator.backend.rawValue, tableName: locator.workKey,
            bookId: 0, bookTitle: hit.title, page: 0, part: 0,
            attributedText: NSAttributedString(string: hit.snippet.readerPlainText),
            backendLocator: locator, locationDisplayText: nil,
            backendHitID: hit.id)
    }

    func title(_ node: LibraryCatalogNode) -> String {
        LibraryPresentationPolicy.prefersHebrew() ? (node.heTitle ?? node.title) : node.title
    }

    func cancelAll() {
        cancelSourceEntries()
        sourcePanel = nil
        sourceEntries = []
        searchTask?.cancel()
        readTask?.cancel()
        catalogTask?.cancel()
        searchGeneration = UUID()
        readGeneration = UUID()
        catalogGeneration = UUID()
        isSearching = false
        isReading = false
        isLoadingCatalog = false
    }


    struct SourceEntry: Identifiable {
        let id = UUID()
        let locator: TextLocator
        let title: String
        let subtitle: String?
    }

    func loadSourceEntries(loadMore: Bool = false) {
        guard let panel = sourcePanel, let section else { return }
        sourceEntriesTask?.cancel()
        let generation = UUID()
        sourceEntriesGeneration = generation
        if !loadMore { sourceEntries = []; sourceEntryLimit = 25 }
        else { sourceEntryLimit = min(100, sourceEntryLimit + 25) }
        let limit = sourceEntryLimit
        let source = selectedLocator
            ?? lastLocator.flatMap { candidate in
                section.segments.contains(where: { $0.locator == candidate }) ? candidate : nil
            }
            ?? section.segments.first?.locator ?? section.locator
        let expectedSection = section.locator
        isLoadingSourceEntries = true
        sourceEntriesError = nil
        sourceEntriesTruncated = false
        sourceEntriesTask = Task { [weak self] in
            guard let self else { return }
            do {
                let entries: [SourceEntry]
                let truncated: Bool
                switch panel {
                case .contents:
                    let work = ActionWorkRef(backend: ActionAppIdentityBridge.actionBackend(source.backend),
                                             workKey: source.workKey)
                    let page = try await service.tableOfContents(for: work, limit: limit)
                    entries = try page.values.map {
                        .init(locator: try ActionAppIdentityBridge.appLocator($0.locator),
                              title: $0.title, subtitle: nil)
                    }
                    truncated = page.truncated
                case .related:
                    let page = try await service.related(to: ActionAppIdentityBridge.actionRef(source), limit: limit)
                    entries = try page.values.map {
                        .init(locator: try ActionAppIdentityBridge.appLocator($0.locator),
                              title: $0.displayRef, subtitle: $0.category)
                    }
                    truncated = page.truncated
                }
                try Task.checkCancellation()
                guard sourceEntriesGeneration == generation, sourcePanel == panel,
                      self.section?.locator == expectedSection else { return }
                sourceEntries = entries
                sourceEntriesTruncated = truncated
                isLoadingSourceEntries = false
            } catch {
                guard sourceEntriesGeneration == generation else { return }
                isLoadingSourceEntries = false
                sourceEntriesError = message(error)
            }
        }
    }

    func openSourceEntry(_ entry: SourceEntry) {
        guard sourceEntries.contains(where: { $0.id == entry.id }) else { return }
        let locator = entry.locator
        sourcePanel = nil
        cancelSourceEntries()
        open(locator)
    }

    func cancelSourceEntries() {
        sourceEntriesTask?.cancel()
        sourceEntriesTask = nil
        sourceEntriesGeneration = UUID()
        isLoadingSourceEntries = false
    }

    private func message(_ error: Error) -> String {
        if error is CancellationError { return MaktabahShareCopy.cancelled }
        if let error = error as? MaktabahShareInputError {
            switch error {
            case .tooLarge: return MaktabahShareCopy.inputTooLarge
            case .unsupported: return MaktabahShareCopy.unsupported
            }
        }
        if let error = error as? LocalizedError, let description = error.errorDescription {
            return description
        }
        return MaktabahShareCopy.failure
    }
}
#endif
