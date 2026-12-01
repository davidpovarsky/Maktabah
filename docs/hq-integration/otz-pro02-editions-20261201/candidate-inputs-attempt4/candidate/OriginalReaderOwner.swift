import Foundation
import Observation
@MainActor @Observable
final class ReaderViewModel {
    var currentBook: BooksData? {
        didSet {
            let previous = oldValue?.backendLocator
            let current = currentBook?.backendLocator
            guard previous?.backend != current?.backend || previous?.workKey != current?.workKey
                || (current == nil && oldValue?.id != currentBook?.id) else { return }
            if !applyTextVersion(.providerDefault) { invalidateBackendTextContent() }
        }
    }
    // MARK: - Selected text edition

    private(set) var selectedTextVersion: LibraryTextVersionSelection?
    private(set) var loadedBackendTextVersion: LibraryTextVersionSelection?
    private(set) var loadedBackendContentToken: ReaderContentRequestToken?
    @ObservationIgnored private var loadedBackendBookContent: BookContent?

    /// Every actual choice change retires the original invocation, including
    /// A→B→A before section resolution or while the renderer is suspended.
    @discardableResult
    func applyTextVersion(_ intent: LibraryTextVersionIntent) -> Bool {
        let selection = intent.resolved(preserving: selectedTextVersion)
        guard selection != selectedTextVersion else { return false }
        selectedTextVersion = selection
        invalidateBackendTextContent()
        #if EDITION_IOS_BOUNDARY
        readerState.selectedTextVersion = selection
        #endif
        return true
    }

    private func invalidateBackendTextContent() {
        contentLoadCoordinator.invalidate()
        backendLoadTask?.cancel()
        backendLoadTask = nil
        loadedBackendBookContent = nil
        loadedBackendTextVersion = nil
        loadedBackendContentToken = nil
    }

    private func canRetainBackendContent(version: LibraryTextVersionSelection?,
                                         token: ReaderContentRequestToken) -> Bool {
        selectedTextVersion == version
            && contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: currentBook?.backendLocator)
    }

    /// Keep exact-edition raw content with its real reader owner. The shared
    /// raw cache remains the provider-default namespace; no locator is changed.
    @discardableResult
    func retainBackendContent(_ content: BookContent, version: LibraryTextVersionSelection?,
                              token: ReaderContentRequestToken) -> Bool {
        guard canRetainBackendContent(version: version, token: token) else { return false }
        loadedBackendBookContent = content
        loadedBackendTextVersion = version
        guard canRetainBackendContent(version: version, token: token) else { return false }
        loadedBackendContentToken = token
        guard canRetainBackendContent(version: version, token: token) else { return false }
        if version == nil, let bookID = currentBook?.id {
            BookPageCache.shared.set(bookId: bookID, content: content)
        }
        return canRetainBackendContent(version: version, token: token)
    }

    private var matchingBackendBookContent: BookContent? {
        guard let token = loadedBackendContentToken, let content = loadedBackendBookContent,
              canRetainBackendContent(version: loadedBackendTextVersion, token: token),
              backendSection?.locator == token.sectionLocator,
              content.backendLocator == token.sectionLocator,
              content.id == currentContentId, content.nash == contentText else { return nil }
        return content
    }

    /// Study ranges and selection lifetimes may attest only a completed
    /// original publication, never the desired edition of an in-flight load.
    var hasCurrentBackendContent: Bool {
        guard case .loaded = state else { return false }
        return matchingBackendBookContent != nil
    }


    // Explicit dependencies around the exact original Reader methods.
    var currentDestination: LibraryReaderDestination?
    var selectedSegmentLocator: TextLocator?
    var navigationItems: [LibraryNavigationItem] = []
    var backendSection: LibraryTextSection?
    var backendRenderModel: LibraryReaderRenderModel?
    var backendLoadTask: Task<Void, Never>?
    var pendingReaderScrollTarget: ReaderScrollTarget?
    let contentLoadCoordinator = ReaderContentLoadCoordinator()
    var state: ViewModelState = .idle
    var contentText = ""
    var currentContentId = 0
    var currentPage: Int?
    var currentPart: Int?
    var currentHeRef: String?
    var currentID: Int?
    var recordHistory = false
    var readerState = ReaderState()
    var needsScrollRestore = false
    var fetchScrollPosition: (() -> CGPoint?)?
    var fetchSelectedRange: (() -> NSRange?)?
    var searchText = ""
    var highlightTerms: [String]?
    var searchHighlightFocusLocator: TextLocator?
    var searchMode: SearchMode?
    var nearDistance = 10
    var targetAnnotation: Annotation?
    var annotationEvent: ReaderAnnotationEvent?
    var searchEvent: ReaderHighlightEvent?
    var searchViewModel = SearchViewModelBoundary()
    var onError: ((Error) -> Void)?
    var otzariaSelectedLineAnchor: OtzariaLineAnchor?
    let bookConnection = LegacyConnectionBoundary()
    let historyVM = HistoryBoundary()
    init(book: BooksData) {
        currentBook = book
        if let locator = book.backendLocator {
            navigationItems = [LibraryNavigationItem(locator: locator, title: book.book, index: 0)]
        }
    }
    var currentLocator: TextLocator? { readerState.currentLocator }
    var currentReaderTextMode: LibraryReaderTextMode { backendRenderModel?.mode ?? TextViewState.shared.readerTextMode }
    var studyLayoutPreferences: LibraryStudyLayoutPreferences {
        get { readerState.studyLayout ?? .init() }
        set { readerState.studyLayout = newValue }
    }
    func loadTOC(book: BooksData) {}
    func loadFromHistory(for book: BooksData, validating isCurrent: (() -> Bool)?) {}
    func getContent(bkId: Int, contentId: Int) -> BookContent? { nil }
    func loadAnnotations() {}
    func clearOtzariaLineSelectionForContentChange() {}
    func updateNavigationLimits() {}
    func closeReaderInspector() {}
    func cleanUpState() { currentBook = nil; contentText = ""; currentContentId = 0 }
    #if !EDITION_CANDIDATE
    // Compatibility adapters for APIs absent from the negative control. They do
    // not manufacture an edition: original baseline requests remain unversioned.
    var selectedTextVersion: LibraryTextVersionSelection? { nil }
    var loadedBackendTextVersion: LibraryTextVersionSelection? { nil }
    var loadedBackendContentToken: ReaderContentRequestToken? { nil }
    var hasCurrentBackendContent: Bool { backendSection != nil && state == .loaded }
    @discardableResult
    func applyTextVersion(_ intent: LibraryTextVersionIntent) -> Bool { false }
    #endif
    var diacriticsText: String {
        currentBookContent?.nash ?? ""
    }

    var currentBookContent: BookContent? {
        if selectedTextVersion != nil { return matchingBackendBookContent }
        guard let bkId = currentBook?.id else { return nil }
        return BookPageCache.shared.get(bookId: bkId, contentId: currentContentId)
    }

    func updateContentState(with content: BookContent, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        let previousContentId = currentContentId
        contentText = content.nash
        guard isCurrent?() ?? true else { return }
        #if os(macOS)
        contentPayload = ContentRenderPayload(bookId: currentBook?.id, text: content.nash, content: content, keepScrollPosition: false)
        guard isCurrent?() ?? true else { return }
        onPayloadChanged?(contentPayload)
        guard isCurrent?() ?? true else { return }
        #endif
        currentPart = content.part
        guard isCurrent?() ?? true else { return }
        currentPage = content.page
        guard isCurrent?() ?? true else { return }
        currentHeRef = content.heRef
        guard isCurrent?() ?? true else { return }
        currentID = content.id
        guard isCurrent?() ?? true else { return }
        currentContentId = content.id
        guard isCurrent?() ?? true else { return }

        if recordHistory, let locator = content.backendLocator, let title = currentBook?.book {
            Task { try? await QualifiedLocatorStore.shared.record(locator, title: title) }
            guard isCurrent?() ?? true else { return }
        } else if recordHistory, let bookId = currentBook?.id {
            historyVM.updateLastContentId(content.id, for: bookId)
            guard isCurrent?() ?? true else { return }
        }

        loadAnnotations()
        guard isCurrent?() ?? true else { return }

        #if os(macOS)
        onContentChanged?(content)
        guard isCurrent?() ?? true else { return }
        updateWindowTitle(
            book: currentBook, page: currentPage, part: currentPart
        )
        guard isCurrent?() ?? true else { return }
        onNavigationLimitsChanged?()
        guard isCurrent?() ?? true else { return }
        #endif

        #if EDITION_IOS_BOUNDARY
        if currentBook?.backendLocator == nil,
           let searchEvent,
           let eventContentId = searchEvent.contentId,
           eventContentId != content.id {
            self.searchEvent = nil
            guard isCurrent?() ?? true else { return }
        }
        if let annotationEvent, annotationEvent.annotation.contentId != content.id {
            self.annotationEvent = nil
            guard isCurrent?() ?? true else { return }
        }
        // Sync to state
        readerState.currentBook = currentBook
        guard isCurrent?() ?? true else { return }
        readerState.selectedTextVersion = selectedTextVersion
        guard isCurrent?() ?? true else { return }
        readerState.currentID = content.id
        guard isCurrent?() ?? true else { return }
        readerState.currentPart = content.part
        guard isCurrent?() ?? true else { return }
        readerState.currentPage = content.page
        guard isCurrent?() ?? true else { return }
        readerState.currentLocator = content.backendLocator ?? backendSection?.locator ?? currentBook?.backendLocator
        guard isCurrent?() ?? true else { return }
        // Clear saved scroll/selection so it scrolls to top on page change
        readerState.scrollPosition = nil
        guard isCurrent?() ?? true else { return }
        readerState.selectedRange = nil
        guard isCurrent?() ?? true else { return }
        if previousContentId != content.id {
            clearOtzariaLineSelectionForContentChange()
            guard isCurrent?() ?? true else { return }
        }
        updateNavigationLimits()
        guard isCurrent?() ?? true else { return }
        #endif
    }
    func navigateToNavigationItem(at index: Int) {
        guard index >= 0, index < navigationItems.count else { return }
        loadBackendContent(navigationItems[index].locator)
    }
}
