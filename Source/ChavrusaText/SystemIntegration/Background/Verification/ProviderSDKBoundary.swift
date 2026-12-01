// SDK-only provider boundary. Production service and models are compiled unchanged.
// This file is not shipped and no runtime success is asserted from these bodies.
import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore
@MainActor final class BackendCoordinator {
 static let selectionDefaultsKey = "activeLibraryBackend.v1"
 init(initialBackend: BackendID? = nil) {}
 func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] { fatalError() }
 func section(at locator: TextLocator) async throws -> LibraryTextSection { fatalError() }
 func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] { fatalError() }
}
@MainActor enum BackendComposition { static func registerAll(with coordinator: BackendCoordinator) {} }
@MainActor final class ActionBackendCoordinatorFacade: ActionBackendStatePort, ActionResolverDataPort, ActionSearchPort {
 func snapshot() async throws -> ActionBackendSnapshot { fatalError() }
 func report(for backend: ActionBackendID) async throws -> ActionBackendReport { fatalError() }
 func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment { fatalError() }
 func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] { fatalError() }
 func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> { fatalError() }
 func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef { fatalError() }
 func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage { fatalError() }
}
@MainActor enum ActionLiveBackendBridge {
 static func make(coordinator: BackendCoordinator) -> ActionBackendCoordinatorFacade { .init() }
}
final class OtzariaMaktabahBridge: Sendable {
 static let shared = OtzariaMaktabahBridge()
 func restoreDatabaseIfPossible() throws -> Bool { fatalError() }
}
enum ITorahSharedContainer {
 static let chavrusaTextAppGroupIdentifier = "group.com.davidpovarsky.chavrusatext"
 static var sharedRootOverride: URL? { nil }
 static var sharedRootURL: URL { URL(fileURLWithPath: "/sdk-check-only") }
 static func resolveSharedRootURL() throws -> URL { fatalError() }
}
enum ITorahSharedContainerError: Error { case appGroupUnavailable(String) }
enum ITorahStorageLock {
 static func tryWithLock<T>(name: String, block: () throws -> T) throws -> T? { fatalError() }
}
enum SefariaExportContract { static let currentSchema = "test" }
actor SefariaSDKCatalogProvider: LibraryCatalogSnapshotProviding {
 func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] { fatalError() }
 func catalogSnapshot(forceRefresh: Bool) async throws -> LibraryCatalogSnapshot { fatalError() }
}
@MainActor final class SefariaBackend {
 static let shared = SefariaBackend()
 let sharedStorageIsReady = true
 let catalog = SefariaSDKCatalogProvider()
}
@MainActor final class SefariaExpoLifecycleAdapter {
 static let shared = SefariaExpoLifecycleAdapter()
 func ensureHeadlessHostStarted() throws {}
}
actor SefariaRuntimeManager {
 static let shared = SefariaRuntimeManager()
 func ensureSearchReady(timeoutSeconds: Double) async throws {}
 func ensureCatalogReady(timeoutSeconds: Double) async throws {}
}

actor SefariaJSRPCBridge {
 static let shared = SefariaJSRPCBridge()
 var sessionEpoch: UInt64 { 0 }
 func call(method: String, paramsJson: String? = nil, generation: UInt64? = nil, timeoutMs: Int = 15000) async throws -> SefariaRPCResponse { fatalError() }
}
