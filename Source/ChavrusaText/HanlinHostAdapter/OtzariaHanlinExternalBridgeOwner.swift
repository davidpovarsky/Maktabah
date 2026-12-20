#if os(iOS)
import Foundation
import SwiftUI
import HanlinHostContracts
import HanlinAgentCore
import HanlinExternalBridge
import HanlinExternalBridgeUI

/// Project only the current original routing identity. The result is the
/// requested target, never an assertion of entitlement.
enum OtzariaHanlinDeviceGrant {
    static func target(context: HanlinHostContext, bundleID: String?, device: String) throws -> HanlinBridgeHostGrant {
        guard let bundleID, bundleID.utf8.elementsEqual("com.davidpovarsky.chavrusatext".utf8),
              context.namespace.app.utf8.elementsEqual("otzaria".utf8) else { throw HanlinHostError.denied }
        return try HanlinBridgeHostGrant(service: "maayanot", appID: bundleID,
                                         deviceID: device, context: context)
    }

    static func transport(target: HanlinBridgeHostGrant, binding: HanlinBridgeAccountBinding,
                          gatewayURL: URL, credentials: any HanlinBridgeCredentialProvider) throws
    -> HanlinBridgeHTTPTransport {
        guard binding.hostGrant == target else { throw HanlinHostError.denied }
        return try HanlinBridgeHTTPTransport(gatewayURL: gatewayURL, credentials: credentials,
                                             accountBinding: binding)
    }
}

/// Only the Account deployment owner can provide current native access and
/// independently authenticated credentials. No credential is stored by the app.
@MainActor
final class OtzariaHanlinExternalDeployment {
    typealias Enrollment = @MainActor @Sendable (HanlinBridgeHostGrant) async throws
        -> (binding: HanlinBridgeAccountBinding, credentials: any HanlinBridgeCredentialProvider)
    let id: String
    let gatewayURL: URL
    let device: HanlinBridgeDeviceIdentity
    let scope: HanlinBridgeScopeDisplay
    let currentAccess: @MainActor @Sendable (HanlinHostSession) async throws -> HanlinExternalAccess
    let revokeCredentials: @Sendable () async throws -> Void
    private let enrollment: Enrollment
    private let validateOriginalAccount: @MainActor @Sendable () throws -> Void

    init(id: String, gatewayURL: URL, device: HanlinBridgeDeviceIdentity, scope: HanlinBridgeScopeDisplay,
         currentAccess: @escaping @MainActor @Sendable (HanlinHostSession) async throws -> HanlinExternalAccess,
         enrollment: @escaping Enrollment,
         revokeCredentials: @escaping @Sendable () async throws -> Void,
         validateOriginalAccount: @escaping @MainActor @Sendable () throws -> Void) throws {
        guard !id.isEmpty, id.utf8.count <= 256,
              !id.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw HanlinExternalBridgeError.invalidConfiguration }
        self.id = id
        self.gatewayURL = gatewayURL
        self.device = device
        self.scope = scope
        self.currentAccess = currentAccess
        self.enrollment = enrollment
        self.revokeCredentials = revokeCredentials
        self.validateOriginalAccount = validateOriginalAccount
        try validateOriginalAccount()
    }

    func validate() throws { try validateOriginalAccount() }

    func transport(for activation: HanlinExternalActivation) async throws -> HanlinBridgeHTTPTransport {
        try validate()
        let target = try OtzariaHanlinDeviceGrant.target(context: activation.session.context,
            bundleID: Bundle.main.bundleIdentifier, device: device.deviceID)
        let approved = try await enrollment(target)
        try Task.checkCancellation()
        try validate()
        guard activation.access.expiresAt > .now else { throw HanlinExternalBridgeError.expiredLease }
        return try OtzariaHanlinDeviceGrant.transport(target: target, binding: approved.binding,
            gatewayURL: gatewayURL, credentials: approved.credentials)
    }
}

/// Owns one dedicated external conversation registration at a time. Every
/// reconnect calls the ORIGINAL issuer for a fresh Session, while the original
/// adapter/dispatcher and their replay/budget ledger remain the same instances.
/// This object has no model, conversation storage, consent or domain engine.
@MainActor
final class OtzariaHanlinExternalAuthority {
    let conversationID: UUID
    let deployment: OtzariaHanlinExternalDeployment
    private let composition: MaktabahNativeRoutingComposition
    private weak var manager: iOSNavigationManager?
    private let sourceAnchor: MaktabahNativeRoutingComposition.HanlinSourcePreparation
    private var issuedSource: MaktabahNativeRoutingComposition.HanlinSourcePreparation?
    private let validateOwner: @MainActor @Sendable () throws -> Void
    private(set) var currentSession: HanlinHostSession?
    private(set) var host: OtzariaHanlinHostAdapter?
    private(set) var dispatcher: HanlinHostDispatcher?
    private var deliveredInitialSession = false
    private var closed = false
    private var epoch = UUID()
    private var activationTask: (id: UUID, task: Task<HanlinExternalActivation, any Error>)?
    private var drains: [UUID: Task<Void, any Error>] = [:]
    private var retirement: Task<Void, any Error>?

    init(conversationID: UUID, deployment: OtzariaHanlinExternalDeployment,
         composition: MaktabahNativeRoutingComposition, manager: iOSNavigationManager,
         source: MaktabahNativeRoutingComposition.HanlinSourcePreparation,
         validateOwner: @escaping @MainActor @Sendable () throws -> Void) {
        self.conversationID = conversationID
        self.deployment = deployment
        self.composition = composition
        self.manager = manager
        sourceAnchor = source
        self.validateOwner = validateOwner
    }

    func prepareInstallation() throws -> HanlinBridgeHostInstallation {
        guard host == nil, currentSession == nil, !closed else { throw HanlinHostError.staleContext }
        try validateSource()
        try issueOriginalSession(source: sourceAnchor)
        guard let host, let dispatcher else { throw HanlinHostError.staleContext }
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: dispatcher)
        let client = HanlinExternalBridgeClient(bridge: bridge, device: deployment.device,
            accountTransport: { [self] in try await transport(for: $0) },
            revokeCredentials: deployment.revokeCredentials)
        try validateSource()
        return HanlinBridgeHostInstallation(client: client,
            sessionProvider: { [self] in try await activation() },
            validateHost: { [self] in try validateSource() },
            invalidateExternalAuthority: { [self] in invalidateCurrentSession() },
            drainExternalAuthority: { [self] in try await retireAndDrain().value })
    }

    private func transport(for activation: HanlinExternalActivation) async throws -> HanlinBridgeHTTPTransport {
        let ticket = epoch
        try require(activation.session, ticket: ticket)
        let transport = try await deployment.transport(for: activation)
        try require(activation.session, ticket: ticket)
        return transport
    }

    /// Source validity does not require an active external registration. P3
    /// deliberately validates while the predecessor is retired and no successor
    /// has been issued. A supplied Session must still be this exact registration.
    func validateSource() throws {
        guard !closed else { throw HanlinHostError.staleContext }
        let ticket = epoch
        try validateOwner()
        guard !closed, ticket == epoch else { throw HanlinHostError.staleContext }
        try deployment.validate()
        guard !closed, ticket == epoch else { throw HanlinHostError.staleContext }
        guard let manager else { throw HanlinHostError.staleContext }
        let current = try composition.prepareHanlinSource(manager: manager, allowing: currentSession)
        defer { current.retire() }
        guard sourceAnchor.hasSameOriginalSource(as: current) else { throw HanlinHostError.staleContext }
        try current.validate(allowing: currentSession)
        if let session = currentSession {
            guard let issuedSource else { throw HanlinHostError.staleContext }
            try issuedSource.validate(allowing: session)
            try composition.validateHanlinHostSession(session)
        }
        guard !closed, ticket == epoch else { throw HanlinHostError.staleContext }
    }

    /// Synchronous revocation belongs to this exact issued registration. The
    /// original Composition's exact-session close cannot revoke a local successor.
    func invalidateCurrentSession() {
        epoch = UUID()
        activationTask?.task.cancel()
        guard let original = currentSession else { return }
        currentSession = nil
        issuedSource?.retire(); issuedSource = nil
        composition.closeHanlinHostSession(original)
        guard drains[original.id] == nil, let host else { return }
        drains[original.id] = Task { try await host.drainRetiredSession(original) }
    }

    /// Only terminal checked retirement permits another local or external owner.
    /// Retain a failed task: uncertainty cannot become success on recomposition.
    @discardableResult
    func retireAndDrain() -> Task<Void, any Error> {
        if let retirement { return retirement }
        closed = true
        let pending = activationTask?.task
        invalidateCurrentSession()
        sourceAnchor.retire()
        let task = Task { @MainActor [self] in
            if let pending { _ = await pending.result }
            try await drainOriginalSessions()
        }
        retirement = task
        return task
    }

    private func activation() async throws -> HanlinExternalActivation {
        try validateSource()
        guard activationTask == nil else { throw HanlinExternalBridgeError.staleRoute }
        let id = UUID()
        let task = Task { @MainActor [self] in
            do {
                if deliveredInitialSession || currentSession == nil {
                    guard let manager else { throw HanlinHostError.staleContext }
                    // A new preparation may observe a reactivated native scene,
                    // but it must still identify the exact original source.
                    // Retired preparations/Session IDs are never restored.
                    let next = try composition.prepareHanlinSource(manager: manager, allowing: currentSession)
                    guard sourceAnchor.hasSameOriginalSource(as: next) else {
                        next.retire(); throw HanlinHostError.staleContext
                    }
                    var adopted = false
                    defer { if !adopted { next.retire() } }
                    // This is the original native worker/receipt barrier, not
                    // just transport cancellation or a retired route response.
                    invalidateCurrentSessionForReconnect()
                    try await drainOriginalSessions()
                    try Task.checkCancellation()
                    try next.validate()
                    try issueOriginalSession(source: next)
                    adopted = true
                }
                guard let session = currentSession, let host else { throw HanlinHostError.staleContext }
                let ticket = epoch
                let grant = try await deployment.currentAccess(session)
                try require(session, ticket: ticket)
                let context = try await host.context(for: session)
                try require(session, ticket: ticket)
                guard context == session.context else { throw HanlinHostError.staleContext }
                let catalog = try await host.catalog(for: context)
                try require(session, ticket: ticket)
                guard catalog.context == session.context, session.context.selectionReferences.isEmpty,
                      try composition.hanlinCurrentWorkReadScope(for: session) == nil else {
                    throw HanlinHostError.denied
                }
                // No local name/schema copy. The original native metadata-only
                // binding and Core policy determine these actual current aliases.
                let aliases = try OtzariaHanlinHostAdapter.externalReadAliases(in: catalog)
                try require(session, ticket: ticket)
                let authorized = Set(grant.allowedAliases.map { Data($0.utf8) })
                let admitted = aliases.filter { authorized.contains(Data($0.utf8)) }
                guard grant.sessionID == session.id, grant.context == context,
                      grant.expiresAt.timeIntervalSinceReferenceDate.isFinite,
                      grant.expiresAt > .now, !admitted.isEmpty else { throw HanlinHostError.denied }
                deliveredInitialSession = true
                return HanlinExternalActivation(session: session,
                    access: HanlinExternalAccess(session: session, allowedAliases: Set(admitted),
                        allowsSelection: false, allowsWrites: false,
                        expiresAt: grant.expiresAt))
            } catch {
                invalidateCurrentSessionForReconnect()
                // Join any partial real issuance before returning an error.
                try await drainOriginalSessions()
                throw error
            }
        }
        activationTask = (id, task)
        defer { if activationTask?.id == id { activationTask = nil } }
        do {
            let value = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: { task.cancel() }
            try Task.checkCancellation()
            guard !closed, currentSession == value.session else { throw HanlinHostError.staleContext }
            try validateSource()
            guard !closed, currentSession == value.session else { throw HanlinHostError.staleContext }
            return value
        } catch {
            invalidateCurrentSessionForReconnect()
            try await drainOriginalSessions()
            throw error
        }
    }

    /// Called inside activation; it must not cancel or join that same task.
    private func invalidateCurrentSessionForReconnect() {
        epoch = UUID()
        guard let original = currentSession else { return }
        currentSession = nil
        issuedSource?.retire(); issuedSource = nil
        composition.closeHanlinHostSession(original)
        guard drains[original.id] == nil, let host else { return }
        drains[original.id] = Task { try await host.drainRetiredSession(original) }
    }

    private func issueOriginalSession(source: MaktabahNativeRoutingComposition.HanlinSourcePreparation) throws {
        try validateSource()
        try source.validate()
        guard currentSession == nil, let manager else { throw HanlinHostError.staleContext }
        let ticket = epoch
        let issued = try composition.makeHanlinHostSession(manager: manager, conversationID: conversationID) { [weak self] in
            self?.invalidateCurrentSession()
        }
        // The canonical issuer creates the real registration. Its new adapter
        // is unused on reconnect; all external calls stay on the FIRST original
        // adapter/dispatcher and the same Core, authority and replay ledger.
        if host == nil {
            host = issued.host
            dispatcher = HanlinHostDispatcher(host: issued.host)
        }
        currentSession = issued.session
        issuedSource = source
        do {
            guard !closed, ticket == epoch else { throw HanlinHostError.staleContext }
            try validateSource()
            try composition.validateHanlinHostSession(issued.session)
            guard issued.session.conversationID == conversationID,
                  issued.session.context.selectionReferences.isEmpty,
                  try composition.hanlinCurrentWorkReadScope(for: issued.session) == nil else {
                throw HanlinHostError.denied
            }
        } catch {
            invalidateCurrentSessionForReconnect()
            throw error
        }
    }

    private func require(_ session: HanlinHostSession, ticket: UUID) throws {
        try Task.checkCancellation()
        guard !closed, epoch == ticket, currentSession == session else { throw HanlinHostError.staleContext }
        try validateSource()
        guard !closed, epoch == ticket, currentSession == session else { throw HanlinHostError.staleContext }
    }

    private func drainOriginalSessions() async throws {
        let original = drains
        var failure: (any Error)?
        for (id, task) in original {
            do { try await task.value; drains[id] = nil }
            catch { failure = failure ?? error }
        }
        if let failure { throw failure }
    }
}

private struct OtzariaHanlinExternalDeploymentKey: EnvironmentKey {
    static let defaultValue: OtzariaHanlinExternalDeployment? = nil
}

private struct OtzariaHanlinBridgeSceneKey: EnvironmentKey {
    static let defaultValue: HanlinBridgeHostScene? = nil
}

extension EnvironmentValues {
    /// The canonical native deployment/account owner supplies its real identity
    /// and authorization session. Nil shows disabled original P3 settings.
    var otzariaHanlinExternalDeployment: OtzariaHanlinExternalDeployment? {
        get { self[OtzariaHanlinExternalDeploymentKey.self] }
        set { self[OtzariaHanlinExternalDeploymentKey.self] = newValue }
    }

    /// A projection of the root's existing scene, including its unavailable state.
    /// Native Settings never creates another connection or lifecycle owner.
    var otzariaHanlinBridgeScene: HanlinBridgeHostScene? {
        get { self[OtzariaHanlinBridgeSceneKey.self] }
        set { self[OtzariaHanlinBridgeSceneKey.self] = newValue }
    }
}

/// Projects the SAME original P3 Form inside native Settings. Only the root
/// observes scene availability; leaving Settings does not suspend its factory.
struct OtzariaHanlinBridgeSettingsProjection: View {
    let scene: HanlinBridgeHostScene
    @Environment(\.locale) private var locale

    var body: some View {
        HanlinBridgeSettingsView(snapshot: scene.snapshot, scope: scene.scope,
            appearance: .init(), actions: scene.settingsActions)
            // Do not carry the SDK Form's pending action/error into a new scene.
            .id(ObjectIdentifier(scene))
            .safeAreaInset(edge: .top, spacing: 0) {
                if let connectionNotice {
                    Text(verbatim: connectionNotice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .accessibilityIdentifier("hanlin.bridge.hostNotice")
                }
            }
    }

    private var connectionNotice: String? {
        let language = locale.language.languageCode?.identifier
        let isHebrew = language == "he" || language == "iw"
        if scene.lastCleanupError != nil {
            return isHebrew
                ? "לא התקבל אישור לניתוק החיבור הקודם של Hanlin או לביטול ההרשאה שלו. יש לבדוק את החיבור לפני התחברות מחדש."
                : "The previous Hanlin connection has not confirmed disconnection or revocation. Check that connection before reconnecting."
        }
        if !scene.hasConnectionSetup && !scene.isConfigured {
            return isHebrew
                ? "החיבור ל־Hanlin אינו זמין כרגע באפליקציה זו."
                : "A Hanlin connection is not available in this app right now."
        }
        return nil
    }
}
#endif
