import Foundation

@MainActor
final class SefariaBackend {
    static let shared = SefariaBackend()

    let sharedStorageIsReady: Bool
    let remote: SefariaRemoteStore
    let offline: SefariaOfflineStore
    let packages: SefariaPackageManager
    let hybrid: SefariaHybridStore
    let navigation: SefariaHybridNavigationStore
    let relationships: SefariaHybridRelationshipsStore
    let catalog: SefariaHybridCatalogStore

    private var cleanup: Task<Void, Never>?

    private init() {
        let client = SefariaHTTPClient()
        let paths = SefariaOfflinePaths()
        sharedStorageIsReady = paths.sharedStorageIsReady
        let remote = SefariaRemoteStore(client: client)
        let offline = SefariaOfflineStore(paths: paths)
        let updates = SefariaUpdateManager(configuration: .production, client: client, paths: paths)
        let packages = SefariaPackageManager(client: client, paths: paths, updates: updates)
        let localNavigation = SefariaOfflineNavigationStore(offline: offline)
        let navigation = SefariaHybridNavigationStore(
            isInstalled: { workKey in await offline.contains(workKey: workKey) },
            local: localNavigation,
            remote: remote
        )
        self.remote = remote
        self.offline = offline
        self.packages = packages
        self.navigation = navigation
        self.relationships = SefariaHybridRelationshipsStore(offline: offline, remote: remote)
        self.catalog = SefariaHybridCatalogStore(remote: remote, packages: packages, offline: offline)
        self.hybrid = SefariaHybridStore(offline: offline, remote: remote, navigation: navigation)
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
            search: remote,
            authors: nil,
            metadata: remote,
            workMetadata: navigation,
            relationships: relationships,
            offline: packages,
            offlineWorks: packages,
            usesNativeMaayanotDataPath: false,
            willActivate: { [self] in cleanup?.cancel() },
            invalidateTransientState: { [self] in
                cleanup = Task {
                    await whileRetired(self.packages) { $0.installOperation(matching: nil)?.task.cancel() }
                    await whileRetired(self.remote) { $0.clearTransientState() }
                    await whileRetired(self.offline) { $0.clearTransientState() }
                    await whileRetired(self.hybrid) { $0.clearTransientState() }
                }
            }
        ))
    }
}

// Check after the actor hop so a quick return cannot cancel a new install or search.
private func whileRetired<Store: Actor>(_ store: isolated Store, _ clear: @Sendable (isolated Store) -> Void) {
    guard !Task.isCancelled else { return }
    clear(store)
}
