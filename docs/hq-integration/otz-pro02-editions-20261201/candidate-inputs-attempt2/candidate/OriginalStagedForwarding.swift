import Foundation
@MainActor
enum OriginalStagedForwarding {
    static func stage(_ tabSession: iOSReaderTabSession, resolvedBook: BooksData) -> PreparedBackendTransition.StagedTabSession {
        var staged: [PreparedBackendTransition.StagedTabSession] = []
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
                        retainedBook: resolvedBook
                    ))
        return staged[0]
    }
    static func publish(_ activeTransition: PreparedBackendTransition) -> [iOSNavigationManager.ReaderTab] {
        typealias ReaderTab = iOSNavigationManager.ReaderTab
        var restoredTabs: [ReaderTab] = []
        var allSucceeded = true
            for staged in activeTransition.stagedTabs {
                guard let book = staged.retainedBook as? BooksData else {
                    allSucceeded = false
                    break
                }

                let viewModel = ReaderViewModel(book: book)
                viewModel.applyTextVersion(.init(selection: staged.selectedTextVersion))
                viewModel.recordHistory = false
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

                if let locator = staged.locator {
                    viewModel.loadBackendContent(locator)
                } else if let contentId = staged.contentId {
                    viewModel.loadInitialContent(initialContentId: contentId)
                } else {
                    viewModel.loadInitialContent(initialContentId: nil)
                }
                viewModel.loadTOC(book: book)

                restoredTabs.append(ReaderTab(
                    id: staged.id,
                    book: book,
                    initialContentId: staged.contentId,
                    viewModel: viewModel
                ))
            }

        return allSucceeded ? restoredTabs : []
    }
}
