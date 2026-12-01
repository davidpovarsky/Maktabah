// Portable test boundary for platform/provider composition only.
// The production service, Action Core, Background Core, models and projection are
// compiled unchanged. This file does not execute SQLite, Sefaria, App Groups,
// Apple SDK APIs, or Core Spotlight and makes no native-runtime acceptance claim.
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
    static var operation: (@MainActor (BackendID) async throws -> [LibraryCatalogNode])?

    static func reset() {
        nodes = []; generation = 0; calls = 0; operation = nil
        CatalogAdmissionFixture.shared.configure()
    }
}

@MainActor final class BackendCoordinator {
    static let selectionDefaultsKey = "activeLibraryBackend.v1"
    let backend: BackendID
    init(initialBackend: BackendID? = nil) { backend = initialBackend ?? .otzaria }
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        precondition(backend == self.backend)
        CatalogProviderFixture.calls += 1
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
    static func make(coordinator: BackendCoordinator) -> ActionBackendCoordinatorFacade {
        .init(coordinator: coordinator)
    }
}
final class OtzariaMaktabahBridge: Sendable {
    static let shared = OtzariaMaktabahBridge()
    func restoreDatabaseIfPossible() throws -> Bool { CatalogAdmissionFixture.shared.restored() }
}
enum ITorahSharedContainer {
    static func resolveSharedRootURL() throws -> URL { try CatalogAdmissionFixture.shared.root() }
}
@MainActor enum MaktabahUserDataEnvironment {
    static func activateOriginalSharedState(mayMigrate: Bool) throws {}
}
@MainActor final class SefariaBackend {
    static let shared = SefariaBackend()
    let sharedStorageIsReady = true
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
