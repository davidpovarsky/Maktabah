import Foundation
import OSLog
import SwiftUI
import UIKit
import ChavrusaUIRoutingHost
import OtzariaUIRouting

/// Manages the navigation and current mode for the iOS application.
@MainActor
@Observable
class iOSNavigationManager: BackendSwitchParticipant {
    #if canImport(iTorahCommunicationKit) && !MAKTABAH_EXTENSION
    @ObservationIgnored let readerMeeting = OtzariaReaderMeeting()
    #endif
    struct AlertMessage: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    struct ReaderTab: Identifiable, Equatable {
        let id: UUID
        let book: BooksData
        var initialContentId: Int?
        var viewModel: ReaderViewModel

        static func == (lhs: ReaderTab, rhs: ReaderTab) -> Bool {
            lhs.id == rhs.id
        }
    }

    @ObservationIgnored let nativeModePresentationPublication = NativeComponentSourcePublication()
    var currentMode: AppMode = .viewer {
        willSet {
            nativeTOCModeWillPublish(newValue)
            nativeModePresentationPublication.invalidateRetainedSources()
            // Observe every original mode publication, including equal writes.
            // This metadata neither selects a mode nor replaces TabView's owner.
            if let revision = nativeModePresentationRevision, revision < .max {
                nativeModePresentationRevision = revision + 1
            } else {
                nativeModePresentationRevision = nil
            }
        }
        didSet { nativeTOCModeDidPublish() }
    }
    @ObservationIgnored private(set) var nativeModePresentationRevision: UInt64? = 0

    // The exact original mode setter remains the sole publisher. These fixed
    // weak hooks cannot call UI, a renderer, admission, or an arbitrary observer.
    @ObservationIgnored private(set) weak var nativeTOCQueryParent: MaktabahNativeTOCQueryParentPublication?
    @ObservationIgnored private(set) var nativeTOCModeWriteDepth: UInt64? = 0
    @ObservationIgnored private weak var nativeTOCModeWriteOwner: MaktabahNativeTOCQueryParentPublication?

    func attachNativeTOCQueryParent(_ original: MaktabahNativeTOCQueryParentPublication) throws {
        guard nativeTOCModeWriteDepth == 0, nativeTOCQueryParent == nil else {
            nativeTOCQueryParent?.retire(); original.retire()
            throw UIRouteError(.staleState, "native_toc_mode_publication_busy")
        }
        nativeTOCQueryParent = original
    }
    func detachNativeTOCQueryParent(_ original: MaktabahNativeTOCQueryParentPublication) {
        guard nativeTOCQueryParent === original else { return }
        nativeTOCQueryParent = nil
    }
    private func nativeTOCModeWillPublish(_ value: AppMode) {
        guard let depth = nativeTOCModeWriteDepth, depth < .max else {
            nativeTOCModeWriteDepth = nil; nativeTOCQueryParent?.retire(); return
        }
        if depth == 0 { nativeTOCModeWriteOwner = nativeTOCQueryParent }
        nativeTOCModeWriteDepth = depth + 1
        if depth != 0 {
            nativeTOCModeWriteOwner?.retire(); nativeTOCQueryParent?.retire()
        }
        nativeTOCModeWriteOwner?.originalModeWillChange(manager: self, to: value)
    }
    private func nativeTOCModeDidPublish() {
        guard let depth = nativeTOCModeWriteDepth, depth > 0 else {
            nativeTOCModeWriteDepth = nil; nativeTOCModeWriteOwner?.retire(); return
        }
        if depth == 1 {
            nativeTOCModeWriteOwner?.originalModeDidChange(manager: self, actual: currentMode)
        }
        nativeTOCModeWriteDepth = depth - 1
        if depth == 1 { nativeTOCModeWriteOwner = nil }
    }
    var selectedBook: BooksData? {
        willSet {
            activeReaderTabPresentation?.bookWillChange(to: newValue)
            StudyWorkspaceNavigationAdapter.nativeGroupBookWillChange(self, to: newValue)
            // Original presentation ownership metadata. Every setter, including
            // an equal-value write, advances; exhaustion can never recycle it.
            if let revision = selectedBookPresentationRevision, revision < .max {
                selectedBookPresentationRevision = revision + 1
            } else {
                selectedBookPresentationRevision = nil
            }
        }
        didSet {
            selectedBookPresentationMode = selectedBook.map { _ in currentMode }
            StudyWorkspaceNavigationAdapter.nativeGroupBookDidChange(self)
            activeReaderTabPresentation?.bookDidChange()
        }
    }
    @ObservationIgnored private weak var activeReaderTabPresentation: ActiveReaderTabPresentation?
    private(set) var selectedBookPresentationRevision: UInt64? = 0
    private(set) var selectedBookPresentationMode: AppMode?
    @ObservationIgnored let nativeBookInfoSetterPublication = MaktabahNativeBookInfoSetterPublication()
    var selectedBookForInfo: BooksData? {
        willSet { nativeBookInfoSetterPublication.originalWillSet(newValue) }
        didSet { nativeBookInfoSetterPublication.originalDidSet(selectedBookForInfo) }
    }
    var selectedContentId: Int?
    var searchText: String = ""
    var showViewOptions: Bool = false
    var activeIntegrationStates: [BundleArchiveDownloadProgressState] = []
    var alertMessage: AlertMessage?

    var libraryViewModel = LibraryViewModel()
    var searchViewModel = SearchViewModel()
    var unifiedSearchSession = UnifiedSearchSessionController()
    var authorViewModel = NarratorViewModel()
    var annotationViewModel = AnnotationViewModel()

    @ObservationIgnored let readerSelectionReadPublication = NativeComponentSourcePublication()
    var openTabs: [ReaderTab] = [] {
        willSet {
            readerSelectionReadPublication.invalidateRetainedSources()
            StudyWorkspaceNavigationAdapter.nativeMappingTabsWillChange(self, to: newValue)
        }
        didSet { StudyWorkspaceNavigationAdapter.nativeMappingDidChange(self) }
    }
    var activeTabId: UUID? {
        willSet {
            readerSelectionReadPublication.invalidateRetainedSources()
            StudyWorkspaceNavigationAdapter.nativeMappingSelectionWillChange(self, to: newValue)
        }
        didSet { StudyWorkspaceNavigationAdapter.nativeMappingDidChange(self) }
    }
    var showingTabsList: Bool = false {
        willSet { StudyWorkspaceNavigationAdapter.nativeGroupOverviewWillChange(self, to: newValue) }
        didSet { StudyWorkspaceNavigationAdapter.nativeGroupOverviewDidChange(self) }
    }
    var readerOpenRequestToken: Int = 0
    /// The tab whose stack shows the reader. The reader itself always belongs
    /// to `.viewer`, as every route and menu command expects; only the stack
    /// that draws it, and the screen it returns to, can be the search tab.
    var readerHost: AppMode = .viewer
    /// The screen in front when a book was asked for. Opening moves to `.viewer` at once.
    @ObservationIgnored private(set) var readerOpenedOver: AppMode = .viewer
    /// The result row the book was opened from, for the system zoom.
    var readerSourceRow: String?
    /// The reader tab that row opened. Another tab has no row to close onto.
    @ObservationIgnored private(set) var readerSourceTabID: UUID?
    @ObservationIgnored var isReaderOnScreen = false
    var closesOntoSearchRow: Bool { readerSourceTabID != nil && readerSourceTabID == activeTabId }

    var activeTab: ReaderTab? {
        openTabs.first(where: { $0.id == activeTabId }) ?? openTabs.first
    }

    var activeReaderViewModel: ReaderViewModel? {
        activeTab?.viewModel
    }

    private var observerTokens: [NotificationToken] = []
    private var lifecycleSubscription: LifecycleSubscription?
    private var lastKnownBackendID: BackendID = BackendCoordinator.shared.activeBackendID
    private var isSwitchingBackend: Bool = false
    @ObservationIgnored var temporaryLibrarySession = false
    private var stagedTransition: PreparedBackendTransition?

    init() {
        unifiedSearchSession.searchViewModel = searchViewModel
        setupObservers()
        BackendCoordinator.shared.addSwitchParticipant(self)
        StudyWorkspaceNavigationAdapter.nativeMappingOwnerInitialized(self)
    }

    isolated deinit {
        StudyWorkspaceNavigationAdapter.nativeMappingOwnerWillDeinitialize(self)
        NotificationCenter.default.removeObserver(self)
    }

    private func setupObservers() {
        lifecycleSubscription = BookLifecycleBus.shared.subscribe(phase: .presentation) { [weak self] event in
            self?.handleBookLifecycleEvent(event)
        }

        observerTokens.append(
            NotificationToken(
                token: NotificationCenter.default.addObserver(
                    forName: .otzariaManagedLibraryDidUpdate, object: nil, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        OtzariaLibraryUpdateNavigation.reload(self)
                    }
                }
            )
        )

        // Note: Library backend switching is orchestrated fail-closed via BackendSwitchParticipant

        observerTokens.append(
            NotificationToken(
                token: NotificationCenter.default.addObserver(
                    forName: UIApplication.didEnterBackgroundNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.persistCurrentSession(immediate: true)
                    }
                }
            )
        )
    }

    private func handleDeletedBooks(_ bookIds: Set<Int>, removedFromCatalog: Set<Int>) {
        let ldm = LibraryCatalogStore.shared
        let tabsToClose = openTabs.filter { tab in
            guard bookIds.contains(tab.book.id) else { return false }
            return removedFromCatalog.contains(tab.book.id)
                || (AppConfig.isUsingBundleMode && !IntegrationCache.shared.isBookIntegrated(tab.book))
                || ldm.booksById[tab.book.id] == nil
        }
        for tab in tabsToClose {
            closeTab(id: tab.id)
        }
        if let infoBook = selectedBookForInfo, bookIds.contains(infoBook.id) {
            let infoBookGone = removedFromCatalog.contains(infoBook.id)
                || (AppConfig.isUsingBundleMode && !IntegrationCache.shared.isBookIntegrated(infoBook))
                || ldm.booksById[infoBook.id] == nil
            if infoBookGone {
                selectedBookForInfo = nil
            }
        }
    }

    private func handleBookLifecycleEvent(_ event: BookLifecycleEvent) {
        switch event {
        case .deleted, .updated, .integrated:
            // Managed Otzaria content does not use legacy archive integration.
            if OtzariaNavigationAdapter.shouldIgnoreBookIntegrationChange() { return }
        default:
            break
        }

        switch event {
        case let .deleted(bookIds, _, removedFromCatalog):
            handleDeletedBooks(bookIds, removedFromCatalog: removedFromCatalog)

        case let .updated(bookIds, _, _), let .integrated(bookIds, _, _):
            let ldm = LibraryCatalogStore.shared
            for i in 0 ..< openTabs.count where bookIds.contains(openTabs[i].book.id) {
                if let freshBook = ldm.booksById[openTabs[i].book.id] {
                    let oldTab = openTabs[i]
                    openTabs[i] = ReaderTab(
                        id: oldTab.id,
                        book: freshBook,
                        initialContentId: oldTab.initialContentId,
                        viewModel: oldTab.viewModel
                    )
                    if selectedBook?.id == freshBook.id {
                        selectedBook = freshBook
                    }
                    if selectedBookForInfo?.id == freshBook.id {
                        selectedBookForInfo = freshBook
                    }
                }
            }

        case let .idChanged(oldId, newId, _, _):
            handleBookIdMigrated(oldId: oldId, newId: newId)

        case .libraryFolderChanged, .bundledDataCleaned:
            clearAllTabs(persistActiveState: false)
        }
    }

    private func handleBookIdMigrated(oldId: Int, newId: Int) {
        let ldm = LibraryCatalogStore.shared
        guard let newBookData = ldm.booksById[newId] else { return }

        for i in 0 ..< openTabs.count where openTabs[i].book.id == oldId {
            let oldTab = openTabs[i]
            openTabs[i] = ReaderTab(
                id: oldTab.id,
                book: newBookData,
                initialContentId: oldTab.initialContentId,
                viewModel: oldTab.viewModel
            )
        }

        if selectedBook?.id == oldId {
            let presentationMode = selectedBookPresentationMode
            selectedBook = newBookData
            selectedBookPresentationMode = presentationMode
        }
        if selectedBookForInfo?.id == oldId {
            selectedBookForInfo = newBookData
        }
    }

    func switchToMode(_ mode: AppMode) {
        currentMode = mode
    }

    /// Words selected in a book, looked up as written in every book. The same
    /// hand-off as the search inside a book uses for its "everywhere" button.
    func searchEverywhere(_ phrase: String) {
        unifiedSearchSession.adopt(query: phrase, mode: .phrase, distance: 0)
        switchToMode(.search)
    }

    func openBook(_ book: BooksData, options: OpenBookOptions = .init()) {
        // A book opened from inside the reader stays where the reader is.
        if !isReaderOnScreen {
            readerHost = options.presentingMode
            readerOpenedOver = currentMode
            if options.presentingMode != .search { readerSourceRow = nil }
        }
        readerOpenRequestToken &+= 1
        // A library book opens in the same update as the tap: the layout sees
        // the request and the new tab together. Through a Task the reader
        // waited for a free main actor, seconds while the app was still busy
        // starting, and the tap looked lost.
        if book.backendLocator != nil {
            presentReader(book, options: options)
            return
        }
        Task {
            await openBookAsync(book, options: options)
        }
    }

    func openBook(
        _ book: BooksData,
        initialContentId: Int? = nil,
        searchText: String? = nil,
        searchMode: SearchMode? = nil,
        nearDistance: Int = 10,
        targetAnnotation: Annotation? = nil,
        recordHistory: Bool = true,
        highlightTerms: [String]? = nil,
        searchPassage: String? = nil,
        textVersionIntent: LibraryTextVersionIntent = .preserve,
        presentingMode: AppMode = .viewer
    ) {
        let options = OpenBookOptions(
            contentId: initialContentId,
            searchEvent: (searchText != nil && !searchText!.isEmpty)
                ? ReaderHighlightEvent(
                    query: searchText!,
                    contentId: initialContentId,
                    mode: searchMode,
                    nearDistance: nearDistance
                )
                : nil,
            annotationEvent: nil,
            recordHistory: recordHistory,
            searchText: searchText,
            searchMode: searchMode,
            nearDistance: nearDistance,
            targetAnnotation: targetAnnotation,
            highlightTerms: highlightTerms,
            searchPassage: searchPassage,
            textVersionIntent: textVersionIntent,
            presentingMode: presentingMode
        )
        openBook(book, options: options)
    }

    func closeTab(id: UUID) {
        if let index = openTabs.firstIndex(where: { $0.id == id }) {
            let tab = openTabs[index]
            if activeTabId == id {
                tab.viewModel.saveCurrentState()
            }

            openTabs.remove(at: index)
            if activeTabId == id {
                activeTabId = openTabs.last?.id
                if let nextTabId = activeTabId, let nextTab = openTabs.first(where: { $0.id == nextTabId }) {
                    nextTab.viewModel.annotationEvent = nil
                    nextTab.viewModel.searchEvent = nil
                    nextTab.viewModel.needsScrollRestore = true
                    if selectedBook != nil {
                        selectedBook = nextTab.book
                    }
                    selectedContentId = nextTab.viewModel.currentContentId
                } else {
                    selectedBook = nil
                    selectedContentId = nil
                }
            } else if selectedBook?.id == tab.book.id {
                selectedBook = nil
            }

            if openTabs.isEmpty {
                showingTabsList = false
            }
            persistCurrentSession(immediate: true)
        }
    }

    func clearAllTabs(persistActiveState: Bool = true) {
        for tab in openTabs {
            if persistActiveState, activeTabId == tab.id {
                tab.viewModel.saveCurrentState()
            }
            tab.viewModel.closeReaderInspector()
            tab.viewModel.clearSearchHighlight()
        }
        openTabs.removeAll()
        activeTabId = nil
        selectedBook = nil
        selectedBookForInfo = nil
        selectedContentId = nil
        activeIntegrationStates.removeAll()
        showingTabsList = false
        persistCurrentSession(immediate: true)
    }

    func selectTab(id: UUID) {
        guard activeTabId != id else { return }
        if let activeId = activeTabId, let currentTab = openTabs.first(where: { $0.id == activeId }) {
            currentTab.viewModel.saveCurrentState()
            if activeId != id { currentTab.viewModel.closeReaderInspector() }
        }
        activeTabId = id
        if let nextTab = openTabs.first(where: { $0.id == id }) {
            presentOriginalSelectedTab(nextTab) { _ in }
        }
        persistCurrentSession(immediate: false)
    }

    /// The ORIGINAL tab-selection presentation, shared without changing the
    /// ordinary selectTab early return, assignments, order or persistence.
    /// Only the retained native caller supplies a read-only boundary check.
    private func presentOriginalSelectedTab(
        _ nextTab: ReaderTab,
        before: (ActiveReaderTabPresentation.Step) throws -> Void
    ) rethrows {
        try before(.annotation)
        nextTab.viewModel.annotationEvent = nil
        try before(.search)
        nextTab.viewModel.searchEvent = nil
        try before(.restore)
        nextTab.viewModel.needsScrollRestore = true
        try before(.book)
        selectedBook = nextTab.book
        try before(.content)
        selectedContentId = nextTab.viewModel.currentContentId
    }

    /// Source metadata only. Core still owns the sole effect grant; the exact
    /// native binding retains this object before any foreground/parent await.
    func retainActiveReaderTabPresentation(requestID: UUID, tab: ReaderTab) throws -> ActiveReaderTabPresentation {
        guard activeReaderTabPresentation == nil else { throw StudyWorkspaceError.invalidMembership }
        let value = try ActiveReaderTabPresentation(requestID: requestID, manager: self, tab: tab)
        activeReaderTabPresentation = value
        do { try value.validate(); return value }
        catch { value.release(); throw error }
    }

    /// One already-active ORIGINAL phone tab. No book-ID lookup, hydration,
    /// tab replacement, mode setter, async task or presentation fallback.
    @MainActor final class ActiveReaderTabPresentation {
        fileprivate enum Step: Int { case annotation, search, restore, book, content }
        private enum Phase: Equatable { case retained, applying, completed, invalid, released }
        private enum BookPhase: Equatable { case waiting, publishing, published }
        let requestID: UUID
        private weak var manager: iOSNavigationManager?
        private let tab: ReaderTab
        private let bookRevision: UInt64
        private var phase: Phase = .retained
        private var bookPhase: BookPhase = .waiting
        private var nextStep = 0

        var hasPublishedBook: Bool { bookPhase == .published }

        fileprivate init(requestID: UUID, manager: iOSNavigationManager, tab: ReaderTab) throws {
            guard !MaktabahApp.isIpad, manager.activeTabId == tab.id,
                  manager.selectedBook == nil, manager.selectedBookPresentationMode == nil,
                  let revision = manager.selectedBookPresentationRevision, revision < .max else {
                throw StudyWorkspaceError.invalidMembership
            }
            self.requestID = requestID; self.manager = manager; self.tab = tab; bookRevision = revision
        }

        private func originalOwner() throws -> iOSNavigationManager {
            guard phase != .invalid, phase != .released, let manager,
                  manager.activeReaderTabPresentation === self, !MaktabahApp.isIpad,
                  manager.activeTabId == tab.id else { throw StudyWorkspaceError.invalidMembership }
            let matches = manager.openTabs.filter { $0.id == tab.id }
            guard matches.count == 1, let actual = matches.first,
                  actual.book === tab.book, actual.viewModel === tab.viewModel else {
                throw StudyWorkspaceError.invalidMembership
            }
            return manager
        }

        func validate() throws {
            let manager = try originalOwner()
            guard bookPhase != .publishing,
                  phase == .retained || manager.currentMode == .viewer,
                  manager.selectedBook === (hasPublishedBook ? tab.book : nil),
                  manager.selectedBookPresentationMode == (hasPublishedBook ? .viewer : nil),
                  manager.selectedBookPresentationRevision == bookRevision + (hasPublishedBook ? 1 : 0) else {
                throw StudyWorkspaceError.invalidMembership
            }
        }

        fileprivate func bookWillChange(to value: BooksData?) {
            do {
                try validate()
                guard phase == .applying, nextStep == Step.book.rawValue + 1,
                      bookPhase == .waiting, value === tab.book else { throw StudyWorkspaceError.invalidMembership }
                // Consume BEFORE the original Group/Observation callbacks.
                // A second/equal/nested setter invalidates; ordinary UI still
                // performs its own setter and is never blocked by this proof.
                bookPhase = .publishing
            } catch { phase = .invalid }
        }

        fileprivate func bookDidChange() {
            do {
                let manager = try originalOwner()
                guard phase == .applying, bookPhase == .publishing,
                      nextStep == Step.book.rawValue + 1, manager.currentMode == .viewer,
                      manager.selectedBook === tab.book, manager.selectedBookPresentationMode == .viewer,
                      manager.selectedBookPresentationRevision == bookRevision + 1 else {
                    throw StudyWorkspaceError.invalidMembership
                }
                bookPhase = .published
            } catch { phase = .invalid }
        }

        /// Called only inside the SAME Core-authorized original selection.
        /// The supplied check cannot grant an effect; it rechecks the retained
        /// binding before each original assignment and around persistence.
        func apply(validateSource: () throws -> Void) throws {
            do {
                try validate()
                guard phase == .retained else { throw StudyWorkspaceError.invalidMembership }
                let manager = try originalOwner()
                guard manager.currentMode == .viewer else { throw StudyWorkspaceError.invalidMembership }
                phase = .applying
                try manager.presentOriginalSelectedTab(tab) { [self] step in
                    guard phase == .applying, nextStep == step.rawValue else { throw StudyWorkspaceError.invalidMembership }
                    nextStep += 1
                    try validate(); try validateSource(); try validate()
                    guard phase == .applying, nextStep == step.rawValue + 1 else { throw StudyWorkspaceError.invalidMembership }
                }
                guard hasPublishedBook, nextStep == Step.content.rawValue + 1 else { throw StudyWorkspaceError.invalidMembership }
                try validate(); try validateSource(); try validate()
                manager.persistCurrentSession(immediate: false)
                try validate(); try validateSource(); try validate()
                guard phase == .applying else { throw StudyWorkspaceError.invalidMembership }
                phase = .completed
            } catch { phase = .invalid; throw error }
        }

        func release() {
            phase = .released
            if manager?.activeReaderTabPresentation === self { manager?.activeReaderTabPresentation = nil }
        }
    }

    func confirmPendingBookIntegration(state: BundleArchiveDownloadProgressState) {
        if OtzariaNavigationAdapter.confirmPendingBookIntegrationIfEnabled(
            state: state,
            presentReader: { [weak self] book, initialContentId in
                self?.presentReader(book, initialContentId: initialContentId)
            },
            removeState: { [weak self] stateId in
                self?.activeIntegrationStates.removeAll { $0.id == stateId }
            }
        ) {
            return
        }
        guard let pendingData = state.pendingData else { return }

        switch pendingData {
        case .bulk:
            handleBulkIntegration(state: state)
        case let .single(book, initialContentId):
            handleSingleIntegration(state: state, book: book, initialContentId: initialContentId)
        }
    }

    private func handleBulkIntegration(state: BundleArchiveDownloadProgressState) {
        state.mode = .downloading
        libraryViewModel.startBulkDownload(progressState: state) { [weak self] message in
            self?.activeIntegrationStates.removeAll { $0.id == state.id }
            self?.libraryViewModel.exitSelectionMode()

            if let message {
                self?.alertMessage = AlertMessage(
                    title: String(localized: .Library.downloadBook),
                    message: message
                )
            }
        }
    }

    private func handleSingleIntegration(
        state: BundleArchiveDownloadProgressState,
        book: BooksData,
        initialContentId: Int?
    ) {
        state.mode = .downloading
        state.message = String(localized: .Library.downloadingBookFromServer)
        state.detail = ""
        state.progress = 0

        if let provider = BackendCoordinator.shared.offlineWorkProvider(),
           let locator = book.backendLocator,
           locator.backend == BackendCoordinator.shared.activeBackendID {
            Task {
                do {
                    try await provider.install(workKeys: [locator.workKey]) { update in
                        Task { @MainActor in
                            state.message = update.phase.rawValue.capitalized
                            state.detail = update.totalBytes > 0
                                ? ByteCountFormatter.string(fromByteCount: update.completedBytes, countStyle: .file)
                                : ""
                            state.progress = update.totalBytes > 0
                                ? Double(update.completedBytes) / Double(update.totalBytes) : 0
                        }
                    }
                    await LibraryOfflineAvailabilityController.shared.refresh()
                    await MainActor.run {
                        self.libraryViewModel.updateDisplayedCategories()
                        self.presentReader(book, options: OpenBookOptions(contentId: initialContentId))
                        self.activeIntegrationStates.removeAll { $0.id == state.id }
                    }
                } catch is CancellationError {
                    await MainActor.run { self.activeIntegrationStates.removeAll { $0.id == state.id } }
                } catch {
                    await MainActor.run {
                        self.activeIntegrationStates.removeAll { $0.id == state.id }
                        self.alertMessage = AlertMessage(
                            title: String(localized: .Library.downloadFailed),
                            message: error.localizedDescription
                        )
                    }
                }
            }
            return
        }

        Task { [weak self] in
            do {
                try await BookMutationEngine.shared.ensureBookIntegrated(
                    book,
                    callbacks: .init(
                        onDownloadProgress: { written, total in
                            let writtenStr = written.formattedByteCount
                            let totalStr = total > 0 ? total.formattedByteCount : ""
                            let progress = total > 0 ? min(1.0, Double(written) / Double(total)) : 0
                            Task { @MainActor in
                                guard state.mode == .downloading else { return }
                                state.detail = total > 0 ? "\(writtenStr) / \(totalStr)" : writtenStr
                                withAnimation(.linear(duration: 0.15)) {
                                    state.progress = progress
                                }
                            }
                        },
                        onIntegrating: { [weak self] in
                            await self?.completeDownloadBeforeIntegrating(for: state)
                        },
                        onProgress: { [weak self] phase in
                            await self?.updateProgressPhase(for: state, phase: phase)
                        }
                    )
                )

                withAnimation(.easeInOut(duration: 0.15)) {
                    state.progress = 1.0
                }
                await Task.yield()

                if !MaktabahApp.isIpad, self?.selectedBook != nil {
                    // Do not automatically push a new book if there is already an active reader on iPhone
                } else {
                    self?.presentReader(book, options: OpenBookOptions(contentId: initialContentId))
                }
                self?.activeIntegrationStates.removeAll { $0.id == state.id }
            } catch is CancellationError {
                await MainActor.run { [weak self] in
                    self?.activeIntegrationStates.removeAll { $0.id == state.id }
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.activeIntegrationStates.removeAll { $0.id == state.id }
                    self?.alertMessage = AlertMessage(
                        title: String(localized: .Library.downloadFailed),
                        message: error.localizedDescription
                    )
                }
            }
        }
    }

    func cancelPendingBookIntegration(state: BundleArchiveDownloadProgressState) {
        if case .bulk = state.pendingData {
            libraryViewModel.exitSelectionMode()
        }
        activeIntegrationStates.removeAll { $0.id == state.id }
        if BackendCoordinator.shared.offlineWorkProvider() != nil {
            Task { await BackendCoordinator.shared.offlineWorkProvider()?.cancelWorkInstall() }
        }
    }

    private func openBookAsync(_ book: BooksData, options: OpenBookOptions) async {
        if book.backendLocator != nil {
            presentReader(book, options: options)
            return
        }
        if OtzariaNavigationAdapter.openBookIfEnabled(
            book,
            initialContentId: options.contentId,
            searchText: options.searchText,
            targetAnnotation: options.targetAnnotation,
            presentReader: { [weak self] book, initialContentId, searchText, targetAnnotation in
                var modOptions = options
                modOptions.contentId = initialContentId
                modOptions.searchText = searchText
                modOptions.targetAnnotation = targetAnnotation
                self?.presentReader(book, options: modOptions)
            }
        ) {
            return
        }
        if AppConfig.isUsingBundleMode,
           !IntegrationCache.shared.isBookIntegrated(book)
        {
            showBookIntegrationConfirmation(for: book, initialContentId: options.contentId)
            return
        }

        presentReader(book, options: options)

        await Task.yield()

        if options.recordHistory {
            HistoryViewModel.shared.addBookToHistory(book.id)
        }
    }

    func showBookIntegrationConfirmation(
        for book: BooksData,
        initialContentId: Int?
    ) {
        if OtzariaNavigationAdapter.presentReaderForIntegrationIfEnabled(
            book,
            initialContentId: initialContentId,
            presentReader: { [weak self] book, initialContentId in
                self?.presentReader(book, initialContentId: initialContentId)
            }
        ) {
            return
        }
        // Prevent duplicate confirmation for the same book
        if activeIntegrationStates.contains(where: {
            if case let .single(b, _) = $0.pendingData { return b.id == book.id }
            return false
        }) {
            return
        }

        let state = BundleArchiveDownloadProgressState.makeConfirmation(for: book)
        state.pendingData = .single(book: book, contentId: initialContentId)
        activeIntegrationStates.append(state)
    }

    func showBulkDownloadConfirmation(books: [BooksData]) {
        if let message = OtzariaNavigationAdapter.bulkDownloadMessageIfEnabled() {
            alertMessage = message
            return
        }
        // Prevent multiple bulk confirmations
        if activeIntegrationStates.contains(where: {
            if case .bulk = $0.pendingData { return true }
            return false
        }) {
            return
        }

        let totalSize = books.reduce(0 as Int64) { $0 + ($1.compressedDownloadSize ?? 0) }
        var sizeString = ""
        if totalSize > 0 {
            sizeString = totalSize.formattedByteCount
        }

        let message = String(localized: .Library.bulkBookDownloadAlert(books.count))

        let state = BundleArchiveDownloadProgressState(
            title: String(localized: .Library.downloadBook),
            message: message,
            mode: .confirmation,
            totalSizeString: sizeString
        )
        state.pendingData = .bulk(books: books)
        activeIntegrationStates.append(state)
    }

    private func showIntegratingState(for state: BundleArchiveDownloadProgressState) {
        state.transitionToIntegrating()
    }

    private func completeDownloadBeforeIntegrating(for state: BundleArchiveDownloadProgressState) async {
        withAnimation(.linear(duration: 0.15)) {
            state.progress = 1.0
        }
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(.easeInOut(duration: 0.25)) {
            showIntegratingState(for: state)
        }
    }

    private func updateProgressPhase(for state: BundleArchiveDownloadProgressState, phase: IntegratePhase) {
        withAnimation(.easeInOut(duration: 0.3)) {
            state.updateIntegrationPhase(phase)
        }
    }

    private func presentReader(
        _ book: BooksData,
        initialContentId: Int?,
        searchText: String? = nil,
        searchMode: SearchMode? = nil,
        nearDistance: Int = 10,
        targetAnnotation: Annotation? = nil,
        recordHistory: Bool = true,
        highlightTerms: [String]? = nil,
        textVersionIntent: LibraryTextVersionIntent = .preserve
    ) {
        let options = OpenBookOptions(
            contentId: initialContentId,
            searchEvent: nil,
            annotationEvent: nil,
            recordHistory: recordHistory,
            searchText: searchText,
            searchMode: searchMode,
            nearDistance: nearDistance,
            targetAnnotation: targetAnnotation,
            highlightTerms: highlightTerms,
            textVersionIntent: textVersionIntent
        )
        presentReader(book, options: options)
    }

    private func presentReader(_ book: BooksData, options: OpenBookOptions) {
        switchToMode(.viewer)
        clearPendingBookIntegration()

        if let activeId = activeTabId, let currentTab = openTabs.first(where: { $0.id == activeId }) {
            currentTab.viewModel.saveCurrentState()
            if currentTab.book.id != book.id { currentTab.viewModel.closeReaderInspector() }
        }

        if let existingTabIndex = openTabs.firstIndex(where: { $0.book.id == book.id }) {
            activeTabId = openTabs[existingTabIndex].id
            // Update initialContentId if provided, so the reader can jump to it
            let updatedTab = openTabs[existingTabIndex]
            let editionChanged = updatedTab.viewModel.applyTextVersion(options.textVersionIntent)
            updatedTab.viewModel.recordHistory = updatedTab.viewModel.recordHistory || options.recordHistory
            updatedTab.viewModel.needsScrollRestore = true
            // Also when there is none: only a search result has a place of its own to land on.
            updatedTab.viewModel.searchPassage = options.searchPassage
            if let terms = options.highlightTerms {
                updatedTab.viewModel.highlightTerms = terms
            }
            if let search = options.searchText {
                updatedTab.viewModel.searchText = search
            }
            if let mode = options.searchMode {
                updatedTab.viewModel.searchMode = mode
            }
            updatedTab.viewModel.nearDistance = options.nearDistance
            // Also when there is none: an earlier target would pull a new
            // search result back to the old note.
            updatedTab.viewModel.targetAnnotation = options.targetAnnotation
            if let contentId = options.contentId {
                // While another place loads, the number is still that of the page before it.
                let isSameContent = updatedTab.viewModel.currentContentId == contentId && updatedTab.viewModel.state != .loading
                if let event = options.searchEvent {
                    updatedTab.viewModel.searchEvent = event
                }
                updatedTab.viewModel.annotationEvent = options.annotationEvent

                if !isSameContent || editionChanged {
                    if isSameContent, let destination = updatedTab.viewModel.currentDestination {
                        updatedTab.viewModel.loadBackendContent(destination)
                    } else {
                        updatedTab.viewModel.fetchContentById(contentId)
                        // Inside the reader the page stays until the next one is there.
                        if !isReaderOnScreen { updatedTab.viewModel.hidePlaceLeftBehind() }
                    }
                }

                openTabs[existingTabIndex] = updatedTab
            } else {
                if editionChanged {
                    if let destination = updatedTab.viewModel.currentDestination {
                        updatedTab.viewModel.loadBackendContent(destination)
                    } else {
                        updatedTab.viewModel.loadInitialContent()
                    }
                }
                updatedTab.viewModel.searchEvent = options.searchEvent
                updatedTab.viewModel.annotationEvent = options.annotationEvent
                openTabs[existingTabIndex] = updatedTab
            }
        } else {
            let viewModel = ReaderViewModel(book: book)
            viewModel.applyTextVersion(options.textVersionIntent)
            viewModel.recordHistory = options.recordHistory
            viewModel.searchEvent = options.searchEvent
            viewModel.annotationEvent = options.annotationEvent
            viewModel.searchText = options.searchText ?? ""
            viewModel.searchMode = options.searchMode
            viewModel.nearDistance = options.nearDistance
            viewModel.targetAnnotation = options.targetAnnotation
            viewModel.highlightTerms = options.highlightTerms
            viewModel.searchPassage = options.searchPassage
            viewModel.loadInitialContent(initialContentId: options.contentId)
            let newTab = ReaderTab(id: UUID(), book: book, initialContentId: options.contentId, viewModel: viewModel)
            openTabs.append(newTab)
            activeTabId = newTab.id
        }

        if options.presentingMode == .search { readerSourceTabID = activeTabId }
        selectedContentId = options.contentId
        selectedBook = book
        persistCurrentSession(immediate: false)
    }

    private func clearPendingBookIntegration() {
        activeIntegrationStates.removeAll { $0.mode == .confirmation }
    }

    // MARK: - Durable Session Persistence (F01)

    private var isRestoringSession = false

    /// True from launch until the saved book is back. The screen is drawn as if the book were already there.
    private(set) var isReaderRestorePending = false

    /// The screen the saved session will bring back, known before the first draw. Launched on the last tab
    /// instead, the app changed tabs in sight, and the tab bar lay over the restored book for a moment.
    func prepareReaderRestore() -> AppMode? {
        guard openTabs.isEmpty, let session = savedSessionToRestore(), !session.tabs.isEmpty else { return nil }
        let mode = temporaryLibrarySession ? .viewer : session.selectedTabMode
        isReaderRestorePending = mode == .viewer
        return mode
    }

    func restoreSessionIfNeeded() {
        // Also when nothing comes back: the tab bar waits for this.
        defer { if isReaderRestorePending { isReaderRestorePending = false } }
        guard openTabs.isEmpty, !isRestoringSession else { return }
        isRestoringSession = true
        defer { isRestoringSession = false }

        if let session = savedSessionToRestore() { restoreSessionFromData(session) }
    }

    private func savedSessionToRestore() -> iOSReaderSession? {
        guard let session = iOSReaderSessionManager.shared.loadSession(allowMigration: !temporaryLibrarySession),
              !session.tabs.isEmpty else {
            return nil
        }
        let activeBackend = BackendCoordinator.shared.activeBackendID
        let (sanitized, foreignTabs, _) = BackendSessionIntegrityRepair.shared.repairSessionSnapshot(
            session: session,
            targetBackend: activeBackend
        )
        if temporaryLibrarySession {
            // Restore only local reader tabs. Never migrate, repair on disk or reopen a notes destination.
            guard Set(sanitized.tabs.map(\.id)).count == sanitized.tabs.count else { return nil }
            return sanitized
        }
        if !foreignTabs.isEmpty {
            Logger.app.warning("savedSessionToRestore detected \(foreignTabs.count) foreign tabs for active backend \(activeBackend.rawValue)")
            if sanitized.tabs.isEmpty {
                if let backendData = BackendNavigationAdapter.shared.retrieveBackendSessionSnapshot(backend: activeBackend),
                   let backendSession = try? JSONDecoder().decode(iOSReaderSession.self, from: backendData),
                   !backendSession.tabs.isEmpty {
                    return backendSession
                }
                return nil
            }
        }
        return sanitized
    }

    // MARK: - BackendSwitchParticipant (Two-Phase Fail-Closed Boundary)

    func prepareTransition(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) throws -> PreparedBackendTransition? {
        let resolver = DefaultTargetBackendBookResolver.shared
        var incomingSession: iOSReaderSession?
        let transition = try BackendNavigationAdapter.shared.prepareTransition(
            outgoingBackend: currentBackend,
            outgoingSession: { [weak self] in
                guard let self, !self.openTabs.isEmpty else { return nil }
                if let active = self.activeTab {
                    active.viewModel.saveCurrentState()
                }
                let tabSessions = self.createTabSessions(from: self.openTabs)
                let session = iOSReaderSession(
                    schemaVersion: iOSReaderSession.currentSchemaVersion,
                    savedAt: Date(),
                    activeTabId: self.activeTabId,
                    selectedTabModeRaw: self.currentMode.rawValue,
                    tabs: tabSessions,
                    backend: currentBackend.rawValue
                )
                return try JSONEncoder().encode(session)
            },
            incomingBackend: targetBackend,
            incomingValidator: { [weak self] data in
                let session = try JSONDecoder().decode(iOSReaderSession.self, from: data)
                let repairResult = BackendSessionIntegrityRepair.shared.repairSessionSnapshot(
                    session: session,
                    targetBackend: targetBackend,
                    rawIncomingData: data
                )
                let sanitized = repairResult.sanitizedSession
                if !repairResult.foreignTabs.isEmpty {
                    Logger.app.warning("Repaired incoming snapshot for \(targetBackend.rawValue): quarantined \(repairResult.foreignTabs.count) foreign tabs")
                    if let sanitizedData = try? JSONEncoder().encode(sanitized) {
                        try? BackendNavigationAdapter.shared.saveBackendSessionSnapshot(backend: targetBackend, sessionData: sanitizedData)
                    }
                }
                var staged: [PreparedBackendTransition.StagedTabSession] = []
                for tabSession in sanitized.tabs {
                    if let locator = tabSession.locator {
                        guard locator.backend == targetBackend else {
                            throw BackendTransitionError.foreignBackendLocator(
                                locator: "\(locator.backend.rawValue):\(locator.workKey)",
                                expectedBackend: targetBackend
                            )
                        }
                    }
                    if let backendLocator = tabSession.backendLocator {
                        guard backendLocator.backend == targetBackend else {
                            throw BackendTransitionError.foreignBackendLocator(
                                locator: "\(backendLocator.backend.rawValue):\(backendLocator.workKey)",
                                expectedBackend: targetBackend
                            )
                        }
                    }

                    let resolvedBook = try resolver.resolveBook(
                        id: tabSession.bookId,
                        backendLocator: tabSession.backendLocator?.workKey,
                        title: tabSession.bookTitle,
                        in: targetBackend
                    )

                    staged.append(PreparedBackendTransition.StagedTabSession(
                        id: tabSession.id,
                        bookId: tabSession.bookId,
                        bookTitle: tabSession.bookTitle ?? "Book \(tabSession.bookId)",
                        backendLocator: tabSession.backendLocator?.workKey,
                        contentId: tabSession.contentId,
                        locator: tabSession.locator,
                        page: tabSession.page,
                        part: tabSession.part,
                        scrollPosition: tabSession.scrollPosition,
                        selectedRange: tabSession.selectedRange,
                        expandedNodeIDs: tabSession.expandedNodeIDs,
                        sidebarScrollPosition: tabSession.sidebarScrollPosition,
                        isSidebarCollapsed: tabSession.isSidebarCollapsed,
                        searchText: tabSession.searchText,
                        searchModeRaw: tabSession.searchModeRaw,
                        nearDistance: tabSession.nearDistance,
                        highlightTerms: tabSession.highlightTerms,
                        studyLayout: tabSession.studyLayout,
                        selectedTextVersion: tabSession.selectedTextVersion,
                        selectedTOCStructure: tabSession.selectedTOCStructure,
                        retainedBook: resolvedBook
                    ))
                }
                incomingSession = sanitized
                return staged
            },
            incomingSelection: {
                (activeTabId: incomingSession?.activeTabId,
                 modeRaw: incomingSession.map { String($0.selectedTabModeRaw) })
            },
            token: token
        )
        self.stagedTransition = transition
        return transition
    }

    func prepareTransitionAsync(from currentBackend: BackendID, to targetBackend: BackendID, token: UInt64) async throws -> PreparedBackendTransition? {
        if targetBackend == .sefaria {
            do {
                _ = try await MaktabahBackendAdapter.loadLibraryIfNeeded()
            } catch {
                Logger.app.error("Failed to preload Sefaria library: \(error.localizedDescription)")
            }
        } else if targetBackend == .sefariaEmbedded {
            do {
                _ = try await MaktabahBackendAdapter.loadLibraryIfNeeded()
            } catch {
                Logger.app.error("Failed to preload Sefaria Embedded library: \(error.localizedDescription)")
            }
        }
        return try prepareTransition(from: currentBackend, to: targetBackend, token: token)
    }

    func publishTransition(to targetBackend: BackendID, transition: PreparedBackendTransition?) {
        let activeTransition = transition ?? self.stagedTransition
        let restoredMode = activeTransition?.targetModeRaw.map { raw in
            Int(raw).flatMap(AppMode.init(rawValue:)) ?? .viewer
        }

        if let activeTransition, !activeTransition.isCleanDestination, !activeTransition.stagedTabs.isEmpty {
            // Priority B1 & B2: Atomically prepare all tabs from pre-resolved retained books
            // NO second throwing book resolver call and NO `continue` dropping failed tabs.
            var restoredTabs: [ReaderTab] = []
            var allSucceeded = true
            // Use the exact snapshot retained by prepare, never a later global file.
            let incomingSession = activeTransition.incomingSnapshotData.flatMap {
                try? JSONDecoder().decode(iOSReaderSession.self, from: $0)
            }

            for staged in activeTransition.stagedTabs {
                guard let book = staged.retainedBook as? BooksData else {
                    allSucceeded = false
                    break
                }

                let viewModel = ReaderViewModel(book: book)
                viewModel.applyTextVersion(.init(selection: staged.selectedTextVersion))
                viewModel.restoreTOCStructureSelection(staged.selectedTOCStructure)
                viewModel.recordHistory = false
                viewModel.recordsHistoryOnceRestored = true
                viewModel.needsScrollRestore = true
                if let pos = staged.scrollPosition { viewModel.readerState.scrollPosition = pos }
                if let range = staged.selectedRange { viewModel.readerState.selectedRange = range }
                if let exp = staged.expandedNodeIDs { viewModel.readerState.expandedNodeIDs = exp }
                if let col = staged.isSidebarCollapsed { viewModel.readerState.isSidebarCollapsed = col }
                if let sidePos = staged.sidebarScrollPosition { viewModel.readerState.sidebarScrollPosition = sidePos }
                if let search = staged.searchText { viewModel.searchText = search }
                if let raw = staged.searchModeRaw, let mode = SearchMode(rawValue: raw) { viewModel.searchMode = mode }
                if let near = staged.nearDistance { viewModel.nearDistance = near }
                if let terms = staged.highlightTerms { viewModel.highlightTerms = terms }
                viewModel.readerState.studyLayout = staged.studyLayout?.normalized(for: book.backendLocator ?? staged.locator)

                let savedTabs = incomingSession?.tabs.filter { $0.id == staged.id } ?? []
                let sourceAnchor = savedTabs.count == 1 ? savedTabs.first?.otzariaSourceAnchor : nil
                viewModel.readerState.currentLocator = staged.locator
                viewModel.readerState.currentID = staged.contentId
                viewModel.readerState.currentPage = staged.page
                viewModel.readerState.currentPart = staged.part
                viewModel.readerState.otzariaSourceAnchor = sourceAnchor
                let savedBook = savedTabs.count == 1 ? savedTabs.first.map {
                    OtzariaReaderRestorationIdentity(bookID: $0.bookId, title: $0.bookTitle, backendLocator: $0.backendLocator)
                } : nil
                viewModel.restoreSavedContent(locator: staged.locator, initialContentId: staged.contentId,
                    savedBook: savedBook ?? .init(bookID: staged.bookId, title: staged.bookTitle, backendLocator: book.backendLocator))
                viewModel.loadTOC(book: book)

                restoredTabs.append(ReaderTab(
                    id: staged.id,
                    book: book,
                    initialContentId: staged.contentId,
                    viewModel: viewModel
                ))
            }

            // ATOMICITY: If ANY tab failed to restore or count does not match stagedTabs, ABORT!
            guard allSucceeded && restoredTabs.count == activeTransition.stagedTabs.count else {
                Logger.app.error("publishTransition failed atomic restoration (\(restoredTabs.count)/\(activeTransition.stagedTabs.count) tabs ready). Preserving existing tabs without mutating state.")
                self.stagedTransition = nil
                self.isSwitchingBackend = false
                return
            }

            // Only AFTER all tabs are safely constructed and verified do we perform irreversible UI modifications
            isSwitchingBackend = true
            clearTabsForBackendSwitch()
            clearPendingBookIntegration()
            alertMessage = nil
            unifiedSearchSession.handleBackendChanged()
            if let restoredMode { currentMode = restoredMode }
            lastKnownBackendID = targetBackend
            BackendNavigationAdapter.shared.commitTransition(incomingBackend: targetBackend)

            self.openTabs = restoredTabs
            let resolution = ReaderSessionRestoreCoordinator().resolveActiveTab(
                savedActiveId: activeTransition.targetActiveTabId,
                restoredTabs: restoredTabs
            )
            self.activeTabId = resolution.activeTabId
            if let targetActiveId = resolution.activeTabId,
               let active = restoredTabs.first(where: { $0.id == targetActiveId }) {
                self.selectedBook = active.book
                self.selectedContentId = active.initialContentId ?? active.viewModel.currentContentId
            }
            self.stagedTransition = nil
            self.isSwitchingBackend = false
            self.persistCurrentSession(immediate: true)
        } else {
            // Clean destination or empty stagedTabs
            isSwitchingBackend = true
            clearTabsForBackendSwitch()
            clearPendingBookIntegration()
            alertMessage = nil
            unifiedSearchSession.handleBackendChanged()
            if let restoredMode { currentMode = restoredMode }
            lastKnownBackendID = targetBackend
            BackendNavigationAdapter.shared.commitTransition(incomingBackend: targetBackend)

            self.openTabs = []
            self.activeTabId = nil
            self.stagedTransition = nil
            self.isSwitchingBackend = false
            self.persistCurrentSession(immediate: true)
        }
    }

    func completeTransition(to targetBackend: BackendID) {
        BackendNavigationAdapter.shared.completeTransition(incomingBackend: targetBackend)
    }

    func abortTransition(from currentBackend: BackendID, to targetBackend: BackendID, error: Error) {
        BackendNavigationAdapter.shared.resetTransition()
        self.stagedTransition = nil
        self.isSwitchingBackend = false
        alertMessage = AlertMessage(
            title: "Backend Switch Failed",
            message: "Unable to switch backend: \(error.localizedDescription)"
        )
    }

    private func clearTabsForBackendSwitch() {
        for tab in openTabs {
            tab.viewModel.closeReaderInspector()
            tab.viewModel.clearSearchHighlight()
        }
        openTabs.removeAll()
        activeTabId = nil
        selectedBook = nil
        selectedContentId = nil
        showingTabsList = false
    }

    private func createTabSessions(from tabs: [ReaderTab]) -> [iOSReaderTabSession] {
        tabs.map { tab in
            let vm = tab.viewModel
            let state = vm.readerState
            let pending = state.otzariaRestorationPosition
            return iOSReaderTabSession(
                id: tab.id,
                bookId: pending?.book.bookID ?? tab.book.id,
                bookTitle: pending == nil ? tab.book.title : pending?.book.title,
                backendLocator: pending == nil ? tab.book.backendLocator : pending?.book.backendLocator,
                contentId: pending == nil ? (vm.currentID ?? tab.initialContentId ?? state.currentID ?? (vm.currentContentId > 0 ? vm.currentContentId : nil)) : pending?.contentID,
                locator: pending == nil ? (vm.currentDestination?.focusLocator ?? vm.currentLocator ?? state.currentLocator) : pending?.locator,
                otzariaSourceAnchor: state.otzariaSourceAnchor,
                page: pending == nil ? (vm.currentPage ?? state.currentPage) : pending?.page,
                part: pending == nil ? (vm.currentPart ?? state.currentPart) : pending?.part,
                scrollPosition: pending == nil ? (state.scrollPosition ?? vm.fetchScrollPosition?()) : pending?.scrollPosition,
                selectedRange: pending == nil ? (state.selectedRange ?? vm.fetchSelectedRange?()) : pending?.selectedRange,
                expandedNodeIDs: state.expandedNodeIDs,
                sidebarScrollPosition: state.sidebarScrollPosition,
                isSidebarCollapsed: state.isSidebarCollapsed,
                searchText: vm.searchText.isEmpty ? nil : vm.searchText,
                searchModeRaw: vm.searchMode?.rawValue,
                nearDistance: vm.nearDistance,
                highlightTerms: vm.highlightTerms,
                studyLayout: state.studyLayout,
                selectedTextVersion: vm.selectedTextVersion,
                selectedTOCStructure: vm.selectedTOCStructure?.normalized(for: tab.book.backendLocator)
            )
        }
    }

    func restoreSessionFromData(_ session: iOSReaderSession) {
        var restoredTabs: [ReaderTab] = []
        let ldm = LibraryCatalogStore.shared

        for tabSession in session.tabs {
            // Find book by ID or backend locator
            var book: BooksData? = ldm.booksById[tabSession.bookId]
            if book == nil, let locator = tabSession.backendLocator {
                book = ldm.booksById.values.first(where: { $0.backendLocator == locator })
            }
            if book == nil {
                book = ldm.getBook([tabSession.bookId]).first
            }

            // Resilient placeholder if catalog is still indexing
            let validBook = book ?? BooksData(
                id: tabSession.bookId,
                title: tabSession.bookTitle ?? "Book \(tabSession.bookId)",
                backendLocator: tabSession.backendLocator
            )

            let viewModel = ReaderViewModel(book: validBook)
            viewModel.applyTextVersion(.init(selection: tabSession.selectedTextVersion))
            viewModel.restoreTOCStructureSelection(tabSession.selectedTOCStructure)
            viewModel.recordHistory = false
            viewModel.recordsHistoryOnceRestored = true
            viewModel.needsScrollRestore = true
            if let pos = tabSession.scrollPosition {
                viewModel.readerState.scrollPosition = pos
            }
            if let range = tabSession.selectedRange {
                viewModel.readerState.selectedRange = range
            }
            if let expanded = tabSession.expandedNodeIDs {
                viewModel.readerState.expandedNodeIDs = expanded
            }
            if let collapsed = tabSession.isSidebarCollapsed {
                viewModel.readerState.isSidebarCollapsed = collapsed
            }
            if let sidebarPos = tabSession.sidebarScrollPosition {
                viewModel.readerState.sidebarScrollPosition = sidebarPos
            }
            if let search = tabSession.searchText {
                viewModel.searchText = search
            }
            if let modeRaw = tabSession.searchModeRaw, let mode = SearchMode(rawValue: modeRaw) {
                viewModel.searchMode = mode
            }
            if let near = tabSession.nearDistance {
                viewModel.nearDistance = near
            }
            if let terms = tabSession.highlightTerms {
                viewModel.highlightTerms = terms
            }
            viewModel.readerState.studyLayout = tabSession.studyLayout?.normalized(for: validBook.backendLocator ?? tabSession.locator)

            viewModel.readerState.currentLocator = tabSession.locator
            viewModel.readerState.currentID = tabSession.contentId
            viewModel.readerState.currentPage = tabSession.page
            viewModel.readerState.currentPart = tabSession.part
            viewModel.readerState.otzariaSourceAnchor = tabSession.otzariaSourceAnchor
            viewModel.restoreSavedContent(locator: tabSession.locator, initialContentId: tabSession.contentId,
                savedBook: .init(bookID: tabSession.bookId, title: tabSession.bookTitle, backendLocator: tabSession.backendLocator))
            viewModel.loadTOC(book: validBook)

            let tab = ReaderTab(
                id: tabSession.id,
                book: validBook,
                initialContentId: tabSession.contentId,
                viewModel: viewModel
            )
            restoredTabs.append(tab)
        }

        guard !restoredTabs.isEmpty else { return }

        self.openTabs = restoredTabs
        let resolution = ReaderSessionRestoreCoordinator().resolveActiveTab(
            savedActiveId: session.activeTabId,
            restoredTabs: restoredTabs
        )
        let targetActiveId = resolution.activeTabId
        self.activeTabId = targetActiveId
        if let targetActiveId, let active = restoredTabs.first(where: { $0.id == targetActiveId }) {
            self.selectedBook = active.book
            // The restored book belongs to the library tab, whichever tab is on screen now. After a launch on
            // the notes tab it was tied to that tab while the library was selected: no book, and no tab bar.
            selectedBookPresentationMode = .viewer
            self.selectedContentId = active.initialContentId ?? active.viewModel.currentContentId
        }
        self.currentMode = temporaryLibrarySession ? .viewer : session.selectedTabMode
    }

    func persistCurrentSession(immediate: Bool = false) {
        guard !temporaryLibrarySession, !isRestoringSession && !isSwitchingBackend else { return }
        if let active = activeTab {
            active.viewModel.saveCurrentState()
        }

        let tabSessions = createTabSessions(from: openTabs)
        let currentBackend = BackendCoordinator.shared.activeBackendID

        let session = iOSReaderSession(
            schemaVersion: iOSReaderSession.currentSchemaVersion,
            savedAt: Date(),
            activeTabId: activeTabId,
            selectedTabModeRaw: currentMode.rawValue,
            tabs: tabSessions,
            backend: currentBackend.rawValue
        )

        if immediate {
            iOSReaderSessionManager.shared.saveSessionImmediately(session)
        } else {
            iOSReaderSessionManager.shared.scheduleSaveSession(session)
        }
    }
}

// MARK: - Target Backend Book Resolution

@MainActor
protocol TargetBackendBookResolver: Sendable {
    func resolveBook(
        id: Int,
        backendLocator: String?,
        title: String?,
        in backend: BackendID
    ) throws -> BooksData
}

@MainActor
final class DefaultTargetBackendBookResolver: TargetBackendBookResolver {
    static let shared = DefaultTargetBackendBookResolver()

    func resolveBook(
        id: Int,
        backendLocator: String?,
        title: String?,
        in backend: BackendID
    ) throws -> BooksData {
        try ChavrusaTextTargetBackendBookResolver.shared.resolveBook(
            id: id,
            backendLocator: backendLocator,
            title: title,
            in: backend
        )
    }
}
