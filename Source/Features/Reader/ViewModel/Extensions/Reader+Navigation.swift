//
//  Reader+Navigation.swift
//  Maktabah
//

import Foundation

extension ReaderViewModel {
    // MARK: - Navigation

    enum PageDirection {
        case next
        case prev
    }

    func navigateToPage(direction: PageDirection) -> BookContent? {
        guard let currentBook, let currentId = currentID else { return nil }

        let content: BookContent? = switch direction {
        case .next:
            bookConnection.getNextPage(from: currentBook, contentId: currentId)
        case .prev:
            bookConnection.getPrevPage(from: currentBook, contentId: currentId)
        }

        #if os(macOS)
        onNeedScrollToTop?()
        #endif

        return content
    }

    func goToNextPage() {
        let action = ReaderBackendPagingCoordinator.resolvePagingAction(
            direction: .next,
            isBackendBook: currentBook?.backendLocator != nil,
            currentLocator: backendSection?.locator ?? currentBook?.backendLocator,
            backendSectionNext: backendSection?.next,
            backendSectionPrevious: backendSection?.previous,
            navigationItems: navigationItems,
            isCommentaryPage: backendSection?.isCommentaryPage == true
        )
        switch action {
        case .loadBackendLocator(let locator, let scrollTarget):
            #if os(iOS)
            if studyLayoutPreferences.mode == .book {
                setPendingReaderScrollTarget(scrollTarget == .top ? .top : .bottom, for: locator)
            }
            #endif
            loadBackendContent(locator)
        case .noOpBoundaryReached:
            return
        case .performLegacyFallback:
            guard let content = navigateToPage(direction: .next) else { return }
            updateContentState(with: content)
        }
    }

    /// Pulling down continues into the end of the previous section; the buttons
    /// and the keyboard open it from its beginning, as in the original.
    func goToPrevPage(landsAtEnd: Bool = false) {
        let action = ReaderBackendPagingCoordinator.resolvePagingAction(
            direction: .previous,
            isBackendBook: currentBook?.backendLocator != nil,
            currentLocator: backendSection?.locator ?? currentBook?.backendLocator,
            backendSectionNext: backendSection?.next,
            backendSectionPrevious: backendSection?.previous,
            navigationItems: navigationItems,
            isCommentaryPage: backendSection?.isCommentaryPage == true
        )
        switch action {
        case .loadBackendLocator(let locator, let scrollTarget):
            #if os(iOS)
            if studyLayoutPreferences.mode == .book {
                setPendingReaderScrollTarget(scrollTarget == .top || !landsAtEnd ? .top : .bottom, for: locator)
            }
            #endif
            loadBackendContent(locator)
        case .noOpBoundaryReached:
            return
        case .performLegacyFallback:
            guard let content = navigateToPage(direction: .prev) else { return }
            updateContentState(with: content)
        }
    }

    // Both a new tab and an existing tab receive the old numeric group ID
    // from the global list. Use its own note's segment for the initial focus.
    func annotationPassage(_ locator: TextLocator, contentID: Int) -> TextLocator {
        #if os(iOS)
        if let note = annotationEvent?.annotation ?? targetAnnotation, note.bkId == currentBook?.id,
           note.contentId == contentID, let anchor = note.backendLocator,
           anchor.commentaryGroup == locator { return anchor }
        #endif
        return locator
    }

    func fetchContentById(_ contentId: Int) {
        guard let currentBook else { return }
        if let bookLocator = currentBook.backendLocator {
            guard let resolved = ReaderDestinationResolver.resolve(
                contentID: contentId, in: bookLocator,
                registeredLocator: LegacyIdentityRegistry.shared.locator(for: contentId).map {
                    annotationPassage($0, contentID: contentId)
                }
            ) else { return }
            loadBackendContent(resolved.destination)
            return
        }
        if let content = bookConnection.getContent(
            bkid: "\(currentBook.id)",
            contentId: contentId,
            quran: false
        ) {
            updateContentState(with: content)
        }
    }

    // MARK: - Navigation Limits

    func resetNavigationLimits() {
        navigationLimitsTask?.cancel()
        navigationLimitsTask = nil
        lastNavigationLimitsKey = nil
        totalParts = 0
        minPageInPart = 0
        maxPageInPart = 0
    }

    func updateNavigationLimits() {
        guard currentBook?.backendLocator == nil else { return }
        guard let part = currentPart, let book = currentBook else { return }
        let bookId = book.id
        let bkid = String(bookId)
        let juz = part < 1 ? 1 : part
        let connection = bookConnection
        let database = connection.db
        let archive = connection.currentArchiveId
        let backend = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        let adapterEnabled = OtzariaBookConnectionAdapter.isEnabled
        let limitsKey = NavigationLimitsKey(
            bookId: bookId, part: juz, backend: backend,
            backendGeneration: backendGeneration, usesOtzariaAdapter: adapterEnabled
        )

        if lastNavigationLimitsKey == limitsKey, totalParts > 0 {
            navigationLimitsTask?.cancel()
            #if os(macOS)
            onNavigationLimitsChanged?()
            #endif
            return
        }

        navigationLimitsTask?.cancel()
        navigationLimitsTask = Task.detached { [weak self] in
            guard !Task.isCancelled else { return }
            let total = connection.getTotalParts(bkid: bkid)
            guard !Task.isCancelled else { return }

            // The single range query reads the archive table directly, so the
            // Otzaria adapter keeps its own per-bound entry points.
            let (minPg, maxPg): (Int, Int) = adapterEnabled
                ? (connection.getMinPagesInPart(bkid: bkid, part: juz), connection.getPagesInPart(bkid: bkid, part: juz))
                : connection.getPageRangeInPart(bkid: bkid, part: juz)
            guard !Task.isCancelled else { return }

            await MainActor.run { [weak self] in
                guard let self else { return }
                @MainActor func isCurrent() -> Bool {
                    let activeJuz = (self.currentPart ?? 0) < 1 ? 1 : (self.currentPart ?? 0)
                    return !Task.isCancelled
                        && self.currentBook === book
                        && self.currentBook?.backendLocator == nil
                        && activeJuz == juz
                        && self.bookConnection === connection
                        && connection.db === database
                        && connection.currentArchiveId == archive
                        && BackendCoordinator.shared.activeBackendID == backend
                        && BackendCoordinator.shared.generation == backendGeneration
                        && OtzariaBookConnectionAdapter.isEnabled == adapterEnabled
                }
                // An observed write can synchronously change the reader's source.
                guard isCurrent() else { return }
                self.totalParts = total
                guard isCurrent() else { return }
                self.minPageInPart = minPg
                guard isCurrent() else { return }
                self.maxPageInPart = maxPg
                self.lastNavigationLimitsKey = limitsKey
                #if os(macOS)
                guard isCurrent() else { return }
                self.onNavigationLimitsChanged?()
                #endif
            }
        }
    }

    func jumpToPart(_ part: Int) {
        guard let book = currentBook, book.backendLocator == nil,
              let request = beginLegacyNavigationContentRequest(for: book) else { return }
        let bkid = String(book.id)
        let connection = bookConnection
        let database = connection.db
        let archive = connection.currentArchiveId
        let backend = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        let adapterEnabled = OtzariaBookConnectionAdapter.isEnabled
        Task.detached { [weak self] in
            guard let self else { return }
            let minPage = connection.getMinPagesInPart(bkid: bkid, part: part)
            let result = connection.getContent(
                bkid: bkid, part: part, page: minPage
            )

            await MainActor.run { [result] in
                defer { self.contentLoadCoordinator.finishInitialContentRequest(request) }
                guard let result else { return }
                self.updateContentState(with: result, validating: {
                    self.contentRequestIsCurrent(request, book: book)
                        && self.currentBook === book
                        && self.currentBook?.backendLocator == nil
                        && self.bookConnection === connection
                        && connection.db === database
                        && connection.currentArchiveId == archive
                        && BackendCoordinator.shared.activeBackendID == backend
                        && BackendCoordinator.shared.generation == backendGeneration
                        && OtzariaBookConnectionAdapter.isEnabled == adapterEnabled
                })
                #if os(macOS)
                if self.currentBook === book { self.updateNavigationLimits() }
                #endif
            }
        }
    }

    func jumpToPage(_ page: Int) {
        guard let book = currentBook, book.backendLocator == nil,
              let request = beginLegacyNavigationContentRequest(for: book) else { return }
        let bkid = String(book.id)
        let part = currentPart ?? -1 <= 1 ? 1 : currentPart!
        let connection = bookConnection
        let database = connection.db
        let archive = connection.currentArchiveId
        let backend = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        let adapterEnabled = OtzariaBookConnectionAdapter.isEnabled
        Task.detached { [weak self] in
            guard let self else { return }
            let result = connection.getContent(
                bkid: bkid, part: part, page: page
            )

            await MainActor.run { [result] in
                defer { self.contentLoadCoordinator.finishInitialContentRequest(request) }
                guard let result else { return }
                self.updateContentState(with: result, validating: {
                    self.contentRequestIsCurrent(request, book: book)
                        && self.currentBook === book
                        && self.currentBook?.backendLocator == nil
                        && self.bookConnection === connection
                        && connection.db === database
                        && connection.currentArchiveId == archive
                        && BackendCoordinator.shared.activeBackendID == backend
                        && BackendCoordinator.shared.generation == backendGeneration
                        && OtzariaBookConnectionAdapter.isEnabled == adapterEnabled
                })
            }
        }
    }
}
