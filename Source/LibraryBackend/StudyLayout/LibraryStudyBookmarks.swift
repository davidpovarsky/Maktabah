#if os(iOS)
import Foundation
import Observation

/// Single commentaries the reader marked, newest first. A favorite is a whole
/// book with one star, so it cannot hold two comments of the same commentator.
@MainActor
@Observable
final class LibraryStudyBookmarks {
    static let shared = LibraryStudyBookmarks()

    struct Bookmark: Codable, Hashable, Identifiable, Sendable {
        let locator: TextLocator
        let title: String
        /// The first words, to tell the marks apart in the list.
        let excerpt: String
        var savedAt = Date()
        var id: String { locator.persistenceKey }
    }

    private(set) var all: [Bookmark]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storageKey: String
    /// Saved by a newer version of the app: shown as empty, and never written over.
    @ObservationIgnored private let isUnreadable: Bool

    init(defaults: UserDefaults = .standard, storageKey: String = "libraryStudy.commentaryBookmarks.v1") {
        self.defaults = defaults
        self.storageKey = storageKey
        let data = defaults.data(forKey: storageKey)
        let saved = data.flatMap { try? JSONDecoder().decode([Bookmark].self, from: $0) }
        all = saved ?? []
        isUnreadable = data != nil && saved == nil
    }

    func contains(_ locator: TextLocator) -> Bool { all.contains { $0.locator == locator } }

    func toggle(_ bookmark: Bookmark) {
        if contains(bookmark.locator) { remove(bookmark) } else { save([bookmark] + all) }
    }

    func remove(_ bookmark: Bookmark) { save(all.filter { $0.locator != bookmark.locator }) }

    /// The marks of the open library, as with favorites.
    func matching(_ search: String, in backend: BackendID) -> [Bookmark] {
        all.filter { mark in
            mark.locator.backend == backend
                && (search.isEmpty || mark.title.localizedStandardContains(search) || mark.excerpt.localizedStandardContains(search))
        }
    }

    private func save(_ next: [Bookmark]) {
        guard !isUnreadable, let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: storageKey)
        all = next
    }
}
#endif
