import Foundation
struct ContentRenderPayload: Equatable, Sendable {
    let bookId: Int?
    let text: String
    let content: BookContent?
    let keepScrollPosition: Bool

    init(bookId: Int? = nil, text: String, content: BookContent? = nil, keepScrollPosition: Bool = false) {
        self.bookId = bookId
        self.text = text
        self.content = content
        self.keepScrollPosition = keepScrollPosition
    }

    static func == (lhs: ContentRenderPayload, rhs: ContentRenderPayload) -> Bool {
        lhs.bookId == rhs.bookId &&
            lhs.content?.id == rhs.content?.id &&
            lhs.keepScrollPosition == rhs.keepScrollPosition &&
            lhs.text == rhs.text
    }
}


extension ReaderViewModel {
    func updateState(_ state: inout ReaderState) {
        state.edit {
            $0.currentBook = currentBook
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
    func refreshCurrentPage(keepScrollPosition: Bool = true) {
        guard let currentBook, let currentID,
              let content = bookConnection.getContent(
                  bkid: "\(currentBook.id)",
                  contentId: currentID
              )
        else { return }

        contentPayload = ContentRenderPayload(bookId: currentBook.id, text: content.nash, content: content, keepScrollPosition: keepScrollPosition)
        onPayloadChanged?(contentPayload)
        onContentChanged?(content)
    }
}
