import Foundation

actor SefariaHybridStore: LibraryVersionedTextProviding {
    private let offline: SefariaOfflineStore
    private let remote: SefariaRemoteStore
    private let navigation: any LibraryNavigationProviding
    private var memoryCache: [String: LibraryTextSection] = [:]
    private var cacheOrder: [String] = []
    private let cacheLimit: Int

    init(
        offline: SefariaOfflineStore,
        remote: SefariaRemoteStore,
        navigation: any LibraryNavigationProviding,
        cacheLimit: Int = 12
    ) {
        self.offline = offline
        self.remote = remote
        self.navigation = navigation
        self.cacheLimit = cacheLimit
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil,
                categories: [], description: nil)
            return try await section(at: navigation.firstReadingUnit(for: work))
        }
        if let cached = memoryCache[locator.persistenceKey] { return cached }
        do {
            let local = try await offline.section(at: locator)
            remember(local)
            return local
        } catch {
            #if DEBUG
            print("[SefariaHybridStore] Local read failed for \(locator), falling back to remote: \(error)")
            #endif
            do {
                if SefariaRef.probingPage == locator, let read = SefariaRef.commentaryRead,
                   let group = read.focus.commentaryGroup, let cached = memoryCache[group.persistenceKey],
                   read.cachedHit(cached) { return cached }
                let fetched = try await remote.section(at: locator)
                remember(fetched)
                // Prefetch re-enters section(at:). Following commentary links here
                // would download successive groups or whole pages without a page turn.
                if SefariaRef.probingPage != locator, !fetched.isCommentaryPage, !fetched.isCommentaryGroup {
                    prefetch(fetched.next)
                }
                return fetched
            } catch is URLError {
                throw LibraryBackendError.unavailableOffline
            }
        }
    }

    func section(
        at locator: TextLocator, version: LibraryTextVersionSelection
    ) async throws -> LibraryTextSection {
        // The embedded package and ordinary memory cache contain default editions.
        // Only the exact-edition remote disk cache can satisfy this explicit tuple.
        do {
            return try await remote.section(at: locator, version: version)
        } catch is URLError {
            throw LibraryBackendError.unavailableOffline
        }
    }

    func clearTransientState() {
        memoryCache.removeAll()
        cacheOrder.removeAll()
    }

    private func remember(_ section: LibraryTextSection) {
        let key = section.locator.persistenceKey
        memoryCache[key] = section
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cacheOrder.count > cacheLimit, let oldest = cacheOrder.first {
            cacheOrder.removeFirst()
            memoryCache.removeValue(forKey: oldest)
        }
    }

    private func prefetch(_ locator: TextLocator?) {
        guard let locator, memoryCache[locator.persistenceKey] == nil else { return }
        Task(priority: .utility) { [weak self] in _ = try? await self?.section(at: locator) }
    }
}

actor SefariaHybridRelationshipsStore: LibraryRelationshipsProviding {
    private let offline: SefariaOfflineStore
    private let remote: SefariaRemoteStore

    init(offline: SefariaOfflineStore, remote: SefariaRemoteStore) {
        self.offline = offline
        self.remote = remote
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        let installed = await offline.contains(workKey: locator.workKey)
        if installed {
            do {
                switch try await offline.relationshipAvailability(at: locator) {
                case .available(let local): return local
                case .missing: break
                }
            } catch {
                #if DEBUG
                print("[SefariaHybridRelationshipsStore] Local relationship lookup failed for \(locator), falling back to remote: \(error)")
                #endif
            }
        }
        do {
            return try await remote.links(for: locator)
        } catch LibraryBackendError.unavailableOffline {
            throw LibraryBackendError.unavailableOffline
        }
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        do {
            return try await remote.topics(for: locator)
        } catch LibraryBackendError.unavailableOffline {
            throw LibraryBackendError.unavailableOffline
        }
    }
}
