import Foundation
import Combine
import Synchronization
import Dispatch
#if canImport(Darwin)
import Darwin
#endif

// These declarations and owner methods are inserted verbatim from the pinned originals.
__ORIGINAL_VALUE_TYPES__

__ORIGINAL_STORAGE_ERROR__
__ORIGINAL_APP_GROUP_IDENTIFIERS__
__ORIGINAL_DATA_COMPONENT__
__ORIGINAL_PROFILE_STORAGE__

// Unreachable fallback boundary: every filesystem call must use the original
// sharedRootOverride hook set to a newly created private test directory.
enum AppConfig {
    static var appSupportDir: URL? {
        preconditionFailure("The original private sharedRootOverride must be installed before any storage call")
    }
}

enum ITorahSharedContainer: Sendable {
__ORIGINAL_SHARED_CONTAINER_MEMBERS__
}

// Complete original NSLock + Darwin flock implementation; no lock double.
__ORIGINAL_STORAGE_LOCK__

final class FixtureBookmarkObservation: @unchecked Sendable {
    private let value = Mutex<UUID?>(nil)
    func observedSelectionRevision() -> UUID? { value.withLock { $0 } }
}

final class OtzariaDatabaseAccessController: @unchecked Sendable {
    static let shared = OtzariaDatabaseAccessController()
__ORIGINAL_SELECTION_SOURCE__
__ORIGINAL_SELECTION_OBSERVATION__
    private let selectionLock = NSLock()
    private var selectedURL: URL?
    private var selectedSource: Source?
    private var selectionRevision: UInt64 = 0
    private var selectedBookmarkRevision: UUID?
    private let bookmarkStore = FixtureBookmarkObservation()
__ORIGINAL_SELECTION_GETTERS__
__ORIGINAL_OBSERVE_SELECTION__
__ORIGINAL_PUBLISH_SELECTION__
    // Boundary: the real picker/restore validates files and persists bookmarks
    // before this original publication. This fixture never claims that admission.
    func fixtureSelect(_ url: URL?, source: Source? = .managedInternal) {
        publishSelection(url: url, source: url == nil ? nil : source)
    }
}

final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let accessController = OtzariaDatabaseAccessController.shared
__ORIGINAL_BRIDGE_GETTERS__
}

enum OtzariaDataProfileRegistry {
__ORIGINAL_PRODUCTION_ID__
    // The production registry is process-fixed; no mutable-profile case is invented.
    static var activeProfileID: String { productionID }
}

final class OtzariaSearchIndexManager: @unchecked Sendable {
    static let shared = OtzariaSearchIndexManager()
__ORIGINAL_INDEX_PATHS__
__ORIGINAL_FINGERPRINT__
__ORIGINAL_CLEAR_INDEX__
}

final class OtzariaTantivySearchRepository: @unchecked Sendable {
    static let shared = OtzariaTantivySearchRepository()
    private let observations = Mutex<[String]>([])
    // Boundary only: record the original invalidation call without creating an engine.
    func invalidate(databasePath: String) { observations.withLock { $0.append(databasePath) } }
    func fixtureReset() { observations.withLock { $0.removeAll() } }
    func fixturePaths() -> [String] { observations.withLock { $0 } }
}

// Declared recovery dependency boundary used only by exclusion controls.
// Any entry is a test failure; no storage preparation or recovery is simulated.
struct OtzariaSearchArtifactStorage: Sendable {
    init() throws {}
}
struct FixtureRecoveryBoundary: Sendable {
    func recover(databasePath: String, storage: OtzariaSearchArtifactStorage) throws {
        preconditionFailure("A held removal entered the physical recovery boundary")
    }
}

actor OtzariaSearchArtifactService {
    static let shared = OtzariaSearchArtifactService()
__ORIGINAL_PROGRESS_ALIAS__
    private var installTask: Task<UInt64, Error>?
__ORIGINAL_REMOVAL_OWNER_FIELD__
    private let installer = FixtureRecoveryBoundary()
__ORIGINAL_SERVICE_INSTALL__
__ORIGINAL_SERVICE_CANCEL__
__ORIGINAL_SERVICE_REMOVE__
__ORIGINAL_SERVICE_RECOVERY__

    enum Outcome: Sendable {
        case success(UInt64)
        case failure(OtzariaSearchArtifactError)
    }
    struct Plan: Sendable {
        let hold: Bool
        let outcome: Outcome
        init(hold: Bool = false, outcome: Outcome = .success(42)) {
            self.hold = hold; self.outcome = outcome
        }
    }
    struct Facts: Codable, Sendable {
        let ownerActive: Bool
        let calls: Int
        let held: Bool
        let paths: [String]
        let cancellationObserved: Bool
    }
    private var plans: [Plan] = []
    private var calls = 0
    private var entered: Set<Int> = []
    private var enteredWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var callbacks: [Int: ProgressHandler] = [:]
    private var paths: [String] = []
    private var cancellationObserved = false

    func fixturePrepare(_ next: [Plan]) {
        precondition(installTask == nil && pending.isEmpty, "Prior original service owner is not closed")
        plans = next; calls = 0; entered = []; enteredWaiters = [:]
        callbacks = [:]; paths = []; cancellationObserved = false
    }
    func fixtureEntered(_ index: Int = 0) async {
        if entered.contains(index) { return }
        await withCheckedContinuation { enteredWaiters[index, default: []].append($0) }
    }
    func fixtureRelease(_ index: Int = 0) {
        guard let continuation = pending.removeValue(forKey: index) else {
            preconditionFailure("No owned performInstall boundary to release")
        }
        continuation.resume()
    }
    func fixtureEmit(_ value: OtzariaSearchArtifactProgress, index: Int = 0) {
        guard let callback = callbacks[index] else { preconditionFailure("No original callback was acquired") }
        callback(value)
    }
    func fixtureRemovalOwnershipActive() -> Bool {
#if REMOVAL_OWNER_CANDIDATE
        return isRemovingIndex
#else
        return false
#endif
    }
    func fixtureFacts() -> Facts {
        .init(ownerActive: installTask != nil, calls: calls, held: !pending.isEmpty,
              paths: paths, cancellationObserved: cancellationObserved)
    }

    // Declared boundary for download/extraction/activation. The complete original
    // public install owner, cancellation handler, fingerprint and task/defer run.
    // Success represents a completed original physical operation; no file is
    // claimed installed by this test, and only tiny owned fingerprint files exist.
    private func performInstall(databasePath: String,
                                validateContext: @escaping @Sendable () throws -> Void,
                                progress: @escaping ProgressHandler) async throws -> UInt64 {
        try validateContext()
        let index = calls; calls += 1
        precondition(index < plans.count, "Unexpected physical-operation boundary")
        let plan = plans[index]
        paths.append(databasePath)
        callbacks[index] = progress
        if plan.hold {
            await withCheckedContinuation { continuation in
                pending[index] = continuation
                entered.insert(index)
                for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
            }
        } else {
            entered.insert(index)
            for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
        }
        cancellationObserved = Task.isCancelled
        try validateContext()
        switch plan.outcome {
        case .success(let count): return count
        case .failure(let error): throw error
        }
    }
}

@MainActor final class FixturePageLedger {
    private(set) var invalidations: [UInt64] = []
    func invalidate(generation: UInt64) { invalidations.append(generation) }
}

@MainActor
final class OtzariaTextSearchViewModel: ObservableObject, @unchecked Sendable {
__ORIGINAL_VM_FIELDS__
    let originalPageLedger = FixturePageLedger()
__ORIGINAL_VM_IS_READY__
__ORIGINAL_VM_INVALIDATE_READINESS__
__ORIGINAL_VM_INSTALL__
__ORIGINAL_VM_REMOVE__

    // Original buildInfoDetail reaches the native engine. This declared
    // presentation boundary is not included in this owner/publication acceptance.
    private func buildInfoDetail() -> String? { "owned-build-info-boundary" }

    struct Snapshot: Equatable {
        let status: OtzariaSearchIndexStatus
        let isIndexing: Bool
        let isInstalling: Bool
        let error: String?
        let detail: String?
        let generation: Int
        var json: [String: Any] {
            ["status": String(reflecting: status), "isIndexing": isIndexing,
             "isInstalling": isInstalling, "error": error.map { $0 as Any } ?? NSNull(),
             "detail": detail.map { $0 as Any } ?? NSNull(), "generation": generation]
        }
    }
    func fixtureSnapshot() -> Snapshot {
        .init(status: status, isIndexing: isIndexing, isInstalling: isInstallingArtifact,
              error: errorMessage, detail: indexStatusDetail, generation: statusGeneration)
    }
}
