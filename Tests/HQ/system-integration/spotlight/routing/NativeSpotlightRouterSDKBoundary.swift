#if os(iOS)
import Foundation
import UIKit
import Combine
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

// Compile-only declarations of original application owners. These bodies must
// never execute. They do not stand in for native UI, providers or route receipts
// in acceptance. The integrated original app target owns those separate gates.
@MainActor final class iOSNavigationManager {
    struct AlertMessage { let title: String; let message: String }
    var alertMessage: AlertMessage?
}

@MainActor final class BackendCoordinator: ObservableObject {
    static var shared: BackendCoordinator { fatalError("SDK declaration boundary") }
    @Published private(set) var activeBackendID: BackendID = .otzaria
    @Published private(set) var generation: UInt64 = 0
    var isTransitioning: Bool { fatalError("SDK declaration boundary") }
    func catalog(for backend: BackendID, forceRefresh: Bool = false) async throws -> [LibraryCatalogNode] {
        fatalError("SDK declaration boundary")
    }
    func catalog(forceRefresh: Bool = false) async throws -> [LibraryCatalogNode] {
        fatalError("SDK declaration boundary")
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        fatalError("SDK declaration boundary")
    }
    func commitCheckedAsync(_ backendID: BackendID, beforeCommit: () throws -> Void = {},
                            publish: () -> Void = {}) async throws {
        fatalError("SDK declaration boundary")
    }
}

actor QualifiedLocatorStore {
    struct HistoryEntry: Sendable { let locator: TextLocator }
    static var shared: QualifiedLocatorStore { fatalError("SDK declaration boundary") }
    func entries() -> [HistoryEntry] { fatalError("SDK declaration boundary") }
}

enum ITorahSharedContainer {
    static var chavrusaTextAppGroupIdentifier: String { fatalError("SDK declaration boundary") }
}

enum MaktabahNativeSceneProjection { enum Surface { case library } }
@MainActor final class MaktabahNativeWindowObservation {
    func validate() throws -> UIWindow { fatalError("SDK declaration boundary") }
}
@MainActor final class MaktabahNativeLibraryQueryBinding {
    struct CanonicalScope {
        let record: NativeLibraryQueryIntentService.ScopeRecord
        let validate: @MainActor () throws -> Void
    }
    var isAvailable: Bool { fatalError("SDK declaration boundary") }
    func prepareCanonicalCategory(backend: BackendID, path: [String],
                                  validateRequest: @MainActor () throws -> Void) throws -> CanonicalScope {
        fatalError("SDK declaration boundary")
    }
}
@MainActor final class MaktabahNativeSceneSession {
    var sceneID: UIStableID { fatalError("SDK declaration boundary") }
    var mounted: Bool { fatalError("SDK declaration boundary") }
    var foreground: Bool { fatalError("SDK declaration boundary") }
    var libraryQueryBinding: MaktabahNativeLibraryQueryBinding? { fatalError("SDK declaration boundary") }
    func retainOriginalWindowObservation() throws -> MaktabahNativeWindowObservation {
        fatalError("SDK declaration boundary")
    }
    func isPresentationReady(for destination: UIDestinationID) -> Bool { fatalError("SDK declaration boundary") }
    func surface(_ kind: MaktabahNativeSceneProjection.Surface) throws -> NativeSurfaceState? {
        fatalError("SDK declaration boundary")
    }
}
@MainActor final class MaktabahNativeRoutingComposition {
    static var shared: MaktabahNativeRoutingComposition { fatalError("SDK declaration boundary") }
    func sessionForSystemNavigation(manager: iOSNavigationManager, until end: UInt64) async throws
        -> MaktabahNativeSceneSession { fatalError("SDK declaration boundary") }
    func systemNavigationSnapshot() throws -> ActionBackendSnapshot { fatalError("SDK declaration boundary") }
    func originalLibraryQueryService(sceneID: UIStableID? = nil) -> NativeLibraryQueryIntentService {
        fatalError("SDK declaration boundary")
    }
    func open(public intent: PublicNavigationSpecV2, manager: iOSNavigationManager,
              origin: ActionOrigin = .deepLink, until end: UInt64) async throws -> UISceneAcknowledgement {
        fatalError("SDK declaration boundary")
    }
}
#endif
