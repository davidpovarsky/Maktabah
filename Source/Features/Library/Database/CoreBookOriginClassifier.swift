//
//  CoreBookOriginClassifier.swift
//  Maktabah
//

import Foundation

/// Klasifikasi buku dan penulis bawaan vs impor/kustom agar aturan penghapusan dapat diuji terisolasi.
final class CoreBookOriginClassifier: Sendable {
    static let shared = CoreBookOriginClassifier()

    private let configProvider: any ConfigurationProviding
    private let indexCache: BookDownloadIndexCache
    private let databaseManager: DatabaseManager
    private let catalogBookLookup: @Sendable (Int) -> BooksData?

    init(
        configProvider: any ConfigurationProviding = LiveConfigurationProvider(),
        indexCache: BookDownloadIndexCache = .shared,
        databaseManager: DatabaseManager = .shared,
        catalogBookLookup: (@Sendable (Int) -> BooksData?)? = nil
    ) {
        self.configProvider = configProvider
        self.indexCache = indexCache
        self.databaseManager = databaseManager
        self.catalogBookLookup = catalogBookLookup ?? { LibraryCatalogStore.shared.booksById[$0] }
    }

    /// Books of the Otzaria/Sefaria backends are read-only library content, never user imports,
    /// so they are always core and can never be offered for deletion.
    private static func isBackendBook(_ book: BooksData?) -> Bool {
        book?.backendLocator != nil
    }

    func isCoreBook(id: Int) -> Bool {
        if Self.isBackendBook(catalogBookLookup(id)) { return true }
        if configProvider.isUsingBundleMode {
            return indexCache.coreIndexIds?.books.contains(id) ?? true
        }
        return catalogBookLookup(id)?.oNum != nil
    }

    func shouldRemoveBook(id: Int) -> Bool {
        !isCoreBook(id: id)
    }

    func makeIsCoreBookPredicate() -> @Sendable (BooksData) -> Bool {
        if configProvider.isUsingBundleMode {
            let coreBooks = indexCache.coreIndexIds?.books
            return { book in Self.isBackendBook(book) || (coreBooks?.contains(book.id) ?? true) }
        }
        return { book in Self.isBackendBook(book) || book.oNum != nil }
    }

    func makeShouldRemoveBookPredicate() -> @Sendable (BooksData) -> Bool {
        let isCore = makeIsCoreBookPredicate()
        return { book in !isCore(book) }
    }

    func shouldRemoveAuthor(muallifId: Int) -> Bool {
        if configProvider.isUsingBundleMode {
            guard let authors = indexCache.coreIndexIds?.authors else { return false }
            return !authors.contains(muallifId)
        }
        return databaseManager.isAddedAuthor(authorId: muallifId)
    }
}
