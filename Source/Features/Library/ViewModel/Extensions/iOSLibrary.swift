//
//  iOSLibrary.swift
//  Maktabah
//

import Foundation


// MARK: - iOS Only

extension LibraryViewModel {
    func selectBook(_ book: BooksData, using navigationManager: iOSNavigationManager) {
        let lastId = historyManager.entriesByBookId[book.id]?.lastContentId
        navigationManager.openBook(book, options: OpenBookOptions(contentId: lastId))
    }

    /// Opens a recent book at the place its card names. A tab already open on
    /// the book keeps its own place, which after a relaunch may be older than
    /// the last recorded one: the card said chapter 20 and chapter 1 opened.
    func continueReading(_ book: BooksData, using navigationManager: iOSNavigationManager) {
        guard let place = book.backendLocator else { return selectBook(book, using: navigationManager) }
        let openTab = navigationManager.openTabs.first { $0.book.id == book.id }
        navigationManager.openBook(book)
        if let reader = openTab?.viewModel, reader.currentLocator != place {
            reader.loadBackendContent(place)
            if !navigationManager.isReaderOnScreen { reader.hidePlaceLeftBehind() }
        }
    }

    func notifySelectionChanged() {
        selectedBookIds = selectedBookIds
    }
}
