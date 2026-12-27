#if os(iOS)
import Foundation
import Observation
import TorahPDFKit

/// The reader's own PDF books, as the shelf and the page of all books show them.
@MainActor @Observable
final class MaayanotPDFShelfModel {
    private(set) var books: [PDFBook] = []
    private(set) var places: [String: PDFReadingPlace] = [:]
    private(set) var hasLoaded = false
    private(set) var isImporting = false
    /// Shown once in an alert, then cleared.
    var problem: Problem?

    enum Problem: Equatable {
        case storage
        /// Names of files that were not added, with the reason of the first.
        case notAdded(names: [String], reason: PDFImportError?)
        case notChanged
    }

    /// Runs for as long as the screen is shown and follows changes made elsewhere.
    func follow() async {
        guard let store = try? MaayanotPDFLibrary.store() else {
            hasLoaded = true
            problem = .storage
            return
        }
        // Subscribed before the first read, so nothing in between is missed.
        let changes = store.changes()
        await load(from: store)
        for await change in changes {
            if case .books = change { await load(from: store) }
        }
    }

    func add(_ urls: [URL]) async {
        guard !urls.isEmpty, !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        let failures = await MaayanotPDFLibrary.importBooks(from: urls).compactMap { item in
            if case let .failure(error) = item.result { (name: item.url.lastPathComponent, error: error) } else { nil }
        }
        await reload()
        if !failures.isEmpty {
            problem = .notAdded(names: failures.map(\.name), reason: failures.first?.error as? PDFImportError)
        }
    }

    func rename(_ book: PDFBook, to title: String) async {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != book.title else { return }
        await change { try await $0.rename(book.id, to: title) }
    }

    func delete(_ book: PDFBook) async {
        await change { try await $0.delete(book.id) }
    }

    func reload() async {
        guard let store = try? MaayanotPDFLibrary.store() else { return }
        await load(from: store)
    }

    private func change(_ body: (PDFLibraryStore) async throws -> Void) async {
        do {
            try await body(MaayanotPDFLibrary.store())
        } catch {
            problem = .notChanged
        }
        await reload()
    }

    private func load(from store: PDFLibraryStore) async {
        do {
            let loaded = try await store.books()
            var found: [String: PDFReadingPlace] = [:]
            for book in loaded { found[book.id] = await store.place(for: book.id) }
            books = loaded
            places = found
        } catch {
            problem = .storage
        }
        hasLoaded = true
    }
}
#endif
