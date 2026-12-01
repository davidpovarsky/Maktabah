import Foundation
@MainActor
extension UnifiedSearchSessionController {
    func openResult(_ item: SearchResultItem, using manager: iOSNavigationManager) {
        guard !resultsAreDirty, !wasCancelled else { return }
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif

        if item.archive == "Zayit" {
            guard scope == .zayit, let hitID = item.backendHitID,
                  let hit = zayitHits[hitID] else {
                errorMessage = "תוצאת זית אינה שייכת לחיפוש הנוכחי. יש לחפש שוב."
                return
            }
            ZayitSearchReaderNavigationAdapter.open(hit, using: manager)
            return
        }

        let textVersionIntent = LibraryTextVersionIntent(searchBackend: item.backendLocator?.backend,
            title: item.versionTitle, language: item.resultLanguage)
        if let book = resolveBook(from: item) {
            let shouldRecord = UserDefaults.standard.recordSearchHistory
            let targetContentId: Int
            if let backendLocator = item.backendLocator {
                // The original Reader resolves this exact hit into its section
                // and focused segment when consuming the registered content ID.
                targetContentId = LegacyIdentityRegistry.shared.id(for: backendLocator)
            } else {
                targetContentId = item.page
            }
            let mode = searchModeForReader
            let dist = nearDistanceForReader
            manager.openBook(
                book,
                initialContentId: targetContentId,
                searchText: query,
                searchMode: mode,
                nearDistance: dist,
                recordHistory: shouldRecord,
                highlightTerms: item.highlightTerms,
                textVersionIntent: textVersionIntent
            )
            return
        }

        Task {
            let table: String
            let contentId: Int
            if item.tableName.hasPrefix("otzaria:") {
                table = String(item.tableName.dropFirst("otzaria:".count))
                contentId = item.page
            } else if item.tableName.hasPrefix("b") {
                table = String(item.tableName.dropFirst())
                contentId = item.bookId
            } else {
                table = item.tableName
                contentId = item.bookId
            }

            if let tableInt = Int(table), let bookData = LibraryDataManager.shared.getBook([tableInt]).first {
                let shouldRecord = UserDefaults.standard.recordSearchHistory
                await MainActor.run {
                    manager.openBook(
                        bookData,
                        initialContentId: contentId,
                        searchText: self.query,
                        searchMode: self.searchModeForReader,
                        nearDistance: self.nearDistanceForReader,
                        recordHistory: shouldRecord,
                        highlightTerms: item.highlightTerms,
                        textVersionIntent: textVersionIntent
                    )
                }
            }
        }
    }

    func resolveBook(from item: SearchResultItem) -> BooksData? {
        if let locator = item.backendLocator {
            let resolved = ReaderDestinationResolver.resolve(locator: locator)
            return MaktabahBackendAdapter.resolveBook(for: resolved.sectionLocator, in: LibraryDataManager.shared)
        }
        return OtzariaSearchResultResolver.resolveBook(
            from: item,
            libraryDataManager: LibraryDataManager.shared
        )
    }

}
