import Foundation

@main @MainActor struct MixedHistory {
    static func main() async throws {
        let ctx = BackendCoordinator.shared
        ctx.activeBackendID = .otzaria
        ctx.usesNativeMaktabahDataPath = true
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "qualified-locators-v1.json")
        let primary = QualifiedLocatorStore(fileURL: file)
        func book(_ id: Int, _ line: Int) -> TextLocator {
            .init(backend: .otzaria, workKey: "book:\(id)", position: .legacyLine(line))
        }
        let first = book(1, 0), second = book(1, 33), psalms = book(28, 0)
        try await primary.record(first, title: "בראשית")
        try await primary.record(second, title: "בראשית")
        try await primary.record(psalms, title: "תהילים")
        try await primary.record(book(9, 0), title: "Stale")
        try await primary.record(book(1, -2), title: "בראשית")
        try await primary.record(.init(backend: .sefaria, workKey: "book:2", position: .legacyLine(3)), title: "Other")
        try await primary.setFavorite(true, locator: first, title: "בראשית")
        try QualifiedLocatorStore.shared.activateSharedStorage(at: file, mayMigrate: false)
        let before = try Data(contentsOf: file)
        let model = HistoryViewModel()
        let legacy = BooksData(id: 2, title: "Legacy")
        LibraryDataManager.shared.available = [
            1: BooksData(id: 1, title: "בראשית"), 28: BooksData(id: 28, title: "תהילים"),
            2: legacy, 9: BooksData(id: 9, title: "Different")
        ]
        model.entriesByBookId = [2: ReadingEntry(bookId: 2, lastContentId: 77, isFavorite: true)]
        model.historyOrder = [1, 2]
        model.loadBooksData()
        for _ in 0..<5000 {
            if model.qualifiedPublication?.isCurrent(in: model) == true { break }
            await Task.yield()
        }
        let ids = model.historyBooks.map(\.id)
        print("history", ids, "favorites", model.favoriteBooks.map(\.id))
        if CommandLine.arguments.contains("--baseline") {
            precondition(ids == [1, 2] && model.qualifiedPublication == nil)
            print("OBSERVED qualified native records omitted")
            return
        }
        precondition(ids == [28, 1, 2] && model.historyBooks.last === legacy)
        precondition(model.historyBooks.compactMap(\.backendLocator) == [psalms, second])
        precondition(model.favoriteBooks.first?.backendLocator == first && model.favoriteBooks.last === legacy)
        precondition(model.entriesByBookId[2]?.lastContentId == 77)
        #if CANDIDATE
        precondition(empty([], []))
        precondition(!empty([1], []) && !empty([], [2]) && !empty([1], [2]))
        precondition(model.historyContentID(for: model.historyBooks[1]) == 33)
        precondition(model.historyContentID(for: model.favoriteBooks[0]) == 0)
        precondition(model.historyContentID(for: legacy) == 77)
        precondition(model.historyContentID(for: BooksData(id: 2, title: "Legacy")) == nil)
        #endif
        let published = model.qualifiedPublication!
        precondition(published.isCurrent(in: model))
        ctx.generation += 1
        precondition(!published.isCurrent(in: model))
        #if CANDIDATE
        precondition(model.historyContentID(for: model.favoriteBooks[0]) == nil)
        print("PASS four filtered empty states, distinct exact favorite/history tiles, unrelated identity and stale publication")
        #endif
        let after = try Data(contentsOf: file)
        precondition(before == after)
        print("PASS committed projection, numeric fallback, identity filters, position and favorite dedup, late generation invalidated, zero writes")
    }
}
