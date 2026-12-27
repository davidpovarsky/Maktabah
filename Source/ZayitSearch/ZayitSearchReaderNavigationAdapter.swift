import Foundation

@MainActor
enum ZayitSearchReaderNavigationAdapter {
    @discardableResult
    static func open(
        _ hit: ZayitSearchHit,
        query: String,
        passage: String? = nil,
        using navigationManager: iOSNavigationManager,
        presentingMode: AppMode = .viewer
    ) -> Bool {
        let bookID = Int(hit.bookId)
        let book = try? OtzariaDatabaseManagerAdapter.resolveBook(
            stableKey: hit.stableBookKey,
            expectedBookId: bookID
        )

        // The resolver can fall back to a reused numeric ID after a library change.
        guard let book, book.id == bookID, let root = book.backendLocator, root.backend == .otzaria,
              OtzariaCorpusIdentity.stableBookID(bookID: bookID, filePath: book.backendSearchPath)
                .utf8.elementsEqual(hit.stableBookKey.utf8) else {
            navigationManager.alertMessage = .init(
                title: "\(MaayanotName.zayit.english) Search",
                message: "The search index does not match the installed library. Update or repair \(MaayanotName.searchData.english) before opening results."
            )
            return false
        }

        // Reader content IDs are qualified registry surrogates, not SQL line
        // indices. Use the same exact locator on a new or already open tab so
        // the content request and its search event identify the same render.
        let locator = TextLocator(backend: .otzaria, workKey: root.workKey,
                                  position: .legacyLine(hit.lineIndex))
        let contentID: Int
        do { contentID = try LegacyIdentityRegistry.shared.id(for: locator) }
        catch {
            navigationManager.alertMessage = .init(title: String(localized: "Error"), message: error.localizedDescription)
            return false
        }
        navigationManager.openBook(
            book,
            options: OpenBookOptions(
                contentId: contentID,
                // The engine's matched terms are not a query: joined into one, their
                // shorter forms would be looked for inside every word.
                searchText: query,
                highlightTerms: hit.matchedTerms,
                searchPassage: passage,
                presentingMode: presentingMode
            )
        )
        return true
    }
}
