import Foundation
import Observation
@MainActor @Observable
final class ReaderViewModel {
    var currentBook: BooksData?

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
