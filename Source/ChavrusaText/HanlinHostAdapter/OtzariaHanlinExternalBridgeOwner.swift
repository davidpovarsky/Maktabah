#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import iTorahAccountKit
import HanlinHostContracts
import HanlinAgentCore
import HanlinExternalBridge
import HanlinExternalBridgeUI
import HanlinPlatformContracts


extension ITorahEnrolledHost: @retroactive HanlinBridgeCredentialProvider {
    func bind(_ context: HanlinHostContext) {
        let ns = context.namespace
        bind(app: ns.app, account: ns.account, workspace: ns.workspace, space: ns.space,
             scene: context.sceneID, generation: context.generation)
    }
}

// The cov01 target projection only requests a grant. The gateway verifies enrollment.
enum OtzariaHanlinDeviceGrant {
    static func accepts(bundleID: String, namespace: String) -> Bool {
        (bundleID == "com.davidpovarsky.chavrusatext" || bundleID == "com.itorah.maayanot")
            && namespace == "otzaria"
    }
}

/// A model endpoint/key is never a deployment or an external identity verifier.
@MainActor
final class OtzariaHanlinExternalDeployment {
    let id: String
    let gatewayURL: URL
    let credentials: any HanlinBridgeCredentialProvider
    let device: HanlinBridgeDeviceIdentity
    let scope: HanlinBridgeScopeDisplay
    let authorize: @MainActor @Sendable () async throws -> Date
    let bind: @MainActor @Sendable (HanlinHostContext) async throws -> Void
    private let validateOriginalAccount: @MainActor @Sendable () throws -> Void

    init(id: String, gatewayURL: URL, credentials: HanlinBridgeOAuthClient,
         device: HanlinBridgeDeviceIdentity, scope: HanlinBridgeScopeDisplay,
         maximumAuthorityLifetime: TimeInterval = 900,
         authorizationSession: @escaping HanlinBridgeOAuthAuthorizationSession,
         validateOriginalAccount: @escaping @MainActor @Sendable () throws -> Void) throws {
        guard !id.isEmpty, id.utf8.count <= 256,
              !id.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              maximumAuthorityLifetime.isFinite, (60...3_600).contains(maximumAuthorityLifetime),
              gatewayURL.appendingPathComponent("mcp").absoluteString.utf8.elementsEqual(
                credentials.configuration.resource.absoluteString.utf8) else {
            throw HanlinExternalBridgeError.invalidConfiguration
        }
        // Reuse the original transport's configuration checks; do not introduce
        // a second URL parser, OAuth store or network implementation.
        _ = try HanlinBridgeHTTPTransport(gatewayURL: gatewayURL, credentials: credentials)
        self.id = id
        self.gatewayURL = gatewayURL
        self.credentials = credentials
        self.device = device
        self.scope = scope
        self.authorize = {
            try await credentials.authorize(using: authorizationSession)
            return Date().addingTimeInterval(maximumAuthorityLifetime)
        }
        self.bind = { _ in }
        self.validateOriginalAccount = validateOriginalAccount
        try validateOriginalAccount()
    }

    static func currentAccount() -> OtzariaHanlinExternalDeployment? {
        ITorahAccountStore.shared.reloadFromSharedKeychain()
        guard let session = ITorahAccountStore.shared.activeSession,
              let bundleID = Bundle.main.bundleIdentifier,
              let deviceID = session.deviceID ?? UIDevice.current.identifierForVendor?.uuidString,
              let gateway = URL(string: "https://mcp.itorah.pp.ua") else { return nil }
        return try? OtzariaHanlinExternalDeployment(account: session.account, bundleID: bundleID,
                                                     deviceID: deviceID, gateway: gateway)
    }

    private init(account: ITorahAccount, bundleID: String, deviceID: String, gateway: URL) throws {
        guard !account.subject.isEmpty,
              OtzariaHanlinDeviceGrant.accepts(bundleID: bundleID, namespace: "otzaria") else {
            throw HanlinHostError.denied
        }
        id = account.subject
        gatewayURL = gateway
        scope = .init(account: account.username)
        let currentToken: @MainActor @Sendable () throws -> String = {
            let store = ITorahAccountStore.shared
            store.reloadFromSharedKeychain()
            guard let active = store.activeSession, !active.sessionToken.isEmpty,
                  active.account.subject == account.subject,
                  (active.deviceID ?? UIDevice.current.identifierForVendor?.uuidString) == deviceID else {
                throw HanlinExternalBridgeError.unauthenticated
            }
            return active.sessionToken
        }
        let provider = try ITorahEnrolledHost(service: "maayanot", appID: bundleID,
            profile: account.subject, sessionToken: currentToken)
        device = try .init(deviceID: provider.deviceID, deviceName: UIDevice.current.name, appName: "מעיינות")
        credentials = provider
        validateOriginalAccount = { _ = try currentToken() }
        // The SDK renews short device leases and checks the account on every request.
        authorize = { _ = try currentToken(); return .distantFuture }
        bind = { context in
            guard OtzariaHanlinDeviceGrant.accepts(bundleID: bundleID, namespace: context.namespace.app)
            else { throw HanlinHostError.denied }
            _ = try currentToken()
            await provider.bind(context)
        }
        try validateOriginalAccount()
    }

    func validate() throws { try validateOriginalAccount() }
}

/// Owns one dedicated external conversation registration at a time. Every
/// reconnect calls the ORIGINAL issuer for a fresh Session, while the original
/// adapter/dispatcher and their replay/budget ledger remain the same instances.
/// This object has no model, conversation storage, consent or domain engine.
@MainActor
final class OtzariaHanlinExternalAuthority {
    let conversationID: UUID
    let deployment: OtzariaHanlinExternalDeployment
    private let composition: MaayanotNativeRoutingComposition
    private weak var manager: iOSNavigationManager?
    private let sourceAnchor: MaayanotNativeRoutingComposition.HanlinSourcePreparation
    private var issuedSource: MaayanotNativeRoutingComposition.HanlinSourcePreparation?
    private let validateOwner: @MainActor @Sendable () throws -> Void
    private(set) var currentSession: HanlinHostSession?
    private(set) var host: OtzariaHanlinHostAdapter?
    private(set) var dispatcher: HanlinHostDispatcher?
    private var deliveredInitialSession = false
    private var authorizedUntil: Date?
    private var closed = false
    private var epoch = UUID()
    private var activationTask: (id: UUID, task: Task<HanlinExternalActivation, any Error>)?
    private var drains: [UUID: Task<Void, any Error>] = [:]
    private var retirement: Task<Void, any Error>?

    init(conversationID: UUID, deployment: OtzariaHanlinExternalDeployment,
         composition: MaayanotNativeRoutingComposition, manager: iOSNavigationManager,
         source: MaayanotNativeRoutingComposition.HanlinSourcePreparation,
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
        let transport = try HanlinBridgeHTTPTransport(gatewayURL: deployment.gatewayURL,
                                                      credentials: deployment.credentials)
        let client = HanlinExternalBridgeClient(bridge: bridge, transport: transport, device: deployment.device)
        try validateSource()
        return HanlinBridgeHostInstallation(client: client,
            sessionProvider: { [self] in try await activation() },
            validateHost: { [self] in try validateSource() },
            invalidateExternalAuthority: { [self] in invalidateCurrentSession() },
            drainExternalAuthority: { [self] in try await retireAndDrain().value },
            authorizeConnection: { [self] in
                try validateSource()
                let ticket = epoch
                let expiration = try await deployment.authorize()
                try Task.checkCancellation()
                guard ticket == epoch else { throw HanlinHostError.staleContext }
                try validateSource()
                authorizedUntil = expiration
            })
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
        authorizedUntil = nil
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
                guard let expiration = authorizedUntil, expiration > Date() else {
                    throw HanlinExternalBridgeError.expiredLease
                }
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
                let context = try await host.context(for: session)
                try require(session, ticket: ticket)
                guard context == session.context else { throw HanlinHostError.staleContext }
                let catalog = try await host.catalog(for: context)
                try require(session, ticket: ticket)
                try catalog.validate()
                guard catalog.context == session.context, session.context.selectionReferences.isEmpty,
                      try composition.hanlinCurrentWorkReadScope(for: session) == nil else {
                    throw HanlinHostError.denied
                }
                // No local name/schema copy. The original native metadata-only
                // binding and Core policy determine these actual current aliases.
                let aliases = Set(catalog.tools.filter { $0.writeGuarantee == .readOnly }.map(\.route.alias))
                guard !aliases.isEmpty else { throw HanlinHostError.denied }
                try await deployment.bind(context)
                try require(session, ticket: ticket)
                guard authorizedUntil == expiration, expiration > Date() else {
                    throw HanlinExternalBridgeError.expiredLease
                }
                deliveredInitialSession = true
                return HanlinExternalActivation(session: session,
                    access: HanlinExternalAccess(session: session, allowedAliases: aliases,
                        allowsSelection: false, allowsWrites: false,
                        expiresAt: expiration))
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

    private func issueOriginalSession(source: MaayanotNativeRoutingComposition.HanlinSourcePreparation) throws {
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
            guard let host, let dispatcher else { throw HanlinHostError.staleContext }
            try composition.shareDispatcher(dispatcher, host: host, for: issued.session)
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
    /// and authorization session. With no override, resolve the shared account.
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
    @AppStorage("useDefaultTheme") private var useDefaultTheme = false

    var body: some View {
        // The notice stands above the SDK's form, not in a top inset over it: as an
        // inset it had no background, so scrolled rows showed through it, and at the
        // largest text sizes the form's first header ran into its second line.
        VStack(spacing: 0) {
            if let connectionNotice {
                Text(verbatim: connectionNotice)
                    .font(.callout)
                    .hanlinSecondaryForeground()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(useDefaultTheme ? Color(uiColor: .systemGroupedBackground) : .appBackground)
                    .accessibilityIdentifier("hanlin.bridge.hostNotice")
            }
            // The SDK's own form. It takes the page, card, text and tint colours from
            // maayanotHanlinColors() below.
            HanlinBridgeSettingsView(snapshot: scene.snapshot, scope: scene.scope,
                actions: scene.settingsActions)
                // Do not carry the SDK Form's pending action/error into a new scene.
                .id(ObjectIdentifier(scene))
        }
        .maayanotHanlinColors()
    }

    private var connectionNotice: String? {
        let language = locale.language.languageCode?.identifier
        let isHebrew = language == "he" || language == "iw"
        if scene.lastCleanupError != nil {
            return isHebrew
                ? "לא התקבל אישור לניתוק החיבור הקודם של \(MaayanotName.hanlin.hebrew) או לביטול ההרשאה שלו. יש לבדוק את החיבור לפני התחברות מחדש."
                : "The previous \(MaayanotName.hanlin.english) connection has not confirmed disconnection or revocation. Check that connection before reconnecting."
        }
        if !scene.hasConnectionSetup && !scene.isConfigured {
            return isHebrew
                ? "החיבור אל \(MaayanotName.hanlin.hebrew) אינו זמין כרגע באפליקציה זו."
                : "A connection to \(MaayanotName.hanlin.english) is not available in this app right now."
        }
        return nil
    }
}
#endif
