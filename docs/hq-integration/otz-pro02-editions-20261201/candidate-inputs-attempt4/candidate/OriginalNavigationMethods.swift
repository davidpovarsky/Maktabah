import Foundation
@MainActor
extension iOSNavigationManager {
    func openBook(_ book: BooksData, options: OpenBookOptions = .init()) {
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
        textVersionIntent: LibraryTextVersionIntent = .preserve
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
            textVersionIntent: textVersionIntent
        )
        openBook(book, options: options)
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
            if let target = options.targetAnnotation {
                updatedTab.viewModel.targetAnnotation = target
            }
            if let contentId = options.contentId {
                let isSameContent = updatedTab.viewModel.currentContentId == contentId
                if let event = options.searchEvent {
                    updatedTab.viewModel.searchEvent = event
                }
                updatedTab.viewModel.annotationEvent = options.annotationEvent

                if !isSameContent || editionChanged {
                    if isSameContent, let destination = updatedTab.viewModel.currentDestination {
                        updatedTab.viewModel.loadBackendContent(destination)
                    } else {
                        updatedTab.viewModel.fetchContentById(contentId)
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
            viewModel.loadInitialContent(initialContentId: options.contentId)
            let newTab = ReaderTab(id: UUID(), book: book, initialContentId: options.contentId, viewModel: viewModel)
            openTabs.append(newTab)
            activeTabId = newTab.id
        }

        selectedContentId = options.contentId
        selectedBook = book
        persistCurrentSession(immediate: false)
    }
    private func createTabSessions(from tabs: [ReaderTab]) -> [iOSReaderTabSession] {
        tabs.map { tab in
            let vm = tab.viewModel
            let state = vm.readerState
            return iOSReaderTabSession(
                id: tab.id,
                bookId: tab.book.id,
                bookTitle: tab.book.title,
                backendLocator: tab.book.backendLocator,
                contentId: vm.currentID ?? tab.initialContentId ?? state.currentID ?? (vm.currentContentId > 0 ? vm.currentContentId : nil),
                locator: vm.currentDestination?.focusLocator ?? vm.currentLocator ?? state.currentLocator,
                page: vm.currentPage ?? state.currentPage,
                part: vm.currentPart ?? state.currentPart,
                scrollPosition: state.scrollPosition ?? vm.fetchScrollPosition?(),
                selectedRange: state.selectedRange ?? vm.fetchSelectedRange?(),
                expandedNodeIDs: state.expandedNodeIDs,
                sidebarScrollPosition: state.sidebarScrollPosition,
                isSidebarCollapsed: state.isSidebarCollapsed,
                searchText: vm.searchText.isEmpty ? nil : vm.searchText,
                searchModeRaw: vm.searchMode?.rawValue,
                nearDistance: vm.nearDistance,
                highlightTerms: vm.highlightTerms,
                studyLayout: state.studyLayout,
                selectedTextVersion: vm.selectedTextVersion
            )
        }
    }
    private func restoreSessionFromData(_ session: iOSReaderSession) {
        var restoredTabs: [ReaderTab] = []
        let ldm = LibraryDataManager.shared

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
            viewModel.recordHistory = false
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

            if let locator = tabSession.locator {
                viewModel.loadBackendContent(locator)
            } else if let contentId = tabSession.contentId {
                viewModel.loadInitialContent(initialContentId: contentId)
            } else {
                viewModel.loadInitialContent(initialContentId: nil)
            }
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
            self.selectedContentId = active.initialContentId ?? active.viewModel.currentContentId
        }
        self.currentMode = session.selectedTabMode
    }

    func regressionPresent(_ book: BooksData, options: OpenBookOptions) { presentReader(book, options: options) }
    func regressionCapture() -> [iOSReaderTabSession] { createTabSessions(from: openTabs) }
    func regressionRestore(_ session: iOSReaderSession) { restoreSessionFromData(session) }
}
