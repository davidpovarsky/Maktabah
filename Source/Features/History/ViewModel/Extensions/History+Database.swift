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

        let books = LibraryCatalogStore.shared.getBook(Array(allNeededIds))
        let booksDict = Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })

        // Books kept by number, from before readings carried their source. They
        // belong to the local library only and join the newer records below.
        let isLocal = BackendCoordinator.shared.usesNativeMaktabahDataPath
        let olderHistory = isLocal ? hIds.compactMap { id in
            booksDict[id].map { (book: $0, date: entriesByBookId[id]?.lastOpenedAt ?? .distantPast) }
        } : []
        let olderFavorites = isLocal ? fIds.compactMap { booksDict[$0] } : []
        if isLocal, historyBooks.isEmpty, favoriteBooks.isEmpty {
            historyBooks = olderHistory.map(\.book)
            favoriteBooks = olderFavorites
        }

        Task { [weak self] in
            let publicationEntries = await QualifiedLocatorStore.shared.entriesWithObservation()
            let qualified = publicationEntries.entries
            await MainActor.run {
                guard let self else { return }
                guard self.isCurrentQualifiedLoad(publicationLoad),
                      publicationEntries.observation?.isCurrent == true else { return }
                let active = BackendCoordinator.shared.activeBackendID
                let relevant = qualified.filter { $0.locator.backend == active }
                self.invalidateQualifiedPublication()
                // Every section read is stored; as in the original, a book has
                // one card, at its latest position.
                var listed: Set<Int> = []
                let recorded = relevant.filter { $0.lastOpened != .distantPast }.compactMap { entry in
                    MaktabahBackendAdapter.resolveBook(for: entry.locator, in: LibraryCatalogStore.shared)
                        .map { (book: $0, date: entry.lastOpened) }
                }
                self.historyBooks = (recorded + olderHistory)
                    .sorted { $0.date > $1.date }.map(\.book)
                    .filter { listed.insert($0.id).inserted }
                // One star per book, wherever in it the star was given.
                var starred: Set<Int> = []
                self.favoriteBooks = (publicationEntries.favoriteLocators
                    .filter { $0.backend == active }.compactMap { locator in
                        MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared)
                    } + olderFavorites).filter { starred.insert($0.id).inserted }
                self.completeQualifiedPublication(publicationLoad, entries: publicationEntries)
            }
        }
    }

}
