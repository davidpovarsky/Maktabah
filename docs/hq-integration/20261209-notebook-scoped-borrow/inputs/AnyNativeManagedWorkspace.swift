import Foundation
import PinkhaAnyHost
import PinkhaAnyEngine
import PinkhaAnyUI

/// The custom workspace mounted by the existing Any account/Space root. It
/// retains the original native service and presentation lifetime, not an engine.
@MainActor
public final class AnyNativeManagedWorkspace {
    public let scope: AnyManagedDocumentTransport.Scope
    public let displayName: String
    public var isCurrent: Bool { active && lifetime.isActive }
    private let service: AnyManagedWorkspaceService
    private let lifetime: AnyUIPresentationLifetime
    private let recovery: AnyNativeLibraryRecovery?
    private let journalNetworkID: String?
    private let selectedApplication: AnyNativeApplication?
    private let selectedWorkspaceOwner: AnyNativeWorkspaceOwner?
    private let closeWorkspace: @MainActor () async -> Void
    private var active = true
    private var calls: [UUID: @Sendable () -> Void] = [:]
    private var drainWaiters: [CheckedContinuation<Void, Never>] = []
    private var registration: UUID?

    init(service: AnyManagedWorkspaceService, displayName: String,
         lifetime: AnyUIPresentationLifetime,
         recovery: AnyNativeLibraryRecovery? = nil,
         expectedNetworkID: String? = nil,
         selectedApplication: AnyNativeApplication? = nil,
         selectedWorkspaceOwner: AnyNativeWorkspaceOwner? = nil,
         closeWorkspace: @escaping @MainActor () async -> Void) throws {
        self.scope = service.scope
        self.service = service
        self.displayName = displayName
        self.lifetime = lifetime
        if let recovery {
            guard Data(recovery.workspace.accountID.utf8) == Data(service.scope.accountID.utf8),
                  Data(recovery.workspace.spaceID.utf8) == Data(service.scope.spaceID.utf8),
                  let expectedNetworkID, !expectedNetworkID.isEmpty else {
                throw AnyHostError.wrongWorkspace
            }
        } else if expectedNetworkID != nil {
            throw AnyHostError.wrongWorkspace
        }
        if selectedApplication != nil {
            guard let selectedWorkspaceOwner, recovery != nil, expectedNetworkID != nil,
                  selectedWorkspaceOwner.session.generation == service.scope.generation,
                  Data(selectedWorkspaceOwner.session.engineStartedAt.utf8) == Data(service.scope.engineStartedAt.utf8),
                  Data(selectedWorkspaceOwner.workspace.accountID.utf8) == Data(service.scope.accountID.utf8),
                  Data(selectedWorkspaceOwner.workspace.spaceID.utf8) == Data(service.scope.spaceID.utf8) else {
                throw AnyHostError.wrongWorkspace
            }
        } else if selectedWorkspaceOwner != nil {
            throw AnyHostError.wrongWorkspace
        }
        self.selectedApplication = selectedApplication
        self.selectedWorkspaceOwner = selectedWorkspaceOwner
        self.recovery = recovery
        self.journalNetworkID = expectedNetworkID
        self.closeWorkspace = closeWorkspace
        registration = try lifetime.register(revoke: { [weak self] in self?.revoke() },
                                              drain: { [weak self] in await self?.drain() })
    }

    /// Attaches an embeddable document host to an already connected original
    /// Any owner. No RootView, library renderer, second account/session/runtime,
    /// or new document store is required. Keep one recovery owner for this
    /// account/Space and reuse it across mounts and same-account run restarts.
    /// Revoke/drain the supplied presentation lifetime before closing the parent.
    public static func attach(
        owner: AnyNativeWorkspaceOwner,
        recovery: AnyNativeLibraryRecovery,
        lifetime: AnyUIPresentationLifetime,
        expectedNetworkID: String,
        displayName: String = "",
        closeWorkspace: @escaping @MainActor () async -> Void
    ) async throws -> AnyNativeManagedWorkspace {
        try lifetime.requireActive()
        try recovery.requireWorkspace(owner.workspace)
        let service = try await AnyManagedWorkspaceService.attach(
            client: owner.client, session: owner.session, journal: owner.journal,
            objects: owner.objects, blocks: owner.blocks,
            expectedNetworkID: expectedNetworkID)
        try Task.checkCancellation()
        try lifetime.requireActive()
        guard service.scope.generation == owner.session.generation,
              Data(service.scope.engineStartedAt.utf8) == Data(owner.session.engineStartedAt.utf8) else {
            throw AnyHostError.engineRestarted
        }
        return try AnyNativeManagedWorkspace(service: service, displayName: displayName,
            lifetime: lifetime, recovery: recovery, expectedNetworkID: expectedNetworkID,
            closeWorkspace: closeWorkspace)
    }

    /// Each SDK operation re-enters this same owner's cancellation/drain slot
    /// and borrows its existing structural journal. Await all work inside the
    /// callback; retain neither service/journal/adapter nor detached tasks.
    /// Swift does not enforce that cooperative borrowing rule in the type.
    /// A late cancellation/owner failure can follow a committed native write:
    /// retain its original durable intent and reconcile; never allocate a new ID.
    public func performEditorOperation<Value: Sendable>(
        _ operation: @escaping @Sendable (
            AnyManagedWorkspaceService, AnyStructuralIntentJournal
        ) async throws -> Value
    ) async throws -> Value {
        try requireCurrent()
        guard let recovery, let journalNetworkID else {
            throw AnyEngineError.invalidOperation("managed editor recovery owner unavailable")
        }
        let workspace = recovery.workspace
        return try await perform { service in
            try await service.validate()
            return try await recovery.withStructuralIntentJournal(
                workspace: workspace, networkID: journalNetworkID
            ) { journal in
                try await service.validate()
                return try await operation(service, journal)
            }
        }
    }

    /// Explicit selected borrow of the SAME service, recovery journal and live
    /// workspace. Root presentation configuration merely retains the original
    /// application/owner; only its genuine binder can issue the opaque token.
    /// Authorization is independent and required on every borrow. Keep the
    /// three values inside this fully awaited callback, as for the ordinary
    /// editor borrow. SDK per-family capability/ACL/ACK checks remain in force.
    public func performSelectedEditorOperation<Value: Sendable>(
        authorize: @escaping @Sendable () async throws -> Void,
        _ operation: @escaping @Sendable (
            AnyManagedWorkspaceService, AnyStructuralIntentJournal,
            AnyManagedExperimentalStructuralOwner
        ) async throws -> Value
    ) async throws -> Value {
        try requireCurrent()
        guard let selectedApplication, let selectedWorkspaceOwner else {
            throw AnyManagedStructuralWriterSelectionError.disabledSelection
        }
        return try await performEditorOperation { service, journal in
            let selected = try await selectedApplication.bindManagedExperimentalStructuralOwner(
                expectedOwner: selectedWorkspaceOwner, authorize: authorize)
            try Task.checkCancellation()
            try await service.validate()
            return try await operation(service, journal, selected)
        }
    }

    /// Consumer revocation runs synchronously before this root starts draining.
    /// Consumers should not await these same native operations from their drain.
    @discardableResult
    public func register(revoke: @escaping @MainActor () -> Void,
                         drain: @escaping @MainActor () async -> Void) throws -> UUID {
        try requireCurrent()
        return try lifetime.register(revoke: revoke, drain: drain)
    }

    public func unregister(_ token: UUID) { lifetime.unregister(token) }

    public func validate() async throws {
        try await perform { service in try await service.validate() }
    }

    public func request(method: String, path: [String], body: Data?) async throws -> Data {
        try await perform { service in try await service.request(method: method, path: path, body: body) }
    }

    public func list(after cursor: String? = nil) async throws -> AnyManagedWorkspacePage {
        try await perform { service in try await service.list(after: cursor) }
    }

    public func create(creationID: UUID, title: String,
                       initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt {
        try await perform { service in
            try await service.create(creationID: creationID, title: title, initialParagraph: initialParagraph)
        }
    }

    public func reconcile(creationID: UUID, title: String,
                          initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt? {
        try await perform { service in
            try await service.reconcile(creationID: creationID, title: title, initialParagraph: initialParagraph)
        }
    }

    public func creationRecovery(creationID: UUID) async throws -> AnyManagedWorkspaceCreationRecovery {
        try await perform { service in try await service.creationRecovery(creationID: creationID) }
    }

    public func resumeOriginalCreation(creationID: UUID, title: String,
                                       initialParagraph: String) async throws -> AnyManagedWorkspaceCreationReceipt {
        try await perform { service in
            try await service.resumeOriginalCreation(creationID: creationID, title: title,
                                                     initialParagraph: initialParagraph)
        }
    }

    public func pendingCreations() async throws -> [AnyManagedWorkspacePendingCreation] {
        try await perform { service in try await service.pendingCreations() }
    }

    /// Call only after the consumer has resolved ordinary dirty/pending navigation.
    /// Forced background/sign-out revocation belongs to the existing root and
    /// bypasses consumer prompts. This close is deliberately outside perform:
    /// putting a close inside its own drain would create a dependency cycle.
    public func requestClose() async { await closeWorkspace() }

    func perform<Value: Sendable>(
        _ operation: @escaping @Sendable (AnyManagedWorkspaceService) async throws -> Value
    ) async throws -> Value {
        try requireCurrent()
        try Task.checkCancellation()
        let id = UUID(), service = service
        let work = Task<Value, Error> { try await operation(service) }
        calls[id] = { work.cancel() }
        defer { finish(id) }
        do {
            let value = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: { work.cancel() }
            try Task.checkCancellation()
            // No suspension between this MainActor owner check and delivery.
            try requireCurrent()
            return value
        } catch {
            if isCurrent, Self.revokesWorkspace(error) {
                lifetime.revoke()
                // Root close drains this call after its terminal throw. It does
                // not run inside this operation's own awaited task.
                Task { @MainActor in await closeWorkspace() }
            }
            throw error
        }
    }

    private func requireCurrent() throws {
        guard isCurrent else { throw AnyHostError.sessionClosed }
    }

    private func revoke() {
        guard active else { return }
        active = false
        for cancel in calls.values { cancel() }
    }

    private func drain() async {
        revoke()
        if !calls.isEmpty {
            await withCheckedContinuation { drainWaiters.append($0) }
        }
    }

    private func finish(_ id: UUID) {
        calls.removeValue(forKey: id)
        if calls.isEmpty {
            let waiters = drainWaiters
            drainWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
    }

    private static func revokesWorkspace(_ error: any Error) -> Bool {
        switch error {
        case AnyHostError.sessionClosed, AnyHostError.engineRestarted, AnyHostError.wrongWorkspace,
             AnyEngineError.accountChanged:
            return true
        case AnyEngineError.http(let status, let code):
            // A reader/writer downgrade may require reopening as a reader. Never
            // keep old account content mounted after native authority is refused.
            return status == 401 || status == 403 || code.hasPrefix("auth.binding")
        default:
            return false
        }
    }
}
