import Foundation

/// Stable negative IDs for old Maktabah APIs. Canonical persistence remains TextLocator.
final class LegacyIdentityRegistry: @unchecked Sendable {
    static let shared = LegacyIdentityRegistry()
    private let lock = NSRecursiveLock()
    private var sharedDatabase: LegacyIdentitySharedDatabase?
    private let defaults: UserDefaults
    private let mapKey = "qualifiedLocatorSurrogates.v1"
    private let locatorKey = "qualifiedLocatorReverse.v1"
    private let titleKey = "qualifiedLocatorTitles.v1"
    private let persistenceQueue = DispatchQueue(label: "com.maayanot.legacy-identity.persistence", qos: .utility)
    private let persistenceDelay: TimeInterval
    private var map: [String: Int]
    private var reverse: [Int: TextLocator]
    private var titles: [String: String]
    private var nextID: Int
    private var mutationGeneration: UInt64 = 0
    private var persistedGeneration: UInt64 = 0
    private var persistenceScheduled = false
    private(set) var persistenceBatchCount = 0

    init(defaults: UserDefaults = .standard, persistenceDelay: TimeInterval = 0.25) {
        self.defaults = defaults
        self.persistenceDelay = persistenceDelay
        let storedMap = defaults.dictionary(forKey: mapKey) as? [String: Int] ?? [:]
        map = storedMap
        reverse = [:]
        titles = defaults.dictionary(forKey: titleKey) as? [String: String] ?? [:]
        if let data = defaults.data(forKey: locatorKey),
           let stored = try? JSONDecoder().decode([String: TextLocator].self, from: data) {
            reverse = Dictionary(uniqueKeysWithValues: stored.compactMap { key, value in Int(key).map { ($0, value) } })
        }
        nextID = (storedMap.values.min() ?? 0) - 1
    }

    func id(for locator: TextLocator) throws -> Int {
        try id(for: locator, title: nil)
    }

    func id(for locator: TextLocator, title: String?) throws -> Int {
        lock.lock(); defer { lock.unlock() }
        if let sharedDatabase { return try sharedDatabase.id(for: locator, title: title) }
        #if MAKTABAH_EXTENSION
        throw MaayanotUserDataStorageError.notPrepared
        #else
        if let title = title, titles[locator.persistenceKey] != title {
            titles[locator.persistenceKey] = title
            mutationGeneration &+= 1
            schedulePersistenceLocked()
        }
        if let existing = map[locator.persistenceKey] { return existing }
        let next = nextID
        nextID -= 1
        map[locator.persistenceKey] = next
        reverse[next] = locator
        mutationGeneration &+= 1
        schedulePersistenceLocked()
        return next
        #endif
    }

    func register(title: String, for locator: TextLocator) {
        lock.lock(); defer { lock.unlock() }
        if let sharedDatabase { try? sharedDatabase.register(title: title, for: locator); return }
        guard titles[locator.persistenceKey] != title else { return }
        titles[locator.persistenceKey] = title
        mutationGeneration &+= 1
        schedulePersistenceLocked()
    }

    func title(for locator: TextLocator) -> String? {
        lock.lock(); defer { lock.unlock() }
        if let sharedDatabase { return try? sharedDatabase.title(for: locator) }
        return titles[locator.persistenceKey]
    }

    func title(for id: Int) -> String? {
        lock.lock(); defer { lock.unlock() }
        if let sharedDatabase { return try? sharedDatabase.title(for: id) }
        guard let locator = reverse[id] else { return nil }
        return titles[locator.persistenceKey]
    }

    func locator(for id: Int) -> TextLocator? {
        lock.lock(); defer { lock.unlock() }
        if let sharedDatabase { return try? sharedDatabase.locator(for: id) }
        return reverse[id]
    }

    /// Activate before catalog/reader publication. The main app imports its
    /// original IDs once; an extension can only open that prepared authority.
    func activateSharedStorage(at url: URL, mayMigrate: Bool) throws {
        lock.lock(); defer { lock.unlock() }
        if sharedDatabase != nil { return }
        if mayMigrate { flush() }
        sharedDatabase = try LegacyIdentitySharedDatabase(url: url, mayMigrate: mayMigrate,
            map: map, reverse: reverse, titles: titles)
        persistenceScheduled = false
        persistedGeneration = mutationGeneration
    }

    func flush() {
        let snapshot: ([String: Int], [Int: TextLocator], [String: String], UInt64)? = lock.synchronized {
            guard sharedDatabase == nil else { return nil }
            guard mutationGeneration > persistedGeneration else {
                persistenceScheduled = false
                return nil
            }
            return (map, reverse, titles, mutationGeneration)
        }
        guard let snapshot else { return }
        persist(snapshot)
        lock.synchronized {
            persistenceScheduled = false
            // A mutation can arrive after the flush snapshot was captured.
            // Keep it scheduled even when the older queued callback is retired.
            if mutationGeneration > persistedGeneration {
                schedulePersistenceLocked()
            }
        }
    }

    private func schedulePersistenceLocked() {
        guard !persistenceScheduled else { return }
        persistenceScheduled = true
        persistenceQueue.asyncAfter(deadline: .now() + persistenceDelay) { [weak self] in
            self?.persistPendingChanges()
        }
    }

    private func persistPendingChanges() {
        let snapshot: ([String: Int], [Int: TextLocator], [String: String], UInt64)? = lock.synchronized {
            guard sharedDatabase == nil, persistenceScheduled, mutationGeneration > persistedGeneration else { return nil }
            return (map, reverse, titles, mutationGeneration)
        }
        guard let snapshot else { return }
        persist(snapshot)
        lock.synchronized {
            persistenceScheduled = false
            if mutationGeneration > persistedGeneration {
                schedulePersistenceLocked()
            }
        }
    }

    private func persist(_ snapshot: ([String: Int], [Int: TextLocator], [String: String], UInt64)) {
        lock.lock(); defer { lock.unlock() }
        // Snapshot capture and this write can be separated by a newer flush.
        // Admit and acknowledge a generation under the same write lock so an
        // older queued snapshot cannot overwrite already persisted identities.
        guard sharedDatabase == nil, snapshot.3 > persistedGeneration else { return }
        defaults.set(snapshot.0, forKey: mapKey)
        defaults.set(snapshot.2, forKey: titleKey)
        let storedReverse = Dictionary(uniqueKeysWithValues: snapshot.1.map { (String($0.key), $0.value) })
        if let data = try? JSONEncoder().encode(storedReverse) {
            defaults.set(data, forKey: locatorKey)
        }
        persistedGeneration = max(persistedGeneration, snapshot.3)
        persistenceBatchCount += 1
    }
}

private extension NSRecursiveLock {
    func synchronized<T>(_ body: () throws -> T) rethrows -> T {
        lock(); defer { unlock() }; return try body()
    }
}

private extension NSLock {
    func synchronized<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}

/// Canonical book IDs shared by backend-specific locators. Otzaria's database
/// ID remains the stable ID when the same work is present in both catalogs.
/// Only unique, exact normalized titles are linked so similarly named
/// commentaries cannot be attached to the wrong work.
final class CrossBackendBookIdentityIndex: @unchecked Sendable {
    static let shared = CrossBackendBookIdentityIndex()

    private let lock = NSLock()
    private var otzariaIDsByTitle: [String: Int] = [:]
    private var canonicalIDsByWork: [String: Int] = [:]
    private var preparedCatalogWorkKeys: Set<String> = []

    func prepare(otzariaBooks: [(id: Int, title: String)]) {
        var candidates: [String: [Int]] = [:]
        for book in otzariaBooks {
            candidates[Self.normalizedTitle(book.title), default: []].append(book.id)
        }
        let unique = candidates.compactMapValues { ids in
            ids.count == 1 ? ids[0] : nil
        }
        lock.synchronized {
            otzariaIDsByTitle = unique
            canonicalIDsByWork.removeAll(keepingCapacity: true)
            preparedCatalogWorkKeys.removeAll(keepingCapacity: true)
            for book in otzariaBooks {
                canonicalIDsByWork[Self.workKey(.otzaria, "book:\(book.id)")] = book.id
            }
        }
    }

    /// Precomputes cross-backend links in stable catalog order. Duplicate
    /// occurrences of the same work are folded together; the first established
    /// match retains its canonical ID while later competing work keys remain
    /// source-qualified and receive their own legacy surrogate.
    func prepare(catalogWorks: [LibraryWork]) {
        var seenWorkKeys = Set<String>()
        let uniqueWorks = catalogWorks.compactMap { work -> (key: String, work: LibraryWork)? in
            let key = Self.workKey(work.locator.backend, work.locator.workKey)
            guard seenWorkKeys.insert(key).inserted else { return nil }
            return (key, work)
        }

        let proposed: [(key: String, canonicalID: Int)] = lock.synchronized {
            uniqueWorks.compactMap { entry in
                let matchedIDs = Set(
                    [entry.work.heTitle, entry.work.title]
                        .compactMap { $0 }
                        .compactMap { otzariaIDsByTitle[Self.normalizedTitle($0)] }
                )
                guard matchedIDs.count == 1, let canonicalID = matchedIDs.first else { return nil }
                return (entry.key, canonicalID)
            }
        }

        var claimedCanonicalIDs = Set<Int>()
        let unambiguous = proposed.filter { claimedCanonicalIDs.insert($0.canonicalID).inserted }

        lock.synchronized {
            canonicalIDsByWork = canonicalIDsByWork.filter { $0.key.hasPrefix("otzaria|") }
            preparedCatalogWorkKeys = Set(uniqueWorks.map(\.key))
            for match in unambiguous {
                canonicalIDsByWork[match.key] = match.canonicalID
            }
        }
    }

    func register(_ work: LibraryWork, canonicalID: Int) {
        lock.synchronized {
            canonicalIDsByWork[Self.workKey(work.locator.backend, work.locator.workKey)] = canonicalID
        }
    }

    func canonicalID(for work: LibraryWork) -> Int? {
        let key = Self.workKey(work.locator.backend, work.locator.workKey)
        let candidates = Set([work.heTitle, work.title].compactMap { $0 }.map(Self.normalizedTitle))
        return lock.synchronized {
            if let existing = canonicalIDsByWork[key] { return existing }
            guard !preparedCatalogWorkKeys.contains(key) else { return nil }
            let matchedIDs = Set(candidates.compactMap { otzariaIDsByTitle[$0] })
            guard matchedIDs.count == 1, let candidate = matchedIDs.first else { return nil }
            let alreadyClaimed = canonicalIDsByWork.contains { existingKey, existingID in
                existingID == candidate
                    && existingKey.hasPrefix("\(work.locator.backend.rawValue)|")
                    && existingKey != key
            }
            guard !alreadyClaimed else { return nil }
            // Admit and publish the claim together. A competing work from the
            // same backend must observe this identity before it can claim it.
            canonicalIDsByWork[key] = candidate
            return candidate
        }
    }

    func canonicalID(for locator: TextLocator) -> Int? {
        lock.synchronized {
            canonicalIDsByWork[Self.workKey(locator.backend, locator.workKey)]
        }
    }

    func areEquivalent(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
        guard lhs.backend != rhs.backend,
              let left = canonicalID(for: lhs),
              let right = canonicalID(for: rhs) else { return false }
        return left == right
    }

    private static func workKey(_ backend: BackendID, _ workKey: String) -> String {
        "\(backend.rawValue)|\(workKey)"
    }

    private static func normalizedTitle(_ title: String) -> String {
        let scalars = title.decomposedStringWithCanonicalMapping.unicodeScalars.filter { scalar in
            !CharacterSet.nonBaseCharacters.contains(scalar)
                && (CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar))
        }
        return String(String.UnicodeScalarView(scalars)).lowercased()
    }
}
