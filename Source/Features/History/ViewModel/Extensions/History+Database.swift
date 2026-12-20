//
//  History+Database.swift
//  Maktabah
//

import Foundation
import OSLog

extension HistoryViewModel {
    // MARK: - Load from Database

    func reloadFromDatabase() {
        loadFromDatabase()
        loadBooksData()
    }

    func loadFromDatabase() {
        let data = HistoryDatabaseManager.shared.loadFromDatabase()
        entriesByBookId = Dictionary(uniqueKeysWithValues: data.entries.map { ($0.bookId, $0) })
        historyOrder = data.historyOrder
    }

    func saveClearedHistoryInDatabase(
        order: [Int],
        deletedIds: [Int],
        upserted: [ReadingEntry],
        ckIdsToDelete: [String]
    ) {
        let ckIdsToDeleteSafe = ckIdsToDelete
        DispatchQueue.global(qos: .background).async {
            do {
                try HistoryDatabaseManager.shared.saveCloudKitChanges(
                    deletedIds: deletedIds,
                    upsertedEntries: upserted,
                    finalOrder: order
                )
                DispatchQueue.main.async {
                    self.loadBooksData()
                }
                if !upserted.isEmpty {
                    CloudKitSyncManager.shared.uploadHistory(entries: upserted, trackPending: false)
                }
                if !ckIdsToDeleteSafe.isEmpty {
                    CloudKitSyncManager.shared.delete(ckRecordIds: ckIdsToDeleteSafe, target: .history, trackPending: false)
                }
            } catch {
                Logger.history.error("Failed to save clearHistory: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func loadBooksData() {
        let publicationLoad = beginQualifiedPublication()
        let hIds = historyOrder
        let fIds = favoriteBookIds
        let allNeededIds = Set(hIds).union(Set(fIds))

        let books = LibraryDataManager.shared.getBook(Array(allNeededIds))
        let booksDict = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

        historyBooks = hIds.compactMap { booksDict[$0] }
        favoriteBooks = fIds.compactMap { booksDict[$0] }

        Task { [weak self] in
            let publicationEntries = await QualifiedLocatorStore.shared.entriesWithObservation()
            let qualified = publicationEntries.entries
            await MainActor.run {
                guard let self else { return }
                guard self.isCurrentQualifiedLoad(publicationLoad),
                      publicationEntries.observation?.isCurrent == true else { return }
                let active = BackendCoordinator.shared.activeBackendID
                if publicationLoad.native {
                    // Otzaria also uses native numeric history. Keep the original
                    // row for each legacy-only work, and prefer the most recent
                    // committed locator when the same work has several positions.
                    let legacyHistory = self.historyBooks, legacyFavorites = self.favoriteBooks
                    let savedTitles = Dictionary(qualified.filter { $0.locator.backend == active }.map {
                        ($0.locator.persistenceKey, $0.title)
                    }, uniquingKeysWith: { first, _ in first })
                    let legacy = Set((legacyHistory + legacyFavorites).map(ObjectIdentifier.init))
                    @MainActor func project(_ locators: [TextLocator], preserving original: [BooksData]) -> [BooksData] {
                        var seen = Set<Int>()
                        var cards: [BooksData] = []
                        for locator in locators where locator.backend == active {
                            guard locator.workKey.hasPrefix("book:"),
                                  let id = Int(locator.workKey.dropFirst(5)), id > 0,
                                  locator.workKey == "book:\(id)", !seen.contains(id),
                                  case .legacyLine(let line) = locator.position, line >= 0,
                                  let book = MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryDataManager.shared),
                                  book.id == id, book.backendLocator == locator,
                                  savedTitles[locator.persistenceKey].map({ $0.utf8.elementsEqual(book.book.utf8) }) != false else { continue }
                            seen.insert(id)
                            cards.append(book)
                        }
                        return cards + original.filter { seen.insert($0.id).inserted }
                    }
                    let history = qualified.filter { $0.lastOpened != .distantPast }.map(\.locator)
                    let current = project(history, preserving: legacyHistory)
                    let favorites = project(publicationEntries.favoriteLocators, preserving: legacyFavorites)
                    guard self.isCurrentQualifiedLoad(publicationLoad),
                          publicationEntries.observation?.isCurrent == true else { return }
                    self.historyBooks = current
                    self.favoriteBooks = favorites
                    self.completeQualifiedPublication(publicationLoad, entries: publicationEntries, legacy: legacy)
                    return
                }
                let relevant = qualified.filter { $0.locator.backend == active }
                self.invalidateQualifiedPublication()
                self.historyBooks = relevant.filter { $0.lastOpened != .distantPast }.compactMap { entry in
                    MaktabahBackendAdapter.resolveBook(for: entry.locator, in: LibraryDataManager.shared)
                }
                self.favoriteBooks = publicationEntries.favoriteLocators
                    .filter { $0.backend == active }.compactMap { locator in
                        MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryDataManager.shared)
                    }
                self.completeQualifiedPublication(publicationLoad, entries: publicationEntries)
            }
        }
    }

}
