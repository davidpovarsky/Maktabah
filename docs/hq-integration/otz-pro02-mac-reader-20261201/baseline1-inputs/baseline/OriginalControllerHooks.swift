import Foundation
@MainActor extension IbarotTextVC {
    func didSelectBook(for book: BooksData, loadContent: Bool) async {
        if loadContent { viewModel.recordHistory = true }
        if viewModel.currentBook?.id == book.id { return }
        try? await displayBook(book, loadContent: loadContent)
    }
    func didSelectResult(for id: Int, highlightText: String, mode: SearchMode?, nearDistance: Int) async {
        if viewModel.currentContentId != id { handleDelegate(id) }
        await textDelegate?.highlightAndScrollToText(highlightText, mode: mode, nearDistance: nearDistance)
    }
    func handleDelegate(_ contentId: Int, fromResults: Bool = false) {
        guard currentBook != nil else {
            Task { @MainActor in
                textView?.string = "Konten tidak ditemukan"
            }
            return
        }

        viewModel.fetchContentById(contentId)
    }
}
