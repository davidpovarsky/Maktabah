import Foundation
extension ReaderViewModel {
    func updateState(_ state: inout ReaderState) {
        state.edit {
            $0.currentBook = currentBook
            $0.currentLocator = currentDestination?.focusLocator ?? backendSection?.locator ?? currentBook?.backendLocator
            $0.selectedTextVersion = selectedTextVersion
            $0.currentPage = currentPage
            $0.currentID = currentID
            $0.currentPart = currentPart
        }
    }
    @discardableResult
    func restore(from state: ReaderState) -> BookContent? {
        guard state.hasContent else {
            cleanUpState()
            return nil
        }

        guard let book = state.currentBook else { return nil }

        if book.backendLocator != nil {
            currentBook = book
            applyTextVersion(.init(selection: state.selectedTextVersion))
            if let locator = state.currentLocator {
                loadBackendContent(locator)
            } else {
                loadInitialContent(initialContentId: state.currentID)
            }
            return nil
        }

        do {
            try bookConnection.connect(archive: book.archive)
            if AppConfig.isUsingBundleMode,
               !BookArchiveIntegrator.shared.isBookIntegrated(book)
            {
                currentBook = nil
                return nil
            } else if currentBook?.id != book.id {
                currentBook = book
            }

            loadTOC(book: book)

            if let id = state.currentID,
               let content = bookConnection.getContent(bkid: String(book.id), contentId: id)
            {
                updateContentState(with: content)
                return content
            }
        } catch {
            onError?(error)
        }

        return nil
    }
}
