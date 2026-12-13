import Foundation

@MainActor final class HistoryViewModel {
    var entriesByBookId: [Int: ReadingEntry] = [:]
    var historyOrder: [Int] = []
    var historyBooks: [BooksData] = []
    var favoriteBooks: [BooksData] = []
    private(set) var qualifiedPublication: HistoryQualifiedPublication?
    private var qualifiedLoadRevision: UInt64? = 0
    func fixtureRevision() -> UInt64? { qualifiedLoadRevision }
    func toggleFavorite(_ bookId: Int) { fatalError("Unused native legacy boundary") }
    func beginQualifiedPublication() -> HistoryQualifiedPublication.Load {
        qualifiedPublication = nil
        if let revision = qualifiedLoadRevision, revision < .max {
            qualifiedLoadRevision = revision + 1
        } else {
            qualifiedLoadRevision = nil
        }
        return .init(revision: qualifiedLoadRevision)
    }

    func invalidateQualifiedPublication() { qualifiedPublication = nil }

    func completeQualifiedPublication(_ load: HistoryQualifiedPublication.Load,
                                      entries: QualifiedLocatorStore.PublishedEntries) {
        qualifiedPublication = nil
        guard let revision = load.revision, qualifiedLoadRevision == revision,
              load.isCurrent, let observation = entries.observation, observation.isCurrent,
              let publication = HistoryQualifiedPublication(
                model: self, load: load, entries: entries.entries,
                favoriteLocators: entries.favoriteLocators, observation: observation) else { return }
        qualifiedPublication = publication
    }

    func isCurrentQualifiedLoad(_ load: HistoryQualifiedPublication.Load) -> Bool {
        guard let revision = load.revision else { return false }
        return qualifiedLoadRevision == revision && load.isCurrent
    }

    var favoriteBookIds: [Int] {
        entriesByBookId.values
            .filter(\.isFavorite)
            .sorted { lhs, rhs in
                // Gunakan favoritedAt atau favoriteUpdatedAt.
                // Jangan gunakan updatedAt/lastOpenedAt karena nilainya akan berubah
                // saat user membaca buku, membuat posisinya naik ke atas.
                let lDate = lhs.favoritedAt ?? Date.distantPast
                let rDate = rhs.favoritedAt ?? Date.distantPast
                if lDate != rDate {
                    return lDate > rDate
                }
                return lhs.bookId < rhs.bookId
            }
            .map(\.bookId)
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
                if BackendCoordinator.shared.usesNativeMaktabahDataPath { return }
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

    func toggleFavorite(_ book: BooksData) {
        guard let locator = book.backendLocator else { toggleFavorite(book.id); return }
        Task { [weak self] in
            try? await QualifiedLocatorStore.shared.toggleFavorite(locator, title: book.book)
            await MainActor.run { self?.loadBooksData() }
        }
    }
}

@MainActor
final class HistoryQualifiedPublication {
    @MainActor struct Load {
        let revision: UInt64?
        let backend: BackendID
        let generation: UInt64
        let transition: UInt64
        let qualified: Bool

        init(revision: UInt64?) {
            let source = BackendCoordinator.shared
            self.revision = revision
            backend = source.activeBackendID; generation = source.generation
            transition = source.activeTransitionToken
            qualified = !source.usesNativeMaktabahDataPath && !source.isTransitioning
        }
        var isCurrent: Bool {
            let source = BackendCoordinator.shared
            return revision != nil && qualified && !source.usesNativeMaktabahDataPath
                && !source.isTransitioning && source.activeBackendID == backend
                && source.generation == generation && source.activeTransitionToken == transition
        }
    }
    struct Card {
        let book: BooksData
        let locator: TextLocator
        let recordID: String
    }
    let load: Load
    let history: [Card]
    let favorites: [Card]
    private weak var model: HistoryViewModel?
    private let observation: QualifiedLocatorStore.PublicationSource.Observation

    init?(model: HistoryViewModel, load: Load,
          entries: [QualifiedLocatorStore.HistoryEntry],
          favoriteLocators: [TextLocator],
          observation: QualifiedLocatorStore.PublicationSource.Observation) {
        guard load.isCurrent, observation.isCurrent else { return nil }
        let relevant = entries.filter { $0.locator.backend == load.backend }
        guard Set(relevant.map(\.id)).count == relevant.count else { return nil }
        let byID = Dictionary(uniqueKeysWithValues: relevant.map { ($0.id, $0) })
        let relevantFavorites = favoriteLocators.filter { $0.backend == load.backend }
        guard Set(relevantFavorites.map(\.persistenceKey)).count == relevantFavorites.count else { return nil }
        let favoritesByID = Dictionary(uniqueKeysWithValues: relevantFavorites.map { ($0.persistenceKey, $0) })
        func cards(_ books: [BooksData], favorite: Bool) -> [Card]? {
            // The original ForEach uses numeric work IDs. Two positions of the
            // same work cannot be distinguished by that original row identity.
            guard Set(books.map(\.id)).count == books.count else { return nil }
            var result: [Card] = []
            for book in books {
                guard let locator = book.backendLocator, locator.backend == load.backend else { return nil }
                if favorite {
                    guard favoritesByID[locator.persistenceKey] == locator else { return nil }
                } else {
                    guard let entry = byID[locator.persistenceKey], entry.locator == locator,
                          entry.lastOpened != .distantPast else { return nil }
                }
                result.append(Card(book: book, locator: locator, recordID: locator.persistenceKey))
            }
            return result
        }
        guard let history = cards(model.historyBooks, favorite: false),
              let favorites = cards(model.favoriteBooks, favorite: true) else { return nil }
        self.model = model; self.load = load; self.observation = observation
        self.history = history; self.favorites = favorites
    }

    func isCurrent(in model: HistoryViewModel) -> Bool {
        guard self.model === model, model.qualifiedPublication === self,
              load.isCurrent, observation.isCurrent else { return false }
        func matches(_ cards: [Card], _ books: [BooksData]) -> Bool {
            cards.count == books.count && zip(cards, books).allSatisfy {
                $0.book === $1 && $1.backendLocator == $0.locator
                    && $0.recordID == $0.locator.persistenceKey
            }
        }
        return matches(history, model.historyBooks) && matches(favorites, model.favoriteBooks)
    }

    /// Atomic only with respect to the original actor's publication metadata;
    /// callers still must validate the exact scene/view/route before reporting.
    func withCurrent<Result>(in model: HistoryViewModel,
                             _ operation: () throws -> Result) rethrows -> Result? {
        try observation.withCurrent {
            guard isCurrent(in: model) else { return nil as Result? }
            return try operation()
        } ?? nil
    }
}

@MainActor enum MaktabahBackendAdapter {
    static func resolveBook(for locator: TextLocator, in manager: LibraryDataManager) -> BooksData? {
        if locator.backend == .otzaria {
            let numericId = locator.workKey.hasPrefix("book:")
                ? Int(locator.workKey.dropFirst("book:".count))
                : Int(locator.workKey)
            if let resolved = try? OtzariaMaktabahBridge.shared.resolveBook(
                stableKey: locator.workKey,
                expectedBookId: numericId ?? 0
            ) {
                let copy = BooksData(
                    id: resolved.id, book: resolved.book, archive: resolved.archive,
                    muallif: resolved.muallif, bithoqoh: resolved.bithoqoh, info: resolved.info,
                    backendLocator: locator, backendSearchPath: resolved.backendSearchPath
                )
                copy.catId = resolved.catId
                copy.pdfCs = resolved.pdfCs
                copy.orderIndex = resolved.orderIndex
                copy.totalLines = resolved.totalLines
                return copy
            }
            if let numericId, let direct = manager.getBook([numericId]).first {
                let copy = BooksData(
                    id: direct.id, book: direct.book, archive: direct.archive,
                    muallif: direct.muallif, bithoqoh: direct.bithoqoh, info: direct.info,
                    backendLocator: locator, backendSearchPath: direct.backendSearchPath
                )
                copy.catId = direct.catId
                copy.pdfCs = direct.pdfCs
                copy.orderIndex = direct.orderIndex
                copy.totalLines = direct.totalLines
                return copy
            }
        }
        let workPosition: TextPosition = switch locator.position {
        case .canonicalRef: .canonicalRef(locator.workKey)
        case .legacyLine:   .legacyLine(0)
        }
        let workLocator = TextLocator(backend: locator.backend, workKey: locator.workKey,
            position: workPosition)
        guard let id = CrossBackendBookIdentityIndex.shared.canonicalID(for: workLocator)
            ?? (try? LegacyIdentityRegistry.shared.id(for: workLocator)) else { return nil }
        if let original = manager.getBook([id]).first {
            let copy = BooksData(id: original.id, book: original.book, archive: original.archive,
                muallif: original.muallif, bithoqoh: original.bithoqoh, info: original.info,
                backendLocator: locator)
            copy.catId = original.catId
            copy.backendSearchPath = original.backendSearchPath
            copy.pdfCs = original.pdfCs
            copy.orderIndex = original.orderIndex
            copy.totalLines = original.totalLines
            return copy
        }
        // Cold catalog miss: Library catalog hasn't been loaded yet (e.g. user
        // went to Search before opening Library tab).  Synthesise a minimal
        // BooksData so the reader can still open the locator.
        let title = LegacyIdentityRegistry.shared.title(for: workLocator) ?? locator.workKey
        let synthetic = BooksData(id: id, book: title, archive: 0, muallif: 0,
            bithoqoh: "", info: locator.workKey, backendLocator: locator)
        return synthetic
    }
}

extension String {
    func removingHarakat() -> String {
        String(unicodeScalars.filter { !$0.isArabicHarakat })
    }
}
