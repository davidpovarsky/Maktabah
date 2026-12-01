import Foundation
@MainActor
extension StudyWorkspaceNavigationAdapter {
    private func capture(_ tabs: [iOSNavigationManager.ReaderTab], backend: BackendID) -> [ReaderDocumentTab] {
        tabs.map { tab in
            let vm = tab.viewModel
            var state = vm.readerState
            state.scrollPosition = vm.fetchScrollPosition?() ?? state.scrollPosition
            state.selectedRange = vm.fetchSelectedRange?() ?? state.selectedRange
            return ReaderDocumentTab(backend: backend, session: .init(
                id: tab.id, bookId: tab.book.id, bookTitle: tab.book.title, backendLocator: tab.book.backendLocator,
                contentId: vm.currentID ?? tab.initialContentId ?? state.currentID,
                locator: vm.currentDestination?.focusLocator ?? vm.currentLocator ?? state.currentLocator,
                page: vm.currentPage ?? state.currentPage, part: vm.currentPart ?? state.currentPart,
                scrollPosition: state.scrollPosition, selectedRange: state.selectedRange, expandedNodeIDs: state.expandedNodeIDs,
                sidebarScrollPosition: state.sidebarScrollPosition, isSidebarCollapsed: state.isSidebarCollapsed,
                searchText: vm.searchText, searchModeRaw: vm.searchMode?.rawValue, nearDistance: vm.nearDistance,
                highlightTerms: vm.highlightTerms, studyLayout: state.studyLayout,
                selectedTextVersion: vm.selectedTextVersion))
        }
    }
    private func hydrate(_ document: ReaderDocumentTab) throws -> iOSNavigationManager.ReaderTab {
        let state = document.session
        let book = try ChavrusaTextTargetBackendBookResolver.shared.resolveBook(
            id: state.bookId, backendLocator: state.backendLocator?.workKey ?? state.locator?.workKey,
            title: state.bookTitle, in: document.backend)
        guard TargetBackendBookIdentity.matches(id: state.bookId, backend: document.backend,
            workKey: state.backendLocator?.workKey ?? state.locator?.workKey ?? book.backendLocator?.workKey,
            candidateID: book.id, candidateBackend: book.backendLocator?.backend,
            candidateWorkKey: book.backendLocator?.workKey) else {
            throw StudyWorkspaceError.backendMismatch
        }
        let vm = ReaderViewModel(book: book)
        vm.applyTextVersion(.init(selection: state.selectedTextVersion))
        vm.recordHistory = false
        vm.readerState.scrollPosition = state.scrollPosition
        vm.readerState.selectedRange = state.selectedRange
        vm.readerState.expandedNodeIDs = state.expandedNodeIDs ?? []
        vm.readerState.sidebarScrollPosition = state.sidebarScrollPosition
        vm.readerState.isSidebarCollapsed = state.isSidebarCollapsed ?? false
        vm.readerState.currentLocator = state.locator
        vm.readerState.currentPage = state.page
        vm.readerState.currentPart = state.part
        vm.readerState.studyLayout = state.studyLayout?.normalized(for: book.backendLocator ?? state.locator)
        vm.searchText = state.searchText ?? ""
        vm.searchMode = state.searchModeRaw.flatMap(SearchMode.init(rawValue:))
        vm.nearDistance = state.nearDistance ?? 10
        vm.highlightTerms = state.highlightTerms
        vm.needsScrollRestore = true
        // Loading is deferred until this tab becomes live, after any backend commit.
        return .init(id: state.id, book: book, initialContentId: state.contentId, viewModel: vm)
    }

    func regressionLoad(_ document: ReaderDocumentTab, tab: iOSNavigationManager.ReaderTab) {
        let initialRequest: ReaderInitialContentRequest? = nil
            if let locator = document.session.locator {
                tab.viewModel.loadBackendContent(locator, continuing: initialRequest)
            } else {
                tab.viewModel.loadInitialContent(initialContentId: document.session.contentId, continuing: initialRequest)
            }
            tab.viewModel.loadTOC(book: tab.book)
    }


    func regressionCapture(_ tabs: [iOSNavigationManager.ReaderTab], backend: BackendID) -> [ReaderDocumentTab] { capture(tabs, backend: backend) }
    func regressionHydrate(_ document: ReaderDocumentTab) throws -> iOSNavigationManager.ReaderTab { try hydrate(document) }
}
