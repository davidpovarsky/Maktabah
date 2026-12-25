import Foundation

/// Non-destructive sidecar persistence for source-qualified positions. Existing numeric
/// Maktabah records remain authoritative until an associated locator is written.
actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()

    /// Read-only provenance for the exact actor-owned history publication.
    /// The lock guards only this monotonically advancing metadata. Existing
    /// state mutation, persistence and actor ordering remain the original path.
    final class PublicationSource: @unchecked Sendable {
        private let lock = NSRecursiveLock()
        private var revision: UInt64? = 0
        private var fileURL: URL?
        private var publishedFileWitness: String?

        fileprivate func publish(fileURL: URL) {
            lock.lock(); defer { lock.unlock() }
            self.fileURL = fileURL
            publishedFileWitness = Self.witness(fileURL)
        }
        private static func witness(_ url: URL) -> String? {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let inode = attributes[.systemFileNumber], let size = attributes[.size],
                  let modified = attributes[.modificationDate] as? Date else { return nil }
            return "\(inode)|\(size)|\(modified.timeIntervalSince1970)"
        }
        private func externalFileIsCurrent() -> Bool {
            guard let fileURL else { return true }
            return Self.witness(fileURL) == publishedFileWitness
        }

        struct Observation: Sendable {
            fileprivate let source: PublicationSource
            fileprivate let revision: UInt64
            var isCurrent: Bool { source.matches(revision) }
            /// The final synchronous native report may revalidate this same
            /// token. No actor call or suspension belongs inside this boundary.
            func withCurrent<Result>(_ operation: () throws -> Result) rethrows -> Result? {
                try source.withCurrent(revision, operation)
            }
        }

        fileprivate func capture() -> Observation? {
            lock.lock(); defer { lock.unlock() }
            guard let revision, externalFileIsCurrent() else { return nil }
            return Observation(source: self, revision: revision)
        }
        fileprivate func willChange() {
            lock.lock(); defer { lock.unlock() }
            guard let revision, revision < .max else { self.revision = nil; return }
            self.revision = revision + 1
        }
        private func matches(_ expected: UInt64) -> Bool {
            lock.lock(); defer { lock.unlock() }
            return revision == expected && externalFileIsCurrent()
        }
        private func withCurrent<Result>(_ expected: UInt64,
                                         _ operation: () throws -> Result) rethrows -> Result? {
            lock.lock(); defer { lock.unlock() }
            let lease: MaayanotUserDataFileLease?
            if let fileURL {
                guard let acquired = try? MaayanotUserDataFileLease(url: fileURL.appendingPathExtension("lock"), exclusive: false) else { return nil }
                lease = acquired
            } else { lease = nil }
            defer { withExtendedLifetime(lease) {} }
            guard revision == expected, externalFileIsCurrent() else { return nil }
            let value = try operation()
            guard revision == expected, externalFileIsCurrent() else { return nil }
            return value
        }
    }

    struct PublishedEntries: Sendable {
        let entries: [HistoryEntry]
        let favoriteLocators: [TextLocator]
        let observation: PublicationSource.Observation?
    }
    nonisolated private let storage: Storage

    private struct State: Codable {
        var schemaVersion = 1
        var locatorsByLegacyKey: [String: TextLocator] = [:]
        var favorites: [String: TextLocator] = [:]
        var history: [HistoryEntry] = []
        // Optional keeps the original v1 JSON readable without a migration of
        // history/favorites. This is replay metadata in the same original file.
        var nativeFavoriteRequests: [String: String]?

        /// Favorites outlive the bounded history. Keep visible history order,
        /// then append retained favorites in a stable order without inventing
        /// a history timestamp or a title for entries that were evicted.
        var orderedFavoriteLocators: [TextLocator] {
            let historyIDs = Set(history.map(\.id))
            return history.compactMap { favorites[$0.id] }
                + favorites.keys.sorted().filter { !historyIDs.contains($0) }
                    .compactMap { favorites[$0] }
        }
    }

    struct HistoryEntry: Codable, Hashable, Identifiable, Sendable {
        let locator: TextLocator
        var title: String
        var lastOpened: Date
        var isFavorite: Bool
        var id: String { locator.persistenceKey }
    }

    init(fileURL: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storage = Storage(fileURL: fileURL ?? base.appendingPathComponent("Maktabah/qualified-locators-v1.json"))
    }

    /// No actor hop is needed during app bootstrap. The same original file
    /// owner serializes activation with all reads and writes.
    nonisolated func activateSharedStorage(at fileURL: URL, mayMigrate: Bool) throws {
        try storage.activateSharedStorage(at: fileURL, mayMigrate: mayMigrate)
    }

    func associate(_ locator: TextLocator, withLegacyKey key: String) async throws {
        try storage.mutate { $0.locatorsByLegacyKey[key] = locator }
    }

    func locator(forLegacyKey key: String) -> TextLocator? {
        storage.read { $0.locatorsByLegacyKey[key] }
    }

    func record(_ locator: TextLocator, title: String) async throws {
        try storage.mutate { state in
            let favorite = state.favorites[locator.persistenceKey] != nil
            state.history.removeAll { $0.id == locator.persistenceKey }
            state.history.insert(.init(locator: locator, title: title, lastOpened: Date(), isFavorite: favorite), at: 0)
            state.history = Array(state.history.prefix(500))
        }
    }

    func setFavorite(_ favorite: Bool, locator: TextLocator, title: String) async throws {
        try storage.mutate { Self.applyFavorite(favorite, locator: locator, title: title, state: &$0) }
    }

    /// Trusted native writes use this synchronous original-store boundary.
    /// Authorization and replay admission occur inside the same file lock as
    /// reload, change and atomic persistence. No actor suspension splits them.
    @MainActor
    func setFavoriteSynchronously(_ favorite: Bool, locator: TextLocator, title: String,
                                  requestID: UUID, requestPayload: String,
                                  authorizing: () throws -> Void) throws -> Bool {
        try storage.mutate { state in
            try authorizing()
            let key = requestID.uuidString.lowercased()
            if let existing = state.nativeFavoriteRequests?[key] {
                guard existing == requestPayload else { throw MaayanotUserDataStorageError.conflict }
                return true
            }
            Self.applyFavorite(favorite, locator: locator, title: title, state: &state)
            if state.nativeFavoriteRequests == nil { state.nativeFavoriteRequests = [:] }
            state.nativeFavoriteRequests?[key] = requestPayload
            return false
        }
    }

    func toggleFavorite(_ locator: TextLocator, title: String) async throws {
        try storage.mutate { state in
            let favorite = state.favorites[locator.persistenceKey] == nil
            Self.applyFavorite(favorite, locator: locator, title: title, state: &state)
        }
    }

    /// Replaces every star of this work, at whatever position, with one or none.
    func setWorkFavorite(_ favorite: Bool, locator: TextLocator, title: String) async throws {
        try storage.mutate { state in
            for other in state.favorites.values
            where other.backend == locator.backend && other.workKey == locator.workKey && other != locator {
                Self.applyFavorite(false, locator: other, title: title, state: &state)
            }
            Self.applyFavorite(favorite, locator: locator, title: title, state: &state)
        }
    }

    func entries() -> [HistoryEntry] { storage.read { $0.history } }

    func entriesWithObservation() -> PublishedEntries {
        storage.readPublishedEntries()
    }

    func removeHistory(_ locator: TextLocator) async throws {
        try storage.mutate { state in
            if let index = state.history.firstIndex(where: { $0.id == locator.persistenceKey }) {
                if state.history[index].isFavorite { state.history[index].lastOpened = .distantPast }
                else { state.history.remove(at: index) }
            }
        }
    }

    nonisolated private static func applyFavorite(_ favorite: Bool, locator: TextLocator, title: String, state: inout State) {
        if favorite { state.favorites[locator.persistenceKey] = locator }
        else { state.favorites.removeValue(forKey: locator.persistenceKey) }
        if let index = state.history.firstIndex(where: { $0.id == locator.persistenceKey }) {
            state.history[index].isFavorite = favorite
        } else if favorite {
            // Starring is not reading: this keeps the title without a place in History.
            state.history.append(.init(locator: locator, title: title, lastOpened: .distantPast, isFavorite: true))
            state.history = Array(state.history.prefix(500))
        }
    }

    /// The original actor delegates to this single backing-file owner so a
    /// synchronous trusted commit can use the same persistence transaction.
    private final class Storage: @unchecked Sendable {
        private let lock = NSRecursiveLock()
        private var fileURL: URL
        private var state = State()
        private var lastData: Data?
        private var shared = false
        private let publicationSource = PublicationSource()

        init(fileURL: URL) {
            self.fileURL = fileURL
            if let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode(State.self, from: data) {
                state = decoded; lastData = data
            }
            publicationSource.publish(fileURL: fileURL)
        }

        func activateSharedStorage(at destination: URL, mayMigrate: Bool) throws {
            lock.lock(); defer { lock.unlock() }
            if shared {
                guard fileURL.standardizedFileURL == destination.standardizedFileURL else {
                    throw MaayanotUserDataStorageError.wrongLocation
                }
                return
            }
            let lease = try MaayanotUserDataFileLease(url: destination.appendingPathExtension("lock"), exclusive: mayMigrate)
            defer { withExtendedLifetime(lease) {} }
            let manager = FileManager.default
            if !manager.fileExists(atPath: destination.path) {
                guard mayMigrate else { throw MaayanotUserDataStorageError.notPrepared }
                if manager.fileExists(atPath: fileURL.path) {
                    _ = try JSONDecoder().decode(State.self, from: Data(contentsOf: fileURL))
                    try MaayanotUserDataAtomicFile.rename(fileURL, to: destination)
                } else {
                    try MaayanotUserDataAtomicFile.write(state, to: destination)
                }
            }
            let data = try Data(contentsOf: destination)
            let decoded = try JSONDecoder().decode(State.self, from: data)
            guard decoded.schemaVersion == 1 else { throw MaayanotUserDataStorageError.invalidState }
            fileURL = destination; shared = true; state = decoded; lastData = data
            publicationSource.willChange(); publicationSource.publish(fileURL: destination)
        }

        func read<Value>(_ body: (State) -> Value) -> Value {
            lock.lock(); defer { lock.unlock() }
            if let lease = try? MaayanotUserDataFileLease(url: fileURL.appendingPathExtension("lock"), exclusive: false) {
                defer { withExtendedLifetime(lease) {} }
                try? reload()
                return body(state)
            }
            return body(state)
        }

        func readPublishedEntries() -> PublishedEntries {
            lock.lock(); defer { lock.unlock() }
            guard let lease = try? MaayanotUserDataFileLease(url: fileURL.appendingPathExtension("lock"), exclusive: false) else {
                return .init(entries: state.history, favoriteLocators: state.orderedFavoriteLocators, observation: nil)
            }
            defer { withExtendedLifetime(lease) {} }
            do {
                try reload()
                return .init(entries: state.history, favoriteLocators: state.orderedFavoriteLocators, observation: publicationSource.capture())
            } catch { return .init(entries: state.history, favoriteLocators: state.orderedFavoriteLocators, observation: nil) }
        }

        func mutate<Value>(_ body: (inout State) throws -> Value) throws -> Value {
            lock.lock(); defer { lock.unlock() }
            let lease = try MaayanotUserDataFileLease(url: fileURL.appendingPathExtension("lock"), exclusive: true)
            defer { withExtendedLifetime(lease) {} }
            try reload()
            var next = state
            let value = try body(&next)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(next)
            if data != lastData {
                publicationSource.willChange()
                try data.write(to: fileURL, options: .atomic)
                state = next; lastData = data
                publicationSource.publish(fileURL: fileURL)
            }
            return value
        }

        private func reload() throws {
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                if shared { throw MaayanotUserDataStorageError.notPrepared }
                return
            }
            let data = try Data(contentsOf: fileURL)
            guard data != lastData else { return }
            let decoded = try JSONDecoder().decode(State.self, from: data)
            guard decoded.schemaVersion == 1 else { throw MaayanotUserDataStorageError.invalidState }
            publicationSource.willChange()
            state = decoded; lastData = data
            publicationSource.publish(fileURL: fileURL)
        }
    }

}
