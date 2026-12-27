//
//  ReaderViewModel.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 18/06/26.
//

import Combine
import Foundation
import Observation
import OSLog
import SwiftUI
import Synchronization

@Observable
class ReaderViewModel: ViewModelBase {
    // MARK: - Shared State

    var currentBook: BooksData? {
        didSet {
            let previous = oldValue?.backendLocator
            let current = currentBook?.backendLocator
            guard previous?.backend != current?.backend || previous?.workKey != current?.workKey
                || (current == nil && oldValue?.id != currentBook?.id) else { return }
            if !applyTextVersion(.providerDefault) { invalidateBackendTextContent() }
        }
    }
    var currentPage: Int?
    var currentPart: Int?
    var currentHeRef: String?
    var currentContentId: Int = 0
    var recordHistory: Bool = true
    /// Set for a restored tab: loading its saved place is not a new reading,
    /// but what is read in it afterwards is recorded again.
    @ObservationIgnored var recordsHistoryOnceRestored = false

    var contentText: String = ""
    #if os(macOS)
    var contentPayload: ContentRenderPayload = .init(
        text: "", keepScrollPosition: false
    )

    /// macOS Annotations Support.
    var currentAnnotations: [Annotation] {
        guard let bkId = currentBook?.id else { return .init() }
        if let section = backendSection, section.isCommentaryPage || section.isCommentaryGroup ||
            CrossBackendAnnotationResolver.usesSegmentMatching(section.locator, backendRenderModel?.renderedSegments ?? []) {
            guard let model = backendRenderModel, let content = contentPayload.content,
                  content.backendLocator == section.locator, model.text.utf8.elementsEqual(contentText.utf8) else { return [] }
            return CrossBackendAnnotationResolver.annotations(forBookID: bkId,
                contentID: content.id, text: contentText, locator: section.locator,
                renderModel: model, repository: annotationStore.repository)
        }
        return annotationStore.loadAnnotations(
            bkId: bkId, contentId: currentContentId
        )
    }
    #else
    var currentAnnotations: [Annotation] = []
    var unplacedAnnotations: [Annotation] = []
    #endif

    var state: ViewModelState = .idle
    var totalParts: Int = 0
    var minPageInPart: Int = 0
    var maxPageInPart: Int = 0
    @ObservationIgnored
    var navigationLimitsTask: Task<Void, Never>?
    @ObservationIgnored
    var lastNavigationLimitsKey: NavigationLimitsKey?

    /// Numeric book IDs are only unique inside one backend generation.
    struct NavigationLimitsKey: Equatable {
        let bookId: Int
        let part: Int
        let backend: BackendID
        let backendGeneration: UInt64
        let usesOtzariaAdapter: Bool
    }

    // MARK: - Backend Navigation & Multi-Backend State

    var backendSection: LibraryTextSection?
    var currentDestination: LibraryReaderDestination? {
        willSet {
            #if os(iOS)
            if newValue != currentDestination { nativeReaderDestinationWillChange?(newValue) }
            #endif
        }
    }
    #if os(iOS)
    // Synchronous native ownership fence; no parsing, rendering or policy here.
    @ObservationIgnored
    var nativeReaderDestinationWillChange: (@MainActor (LibraryReaderDestination?) -> Void)?
    #endif
    var searchText: String = ""
    var currentLocator: TextLocator? {
        #if os(iOS)
        readerState.currentLocator
        #else
        currentBook?.backendLocator == nil ? nil
            : (currentDestination?.sectionLocator ?? backendSection?.locator ?? currentBook?.backendLocator)
        #endif
    }
    var navigationItems: [LibraryNavigationItem] = []
    private(set) var selectedTOCStructure: ReaderTOCStructureSelection?

    /// Install the saved preference before any initial content/TOC task starts.
    /// Actual structure availability is resolved by the original TOC owner.
    func restoreTOCStructureSelection(_ selection: ReaderTOCStructureSelection?) {
        setTOCStructureSelection(selection)
        if let book = currentBook {
            tocViewModel.prepareRestoredStructureSelection(selectedTOCStructure, for: book)
        }
    }

    #if os(macOS)
    /// The decoded backend book becomes current inside the original content
    /// entry point; seed its preference without an extra book publication.
    func restoreTOCStructureSelection(_ selection: ReaderTOCStructureSelection?, for book: BooksData) {
        selectedTOCStructure = selection?.normalized(for: book.backendLocator)
        tocViewModel.prepareRestoredStructureSelection(selectedTOCStructure, for: book)
    }
    #endif

    private func setTOCStructureSelection(_ selection: ReaderTOCStructureSelection?) {
        selectedTOCStructure = selection?.normalized(for: currentBook?.backendLocator)
        #if os(iOS)
        readerState.selectedTOCStructure = selectedTOCStructure
        #endif
    }
    var backendRenderModel: LibraryReaderRenderModel?
    var selectedSegmentLocator: TextLocator?
    var otzariaSelectedLineAnchor: OtzariaLineAnchor?
    var otzariaLinkedSources: [OtzariaLinkedSource] = []
    @ObservationIgnored
    private(set) var nativeInspectorPresentationRevision: UInt64? = 0
    /// The chooser of commentaries for the study layouts, opened from several places.
    var studyCommentatorsPresented = false
    var readerInspectorVisible: Bool = false {
        willSet {
            // Passive original publication metadata. Equal writes count too;
            // exhaustion is permanent and no observer callback is invoked.
            if let revision = nativeInspectorPresentationRevision {
                nativeInspectorPresentationRevision = revision == .max ? nil : revision + 1
            }
        }
    }
    var otzariaSourcesIsLoading: Bool = false
    var otzariaSourcesError: String?
    var otzariaSourcesSelectedGroupID: String?
    var otzariaSourcesSelectedBookID: String?
    var otzariaSourcesExpandedSourceIDs: Set<Int> = []
    var otzariaSourcesLoadTask: Task<Void, Never>?
    var backendLoadTask: Task<Void, Never>?
    let contentLoadCoordinator = ReaderContentLoadCoordinator()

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
        #if os(iOS)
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
              let section = backendSection,
              content.backendLocator == section.locator,
              section.locator.backend == token.backend,
              section.locator.workKey == token.workKey,
              // A book without chapters loads whole, whichever paragraph was asked for.
              (section.locator == token.sectionLocator
                || ReaderDestinationResolver.verifiedFallback(section, requested: token.sectionLocator, destination: currentDestination)
                || section.segments.contains { $0.locator == token.sectionLocator }),
              content.id == currentContentId, content.nash == contentText else { return nil }
        return content
    }

    /// Study ranges and selection lifetimes may attest only a completed
    /// original publication, never the desired edition of an in-flight load.
    var hasCurrentBackendContent: Bool {
        guard case .loaded = state else { return false }
        return matchingBackendBookContent != nil
    }

    enum PendingReaderScrollTarget: Equatable {
        case top
        case bottom
    }

    var highlightTerms: [String]? = nil
    /// The words of the opened search result to land on, once (iOSIbarotTextView.foundWords).
    @ObservationIgnored var searchPassage: String?
    var searchHighlightFocusLocator: TextLocator?
    var pendingReaderScrollTarget: PendingReaderScrollTarget?
    var pendingReaderScrollTargetLocator: TextLocator?

    func setPendingReaderScrollTarget(_ target: PendingReaderScrollTarget?, for locator: TextLocator? = nil) {
        pendingReaderScrollTarget = target
        pendingReaderScrollTargetLocator = locator
    }

    func consumePendingReaderScrollTarget(for locator: TextLocator? = nil) -> PendingReaderScrollTarget? {
        guard let target = pendingReaderScrollTarget else { return nil }
        if let expected = pendingReaderScrollTargetLocator, let locator {
            guard expected == locator else { return nil }
        }
        pendingReaderScrollTarget = nil
        pendingReaderScrollTargetLocator = nil
        return target
    }

    var currentNavigationIndex: Int? {
        guard let sectionLocator = backendSection?.locator else { return nil }
        if let focus = backendRenderModel?.commentaryFocus(in: sectionLocator, requested: currentDestination?.focusLocator),
           let index = ReaderBackendPagingCoordinator.findCurrentIndex(currentLocator: focus, in: navigationItems,
               verifiedPage: backendRenderModel?.commentaryPage) {
            return index
        }
        if let exact = navigationItems.firstIndex(where: { $0.locator == sectionLocator }) {
            return exact
        }
        if case .canonicalRef(let sectionRef) = sectionLocator.position {
            if let match = navigationItems.firstIndex(where: { item in
                if case .canonicalRef(let itemRef) = item.locator.position {
                    return SefariaRef.sectionMatches(sectionRef, itemRef)
                }
                return false
            }) {
                return match
            }
        }
        return nil
    }

    func navigateToNavigationItem(at index: Int) {
        guard index >= 0, index < navigationItems.count else { return }
        loadBackendContent(navigationItems[index].locator)
    }

    // MARK: - macOS-Only State

    #if os(macOS)
    var windowTitle: String = ""
    var windowSubtitle: String = ""

    enum ReaderPresentationResetKind {
        case clearUI
        case fullReset
    }

    /// Called when content changes — UI should update text view
    var onContentChanged: ((BookContent) -> Void)?
    var onNeedScrollToTop: (() -> Void)?
    var onError: ((Error) -> Void)?
    var onWindowTitleChanged: ((String, String) -> Void)?
    var onPayloadChanged: ((ContentRenderPayload) -> Void)?
    var onNavigationLimitsChanged: (() -> Void)?
    /// Called when lifecycle mutation requires clearing or resetting macOS reader UI
    var onPresentationReset: ((ReaderPresentationResetKind) -> Void)?
    #endif

    // MARK: - iOS-Only State

    #if os(iOS)
    static let kfgqpc = Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16)
    static let kfgqpcTitle = Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18)
    static let kfgqpcList = Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 20)

    var searchEvent: ReaderHighlightEvent?
    var annotationEvent: ReaderAnnotationEvent?
    var targetAnnotation: Annotation?
    var searchMode: SearchMode?
    var nearDistance: Int = UserDefaults.standard.searchNearDistance {
        didSet {
            UserDefaults.standard.searchNearDistance = nearDistance
        }
    }

    var searchViewModel = SearchViewModel(tracksCatalogHierarchy: false)
    var bookAnnotationsViewModel = BookAnnotationsViewModel()
    @ObservationIgnored
    private var readerStateStorage: ReaderState = .init()
    /// Saved fields stay observable: study layout, qualified locator, selection
    /// and workspace checkpoints all depend on their publication.
    var readerState: ReaderState {
        get {
            access(keyPath: \.readerState)
            return readerStateStorage
        }
        set {
            withMutation(keyPath: \.readerState) { readerStateStorage = newValue }
        }
    }
    /// Continuous scrolling keeps the saved position current without
    /// invalidating every reader view on each scroll callback.
    func recordLiveScrollPosition(_ position: CGPoint) {
        guard unopenedTab == nil else { return }
        readerStateStorage.scrollPosition = position
    }
    /// Set while a saved tab's book has not opened (TargetBackendBookResolver).
    var unopenedTab: UnopenedSavedTab?
    @ObservationIgnored
    var needsScrollRestore: Bool = false
    @ObservationIgnored
    var fetchScrollPosition: (() -> CGPoint?)?
    @ObservationIgnored
    var fetchSelectedRange: (() -> NSRange?)?
    /// Semantic handoff from the original TextKit viewport to downstream layouts.
    @ObservationIgnored
    var fetchVisibleSourceCharacterIndex: (() -> Int?)?
    /// Supplied only by this model's actual original TextKit view. A model
    /// locator alone cannot attest rendered text or a visible focused segment.
    @ObservationIgnored
    var isNativeReaderTextVisible: (@MainActor (String, NSRange?) -> Bool)?
    var isShowingNavigationPopover: Bool = false
    var isShowingOptionsPopover: Bool = false
    /// The original in-book search sheet blocks native routing like the popovers.
    var isShowingSearchSheet: Bool = false
    var isPopoverPresented: Bool {
        isShowingNavigationPopover || isShowingOptionsPopover || isShowingSearchSheet
    }
    #endif

    // MARK: - Computed Properties

    @ObservationIgnored
    lazy var tocViewModel: BookTOCViewModel = {
        let model = BookTOCViewModel(connFactory: { [weak self] in
            guard let self else { return BookConnection() }
            return bookConnectionMutex.withLock { $0 }
        })
        model.onStructureChanged = { [weak self, weak model] items in
            guard let self, let model, let book = self.currentBook,
                  let locator = book.backendLocator,
                  model.hasCurrentNavigationStructure(for: book) else { return }
            // A retained default-navigation response cannot replace the
            // structure the original TOC owner has just selected.
            _ = self.contentLoadCoordinator.beginNavigationItemsRequest(for: locator.workKey)
            self.navigationItems = items
            guard self.currentBook === book, model.hasCurrentNavigationStructure(for: book) else { return }
            self.setTOCStructureSelection(.init(backend: locator.backend, workKey: locator.workKey,
                structureID: model.selectedStructureID))
        }
        return model
    }()

    @ObservationIgnored
    var bookConnection: BookConnection {
        bookConnectionMutex.withLock { $0 }
    }

    var showHarakat: Bool {
        TextViewState.shared.showHarakat
    }

    var statusSubtitle: String {
        if let otzariaReference = otzariaCurrentReferencePage() {
            return otzariaReference
        }
        if let section = backendSection {
            return LibraryPresentationPolicy.reference(displayRef: section.displayRef, heRef: section.heRef)
        }
        if let currentBook, currentBook.backendLocator != nil {
            return currentBook.book
        }
        if let currentPage {
            let page = LibraryPresentationPolicy.localizedNumber(currentPage)
            if let currentPart, currentPart != -1 {
                let part = LibraryPresentationPolicy.localizedNumber(currentPart)
                return "\(String(localized: "Page")) \(page) · \(String(localized: "Part")) \(part)"
            } else {
                return "\(String(localized: "Page")) \(page)"
            }
        } else {
            return String(localized: "Page")
        }
    }

    var diacriticsText: String {
        currentBookContent?.nash ?? ""
    }

    var currentBookContent: BookContent? {
        if selectedTextVersion != nil { return matchingBackendBookContent }
        guard let bkId = currentBook?.id else { return nil }
        return BookPageCache.shared.get(bookId: bkId, contentId: currentContentId)
    }

    // MARK: - Dependencies

    let bookConnectionMutex = Mutex(BookConnection())
    let historyVM: HistoryViewModel = .shared
    let annotationStore: AnnotationStore = .shared
    let annotationCoordinator: AnnotationCoordinator = .init()
    @ObservationIgnored var annotationCancellable: AnyCancellable?

    // MARK: - Private Properties

    var _currentID: Int?

    var currentID: Int? {
        get { _currentID }
        set { _currentID = newValue }
    }

    // MARK: - Initialization

    init(book: BooksData? = nil) {
        super.init()
        if let book {
            currentBook = book
            #if os(iOS)
            bookAnnotationsViewModel.bookId = book.id
            #endif
        }
        setupNotificationObservers()
    }

    // MARK: - Book ID Migration

    func migrateBookId(from oldId: Int, to newId: Int) {
        guard currentBook?.backendLocator == nil else { return }
        guard let current = currentBook, current.id == oldId else { return }
        guard let newBookData = LibraryCatalogStore.shared.booksById[newId] else { return }

        resetNavigationLimits()
        currentBook = newBookData
        #if os(iOS)
        bookAnnotationsViewModel.bookId = newId
        Task { [weak self] in
            await self?.bookAnnotationsViewModel.loadBookAnnotations(bookId: newId)
        }
        #endif
        BookPageCache.shared.remove(bookId: oldId)
        BookPageCache.shared.remove(bookId: newId)
        BookConnection.invalidateTOC(for: oldId)
        BookConnection.invalidateTOC(for: newId)
        BookConnection.totalPartsCache.removeObject(forKey: NSString(string: String(oldId)))
        BookConnection.totalPartsCache.removeObject(forKey: NSString(string: String(newId)))

        do {
            try bookConnection.connect(archive: newBookData.archive, force: true)
        } catch {
            Logger.reader.error("Failed to reconnect after migrateBookId: \(error.localizedDescription, privacy: .public)")
        }

        loadTOC(book: newBookData)

        if let content = bookConnection.getContent(bkid: String(newId), contentId: currentContentId) {
            updateContentState(with: content)
        } else {
            getFirstBookContent(for: newBookData)
        }
    }

    // MARK: - Private: Core Update

    func updateContentState(with content: BookContent, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        // A newer synchronous legacy publication retires detached page/part loads.
        // Qualified render-mode publications retain their original backend token.
        if isCurrent == nil, let book = currentBook, book.backendLocator == nil {
            contentLoadCoordinator.invalidate()
        }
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
            let position = backendRenderModel?.commentaryFocus(in: locator, requested: currentDestination?.focusLocator) ?? locator
            Task {
                try? await QualifiedLocatorStore.shared.record(position, title: title)
                HistoryViewModel.shared.scheduleReloadBooksData()
            }
            guard isCurrent?() ?? true else { return }
        } else if recordHistory, let bookId = currentBook?.id {
            historyVM.updateLastContentId(content.id, for: bookId)
            guard isCurrent?() ?? true else { return }
        }
        if recordsHistoryOnceRestored {
            recordsHistoryOnceRestored = false
            recordHistory = true
        }

        loadAnnotations()
        guard isCurrent?() ?? true else { return }

        #if os(macOS)
        onContentChanged?(content)
        guard isCurrent?() ?? true else { return }
        updateWindowTitle(
            book: currentBook, page: currentPage, part: currentPart
        )
        #endif

        #if os(iOS)
        if currentBook?.backendLocator == nil,
           let searchEvent,
           let eventContentId = searchEvent.contentId,
           eventContentId != content.id {
            self.searchEvent = nil
            guard isCurrent?() ?? true else { return }
        }
        if let model = backendRenderModel, let unit = content.backendLocator,
           model.commentaryPage == unit || model.cachedGroup == unit, model.text.utf8.elementsEqual(content.nash.utf8),
           let note = annotationEvent?.annotation ?? targetAnnotation, note.bkId == currentBook?.id {
            // Scroll with a display-only copy. Editing still uses currentAnnotations,
            // whose members retain the original storage IDs.
            targetAnnotation = nil
            guard isCurrent?() ?? true else { return }
            annotationEvent = CrossBackendAnnotationResolver.scrollTarget(note, model: model, pageID: content.id)
                .map { ReaderAnnotationEvent(annotation: $0) }
            guard isCurrent?() ?? true else { return }
        } else if let annotationEvent, annotationEvent.annotation.contentId != content.id {
            self.annotationEvent = nil
            guard isCurrent?() ?? true else { return }
        }
        if unopenedTab != nil { unopenedTab = nil }
        guard isCurrent?() ?? true else { return }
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

    #if os(iOS)
    var availableReaderTextModes: [LibraryReaderTextMode] {
        backendRenderModel?.capabilities.availableModes ?? []
    }

    var currentReaderTextMode: LibraryReaderTextMode {
        backendRenderModel?.mode ?? TextViewState.shared.readerTextMode
    }

    var selectedSegmentRange: NSRange? {
        if let visualRange = backendRenderModel?.renderedSegment(for: selectedSegmentLocator)?.visualRange {
            return visualRange
        }
        return otzariaSelectedLineAnchor?.range
    }

    var usesNaturalReaderTextDirection: Bool {
        guard let model = backendRenderModel else { return currentBook?.isMultiLanguage ?? false }
        switch model.mode {
        case .both:
            return true
        case .source:
            return model.capabilities.sourceDirection != .rightToLeft
        case .translation:
            return model.capabilities.translationDirection != .rightToLeft
        }
    }

    @MainActor
    func setReaderTextMode(_ mode: LibraryReaderTextMode) {
        MaayanotBackendAdapter.setReaderTextMode(mode, reader: self)
    }
    #endif
}
