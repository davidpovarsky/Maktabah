import Foundation
import Network

/// Wait for the initial OS path observation even on a cold app launch.
actor SefariaNetworkState {
    private let monitor = NWPathMonitor()
    private var observed: Bool?
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    func isOffline() async -> Bool {
        if let observed { return observed }
        return await withCheckedContinuation { waiting.append($0) }
    }

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status == .unsatisfied
            Task { await self?.update(offline) }
        }
        monitor.start(queue: DispatchQueue(label: "Maktabah.Sefaria.Reachability"))
    }

    private func update(_ offline: Bool) {
        observed = offline
        for continuation in waiting { continuation.resume(returning: offline) }
        waiting.removeAll()
    }
    deinit { monitor.cancel() }
}

@MainActor
final class SefariaBackend {
    static let shared = SefariaBackend()

    let sharedStorageIsReady: Bool
    let remote: SefariaRemoteStore
    let offline: SefariaOfflineStore
    let packages: SefariaPackageManager
    let offlineSearch: SefariaOfflineSearchStore
    let search: SefariaHybridSearchStore
    let hybrid: SefariaHybridStore
    let navigation: SefariaHybridNavigationStore
    let relationships: SefariaHybridRelationshipsStore
    let catalog: SefariaHybridCatalogStore

    private init() {
        let client = SefariaHTTPClient()
        let paths = SefariaOfflinePaths()
        sharedStorageIsReady = paths.sharedStorageIsReady
        let remote = SefariaRemoteStore(client: client)
        let offline = SefariaOfflineStore(paths: paths)
        let updates = SefariaUpdateManager(configuration: .production, client: client, paths: paths)
        let packages = SefariaPackageManager(client: client, paths: paths, updates: updates)
        let localNavigation = SefariaOfflineNavigationStore(offline: offline)
        let network = SefariaNetworkState()
        Task { await network.start() }
        let isOffline: @Sendable () async -> Bool = { await network.isOffline() }
        let navigation = SefariaHybridNavigationStore(
            isInstalled: { workKey in await offline.contains(workKey: workKey) },
            local: localNavigation,
            remote: remote,
            isOffline: isOffline
        )
        let searchCache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Maktabah/SefariaSearch/v1", isDirectory: true)
        let offlineSearch = SefariaOfflineSearchStore(packages: packages, cache: searchCache)
        self.offlineSearch = offlineSearch
        self.search = SefariaHybridSearchStore(local: offlineSearch, remote: remote,
                                              isOffline: isOffline)
        self.remote = remote
        self.offline = offline
        self.packages = packages
        self.navigation = navigation
        self.relationships = SefariaHybridRelationshipsStore(offline: offline, remote: remote, isOffline: isOffline)
        self.catalog = SefariaHybridCatalogStore(remote: remote, packages: packages, offline: offline,
                                                 isOffline: isOffline)
        self.hybrid = SefariaHybridStore(offline: offline, remote: remote, navigation: navigation, isOffline: isOffline)
    }

    func register() {
        register(with: .shared)
    }

    func register(with coordinator: BackendCoordinator) {
        coordinator.register(LibraryBackendRegistration(
            id: .sefaria,
            sourceDescription: String(localized: "Read from Sefaria downloads first, with cloud fallback when needed."),
            capabilities: [.catalog, .reading, .navigation, .search, .links, .versions, .offlineLibrary, .workMetadata],
            catalog: catalog,
            text: hybrid,
            navigation: navigation,
            search: search,
            authors: nil,
            metadata: relationships,
            workMetadata: navigation,
            relationships: relationships,
            offline: packages,
            offlineWorks: packages,
            usesNativeMaktabahDataPath: false,
            invalidateTransientState: { [remote = self.remote, offline = self.offline,
                hybrid = self.hybrid, packages = self.packages, search = self.search] in
                await search.clearTransientState()
                await packages.cancelInstall()
                await remote.clearTransientState()
                await offline.clearTransientState()
                await hybrid.clearTransientState()
            }
        ))
    }
}
