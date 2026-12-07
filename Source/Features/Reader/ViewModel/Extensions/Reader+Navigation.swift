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
            navigationItems: navigationItems
        )
        switch action {
        case .loadBackendLocator(let locator, let scrollTarget):
            #if os(iOS)
            setPendingReaderScrollTarget(scrollTarget == .top ? .top : .bottom, for: locator)
            #endif
            loadBackendContent(locator)
        case .noOpBoundaryReached:
            return
        case .performLegacyFallback:
            guard let content = navigateToPage(direction: .next) else { return }
            updateContentState(with: content)
        }
    }

    func goToPrevPage() {
        let action = ReaderBackendPagingCoordinator.resolvePagingAction(
            direction: .previous,
            isBackendBook: currentBook?.backendLocator != nil,
            currentLocator: backendSection?.locator ?? currentBook?.backendLocator,
            backendSectionNext: backendSection?.next,
            backendSectionPrevious: backendSection?.previous,
            navigationItems: navigationItems
        )
        switch action {
        case .loadBackendLocator(let locator, let scrollTarget):
            #if os(iOS)
            setPendingReaderScrollTarget(scrollTarget == .top ? .top : .bottom, for: locator)
            #endif
            loadBackendContent(locator)
        case .noOpBoundaryReached:
            return
        case .performLegacyFallback:
            guard let content = navigateToPage(direction: .prev) else { return }
            updateContentState(with: content)
        }
    }

    func fetchContentById(_ contentId: Int) {
        guard let currentBook else { return }
        if let bookLocator = currentBook.backendLocator {
            guard let resolved = ReaderDestinationResolver.resolve(
                contentID: contentId, in: bookLocator,
                registeredLocator: LegacyIdentityRegistry.shared.locator(for: contentId)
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

    func updateNavigationLimits() {
        guard currentBook?.backendLocator == nil else { return }
        guard let part = currentPart, let book = currentBook else { return }
        let bkid = String(book.id)
        let connection = bookConnection
        let database = connection.db
        let archive = connection.currentArchiveId
        let backend = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        let adapterEnabled = OtzariaBookConnectionAdapter.isEnabled

        Task.detached { [weak self] in
            guard let self else { return }
            let total = connection.getTotalParts(bkid: bkid)

            let juz = part < 1 ? 1 : part
            let minPg = connection.getMinPagesInPart(bkid: bkid, part: juz)
            let maxPg = connection.getPagesInPart(bkid: bkid, part: juz)

            await MainActor.run {
                @MainActor func isCurrent() -> Bool {
                    self.currentBook === book
                        && self.currentBook?.backendLocator == nil
                        && self.currentPart == part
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
