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
                if BackendCoordinator.shared.usesNativeMaktabahDataPath { return }
                let relevant = qualified.filter { $0.locator.backend == active }
                self.invalidateQualifiedPublication()
                self.historyBooks = relevant.filter { $0.lastOpened != .distantPast }.compactMap { entry in
                    MaktabahBackendAdapter.resolveBook(for: entry.locator, in: LibraryCatalogStore.shared)
                }
                self.favoriteBooks = publicationEntries.favoriteLocators
                    .filter { $0.backend == active }.compactMap { locator in
                        MaktabahBackendAdapter.resolveBook(for: locator, in: LibraryCatalogStore.shared)
                    }
                self.completeQualifiedPublication(publicationLoad, entries: publicationEntries)
            }
        }
    }

}
