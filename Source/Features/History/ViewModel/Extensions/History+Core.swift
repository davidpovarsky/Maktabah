//
//  History+Core.swift
//  Maktabah
//

import Foundation
import OSLog
import SwiftUI

extension HistoryViewModel {
    // MARK: - Core Operations

    func getOrCreateEntry(for bookId: Int) -> ReadingEntry {
        entriesByBookId[bookId] ?? ReadingEntry(defaultForBookId: bookId)
    }

    func saveAndSync(entry: inout ReadingEntry, reloadUI: Bool = true) {
        if entry.ckRecordId == nil {
            entry.ckRecordId = String(entry.bookId)
        }
        entriesByBookId[entry.bookId] = entry
        HistoryDatabaseManager.shared.upsertEntryAsync(entry)
        if reloadUI {
            loadBooksData()
            notifyHistoryChanged()
        } else {
            WidgetUpdateCoordinator.shared.markHistoryDirty()
        }
        CloudKitSyncManager.shared.uploadHistory(entries: [entry], trackPending: false)
    }

    func addBookToHistory(_ bookId: Int) {
        guard DatabaseManager.shared.bookExists(id: bookId) else { return }

        var entry = getOrCreateEntry(for: bookId)
        let now = Date()
        entry.lastOpenedAt = now
        entry.updatedAt = now

        historyOrder.removeAll { $0 == bookId }
        historyOrder.insert(bookId, at: 0)

        if historyOrder.count > maxHistoryCount {
            historyOrder = Array(historyOrder.prefix(maxHistoryCount))
        }

        HistoryDatabaseManager.shared.saveHistoryOrderAsync(historyOrder)
        saveAndSync(entry: &entry, reloadUI: true)
    }

    func updateLastContentId(_ contentId: Int, for bookId: Int) {
        if var entry = entriesByBookId[bookId] {
            guard entry.lastContentId != contentId else { return }
            let now = Date()
            entry.lastContentId = contentId
            entry.positionUpdatedAt = now
            entry.updatedAt = now
            // Hanya simpan ke DB — tidak reload UI library (tidak ada perubahan visible)
            saveAndSync(entry: &entry, reloadUI: false)
        } else {
            addBookToHistory(bookId)
            guard entriesByBookId[bookId] != nil else { return }
            updateLastContentId(contentId, for: bookId)
        }
    }

    func toggleFavorite(_ bookId: Int) {
        guard DatabaseManager.shared.bookExists(id: bookId) else { return }

        var entry = getOrCreateEntry(for: bookId)
        entry.isFavorite.toggle()
        let now = Date()
        if entry.isFavorite {
            entry.favoritedAt = now
        }
        entry.updatedAt = now
        saveAndSync(entry: &entry, reloadUI: true)
    }

    func removeHistory(for bookId: Int) {
        historyOrder.removeAll { $0 == bookId }
        notifyHistoryChanged()
        guard let entry = entriesByBookId[bookId] else { return }

        if entry.isFavorite {
            handleFavoritedHistoryRemoval(entry: entry, bookId: bookId)
        } else {
            handleNonFavoritedHistoryRemoval(entry: entry, bookId: bookId)
        }
    }

    func handleFavoritedHistoryRemoval(entry: ReadingEntry, bookId: Int) {
        var updatedEntry = entry
        updatedEntry.lastOpenedAt = nil
        updatedEntry.updatedAt = Date()
        entriesByBookId[bookId] = updatedEntry

        let upserted = [updatedEntry]
        let order = historyOrder

        DispatchQueue.global(qos: .background).async {
            do {
                try HistoryDatabaseManager.shared.saveCloudKitChanges(deletedIds: [], upsertedEntries: upserted, finalOrder: order)
                DispatchQueue.main.async {
                    self.loadBooksData()
                }
                CloudKitSyncManager.shared.uploadHistory(entries: upserted, trackPending: false)
            } catch {
                Logger.history.error("Failed to save removeHistory: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func handleNonFavoritedHistoryRemoval(entry: ReadingEntry, bookId: Int) {
        let ckId = entry.ckRecordId
        entriesByBookId.removeValue(forKey: bookId)

        let order = historyOrder
        let deletedIds = [bookId]

        DispatchQueue.global(qos: .background).async {
            do {
                try HistoryDatabaseManager.shared.deleteEntries(bookIds: deletedIds, replacingHistoryOrder: order)
                DispatchQueue.main.async {
                    self.loadBooksData()
                    if let ckId {
                        self.pendingCloudKitDeletes.insert(ckId)
                        self.triggerDeleteDebounce()
                    }
                }
            } catch {
                Logger.history.error("Failed to save removeHistory: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func clearHistory() {
        let historyIdsToRemove = historyOrder
        historyOrder.removeAll()
        notifyHistoryChanged()

        var ckIdsToDelete = [String]()
        var upserted = [ReadingEntry]()
        var deletedIds = [Int]()

        for bookId in historyIdsToRemove {
            if var entry = entriesByBookId[bookId] {
                if entry.isFavorite {
                    entry.lastOpenedAt = nil
                    entry.updatedAt = Date()
                    entriesByBookId[bookId] = entry
                    upserted.append(entry)
                } else {
                    if let ckId = entry.ckRecordId {
                        ckIdsToDelete.append(ckId)
                    }
                    entriesByBookId.removeValue(forKey: bookId)
                    deletedIds.append(bookId)
                }
            }
        }

        saveClearedHistoryInDatabase(
            order: historyOrder,
            deletedIds: deletedIds,
            upserted: upserted,
            ckIdsToDelete: ckIdsToDelete
        )
    }

    func isFavorite(_ bookId: Int) -> Bool {
        entriesByBookId[bookId]?.isFavorite ?? false
    }

    /// A star belongs to the book, not to the place where it was given: a card
    /// in History carries its last position, a cover on the shelf none.
    func toggleFavorite(_ book: BooksData) {
        guard let locator = book.backendLocator else { toggleFavorite(book.id); return }
        let favorite = !isFavorite(book)
        // An older star of the same book, kept by number.
        if !favorite, entriesByBookId[book.id]?.isFavorite == true { toggleFavorite(book.id) }
        let whole = LibraryCatalogStore.shared.booksById[book.id]?.backendLocator ?? locator
        Task { [weak self] in
            try? await QualifiedLocatorStore.shared.setWorkFavorite(favorite, locator: whole, title: book.book)
            await MainActor.run { self?.loadBooksData() }
        }
    }

    func isFavorite(_ book: BooksData) -> Bool {
        guard book.backendLocator != nil else { return isFavorite(book.id) }
        return favoriteBooks.contains { $0.id == book.id }
    }

    func removeHistory(for book: BooksData) {
        guard let locator = book.backendLocator else { removeHistory(for: book.id); return }
        if historyOrder.contains(book.id) { removeHistory(for: book.id) }
        Task { [weak self] in
            // The card stands for all recorded positions of this book.
            for entry in await QualifiedLocatorStore.shared.entries()
            where entry.locator.backend == locator.backend && entry.locator.workKey == locator.workKey {
                try? await QualifiedLocatorStore.shared.removeHistory(entry.locator)
            }
            await MainActor.run { self?.loadBooksData() }
        }
    }
}
