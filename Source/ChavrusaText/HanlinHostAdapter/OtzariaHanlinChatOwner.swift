#if os(iOS)
import Foundation
import Observation
import SwiftUI
import UIKit
import AI_Hanlin
import HanlinHostContracts
import HanlinAgentCore
import HanlinExternalBridge
import HanlinExternalBridgeUI
import HanlinRichUI
import OtzariaActionCore
import OtzariaUIRouting

/// A source click retains one original host identity through actual dismissal.
/// Its dispatcher performs the context transition after the covering sheet is gone.
@MainActor
final class OtzariaHanlinNavigationHandoff {
    let destination: HanlinHostDestination
    let session: HanlinHostSession
    let host: OtzariaHanlinHostAdapter
    var requestID: UUID { destination.requestID }
    private var action: (@MainActor () async throws -> HanlinHostNavigationReceipt)?
    private let closeOriginal: @MainActor () -> Void
    init(destination: HanlinHostDestination, session: HanlinHostSession,
         host: OtzariaHanlinHostAdapter, closeOriginal: @escaping @MainActor () -> Void) {
        self.destination = destination; self.session = session; self.host = host
        self.closeOriginal = closeOriginal
        let dispatcher = HanlinHostDispatcher(host: host)
        action = { try await dispatcher.openWithContextTransition(destination, session: session) }
    }
    func consume() async throws -> HanlinHostNavigationReceipt {
        guard let action else { throw HanlinHostError.duplicateInvocation }
        self.action = nil
        try Task.checkCancellation()
        return try await action()
    }
    func cancel() { action = nil; closeOriginal() }
}

@MainActor @Observable
final class OtzariaHanlinChatOwner {
    private(set) var presentation: OtzariaHanlinChatSession?
    private(set) var isPresented = false
    private(set) var navigationReceipt: HanlinHostNavigationReceipt?
    private(set) var bridgeScene: HanlinBridgeHostScene
    @ObservationIgnored private weak var manager: iOSNavigationManager?
    @ObservationIgnored private weak var nativeSession: MaktabahNativeSceneSession?
    @ObservationIgnored private let composition: MaktabahNativeRoutingComposition
    @ObservationIgnored private var host: OtzariaHanlinHostAdapter?
    @ObservationIgnored private var presentedSceneID: String?
    @ObservationIgnored private var pendingNavigation: OtzariaHanlinNavigationHandoff?
    @ObservationIgnored private var pendingNoteDraft: (sessionID: UUID, consume: @MainActor () async throws -> ActionResult)?
    @ObservationIgnored private var pendingHistory: (namespace: HanlinConversationNamespace, id: UUID)?
    private struct ReadReopen {
        let originalSessionID: UUID
        let namespace: HanlinConversationNamespace
        let conversationID: UUID
        let consent: MaktabahNativeRoutingComposition.HanlinReadConsent?
        let connection: OtzariaHanlinConnectionRequest?
        var recovery: OtzariaHanlinSetupRecovery? = nil
    }
    @ObservationIgnored private var pendingReadReopen: ReadReopen?
    /// Shown after dismissal; an alert set while the sheet closes can be lost.
    @ObservationIgnored private var showsUnfinishedSetupNotice = false
    @ObservationIgnored private var connectionAfterMount: (sessionID: UUID, request: OtzariaHanlinConnectionRequest)?
    /// The chat refuses every edit until its window is up, so a quotation written
    /// while it opens is dropped without a word. It waits here for the mount.
    @ObservationIgnored private var draftAfterMount: (sessionID: UUID, text: String)?
    @ObservationIgnored private let conversations = OtzariaHanlinConversationStore.shared
    @ObservationIgnored private var navigationTask: Task<Void, Never>?
    @ObservationIgnored private var retired = false
    @ObservationIgnored private var retirementTask: Task<Void, any Error>?
    private struct CanonicalConversation: Equatable {
        let id: UUID
        let namespace: HanlinConversationNamespace
    }
    @ObservationIgnored private var canonicalConversation: CanonicalConversation?
    @ObservationIgnored private var externalDeployment: OtzariaHanlinExternalDeployment?
    @ObservationIgnored private var externalAuthority: OtzariaHanlinExternalAuthority?
    @ObservationIgnored private var bridgeGeneration = UUID()
    @ObservationIgnored private var configurationChange = UUID()
    private var configurationInFlight: UUID?
    private var externalFactoryID: UUID?
    private var inspectorAdmissionID: UUID?
    private var localHandoff: Task<Void, Never>?
    @ObservationIgnored private var localDismissal: (sessionID: UUID, continuation: CheckedContinuation<Void, any Error>)?

    @ObservationIgnored private var inspectorEmbedding: OtzariaHanlinInspectorMount?
    @ObservationIgnored private var presentationCompletion: Task<Void, Never>?
    @ObservationIgnored private var failedDrainSessionID: UUID?
    private struct InspectorReopen {
        let originalSessionID: UUID
        let mount: OtzariaHanlinInspectorMount
        let conversationID: UUID
        let namespace: HanlinConversationNamespace
        let read: ReadReopen?
    }
    @ObservationIgnored private var pendingInspectorReopen: InspectorReopen?

    /// Navon's full screen from the SDK, in place of `presentation`; nil while `MaayanotNavonScreen` is off.
    @ObservationIgnored let navon: MaayanotNavonChat?

    var isModalPresented: Bool { navon?.isPresented ?? (isPresented && inspectorEmbedding == nil) }
    var inspectorContextID: UUID? { inspectorEmbedding?.context.id }
    var canAdmitInspector: Bool {
        !retired && presentation == nil && navigationTask == nil && presentationCompletion == nil
            && localHandoff == nil && externalFactoryID == nil
            && inspectorAdmissionID == nil
            && configurationInFlight == nil
    }

    /// Called once from the actual Inspector container, never from a view factory.
    func openInInspector(_ mount: OtzariaHanlinInspectorMount) async -> Bool {
        guard canAdmitInspector else { return false }
        inspectorAdmissionID = mount.context.id
        defer { if inspectorAdmissionID == mount.context.id { inspectorAdmissionID = nil } }
        do {
            try mount.validateAdmission()
            let externalConversation = externalAuthority?.conversationID
            let preparation = try await retireExternalBeforeLocal()
            defer { preparation?.retire() }
            try Task.checkCancellation()
            try mount.validateAdmission()
            guard !retired, inspectorAdmissionID == mount.context.id, presentation == nil,
                  presentationCompletion == nil, navigationTask == nil else { throw HanlinHostError.staleContext }
            let reopen = pendingInspectorReopen
            if let reopen {
                try reopen.mount.validateOriginalSource()
                guard reopen.mount.validatesSameSource(as: mount),
                      reopen.mount.context.id != mount.context.id,
                      reopen.mount.scope.presentationID != mount.scope.presentationID else {
                    throw HanlinHostError.staleContext
                }
            }
            pendingInspectorReopen = nil
            inspectorEmbedding = mount
            openConversation(conversationID: reopen?.conversationID ?? externalConversation,
                expectedNamespace: reopen?.namespace, readReopen: reopen?.read, sourcePreparation: preparation)
            guard presentation != nil else {
                inspectorEmbedding = nil
                reopen?.read?.consent?.revoke()
                return false
            }
            return true
        } catch {
            pendingInspectorReopen?.read?.consent?.revoke()
            pendingInspectorReopen = nil
            return false
        }
    }

    func cancelInspectorReopen(presenterID: UUID) {
        guard pendingInspectorReopen?.mount.presenterID == presenterID else { return }
        pendingInspectorReopen?.read?.consent?.revoke()
        pendingInspectorReopen = nil
    }

    /// Switching the existing source/tool retires AI without closing its Sheet.
    /// No navigation, consent or history continuation is allowed on this path.
    func retireInspectorContext(contextID: UUID) {
        guard inspectorEmbedding?.context.id == contextID, isPresented else { return }
        requestClose(dismissInspector: false)
    }

    func inspectorMountFinished(_ mount: OtzariaHanlinInspectorMount, afterOuterDismissal: Bool) {
        guard inspectorEmbedding === mount, let current = presentation, !isPresented else { return }
        finishOriginalPresentation(current, mount: mount, afterOuterDismissal: afterOuterDismissal)
    }

    /// Both native paths join the original SDK writer before a continuation can
    /// create another Session. This task is separate from model/navigation work.
    private func finishOriginalPresentation(_ current: OtzariaHanlinChatSession,
        mount: OtzariaHanlinInspectorMount?, afterOuterDismissal: Bool) {
        guard presentation === current, inspectorEmbedding === mount,
              !isPresented, presentationCompletion == nil, failedDrainSessionID != current.id else { return }
        presentationCompletion = Task { @MainActor [weak self] in
            do { try await current.revokeAndDrain() }
            catch {
                guard let self, self.inspectorEmbedding === mount, self.presentation === current else { return }
                self.presentationCompletion = nil
                self.failedDrainSessionID = current.id
                self.discardPresentation(current, mount: mount, permitsReplacement: false)
                self.finishLocalDismissal(current.id, error: error)
                if !self.retired {
                    self.manager?.alertMessage = .init(title: String(localized: "\(MaayanotName.studyChat.text) unavailable"),
                        message: String(localized: "The previous study session could not finish closing."))
                }
                return
            }
            guard let self, self.inspectorEmbedding === mount, self.presentation === current else { return }
            self.presentationCompletion = nil
            if afterOuterDismissal { self.consumeDismissal(current, closedInspector: mount) }
            else { self.discardPresentation(current, mount: mount) }
            self.finishLocalDismissal(current.id, error: nil)
        }
    }

    private func discardPresentation(_ current: OtzariaHanlinChatSession,
                                     mount: OtzariaHanlinInspectorMount?, permitsReplacement: Bool = true) {
        pendingNavigation?.cancel(); pendingNavigation = nil
        pendingNoteDraft = nil; pendingHistory = nil
        pendingReadReopen?.consent?.revoke(); pendingReadReopen = nil
        connectionAfterMount = nil
        composition.closeHanlinHostSession(current.identity)
        nativeSession?.finishStudyChatPresentation(current.id)
        // A failed SDK drain is not a completion receipt. Retain the closed
        // original Session as an admission barrier until this native owner ends.
        if permitsReplacement { presentation = nil }
        host = nil; isPresented = false; presentedSceneID = nil
        inspectorEmbedding = nil
        mount?.release()
    }

    private func reopenInspector(_ mount: OtzariaHanlinInspectorMount, sessionID: UUID,
                                 conversationID: UUID, namespace: HanlinConversationNamespace,
                                 read: ReadReopen?) {
        guard !retired, pendingInspectorReopen == nil else { read?.consent?.revoke(); return }
        pendingInspectorReopen = .init(originalSessionID: sessionID, mount: mount,
            conversationID: conversationID, namespace: namespace, read: read)
        do { try mount.reopenOriginal() }
        catch {
            read?.consent?.revoke()
            pendingInspectorReopen = nil
            if read?.connection != nil || read?.recovery != nil { reportUnfinishedSetup() }
        }
    }

    init(manager: iOSNavigationManager, session: MaktabahNativeSceneSession,
         composition: MaktabahNativeRoutingComposition) {
        self.manager = manager; nativeSession = session; self.composition = composition
        navon = MaayanotNavonScreen.isOn ? (try? OtzariaHanlinApplicationCatalog.context()).map { application in
            MaayanotNavonChat(application: application,
                authority: MaayanotNavonLibrary(composition: composition, manager: manager), oldChats: .shared) { [weak manager] in
                    manager?.alertMessage = .init(title: String(localized: "Source unavailable"),
                        message: String(localized: "The source could not be opened in the original study window."))
                }
        } : nil
        // Shown on the connection page: the app's own name, from its one central source.
        // A real deployment keeps the name it was registered with (rebuildBridgeScene).
        bridgeScene = HanlinBridgeHostScene(appDisplayName: MaayanotName.appName.text,
                                           deviceDisplayName: UIDevice.current.name)
    }

    func open(conversationID: UUID? = nil, expectedNamespace: HanlinConversationNamespace? = nil,
              initialDraft: String? = nil) {
        if let navon { navon.open(draft: initialDraft.map { .init(text: $0) }); return }
        guard inspectorEmbedding == nil, pendingInspectorReopen == nil, presentationCompletion == nil,
              localHandoff == nil, externalFactoryID == nil, inspectorAdmissionID == nil,
              configurationInFlight == nil else { return }
        if externalAuthority != nil || bridgeScene.isConfigured {
            beginLocalHandoff(conversationID: conversationID, expectedNamespace: expectedNamespace,
                              initialDraft: initialDraft)
            return
        }
        openConversation(conversationID: conversationID, expectedNamespace: expectedNamespace, readReopen: nil)
        holdDraftUntilMounted(initialDraft)
    }

    private func holdDraftUntilMounted(_ draft: String?) {
        guard let draft, let presentation else { return }
        draftAfterMount = (presentation.id, draft)
    }

    /// Explicit quotation goes into the original composer for user review.
    /// This neither sends a message nor changes the current-work read consent.
    func openStudySelection(_ selection: LibraryStudySelectionDraft) {
        openQuotation(selection.selectedText, source: selection.title, composerText: selection.composerText)
    }

    /// The book page has no study draft; its quotation follows the same rules.
    /// - Parameter composerText: the same passage as plain text, for the older chat.
    func openQuotation(_ passage: String, source: String, composerText: String) {
        guard presentation == nil, composerText.utf8.count <= 32_768 else { return }
        if let navon {
            guard let quotation = HanlinQuotation(text: ReaderPassageText.withoutDirectionMarks(passage), source: source) else { return }
            navon.open(draft: .init(quotation: quotation))
            return
        }
        open(initialDraft: composerText)
    }

    /// Real deployment injection is observed at the original native root. Nil
    /// has no connection factory. Replacement first joins the old exact native
    /// authority, including an in-flight original installation factory.
    func configureExternalDeployment(_ deployment: OtzariaHanlinExternalDeployment?) async {
        if externalDeployment === deployment, configurationInFlight == nil { return }
        let ticket = UUID()
        configurationChange = ticket; configurationInFlight = ticket
        defer { if configurationInFlight == ticket { configurationInFlight = nil } }
        let originalScene = bridgeScene
        let originalAuthority = externalAuthority
        bridgeGeneration = UUID()
        externalDeployment = nil
        let closing = originalScene.retire()
        var failure: (any Error)?
        do { try await closing.value } catch { failure = error }
        if let originalAuthority {
            do { try await originalAuthority.retireAndDrain().value }
            catch { failure = failure ?? error }
        }
        guard !retired, configurationChange == ticket else { return }
        if failure != nil {
            reportExternalHandoffFailure()
            return // Keep the closed original authority as a replacement barrier.
        }
        externalAuthority = nil
        externalDeployment = deployment
        rebuildBridgeScene()
    }

    private func rebuildBridgeScene() {
        let ticket = UUID()
        bridgeGeneration = ticket
        let deployment = externalDeployment
        let factory: HanlinBridgeHostScene.InstallationFactory?
        if let deployment {
            factory = { @MainActor [weak self, weak deployment] in
                guard let self, let deployment else { throw HanlinHostError.staleContext }
                return try await self.makeExternalInstallation(deployment, generation: ticket)
            }
        } else { factory = nil }
        bridgeScene = HanlinBridgeHostScene(
            appDisplayName: deployment?.device.appName ?? MaayanotName.appName.text,
            deviceDisplayName: deployment?.device.deviceName ?? UIDevice.current.name,
            scope: deployment?.scope ?? .init(), makeInstallation: factory)
    }

    private func validateExternalOwner(_ deployment: OtzariaHanlinExternalDeployment, generation: UUID) throws {
        guard !retired, bridgeGeneration == generation, externalDeployment === deployment,
              configurationInFlight == nil, let nativeSession, nativeSession.mounted,
              nativeSession.foreground, manager != nil else { throw HanlinHostError.staleContext }
    }

    private func makeExternalInstallation(_ deployment: OtzariaHanlinExternalDeployment,
                                          generation: UUID) async throws -> HanlinBridgeHostInstallation {
        try validateExternalOwner(deployment, generation: generation)
        guard externalFactoryID == nil, externalAuthority == nil, localHandoff == nil,
              inspectorAdmissionID == nil, presentationCompletion == nil, failedDrainSessionID == nil,
              pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil,
              pendingReadReopen == nil, pendingInspectorReopen == nil, navigationTask == nil,
              localDismissal == nil, let manager,
              presentation == nil || isPresented else { throw HanlinHostError.staleContext }
        let factoryID = UUID()
        externalFactoryID = factoryID
        defer { if externalFactoryID == factoryID { externalFactoryID = nil } }
        try deployment.validate()
        try validateExternalOwner(deployment, generation: generation)
        let original = presentation
        let remembered = canonicalConversation
        let conversation = original?.identity.conversationID ?? remembered?.id ?? UUID()
        let expectedNamespace = original?.identity.context.namespace ?? remembered?.namespace
        // This opaque witness executes the ORIGINAL source projector. It owns
        // no registration and cannot silently recapture a later source after await.
        let source = try composition.prepareHanlinSource(manager: manager, allowing: original?.identity)
        var candidate: OtzariaHanlinExternalAuthority?
        var mismatchedRemembered: CanonicalConversation?
        do {
            if let original { try await dismissLocalForExternal(original) }
            try Task.checkCancellation()
            try validateExternalOwner(deployment, generation: generation)
            try source.validate()
            guard externalFactoryID == factoryID, presentation == nil,
                  presentationCompletion == nil, navigationTask == nil,
                  failedDrainSessionID == nil, externalAuthority == nil else { throw HanlinHostError.staleContext }
            let authority = OtzariaHanlinExternalAuthority(conversationID: conversation, deployment: deployment,
                composition: composition, manager: manager, source: source,
                validateOwner: { [weak self, weak deployment] in
                    guard let self, let deployment else { throw HanlinHostError.staleContext }
                    try self.validateExternalOwner(deployment, generation: generation)
                })
            candidate = authority
            externalAuthority = authority
            let installation = try authority.prepareInstallation()
            try validateExternalOwner(deployment, generation: generation)
            guard externalAuthority === authority, externalFactoryID == factoryID,
                  let issued = authority.currentSession, issued.conversationID == conversation else {
                throw HanlinHostError.staleContext
            }
            if let expectedNamespace, issued.context.namespace != expectedNamespace {
                if original == nil { mismatchedRemembered = remembered }
                throw HanlinHostError.staleContext
            }
            try retainOriginalExternalConversation(authority, session: issued,
                deployment: deployment, generation: generation, factoryID: factoryID)
            canonicalConversation = .init(id: issued.conversationID, namespace: issued.context.namespace)
            return installation
        } catch {
            if let candidate {
                // P3 can retire only a returned installation. An incomplete
                // native issuance is still this original factory's obligation.
                do { try await candidate.retireAndDrain().value }
                catch {
                    reportExternalHandoffFailure()
                    throw error
                }
                if externalAuthority === candidate { externalAuthority = nil }
            }
            source.retire()
            // The original history remains in its original namespace. Only a
            // successfully retired mismatched pointer is cleared; the next
            // explicit Connect can create a new actual conversation. Never
            // silently issue a second Session for this same user action.
            if let mismatchedRemembered, canonicalConversation == mismatchedRemembered {
                canonicalConversation = nil
            }
            throw error
        }
    }

    /// Explicit Connect is an original user creation intent. Establish the row
    /// through the SAME app-owned store before handing the client to P3; an
    /// existing conversation is read without overwriting its history/metadata.
    private func retainOriginalExternalConversation(_ authority: OtzariaHanlinExternalAuthority,
        session: HanlinHostSession, deployment: OtzariaHanlinExternalDeployment,
        generation: UUID, factoryID: UUID) throws {
        let validate: @MainActor () throws -> Void = { [weak self, weak authority] in
            guard let self, let authority,
                  self.externalAuthority === authority, self.externalFactoryID == factoryID,
                  authority.currentSession == session else { throw HanlinHostError.staleContext }
            try self.validateExternalOwner(deployment, generation: generation)
            try authority.validateSource()
            // Original account/source validators can reenter. The exact issued
            // Session and owner generation must still be current afterwards.
            try self.validateExternalOwner(deployment, generation: generation)
            guard self.externalAuthority === authority, self.externalFactoryID == factoryID,
                  authority.currentSession == session else { throw HanlinHostError.staleContext }
        }
        try validate()
        let scoped = OtzariaHanlinScopedConversationStore(identity: session, store: conversations,
                                                         validateOwner: validate)
        defer { scoped.revoke() }
        let existing = try scoped.history()
        try validate()
        if existing != nil { return }

        let descriptor = try OpenUICatalogs.host(appID: session.context.namespace.app, research: true)
        try validate()
        let initial = OtzariaHanlinHistory(draft: "", selectedProfile: descriptor.defaultProfile,
            messages: [], presentations: [:], activities: [], reasoning: [:])
        let revision = try scoped.saveHistory(initial, replacing: nil)
        try validate()
        let committed = try scoped.history()
        try validate()
        guard revision == 0, let committed, committed.1 == revision, committed.0 == initial else {
            throw HanlinHostError.storeConflict
        }
    }

    private func dismissLocalForExternal(_ original: OtzariaHanlinChatSession) async throws {
        guard presentation === original, isPresented, localDismissal == nil else { throw HanlinHostError.staleContext }
        try await withCheckedThrowingContinuation { continuation in
            // Registered before synchronous native revocation can reenter.
            localDismissal = (original.id, continuation)
            requestClose(sessionID: original.id, preservingInspectorSource: true)
        }
        try Task.checkCancellation()
        guard presentation == nil, failedDrainSessionID == nil else { throw HanlinHostError.unresolvedWrite }
    }

    private func finishLocalDismissal(_ sessionID: UUID, error: (any Error)?) {
        guard let waiting = localDismissal, waiting.sessionID == sessionID else { return }
        localDismissal = nil
        if let error { waiting.continuation.resume(throwing: error) }
        else { waiting.continuation.resume() }
    }

    private func retireExternalBeforeLocal() async throws -> MaktabahNativeRoutingComposition.HanlinSourcePreparation? {
        guard externalAuthority != nil || bridgeScene.isConfigured else { return nil }
        guard let authority = externalAuthority, let manager, !retired else { throw HanlinHostError.staleContext }
        let originalScene = bridgeScene
        let ticket = bridgeGeneration
        let source = try composition.prepareHanlinSource(manager: manager, allowing: authority.currentSession)
        var failure: (any Error)?
        do { try await originalScene.retire().value } catch { failure = error }
        // Also covers a factory whose real native issuance failed before it
        // returned an installation to P3. Do not erase that retained failure.
        do { try await authority.retireAndDrain().value } catch { failure = failure ?? error }
        if let failure { source.retire(); throw failure }
        do {
            try Task.checkCancellation()
            guard !retired, ticket == bridgeGeneration, bridgeScene === originalScene,
                  externalAuthority === authority else { throw HanlinHostError.staleContext }
            try source.validate()
            externalAuthority = nil
            rebuildBridgeScene()
            return source
        } catch { source.retire(); throw error }
    }

    private func beginLocalHandoff(conversationID: UUID?, expectedNamespace: HanlinConversationNamespace?,
                                   initialDraft: String?) {
        guard localHandoff == nil, externalFactoryID == nil else { return }
        let conversation = conversationID ?? externalAuthority?.conversationID
        localHandoff = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.localHandoff = nil }
            do {
                let source = try await self.retireExternalBeforeLocal()
                defer { source?.retire() }
                try Task.checkCancellation()
                guard !self.retired, self.presentation == nil, self.inspectorAdmissionID == nil else {
                    throw HanlinHostError.staleContext
                }
                self.openConversation(conversationID: conversation, expectedNamespace: expectedNamespace,
                    readReopen: nil, sourcePreparation: source)
                self.holdDraftUntilMounted(initialDraft)
            } catch { if !self.retired { self.reportExternalHandoffFailure() } }
        }
    }

    private func reportExternalHandoffFailure() {
        manager?.alertMessage = .init(title: String(localized: "\(MaayanotName.studyChat.text) unavailable"),
            message: String(localized: "The previous study session could not finish closing."))
    }

    private func openConversation(conversationID: UUID?, expectedNamespace: HanlinConversationNamespace?, readReopen: ReadReopen?,
                                  sourcePreparation: MaktabahNativeRoutingComposition.HanlinSourcePreparation? = nil) {
        OtzariaHanlinConnectionDiagnostic.record(.openEntered, flags: [
            .retired: retired, .hasPresentation: presentation != nil,
            .hasNavigationTask: navigationTask != nil, .hasNativeSession: nativeSession != nil,
            .mounted: nativeSession?.mounted == true, .foreground: nativeSession?.foreground == true,
            .hasConsent: readReopen?.consent != nil, .hasConnection: readReopen?.connection != nil,
        ])
        guard !retired, presentation == nil, navigationTask == nil,
              let manager, let nativeSession, nativeSession.mounted, nativeSession.foreground else {
            OtzariaHanlinConnectionDiagnostic.record(.openRejected)
            return
        }
        var issued: HanlinHostSession?
        do {
            try sourcePreparation?.validate()
            try inspectorEmbedding?.validateAdmission()
            let readConnection: (consent: MaktabahNativeRoutingComposition.HanlinReadConsent, dismissedSessionID: UUID, configurationID: UUID)?
            if let readReopen, let consent = readReopen.consent, let connection = readReopen.connection {
                readConnection = (consent, readReopen.originalSessionID, connection.id)
            } else { readConnection = nil }
            let prepared = try composition.makeHanlinHostSession(manager: manager, conversationID: conversationID ?? UUID(),
                readConnection: readConnection) { [weak self] in
                self?.closeReportingUnfinishedSetup()
            }
            issued = prepared.session
            let identity = prepared.session
            try sourcePreparation?.validate(allowing: identity)
            if let expectedNamespace {
                guard identity.context.namespace == expectedNamespace else { throw HanlinHostError.staleContext }
                if readReopen == nil {
                    guard try conversations.history(identity.conversationID, namespace: expectedNamespace) != nil else {
                        throw HanlinHostError.staleContext
                    }
                }
            }
            let sessionID = identity.id
            let scopedStore = OtzariaHanlinScopedConversationStore(identity: identity, store: conversations) { [weak self] in
                guard let self, !self.retired, let nativeSession = self.nativeSession,
                      nativeSession.mounted, nativeSession.foreground else { throw HanlinHostError.staleContext }
                try self.inspectorEmbedding?.validateAdmission()
                try self.composition.validateHanlinHostSession(identity)
                try self.inspectorEmbedding?.validateAdmission()
            }
            let readScope = try composition.hanlinCurrentWorkReadScope(for: identity)
            let readOffer = try? composition.hanlinCurrentWorkReadOffer(manager: manager, session: identity)
            let prepareOriginalTools: (@MainActor () async throws -> Void)?
            // The Inspector's extra tools read Otzaria only. In Sefaria the
            // ordinary reading tools read the book.
            if readScope?.workRef.backend == .otzaria, let originalInspector = inspectorEmbedding {
                prepareOriginalTools = { [weak self] in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.validate(sessionID)
                    try await originalInspector.installReadOnlyTools(for: identity, host: prepared.host)
                    try self.validate(sessionID)
                }
            } else { prepareOriginalTools = nil }
            let value = try OtzariaHanlinChatSession(identity: identity, host: prepared.host, store: scopedStore,
                currentWorkReadOffer: readOffer,
                openBookTitle: manager.openTabs.first(where: { $0.id == manager.activeTabId })?.book.title,
                currentWorkReadScope: readScope,
                requiredConfigurationID: readScope == nil ? nil : readReopen?.connection?.id,
                prepareOriginalLibraryTools: prepareOriginalTools,
                onConnectionConfigured: { [weak self] configurationID in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.validate(sessionID)
                    try self.composition.hanlinConnectionConfigured(configurationID, session: identity)
                }, onRequestReadConnection: { [weak self] request, scope in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.requestReadConnection(request, displayedScope: scope, sessionID: sessionID)
                }, onReadSetupFailed: { [weak self] request in
                    self?.reopenAfterFailedSetup(request, sessionID: sessionID)
                }, setupRecovery: readReopen?.recovery,
                sourceDestination: { [weak self] request in
                    guard let self else { throw HanlinHostError.staleContext }
                    return try self.composition.hanlinSourceDestination(request, session: identity)
                }, validateOwner: { [weak self] in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.validate(sessionID)
                }, onClose: { [weak self] in self?.requestClose(sessionID: sessionID) },
                onNavigate: { [weak self] url in
                    guard let self else { throw HanlinHostError.staleContext }
                    try await self.queueNavigation(url, sessionID: sessionID)
                }, onPrepareNoteDraft: { [weak self] text in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.queueNoteDraft(text, sessionID: sessionID)
                })
            try inspectorEmbedding?.validateAdmission()
            try sourcePreparation?.validate(allowing: identity)
            try nativeSession.beginStudyChatPresentation(sessionID)
            host = prepared.host; presentation = value; presentedSceneID = nil; isPresented = true
            canonicalConversation = .init(id: identity.conversationID, namespace: identity.context.namespace)
            if let connection = readReopen?.connection {
                connectionAfterMount = (sessionID, connection)
            }
            OtzariaHanlinConnectionDiagnostic.record(.openIssued, flags: [.hasReadScope: readScope != nil])
        } catch {
            OtzariaHanlinConnectionDiagnostic.record(.openFailed,
                reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
            readReopen?.consent?.revoke()
            connectionAfterMount = nil
            if let issued {
                nativeSession.finishStudyChatPresentation(issued.id)
                composition.closeHanlinHostSession(issued)
            }
            manager.alertMessage = .init(title: String(localized: "\(MaayanotName.studyChat.text) unavailable"),
                message: String(localized: "The original study window is not ready. Try again from the reader."))
        }
    }

    func didMount(sceneID: String, sessionID: UUID) {
        OtzariaHanlinConnectionDiagnostic.record(.mountObserved, flags: [
            .matchingSession: presentation?.id == sessionID, .isPresented: isPresented,
            .retired: retired, .hasNativeSession: nativeSession != nil,
        ])
        guard presentation?.id == sessionID, isPresented, !retired else { return }
        guard let nativeSession, sceneID == nativeSession.sceneID.rawValue else {
            closeReportingUnfinishedSetup(); return
        }
        do { try inspectorEmbedding?.validateMounted() }
        catch { closeReportingUnfinishedSetup(); return }
        presentedSceneID = sceneID
        if let pending = draftAfterMount, pending.sessionID == sessionID {
            draftAfterMount = nil
            presentation?.updateDraftFromEditor(pending.text)
        }
        if let pending = connectionAfterMount, pending.sessionID == sessionID {
            connectionAfterMount = nil
            presentation?.configure(pending.request)
        }
    }

    private func validate(_ sessionID: UUID) throws {
        guard !retired, isPresented, let presentation, presentation.id == sessionID,
              let nativeSession, nativeSession.mounted, nativeSession.foreground,
              presentedSceneID == nativeSession.sceneID.rawValue else { throw HanlinHostError.staleContext }
        try inspectorEmbedding?.validateMounted()
        try composition.validateHanlinHostSession(presentation.identity)
        try inspectorEmbedding?.validateMounted()
        guard isPresented, self.presentation === presentation else { throw HanlinHostError.staleContext }
    }

    private func queueNavigation(_ url: URL, sessionID: UUID) async throws {
        try validate(sessionID)
        guard pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil, pendingReadReopen == nil, navigationTask == nil,
              let host, let presentation else { throw HanlinHostError.duplicateInvocation }
        let destination = HanlinHostDestination(context: presentation.identity.context, objectReference: url.absoluteString)
        let response = try await host.open(destination)
        try response.validate(for: destination)
        guard case .queued = response else { throw HanlinHostError.resultMismatch }
        try validate(sessionID)
        let identity = presentation.identity
        pendingNavigation = .init(destination: destination, session: identity, host: host) { [weak self] in
            self?.composition.closeHanlinHostSession(identity)
        }
        requestClose(sessionID: sessionID, preservingContinuation: true)
    }

    /// A native user action captures the actual original selection while this
    /// exact chat still owns its sheet. No SDK permission follows dismissal.
    private func queueNoteDraft(_ proposedText: String, sessionID: UUID) throws {
        try validate(sessionID)
        guard pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil,
              pendingReadReopen == nil, navigationTask == nil,
              let presentation, let manager, !presentation.isStreaming, !presentation.isConnecting else {
            throw HanlinHostError.duplicateInvocation
        }
        let consume = try composition.captureHanlinNoteDraftContinuation(proposedText: proposedText,
            manager: manager, session: presentation.identity)
        try validate(sessionID)
        pendingNoteDraft = (sessionID, consume)
        requestClose(sessionID: sessionID, preservingContinuation: true)
    }

    func history() throws -> [OtzariaHanlinConversationSummary] {
        guard let presentation else { throw HanlinHostError.staleContext }
        try validate(presentation.id)
        return try conversations.summaries(namespace: presentation.identity.context.namespace)
    }

    func selectHistory(_ id: UUID) throws {
        guard let presentation, pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil, pendingReadReopen == nil,
              navigationTask == nil else { throw HanlinHostError.staleContext }
        try validate(presentation.id)
        let namespace = presentation.identity.context.namespace
        guard try conversations.history(id, namespace: namespace) != nil else { throw HanlinHostError.invalidRecord }
        pendingHistory = (namespace, id)
        requestClose(sessionID: presentation.id, preservingContinuation: true)
    }

    func deleteHistory(_ summary: OtzariaHanlinConversationSummary) throws {
        guard let presentation, summary.id != presentation.identity.conversationID else { throw HanlinHostError.denied }
        try validate(presentation.id)
        try conversations.deleteConversation(summary, namespace: presentation.identity.context.namespace)
    }

    /// Called only by the native connection form after the user confirms the
    /// displayed work and supplies the exact immutable model configuration.
    private func requestReadConnection(_ request: OtzariaHanlinConnectionRequest,
        displayedScope: OtzariaHanlinCurrentWorkReadScope, sessionID: UUID) throws {
        OtzariaHanlinConnectionDiagnostic.record(.consentCaptureEntered)
        try validate(sessionID)
        guard let presentation, let manager, !presentation.isConfigured,
              !presentation.isConnecting, !presentation.isStreaming,
              pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil, pendingReadReopen == nil,
              navigationTask == nil else { throw HanlinHostError.denied }
        let consent = try composition.makeHanlinCurrentWorkReadConsent(manager: manager,
            session: presentation.identity, displayedScope: displayedScope, configurationID: request.id) { [weak self] in
                self?.requestClose(sessionID: sessionID)
            }
        pendingReadReopen = .init(originalSessionID: sessionID, namespace: presentation.identity.context.namespace,
            conversationID: presentation.identity.conversationID, consent: consent, connection: request)
        OtzariaHanlinConnectionDiagnostic.record(.consentCaptured)
        requestClose(sessionID: sessionID, preservingContinuation: true)
    }

    /// The failed connection's permission ends with its chat. The same saved
    /// conversation opens again without it and offers what to do next.
    private func reopenAfterFailedSetup(_ request: OtzariaHanlinConnectionRequest, sessionID: UUID) {
        guard let presentation, presentation.id == sessionID, isPresented else { return }
        do {
            try validate(sessionID)
            guard pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil, pendingReadReopen == nil,
                  navigationTask == nil else { throw HanlinHostError.staleContext }
            pendingReadReopen = .init(originalSessionID: sessionID, namespace: presentation.identity.context.namespace,
                conversationID: presentation.identity.conversationID, consent: nil, connection: nil,
                recovery: .init(request: request))
            requestClose(sessionID: sessionID, preservingContinuation: true)
        } catch { closeReportingUnfinishedSetup() }
    }

    /// The book or window changed. A chat that was still connecting with book
    /// access cannot continue, so the user is told instead of seeing it vanish.
    private func closeReportingUnfinishedSetup() {
        if isPresented, let presentation, presentation.currentWorkReadScope != nil, !presentation.isConfigured {
            showsUnfinishedSetupNotice = true
        }
        requestClose()
    }

    private func reportUnfinishedSetup() {
        manager?.alertMessage = .init(title: MaayanotName.studyChat.text,
            message: String(localized: "The chat closed before it was connected. Open the assistant again to retry."))
    }

    /// Revocation cancels the original stream now, before asynchronous SDK
    /// invalidation or sheet dismissal. No connection/key follows the reopen.
    func endCurrentWorkReadAccess(sessionID: UUID) {
        guard let presentation, presentation.id == sessionID, presentation.currentWorkReadScope != nil else { return }
        // Remembered, or the default would turn access on again at the next connection.
        OtzariaHanlinBookAccess.turnOff()
        do {
            try validate(sessionID)
            guard pendingNavigation == nil, pendingNoteDraft == nil, pendingHistory == nil, pendingReadReopen == nil,
                  navigationTask == nil else { throw HanlinHostError.staleContext }
            pendingReadReopen = .init(originalSessionID: sessionID, namespace: presentation.identity.context.namespace,
                conversationID: presentation.identity.conversationID, consent: nil, connection: nil)
            requestClose(sessionID: sessionID, preservingContinuation: true)
        } catch { requestClose(sessionID: sessionID) }
    }

    /// A programmatic dismissal already owns its continuation. SwiftUI echoing
    /// false must not cancel the native handoff or the selected history reopen.
    func presentationBindingChanged(_ value: Bool, sessionID: UUID?) {
        guard let sessionID, presentation?.id == sessionID else { return }
        if !value && isPresented { requestClose(sessionID: sessionID) }
    }

    func requestClose(sessionID: UUID? = nil, preservingContinuation: Bool = false,
                      dismissInspector: Bool = true, preservingInspectorSource: Bool = false) {
        if let pending = pendingInspectorReopen,
           sessionID == nil || pending.originalSessionID == sessionID {
            pending.read?.consent?.revoke()
            pendingInspectorReopen = nil
        }
        OtzariaHanlinConnectionDiagnostic.record(.closeRequested, flags: [
            .hasPresentation: presentation != nil,
            .matchingSession: presentation != nil && (sessionID == nil || presentation?.id == sessionID),
            .preservingContinuation: preservingContinuation, .hasPendingReadReopen: pendingReadReopen != nil,
        ])
        guard let presentation, sessionID == nil || presentation.id == sessionID else { return }
        if !preservingContinuation {
            pendingNavigation?.cancel(); pendingNavigation = nil; pendingHistory = nil
            pendingNoteDraft = nil
            pendingReadReopen?.consent?.revoke(); pendingReadReopen = nil
        }
        connectionAfterMount = nil
        isPresented = false; presentedSceneID = nil
        presentation.revoke()
        if pendingNavigation == nil { composition.closeHanlinHostSession(presentation.identity) }
        host = nil
        inspectorEmbedding?.requestClose(dismissOuter: dismissInspector,
                                          preservingSource: preservingContinuation || preservingInspectorSource)
    }

    /// SwiftUI calls this after the actual owned sheet finishes dismissing.
    /// A replacement cannot be opened while that old presentation is retained.
    func didDismiss(sessionID: UUID?) {
        OtzariaHanlinConnectionDiagnostic.record(.dismissObserved, flags: [
            .hasPresentation: presentation != nil,
            .matchingSession: sessionID != nil && presentation?.id == sessionID,
            .isPresented: isPresented, .hasPendingReadReopen: pendingReadReopen != nil,
        ])
        // A superseded SwiftUI callback has no ownership over this sheet or its
        // pending grant, even if the current sheet is itself already dismissing.
        guard let sessionID, let current = presentation, current.id == sessionID, !isPresented else { return }
        // Embedded completion comes only from its exact mount after BOTH native
        // acknowledgements. The standalone callback cannot complete that path.
        guard inspectorEmbedding == nil else { return }
        finishOriginalPresentation(current, mount: nil, afterOuterDismissal: true)
    }

    private func consumeDismissal(_ current: OtzariaHanlinChatSession,
                                  closedInspector: OtzariaHanlinInspectorMount?) {
        guard presentation === current, inspectorEmbedding === closedInspector,
              !isPresented, presentationCompletion == nil else { return }
        if let closedInspector, !closedInspector.completedOuterDismissal { return }
        let sessionID = current.id
        OtzariaHanlinConnectionDiagnostic.record(.dismissAccepted)
        current.revoke()
        if pendingNavigation == nil { composition.closeHanlinHostSession(current.identity) }
        nativeSession?.finishStudyChatPresentation(sessionID)
        presentation = nil; host = nil; isPresented = false; presentedSceneID = nil
        inspectorEmbedding = nil
        closedInspector?.release()
        connectionAfterMount = nil
        draftAfterMount = nil
        if showsUnfinishedSetupNotice {
            showsUnfinishedSetupNotice = false
            if !retired { reportUnfinishedSetup() }
        }
        if let noteDraft = pendingNoteDraft {
            pendingNoteDraft = nil
            guard !retired, noteDraft.sessionID == sessionID, navigationTask == nil,
                  pendingNavigation == nil, pendingHistory == nil, pendingReadReopen == nil else { return }
            navigationTask = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.navigationTask = nil }
                do {
                    try Task.checkCancellation()
                    guard !self.retired else { throw HanlinHostError.staleContext }
                    let result = try await noteDraft.consume()
                    try Task.checkCancellation()
                    guard !self.retired, result.status == .completed else { throw HanlinHostError.resultMismatch }
                    // The original unsaved editor is now visible. Only its
                    // ordinary user-operated Save may persist an Annotation.
                } catch {
                    if !self.retired {
                        self.manager?.alertMessage = .init(title: String(localized: "Prepare note draft"),
                            message: String(localized: "The note draft could not be opened for the original reader selection."))
                    }
                }
            }
            return
        }
        if let readReopen = pendingReadReopen {
            pendingReadReopen = nil
            guard !retired, readReopen.originalSessionID == sessionID else {
                readReopen.consent?.revoke(); return
            }
            OtzariaHanlinConnectionDiagnostic.record(.readReopenEntered, flags: [
                .hasConsent: readReopen.consent != nil, .hasConnection: readReopen.connection != nil,
            ])
            if let closedInspector {
                reopenInspector(closedInspector, sessionID: sessionID, conversationID: readReopen.conversationID,
                    namespace: readReopen.namespace, read: readReopen)
            } else {
                openConversation(conversationID: readReopen.conversationID,
                    expectedNamespace: readReopen.namespace, readReopen: readReopen)
            }
            return
        }
        if !retired, let history = pendingHistory {
            pendingHistory = nil
            if let closedInspector {
                reopenInspector(closedInspector, sessionID: sessionID, conversationID: history.id,
                    namespace: history.namespace, read: nil)
            } else {
                open(conversationID: history.id, expectedNamespace: history.namespace)
            }
            return
        }
        pendingHistory = nil
        guard !retired, let handoff = pendingNavigation, navigationTask == nil else {
            pendingNavigation?.cancel(); pendingNavigation = nil; return
        }
        pendingNavigation = nil
        navigationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.navigationTask = nil }
            do {
                let receipt = try await handoff.consume()
                try Task.checkCancellation()
                try receipt.validate(for: handoff.destination, session: handoff.session)
                guard !self.retired, receipt.presentationAcknowledged else { throw HanlinHostError.staleContext }
                self.navigationReceipt = receipt
                // A source button keeps the existing close-chat behavior. Do not
                // silently resume a model or transfer its former consent. A later
                // explicit chat opening uses the same saved conversation store.
                if let successor = receipt.successorSession { self.composition.closeHanlinHostSession(successor) }
                self.composition.closeHanlinHostSession(handoff.session)
            } catch {
                let observed = await handoff.host.navigationReceipt(for: handoff.requestID, session: handoff.session)
                if let successor = observed?.successorSession { self.composition.closeHanlinHostSession(successor) }
                self.composition.closeHanlinHostSession(handoff.session)
                if !self.retired {
                    self.manager?.alertMessage = .init(title: String(localized: "Source unavailable"),
                        message: String(localized: "The source could not be opened in the original study window."))
                }
            }
        }
    }

    /// The actual routing/window owner must keep and join this exact barrier
    /// before creating a replacement ChatOwner. Failure remains terminal.
    @discardableResult
    func retire() -> Task<Void, any Error> {
        if let retirementTask { return retirementTask }
        let originalScene = bridgeScene
        let originalAuthority = externalAuthority
        let originalPresentation = presentation
        let completion = presentationCompletion
        let navigation = navigationTask
        let handoff = localHandoff
        let navonClosing = navon?.retire()
        // Publish the join before synchronous revocation callbacks can reenter.
        // Each original retire method returns its own retained, idempotent task.
        let task = Task { @MainActor in
            var failure: (any Error)?
            do { try await originalScene.retire().value } catch { failure = error }
            if let originalAuthority {
                do { try await originalAuthority.retireAndDrain().value }
                catch { failure = failure ?? error }
            }
            do { try await originalPresentation?.revokeAndDrain() }
            catch { failure = failure ?? error }
            await completion?.value
            await navigation?.value
            await handoff?.value
            await navonClosing?.value
            if let failure { throw failure }
        }
        retirementTask = task
        retired = true
        configurationChange = UUID(); bridgeGeneration = UUID()
        localHandoff?.cancel()
        originalScene.retire()
        originalAuthority?.retireAndDrain()
        if let waiting = localDismissal {
            localDismissal = nil
            waiting.continuation.resume(throwing: HanlinHostError.staleContext)
        }
        pendingInspectorReopen?.read?.consent?.revoke(); pendingInspectorReopen = nil
        if let presentation { nativeSession?.finishStudyChatPresentation(presentation.id) }
        navigationTask?.cancel(); navigationTask = nil
        pendingNavigation?.cancel(); pendingNavigation = nil; pendingHistory = nil
        pendingNoteDraft = nil
        pendingReadReopen?.consent?.revoke(); pendingReadReopen = nil; connectionAfterMount = nil
        requestClose()
        return task
    }
}

private struct OtzariaHanlinChatOwnerKey: EnvironmentKey {
    static let defaultValue: OtzariaHanlinChatOwner? = nil
}
extension EnvironmentValues {
    var otzariaHanlinChatOwner: OtzariaHanlinChatOwner? {
        get { self[OtzariaHanlinChatOwnerKey.self] }
        set { self[OtzariaHanlinChatOwnerKey.self] = newValue }
    }
}
#endif
