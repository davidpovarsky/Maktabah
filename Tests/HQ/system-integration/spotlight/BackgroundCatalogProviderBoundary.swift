// Portable test boundary for platform/provider composition only.
// The production service, Action Core, Background Core, models and projection are
// compiled unchanged. The real Sefaria Hybrid catalog and JSON snapshot store
// also execute; only its remote, package and offline-index entry points are
// fixtures. No SQLite, network, App Groups, Apple SDK or Core Spotlight runtime
// acceptance is claimed.
import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore

enum CatalogFixtureError: Error { case providerFailed, appGroupUnavailable, assertion(String) }

final class CatalogAdmissionFixture: @unchecked Sendable {
    static let shared = CatalogAdmissionFixture()
    private let lock = NSLock()
    private var groupAvailable = true
    private var databaseRestored = true

    func configure(groupAvailable: Bool = true, databaseRestored: Bool = true) {
        lock.lock(); defer { lock.unlock() }
        self.groupAvailable = groupAvailable
        self.databaseRestored = databaseRestored
    }
    func root() throws -> URL {
        lock.lock(); defer { lock.unlock() }
        guard groupAvailable else { throw CatalogFixtureError.appGroupUnavailable }
        return URL(fileURLWithPath: "/portable-provider-boundary")
    }
    func restored() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return databaseRestored
    }
}

@MainActor enum CatalogProviderFixture {
    static var nodes: [LibraryCatalogNode] = []
    static var generation: UInt64 = 0
    static var calls = 0
    static var remoteCalls = 0
    static var installedWorks: Set<String> = []
    static var offlineIndexes: [String: SefariaOfflineIndexDTO] = [:]
    static var operation: (@MainActor (BackendID) async throws -> [LibraryCatalogNode])?
    static var directory = newDirectory()
    static var temporaryDirectories: [URL] = []

    static func newDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("maktabah-catalog-fixture-" + UUID().uuidString, isDirectory: true)
    }
    static func reset() {
        nodes = []; generation = 0; calls = 0; remoteCalls = 0; operation = nil
        installedWorks = []; offlineIndexes = [:]
        CatalogAdmissionFixture.shared.configure()
        directory = newDirectory()
        temporaryDirectories.append(directory)
        SefariaBackend.shared.reset(directory: directory)
    }
    static func remoteCatalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] {
        remoteCalls += 1
        if let operation { return try await operation(.sefaria) }
        return nodes
    }
    static func offlineIndex(for work: String) throws -> SefariaOfflineIndexDTO {
        guard let index = offlineIndexes[work] else { throw CatalogFixtureError.providerFailed }
        return index
    }
    static func cleanup() {
        for directory in temporaryDirectories { try? FileManager.default.removeItem(at: directory) }
        temporaryDirectories = []
    }
}

@MainActor final class BackendCoordinator {
    static let selectionDefaultsKey = "activeLibraryBackend.v1"
    let backend: BackendID
    init(initialBackend: BackendID? = nil) { backend = initialBackend ?? .otzaria }
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        precondition(backend == self.backend)
        CatalogProviderFixture.calls += 1
        if backend == .sefaria {
            return try await SefariaBackend.shared.catalog.catalog(forceRefresh: false)
        }
        if let operation = CatalogProviderFixture.operation { return try await operation(backend) }
        return CatalogProviderFixture.nodes
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        fatalError("not part of the catalog regression")
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        fatalError("not part of the catalog regression")
    }
}
@MainActor enum BackendComposition {
    static func registerAll(with coordinator: BackendCoordinator) {}
}

@MainActor final class ActionBackendCoordinatorFacade:
    ActionBackendStatePort, ActionResolverDataPort, ActionSearchPort {
    let coordinator: BackendCoordinator
    init(coordinator: BackendCoordinator) { self.coordinator = coordinator }
    func snapshot() async throws -> ActionBackendSnapshot {
        .init(backend: ActionAppIdentityBridge.actionBackend(coordinator.backend),
              generation: CatalogProviderFixture.generation)
    }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport {
        fatalError("not part of the catalog regression")
    }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        fatalError("not part of the catalog regression")
    }
    func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] {
        fatalError("not part of the catalog regression")
    }
    func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        fatalError("not part of the catalog regression")
    }
    func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        fatalError("not part of the catalog regression")
    }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage {
        fatalError("not part of the catalog regression")
    }
}
@MainActor enum ActionLiveBackendBridge {
    static func make(coordinator: BackendCoordinator,
                     legacyNetwork: (@Sendable () async -> ActionReadinessEvidence)? = nil) -> ActionBackendCoordinatorFacade {
        .init(coordinator: coordinator)
    }
}
final class OtzariaMaayanotBridge: Sendable {
    static let shared = OtzariaMaayanotBridge()
    func restoreDatabaseIfPossible() throws -> Bool { CatalogAdmissionFixture.shared.restored() }
}
enum ITorahSharedContainer {
    static func resolveSharedRootURL() throws -> URL { try CatalogAdmissionFixture.shared.root() }
}
@MainActor enum MaayanotUserDataEnvironment {
    static func activateOriginalSharedState(mayMigrate: Bool) throws {}
}
@MainActor final class SefariaBackend {
    static let shared = SefariaBackend()
    let sharedStorageIsReady = true
    let remote = SefariaRemoteStore()
    var snapshot: SefariaCatalogSnapshotStore
    var catalog: SefariaHybridCatalogStore

    private init() {
        let snapshot = SefariaCatalogSnapshotStore(directory: CatalogProviderFixture.directory)
        self.snapshot = snapshot
        catalog = SefariaHybridCatalogStore(remote: SefariaRemoteStore(),
            packages: SefariaPackageManager(), offline: SefariaOfflineStore(), snapshot: snapshot)
    }
    func reset(directory: URL) {
        let snapshot = SefariaCatalogSnapshotStore(directory: directory)
        self.snapshot = snapshot
        catalog = SefariaHybridCatalogStore(remote: SefariaRemoteStore(),
            packages: SefariaPackageManager(), offline: SefariaOfflineStore(), snapshot: snapshot)
    }
}
actor SefariaRemoteStore {
    func observeSearchService(timeout: TimeInterval = 2) async throws -> Bool {
        fatalError("not part of the catalog regression")
    }
    func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] {
        try await CatalogProviderFixture.remoteCatalog(forceRefresh: forceRefresh)
    }
}
actor SefariaPackageManager {
    func installedWorkKeys() async -> Set<String> { await CatalogProviderFixture.installedWorks }
}
actor SefariaOfflineStore {
    func index(for work: String) async throws -> SefariaOfflineIndexDTO {
        try await CatalogProviderFixture.offlineIndex(for: work)
    }
}
struct SefariaRPCError: Error { let code: String }
@MainActor final class SefariaExpoLifecycleAdapter {
    static let shared = SefariaExpoLifecycleAdapter()
    func ensureHeadlessHostStarted() throws {}
}
actor SefariaRuntimeManager {
    static let shared = SefariaRuntimeManager()
    func ensureSearchReady(timeoutSeconds: Double) async throws {}
    func ensureCatalogReady(timeoutSeconds: Double) async throws {}
}
enum SefariaEmbeddedSharedStorage {
    static func verifyRuntimePaths() async throws {}
}

#if os(Linux)
// Localization is an unavailable Foundation SDK surface on this portable host.
// Only diagnostic labels cross this boundary; no catalog behavior does.
extension String {
    init(localized: String, table: String? = nil) { self = localized }
}
#endif
