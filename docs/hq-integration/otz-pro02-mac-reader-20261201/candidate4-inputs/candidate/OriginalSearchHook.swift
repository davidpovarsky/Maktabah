import Foundation
@MainActor extension OptionSearchVC {
    func didSelectItem(_ row: Int) async {
        let book = results[row]

        guard let bookData = viewModel.resolveBook(from: book) else {
            Logger.search.debug("bookData not cached")
            return
        }

        let shouldRecord = UserDefaults.standard.recordSearchHistory
        if let ibarotVC = delegate as? IbarotTextVC {
            ibarotVC.viewModel.recordHistory = ibarotVC.viewModel.currentBook?.id == bookData.id
                ? (ibarotVC.viewModel.recordHistory || shouldRecord)
                : shouldRecord
        }

        if shouldRecord, bookData.backendLocator == nil {
            HistoryViewModel.shared.addBookToHistory(bookData.id)
        }

        // Penggunaan Task sudah benar di sini, tidak perlu Task.detached lagi
        if book.backendLocator != nil, bookData.backendLocator != nil,
           let reader = itemDelegate as? IbarotTextVC {
            await reader.didSelectBackendResult(book, book: bookData, query: searchText,
                mode: viewModel.searchMode, nearDistance: viewModel.nearDistance)
        } else {
            await delegate?.didSelectBook(for: bookData, loadContent: false)
            await itemDelegate?.didSelectResult(
                for: book.bookId,
                highlightText: searchText,
                mode: viewModel.searchMode,
                nearDistance: viewModel.nearDistance
            )
        }
        onSelectedItem?(
            book.bookId,
            searchField.stringValue,
            viewModel.searchMode,
            nearDistanceField?.stringValue ?? "10"
        )
    }
}
