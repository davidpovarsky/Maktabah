import Foundation
import Synchronization

// The original protocol is compiled; acquisition is an owned continuation.
// This boundary never installs, removes, opens a database, calls RPC or accesses files.
__ORIGINAL_OFFLINE_PROTOCOL__

__ORIGINAL_OFFLINE_PROGRESS__

actor ControlledOfflineProvider: OfflineWorkProviding {
    struct Plan: Sendable {
        let keys: Set<String>
        let hold: Bool
        init(_ keys: Set<String>, hold: Bool = false) { self.keys = keys; self.hold = hold }
    }
    private let plans: [Plan]
    private var calls = 0
    private var held: [Int: CheckedContinuation<Set<String>, Never>] = [:]
    private var entered: Set<Int> = []
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var returnedCancellation: [Int: Bool] = [:]
    init(_ plans: [Plan]) { self.plans = plans }
    func installedWorkKeys() async -> Set<String> {
        let index = calls; calls += 1
        precondition(index < plans.count, "Unexpected provider boundary call")
        let plan = plans[index]
        let keys: Set<String>
        if plan.hold {
            keys = await withCheckedContinuation { continuation in
                held[index] = continuation
                entered.insert(index)
                for waiter in waiters.removeValue(forKey: index) ?? [] { waiter.resume() }
            }
        } else {
            entered.insert(index)
            for waiter in waiters.removeValue(forKey: index) ?? [] { waiter.resume() }
            keys = plan.keys
        }
        returnedCancellation[index] = Task.isCancelled
        return keys
    }
    func awaitEntered(_ index: Int = 0) async {
        if entered.contains(index) { return }
        await withCheckedContinuation { waiters[index, default: []].append($0) }
    }
    func release(_ index: Int = 0) {
        guard let continuation = held.removeValue(forKey: index) else {
            preconditionFailure("Owned provider continuation is missing")
        }
        continuation.resume(returning: plans[index].keys)
    }
    struct Facts: Codable, Sendable { let calls: Int; let held: Int; let returnedCancellation: [String: Bool] }
    func facts() -> Facts {
        .init(calls: calls, held: held.count,
              returnedCancellation: Dictionary(uniqueKeysWithValues: returnedCancellation.map { (String($0.key), $0.value) }))
    }
    func install(workKeys: Set<String>, progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws {
        preconditionFailure("Original install is not part of this controller boundary matrix")
    }
    func remove(workKeys: Set<String>) async throws { preconditionFailure("No removal is permitted") }
    func cancelWorkInstall() async { preconditionFailure("No installer is active") }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 100
    var providers: [BackendID: any OfflineWorkProviding] = [:]
    private var inFlightCancellations: [UUID: @Sendable () -> Void] = [:]
    private var resourceWitnesses: [BackendID: ResourceWitness] = [:]
__ORIGINAL_RESOURCE_WITNESS__
    func publishFixtureBackend(_ targetBackend: BackendID) {
__ORIGINAL_BACKEND_PUBLICATION__
    }
    func offlineWorkProvider() -> (any OfflineWorkProviding)? { providers[activeBackendID] }
}

final class NotificationRecorder: Sendable {
    private let state = Mutex<[String]>([])
    func append(_ notification: Notification) {
        let value = (notification.object as? BackendID)?.rawValue ?? "unexpected"
        state.withLock { $0.append(value) }
    }
    func events() -> [String] { state.withLock { $0 } }
}
