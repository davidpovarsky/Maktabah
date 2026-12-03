#if os(iOS) && !MAKTABAH_EXTENSION
import Foundation
import Observation

/// App-only registrations on actual original workspace owners. The registry
/// tracks observer lifetimes/errors, never copies or persists workspace data.
@MainActor @Observable
final class MaktabahHanlinConnectionLifecycle {
    static let shared = MaktabahHanlinConnectionLifecycle()
    private(set) var errorMessage: String?
    @ObservationIgnored private var registrations: [ObjectIdentifier: Registration] = [:]

    /// Called immediately after the original store.attach succeeds. Register
    /// each actual owner, including DEBUG's separate Store instances; never
    /// replace another window's observer or construct a second workspace owner.
    func start(observing owner: StudyWorkspaceStore) throws {
        registrations = registrations.filter { $0.value.owner != nil }
        let id = ObjectIdentifier(owner)
        let registration: Registration
        if let existing = registrations[id] { registration = existing }
        else {
            registration = Registration(owner: owner, changed: { [weak self] in self?.updateError() },
                retired: { [weak self] in self?.registrations.removeValue(forKey: id); self?.updateError() })
            registrations[id] = registration
        }
        defer { updateError() }
        try registration.start()
    }

    func retry() {
        for registration in Array(registrations.values) { try? registration.start() }
        updateError()
    }

    private func updateError() {
        errorMessage = registrations.values.contains { $0.failed }
            ? String(localized: "Saved model access could not be updated. Unlock this device and retry.", table: "SystemIntegration")
            : nil
    }

    @MainActor private final class Registration: StudyWorkspaceSnapshotObserver {
        weak var owner: StudyWorkspaceStore?
        private var token: UUID?
        private var context: Context?
        private var reconciled = false
        private(set) var failed = false
        private let changed: @MainActor () -> Void
        private let retired: @MainActor () -> Void

        private struct Context: Equatable {
            let dataProfile: String
            let dataProfileVersion: Int
            let workspaceTestingNamespace: String?
            static func current() throws -> Self {
                let profile = try MaktabahHanlinConnectionScope.activeDataProfile()
                return try .init(dataProfile: profile.id, dataProfileVersion: profile.version,
                    workspaceTestingNamespace: MaktabahHanlinConnectionScope.currentWorkspaceTestingNamespace())
            }
        }

        private struct Membership: Hashable {
            let profile: UUID
            let group: UUID
        }

        init(owner: StudyWorkspaceStore, changed: @escaping @MainActor () -> Void,
             retired: @escaping @MainActor () -> Void) {
            self.owner = owner
            self.changed = changed
            self.retired = retired
            token = owner.observeSnapshotPublication(self)
        }

        func start() throws {
            // Missing/unloaded/error snapshots never revoke anything. Keep a
            // failed setup eligible for another genuine owner publication/retry.
            guard !reconciled, let owner, owner.loadError == nil, let snapshot = owner.snapshot else { return }
            do { try reconcile(snapshot); failed = false }
            catch { failed = true; reconciled = false; throw MaktabahHanlinFailure.unavailable }
        }

        func workspaceSnapshotWillPublish(before: StudyWorkspaceSnapshot?, after: StudyWorkspaceSnapshot) {
            guard let owner, owner.loadError == nil else { return }
            let previous = before.map { Set($0.groups.map { Membership(profile: $0.profileID, group: $0.id) }) }
            let next = Set(after.groups.map { Membership(profile: $0.profileID, group: $0.id) })
            guard !reconciled || previous != next else { return }
            // This is the original Store's already validated and persisted
            // publication. Focus, mounting, tabs and backend changes do not revoke.
            do { try reconcile(after); failed = false }
            catch { failed = true; reconciled = false }
            changed()
        }

        func workspaceSnapshotDidPublish(_ snapshot: StudyWorkspaceSnapshot) { }

        func workspaceSnapshotOwnerDidRetire() {
            token = nil
            owner = nil
            retired()
            // A window/Store ending its lifetime is not a deletion of its grant.
        }

        private func reconcile(_ snapshot: StudyWorkspaceSnapshot) throws {
            try snapshot.validate() // rejects empty/uninitialized or corrupt state
            let current = try Context.current()
            if let context {
                guard context == current else { throw MaktabahHanlinFailure.invalidScope }
            } else { context = current }
            let membership = Set(snapshot.groups.map { Membership(profile: $0.profileID, group: $0.id) })
            for scope in try MaktabahHanlinConnections.savedScopes() {
                guard scope.dataProfile == current.dataProfile,
                      scope.dataProfileVersion == current.dataProfileVersion,
                      scope.workspaceTestingNamespace == current.workspaceTestingNamespace,
                      let profile = UUID(uuidString: scope.namespace.account),
                      let group = UUID(uuidString: scope.namespace.workspace) else {
                    throw MaktabahHanlinFailure.invalidScope
                }
                if !membership.contains(.init(profile: profile, group: group)) {
                    try MaktabahHanlinConnections.disable(scope)
                }
            }
            // SDK clear failures must never leave this true: a retry rereads the
            // same original owner snapshot and repeats idempotent SDK clears.
            reconciled = true
        }

        isolated deinit {
            if let token { owner?.removeSnapshotPublicationObserver(token) }
        }
    }
}
#endif
