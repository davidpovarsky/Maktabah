#if os(iOS)
import Foundation
import Observation
import HanlinAgentCore
import HanlinChatCore
import HanlinChatUI
import HanlinHostContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinPlatformContracts
import AI_Hanlin

/// A stateless projection for the original SDK interaction port. It creates
/// only user input; the existing Session/host retain all execution authority.
struct OtzariaHanlinConversationInteractionSource: HanlinHostInteractionSource {
    static func userMessage(for request: HanlinHostInteractionRequest) throws -> String {
        guard request.actionID == "continue_conversation",
              case .object(let parameters) = request.arguments else { throw HanlinHostError.invalidArguments }
        let message: String
        if Set(parameters.keys) == ["message"], case .string(let value)? = parameters["message"] {
            message = value
        } else {
            // The original A2UI renderer serializes RendererAction, not the
            // smaller OpenUI action object. Its resolved context is user input;
            // only the same conversation continuation is supported here.
            let required: Set<String> = ["name", "surfaceId", "sourceComponentId", "timestamp", "context"]
            let keys = Set(parameters.keys)
            guard required.isSubset(of: keys), keys.isSubset(of: required.union(["userMessage", "metadata"])),
                  case .string(let name)? = parameters["name"], name == request.actionID,
                  case .string(let surface)? = parameters["surfaceId"], !surface.isEmpty, surface.utf8.count <= 512,
                  case .string(let component)? = parameters["sourceComponentId"], !component.isEmpty, component.utf8.count <= 512,
                  case .string(let timestamp)? = parameters["timestamp"], !timestamp.isEmpty, timestamp.utf8.count <= 128,
                  case .object(let context)? = parameters["context"], Set(context.keys) == ["message"],
                  case .string(let value)? = context["message"] else { throw HanlinHostError.invalidArguments }
            if let supplied = parameters["userMessage"], case .string = supplied {} else if parameters["userMessage"] != nil {
                throw HanlinHostError.invalidArguments
            }
            if let supplied = parameters["metadata"], case .object = supplied {} else if parameters["metadata"] != nil {
                throw HanlinHostError.invalidArguments
            }
            message = value
        }
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              message.utf8.count <= 32_768 else { throw HanlinHostError.invalidArguments }
        return message
    }

    func prepareInteraction(_ request: HanlinHostInteractionRequest) async throws -> HanlinHostInteractionContinuation {
        .init(userMessage: try Self.userMessage(for: request))
    }
}

/// The original SDK requires one process-owned model container. Install it
/// before borrowing AssistantServices, then reuse it across host windows. This
/// private application catalog never creates an SDK conversation or adopts the
/// Hanlin app's CloudKit, App Group, credentials or conversation database.
@MainActor
enum OtzariaHanlinApplicationCatalog {
    private static var retained: HanlinApplicationContext?

    static func context() throws -> HanlinApplicationContext {
        guard let appID = Bundle.main.bundleIdentifier, !appID.isEmpty else {
            throw HanlinHostError.invalidContext
        }
        if let retained {
            guard retained.configuration.appIdentifier == appID else { throw HanlinHostError.staleContext }
            return retained
        }
        // The one place that decides where provider accounts come from: those all iTorah
        // apps share, with Navon's screen only. The old chat has its own form for them, and
        // with the switch off nothing in it may change. Keys saved in this app stay here.
        let shared = MaayanotNavonScreen.isOn ? MaayanotNavonSharedAccounts(appID: appID) : nil
        let context = try HanlinApplicationContext(configuration: .init(
            appIdentifier: appID, accountIdentifier: "local-provider-catalog",
            workspaceIdentifier: "application-models", storage: .applicationSupport,
            externalCredentials: shared,
            runtime: .applicationSupport(appIdentifier: appID),
            // The full screen reports scene changes to the SDK. This app has its own
            // scripts and background jobs, so the SDK must not start a second set.
            embeddedHost: MaayanotNavonScreen.isOn))
        retained = context
        return context
    }
}

/// Carries only the original current-host callback. It grants no tool or book
/// access. The original SDK retains and revalidates its frozen model, provider
/// and protected credential generation before every request, including retries.
@MainActor
final class OtzariaHanlinCatalogHostBinding {
    private enum Phase { case preparing, suspended, active, revoked }
    private let origin: HanlinHostSession
    private var phase: Phase = .preparing
    private var generation = UUID()
    private var validator: (@MainActor @Sendable () throws -> Void)?

    init(origin: HanlinHostSession,
         validate: @escaping @MainActor @Sendable () throws -> Void) {
        self.origin = origin
        validator = validate
    }

    func requireCurrent() throws {
        try Task.checkCancellation()
        let observed = generation
        guard phase == .preparing || phase == .active, let validator else {
            throw HanlinHostError.staleContext
        }
        try validator()
        // A synchronous native validator may retire this exact callback.
        guard generation == observed, phase == .preparing || phase == .active else {
            throw HanlinHostError.staleContext
        }
        try Task.checkCancellation()
    }

    func suspendForOriginalHandoff() throws {
        guard phase == .preparing else { throw HanlinHostError.staleContext }
        try requireCurrent()
        phase = .suspended; validator = nil; generation = UUID()
    }

    /// Called only after the existing host accepts the connection nonce. The
    /// same conversation and namespace must survive its actual dismissal.
    func activate(identity: HanlinHostSession,
                  validate: @escaping @MainActor @Sendable () throws -> Void) throws {
        guard identity.conversationID == origin.conversationID,
              identity.context.namespace == origin.context.namespace,
              (phase == .preparing && identity.id == origin.id)
                || (phase == .suspended && identity.id != origin.id) else {
            throw HanlinHostError.staleContext
        }
        let observed = generation
        try validate()
        guard generation == observed else { throw HanlinHostError.staleContext }
        phase = .active; validator = validate; generation = UUID()
        try requireCurrent()
    }

    func revoke() {
        phase = .revoked; validator = nil; generation = UUID()
    }
}

/// Restricts the original host protocol for a model that cannot accept tools.
/// The existing host still owns identity, cancellation and source navigation;
/// this projection has no registry, execution path, consent or stored grants.
actor OtzariaHanlinTextOnlyHost: HanlinHostNavigationTransitionSource, HanlinHostCapabilitySource {
    nonisolated let apiVersion: HanlinAPIVersion
    private let identity: HanlinHostSession
    private let original: any HanlinHostNavigationTransitionSource & HanlinHostCapabilitySource

    init(identity: HanlinHostSession,
         original: any HanlinHostNavigationTransitionSource & HanlinHostCapabilitySource) {
        self.identity = identity; self.original = original; apiVersion = original.apiVersion
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try Task.checkCancellation()
        guard session == identity else { throw HanlinHostError.staleContext }
        let current = try await original.context(for: session)
        try Task.checkCancellation()
        guard current == identity.context else { throw HanlinHostError.staleContext }
        return current
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        guard context == identity.context else { throw HanlinHostError.staleContext }
        let current = try await self.context(for: identity)
        return .init(apiVersion: apiVersion, revision: .init(0), context: current, tools: [])
    }

    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        _ = try await context(for: session)
        return .init(activeAliases: [])
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        _ = try await context(for: invocation.session)
        throw HanlinHostError.unsupportedProviderCapability
    }

    func cancel(_ invocation: HanlinToolInvocationID) async { await original.cancel(invocation) }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        guard destination.context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await context(for: identity)
        return try await original.open(destination)
    }

    func openWithContextTransition(_ destination: HanlinHostDestination,
                                   session: HanlinHostSession) async throws -> HanlinHostNavigationReceipt {
        guard destination.context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await context(for: session)
        return try await original.openWithContextTransition(destination, session: session)
    }
}

/// One immutable request from explicit native input. The nonce binds book
/// consent either to the exact temporary configuration or to the original SDK's
/// already-prepared catalog model. No credential is copied into host history.
@MainActor
final class OtzariaHanlinConnectionRequest {
    enum Source {
        case temporary(HanlinChatModelConfiguration)
        case catalog(HanlinApplicationHostModel, OtzariaHanlinCatalogHostBinding)
    }

    let id = UUID()
    let source: Source
    let supportsTools: Bool
    let allowsBackgroundUse: Bool
    init(endpoint: String, modelID: String, credential: String, allowsBackgroundUse: Bool = false) throws {
        let configuration = try OtzariaHanlinChatSession.configuration(
            endpoint: endpoint, modelID: modelID, credential: credential)
        source = .temporary(configuration)
        supportsTools = configuration.supportsToolUse
        self.allowsBackgroundUse = allowsBackgroundUse
    }

    init(model: HanlinApplicationHostModel, binding: OtzariaHanlinCatalogHostBinding, supportsTools: Bool) {
        source = .catalog(model, binding)
        self.supportsTools = supportsTools
        // Catalog credentials stay with the original SDK; this request never exports them.
        self.allowsBackgroundUse = false
    }
}


/// One reusable Stop of the original SDK run. Mark the request synchronously,
/// then join the original producer and native workers before releasing its
/// consumer. Cancelling that consumer first terminally invalidates the SDK
/// Session, which is reserved for an actual presentation/account close.
@MainActor
final class OtzariaHanlinTurnStop {
    private(set) var isRequested = false
    private var originalDrain: Task<HanlinAgentRunCancellation?, any Error>?

    @discardableResult
    func request(agent: HanlinAgentSession, consumer: Task<Void, Never>,
                 drainNativeWorkers: @escaping @MainActor @Sendable () async throws -> Void) -> Task<HanlinAgentRunCancellation?, any Error> {
        if let originalDrain { return originalDrain }
        isRequested = true
        let drain = Task { @MainActor in
            var failure: (any Error)?
            var cancellation: HanlinAgentRunCancellation?
            do {
                let result = try await agent.cancelCurrentRun()
                cancellation = result
                try await drainNativeWorkers()
                guard result?.requiresReconciliation != true else { throw HanlinHostError.unresolvedWrite }
                guard !agent.isInvalidated, !agent.isRunning else { throw HanlinHostError.staleContext }
            } catch { failure = error }
            // The SDK has recorded its reusable cancellation before terminating
            // delivery; its onTermination must never infer an account close.
            consumer.cancel()
            await consumer.value
            if let failure { throw failure }
            return cancellation
        }
        originalDrain = drain
        return drain
    }
}

/// A bounded acceptance journal of original control flow. Every value is a fixed
/// enum or boolean; credentials, model/source text and session identities never
/// enter this schema. It cannot grant access or alter an original outcome.
@MainActor
enum OtzariaHanlinConnectionDiagnostic {
    enum Stage: String {
        case inputConsumed, connectEntered, connectRejected, requestValidated, readRequestValidated
        case readRequestReturned, connectFailed
        case carriedConfigureEntered, carriedConfigureRejected, carriedConfigurationMismatch
        case engineConstructed, configurationActivated, configurationCompleted, configureFailed
        case openEntered, openRejected, openIssued, openFailed, mountObserved
        case consentCaptureEntered, consentCaptured, closeRequested
        case dismissObserved, dismissAccepted, readReopenEntered
        case consentConsumeEntered, consentConsumed
        case sourceComparisonRejected, sourceValidationFailed
        case sendEntered, sendRejected, sendCheckpointFailed, sendCheckpointed, sendSettled
        case streamOpening, streamOpened, streamFinished, streamFailed
        case hostResultObserved, hostResultRetained, hostResultLimitReached, sessionInvalidated
        case streamToolCallObserved, streamToolResultObserved, streamToolResultUnmatched
        case sourceResultObserved, sourceLinkCreated, streamToolOutputDenied
        case streamRunStarted, streamStepStarted, streamTextObserved, streamReasoningObserved
        case streamToolInputStarted, streamToolInputDeltaObserved, streamApprovalRequested, streamApprovalResolved
        case streamStepFinished, streamFinishObserved, streamCancelledObserved, runCompletionObserved
    }
    enum Reason: String {
        case none, cancelled, invalidArguments, invalidContext, staleContext
        case denied, duplicateInvocation, otherHostError, otherError
        case unknownTool, deadlineExceeded, resultMismatch, outputLimitExceeded, unresolvedWrite
        case unsupportedProviderCapability, storeConflict, invalidRecord, storageLimitExceeded
        case nativeProviderInjectionRequired, nativeUnsupportedContent, nativeUnsupportedToolInput, invalidProviderToolSchema
        case invalidSDKConversation, emptyProviderResponse, incompleteProviderResponse
        case finishStop, finishToolCalls, finishLength, finishContentFilter, finishError, finishOther
    }
    enum Flag: String {
        case closed, storageFailed, configured, connecting, hasOperation
        case allowRead, hasReadOffer, hasReadScope, credentialPresent
        case retired, hasPresentation, hasNativeSession, mounted, foreground
        case hasNavigationTask, matchingSession, isPresented, hasPendingReadReopen
        case preservingContinuation, hasConsent, hasConnection
        case sameBackend, sameMappingSource, sameMappingEpoch, sameWorkspaceProjection
        case sameReaderContent, sameReadSource, sameSelection, sameLocale
        case streaming, referenceResult, hostSucceeded, toolFailed, hasOriginalResult
        case hasSources, hasActivities
        case hasActiveTools, searchAdvertised, referenceAdvertised, hasVisibleSchemas
        case approvalAllowed, hasMeaningfulEvents, completionSucceeded, completionCancelled, completionFailed
        case hasAssistantText, hasReasoning
    }

    #if DEBUG && targetEnvironment(simulator)
    private static var boundNonce: String?
    private static var destination: URL?
    private static var events: [[String: Any]] = []
    private static var overflow = false
    private static var firstStreamObservations = Set<String>()
    #endif

    static func reason(for error: any Error) -> Reason {
        if error is CancellationError { return .cancelled }
        if let error = error as? HanlinAISDKError {
            switch error {
            case .nativeProviderInjectionRequired: return .nativeProviderInjectionRequired
            case .nativeUnsupportedContent: return .nativeUnsupportedContent
            case .nativeUnsupportedToolInput: return .nativeUnsupportedToolInput
            case .invalidToolSchema(_): return .invalidProviderToolSchema
            case .invalidConversation(_): return .invalidSDKConversation
            case .emptyProviderResponse(_): return .emptyProviderResponse
            case .incompleteProviderResponse(_): return .incompleteProviderResponse
            }
        }
        guard let error = error as? HanlinHostError else { return .otherError }
        switch error {
        case .invalidArguments: return .invalidArguments
        case .invalidContext: return .invalidContext
        case .staleContext: return .staleContext
        case .denied: return .denied
        case .duplicateInvocation: return .duplicateInvocation
        case .unknownTool: return .unknownTool
        case .deadlineExceeded: return .deadlineExceeded
        case .resultMismatch: return .resultMismatch
        case .outputLimitExceeded: return .outputLimitExceeded
        case .unresolvedWrite: return .unresolvedWrite
        case .unsupportedProviderCapability: return .unsupportedProviderCapability
        case .storeConflict: return .storeConflict
        case .invalidRecord: return .invalidRecord
        case .storageLimitExceeded: return .storageLimitExceeded
        default: return .otherHostError
        }
    }



    /// Observe only finite facts from original public stream events. Payloads,
    /// provider strings, IDs and usage values never enter the journal.
    static func observeStreamEvent(_ event: HanlinAISDKStreamEvent) {
        #if DEBUG && targetEnvironment(simulator)
        switch event {
        case .runStarted:
            record(.streamRunStarted)
        case .stepStarted(_, let preparation):
            record(.streamStepStarted, flags: [
                .hasActiveTools: !preparation.activeToolAliases.isEmpty,
                .searchAdvertised: preparation.activeToolAliases.contains("otzaria_search_query"),
                .referenceAdvertised: preparation.activeToolAliases.contains("otzaria_catalog_resolve_reference"),
                .hasVisibleSchemas: preparation.visibleSchemaBytes > 0,
            ])
        case .textDelta(let text):
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                recordFirst(.streamTextObserved)
            }
        case .reasoningDelta(let text):
            if !text.isEmpty { recordFirst(.streamReasoningObserved) }
        case .toolCallArgumentsStarted:
            recordFirst(.streamToolInputStarted)
        case .toolCallArgumentsDelta(_, let delta):
            if !delta.isEmpty { recordFirst(.streamToolInputDeltaObserved) }
        case .toolApprovalRequest:
            recordFirst(.streamApprovalRequested)
        case .toolApprovalResolved(_, let allowed):
            recordFirst(.streamApprovalResolved, flags: [.approvalAllowed: allowed])
        case .stepFinished(_, let reason, _, let meaningfulEventCount):
            record(.streamStepFinished, reason: finishReason(reason), flags: [
                .hasMeaningfulEvents: meaningfulEventCount > 0,
            ])
        case .finished(let reason, _):
            record(.streamFinishObserved, reason: finishReason(reason))
        case .cancelled:
            record(.streamCancelledObserved)
        default:
            break
        }
        #endif
    }

    /// This callback only observes the original completion; it cannot settle,
    /// cancel, invalidate or otherwise change the original run.
    static func observeRunCompletion(_ completion: HanlinAgentRunCompletion, matchingSession: Bool) {
        #if DEBUG && targetEnvironment(simulator)
        var flags: [Flag: Bool] = [
            .matchingSession: matchingSession,
            .completionSucceeded: false, .completionCancelled: false, .completionFailed: false,
        ]
        let completionReason: Reason
        switch completion.outcome {
        case .completed:
            flags[.completionSucceeded] = true
            completionReason = .none
        case .cancelled:
            flags[.completionCancelled] = true
            completionReason = .cancelled
        case .failed(let error):
            flags[.completionFailed] = true
            completionReason = reason(for: error)
        }
        record(.runCompletionObserved, reason: completionReason, flags: flags)
        #endif
    }

    static func beginStreamObservation() {
        #if DEBUG && targetEnvironment(simulator)
        firstStreamObservations.removeAll(keepingCapacity: true)
        #endif
    }

    private static func recordFirst(_ stage: Stage, flags: [Flag: Bool] = [:]) {
        #if DEBUG && targetEnvironment(simulator)
        guard firstStreamObservations.insert(stage.rawValue).inserted else { return }
        record(stage, flags: flags)
        #endif
    }

    private static func finishReason(_ value: String) -> Reason {
        switch value {
        case "stop": return .finishStop
        case "tool_calls", "tool-calls": return .finishToolCalls
        case "length": return .finishLength
        case "content_filter", "content-filter": return .finishContentFilter
        case "error": return .finishError
        default: return .finishOther
        }
    }

    /// Only the original one-use input consumer calls this after validating,
    /// consuming and applying that exact input. Existing evidence is preserved.
    static func beginOwnedLiveInput(nonce: String) {
        #if DEBUG && targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        guard boundNonce == nil,
              environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"] == "1",
              environment["OTZARIA_HANLIN_LIVE_NONCE"] == nonce,
              UUID(uuidString: nonce)?.uuidString == nonce else { return }
        do {
            let directory = try FileManager.default.url(for: .documentDirectory,
                in: .userDomainMask, appropriateFor: nil, create: false)
            let file = directory.appendingPathComponent("otzaria-hanlin-connection-stages-" + nonce + ".json")
            let initial: [[String: Any]] = [[
                "sequence": 1, "stage": Stage.inputConsumed.rawValue,
                "reason": Reason.none.rawValue, "flags": [String: Bool](),
            ]]
            let data = try JSONSerialization.data(withJSONObject: [
                "schemaVersion": 1, "overflow": false, "events": initial,
            ], options: [.sortedKeys])
            try data.write(to: file, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            events = initial
            overflow = false
            destination = file
            boundNonce = nonce
        } catch {
            // Keep the original business flow and any preexisting evidence.
            // A missing/incomplete journal is not diagnostic success.
        }
        #endif
    }

    static func record(_ stage: Stage, reason: Reason = .none, flags: [Flag: Bool] = [:]) {
        #if DEBUG && targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        guard let boundNonce, let file = destination,
              environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"] == "1",
              environment["OTZARIA_HANLIN_LIVE_NONCE"] == boundNonce else { return }
        if events.count < 96 && flags.count <= 9 {
            events.append([
                "sequence": events.count + 1,
                "stage": stage.rawValue,
                "reason": reason.rawValue,
                "flags": Dictionary(uniqueKeysWithValues: flags.map { ($0.key.rawValue, $0.value) }),
            ])
        } else { overflow = true }
        do {
            let data = try JSONSerialization.data(withJSONObject: [
                "schemaVersion": 1, "overflow": overflow, "events": events,
            ], options: [.sortedKeys])
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            // Diagnostic I/O never changes the original action, error, guard or
            // cleanup. The collector reports a missing journal explicitly.
        }
        #endif
    }
}

/// Owner decision, 2026-12-22: the assistant may read the open book unless the
/// user turned that off. This covers `OtzariaHanlinCurrentWorkReadScope` only, one
/// book and no changes. It must never become the default for another permission.
enum OtzariaHanlinBookAccess {
    static let key = "maayanot.assistant.readsOpenBook"
    /// Only the user's own switch writes a value, so a missing one means this.
    static let defaultValue = true

    static func turnOff(in defaults: UserDefaults = .standard) { defaults.set(false, forKey: key) }

    /// A default must not block a chat that cannot use it: with no readable book,
    /// or a text-only model, the chat connects without book access.
    static func shouldRequest(isOn: Bool, hasOpenBook: Bool, supportsTools: Bool) -> Bool {
        isOn && hasOpenBook && supportsTools
    }
}

/// The host refuses a chat with book access until its connection is recorded.
/// Asking the host first made every such connection fail, so it is asked last.
enum OtzariaHanlinConnectionActivation {
    @MainActor
    static func run(checkOwner: @MainActor () throws -> Void,
                    recordConnection: @MainActor () throws -> Void,
                    checkHost: @MainActor () async throws -> Void) async throws {
        try checkOwner()
        try recordConnection()
        try await checkHost()
    }
}

/// What the chat offers after connecting with book access failed. The failed
/// connection's book permission has ended; a retry asks for a new one.
@MainActor
struct OtzariaHanlinSetupRecovery {
    enum Choice { case retryWithBook, continueWithoutBook }
    enum Action {
        case requestBook(OtzariaHanlinConnectionRequest)
        case connect(OtzariaHanlinConnectionRequest)
        case catalogModel(UUID, readsBook: Bool)
    }

    let request: OtzariaHanlinConnectionRequest

    func choices(hasOpenBook: Bool) -> [Choice] {
        hasOpenBook ? [.retryWithBook, .continueWithoutBook] : [.continueWithoutBook]
    }

    func action(for choice: Choice) -> Action {
        let readsBook = choice == .retryWithBook
        switch request.source {
        // A saved model's binding ended with the failed connection, so the
        // model is prepared again instead of reusing the request.
        case .catalog(let prepared, _): return .catalogModel(prepared.model.id, readsBook: readsBook)
        case .temporary: return readsBook ? .requestBook(request) : .connect(request)
        }
    }
}

/// Scene-owned presentation state around the original SDK session and engine.
/// The original Core/scene adapter remains the only source of host authority.
@MainActor @Observable
final class OtzariaHanlinChatSession: Identifiable {
    let identity: HanlinHostSession
    nonisolated var id: UUID { identity.id }
    private var draftRevision = UUID()
    private(set) var draft = "" {
        didSet {
            // Write identity is ephemeral and advances even for an explicit
            // same-string clear. History remains owned by the existing store.
            draftRevision = UUID()
            historyChanged()
        }
    }
    var selectedProfile: PresentationReference { didSet { historyChanged() } }
    private(set) var messages: [HanlinChatMessage] = []
    private(set) var messageStates: [UUID: MessageOpenUIStateStore] = [:]
    private(set) var activities: [Activity] = []
    private(set) var reasoning: [UUID: String] = [:]
    private(set) var sources: [OtzariaHanlinSourceLink] = []
    private(set) var draftCapabilities: [HanlinCapabilityAttachment] = [] { didSet { historyChanged() } }
    private(set) var messageCapabilities: [UUID: [HanlinCapabilityAttachment]] = [:]
    private(set) var structuredRuns: [UUID: UUID] = [:]
    private(set) var visibleStructuredMessages = Set<UUID>()
    private(set) var structuredDisplayRevision: UInt64 = 0
    private var structuredAdmission = OtzariaHanlinStructuredPresentationAdmission()
    private(set) var capabilityCatalog: [HanlinComposerCapabilityDescriptor] = []
    private(set) var supportsModelTools = true
    private(set) var assistantServices: HanlinAssistantServices?
    private(set) var modelCatalog: HanlinApplicationContext?
    private(set) var miniAppsCatalog: OtzariaMiniAppsCatalogSession?
    let assistantConsent = HanlinAppToolConsent()
    private(set) var isNavigating = false
    private(set) var isConfigured = false
    private(set) var isConnecting = false
    private(set) var isStreaming = false
    private(set) var errorMessage: String?
    private(set) var setupRecovery: OtzariaHanlinSetupRecovery?
    let presentationDescriptor: HostPresentationDescriptor
    let currentWorkReadOffer: OtzariaHanlinCurrentWorkReadScope?
    /// The book in the reader, also when the assistant cannot read it.
    let openBookTitle: String?
    let currentWorkReadScope: OtzariaHanlinCurrentWorkReadScope?
    private let requiredConfigurationID: UUID?

    typealias Activity = OtzariaHanlinToolActivity

    @ObservationIgnored private let host: OtzariaHanlinHostAdapter
    @ObservationIgnored private let validateOwner: @MainActor () throws -> Void
    @ObservationIgnored private let onClose: @MainActor () -> Void
    @ObservationIgnored private let onNavigate: @MainActor (URL) async throws -> Void
    @ObservationIgnored private let onPrepareNoteDraft: @MainActor (String) throws -> Void
    @ObservationIgnored private let onConnectionConfigured: @MainActor (UUID) throws -> Void
    @ObservationIgnored private let onRequestReadConnection: @MainActor (OtzariaHanlinConnectionRequest, OtzariaHanlinCurrentWorkReadScope) throws -> Void
    @ObservationIgnored private let onReadSetupFailed: @MainActor (OtzariaHanlinConnectionRequest) -> Void
    @ObservationIgnored private let sourceDestination: @MainActor (OtzariaHanlinSourceRequest) throws -> URL?
    @ObservationIgnored private let prepareOriginalLibraryTools: (@MainActor () async throws -> Void)?
    @ObservationIgnored private var originalLibraryPreparationAttempted = false
    @ObservationIgnored private var originalLibraryPrepared = false
    @ObservationIgnored private var pendingHostResults: [String: HanlinHostResultEvent] = [:]
    @ObservationIgnored private var pendingSourceReceipts: [UUID: HanlinHostResultEvent] = [:]
    /// Ephemeral UI bindings to the original SDK's admitted receipt. History
    /// retains the label/destination only and never restores this authority.
    private struct LiveSource {
        let link: OtzariaHanlinSourceLink
        let event: HanlinHostResultEvent
        let origin: HanlinHostInteractionOrigin
    }
    @ObservationIgnored private var liveSources: [UUID: LiveSource] = [:]
    private struct RestoredCatalogSource {
        let link: OtzariaHanlinSourceLink
        let receipt: OtzariaHanlinRestoredCatalogSource
    }
    /// Public metadata only, recovered from the original store. This map never
    /// restores SDK interaction admission or enables OpenUI/prose actions.
    @ObservationIgnored private var restoredCatalogSources: [UUID: RestoredCatalogSource] = [:]
    private struct PresentationPartKey: Hashable {
        let messageID: UUID
        let partID: String
    }
    /// Original inline part IDs are strings. The SDK accepts a host-owned UUID
    /// per actual completed part; the mapping is transient and never replayed.
    @ObservationIgnored private var liveConversationInteractions: [PresentationPartKey: HanlinHostInteractionOrigin] = [:]
    @ObservationIgnored private var completedSourceRuns = Set<UUID>()
    /// A native note proposal is offered only after this consumer has drained
    /// an actually completed response. History never recreates this admission.
    @ObservationIgnored private var completedNoteMessages = Set<UUID>()
    @ObservationIgnored private let store: OtzariaHanlinScopedConversationStore
    @ObservationIgnored private var historyRevision: UInt64?
    @ObservationIgnored private var storageFailed = false
    @ObservationIgnored private var isMutatingHistory = false
    @ObservationIgnored private var agent: HanlinAgentSession?
    @ObservationIgnored private var model: HanlinModelReference?
    @ObservationIgnored private var modelSystemPrompt: String?
    @ObservationIgnored private var supportsStructuredResponses = false
    @ObservationIgnored private var structuredConsumer: HanlinA2UIPresentationConsumer?
    @ObservationIgnored private var structuredHistory: HanlinA2UIPresentationConsumer?
    @ObservationIgnored private var completedStructuredRuns = Set<UUID>()
    @ObservationIgnored private var catalogHostBinding: OtzariaHanlinCatalogHostBinding?
    @ObservationIgnored private var preparingCatalogBinding: OtzariaHanlinCatalogHostBinding?
    @ObservationIgnored private var connectionOperationID: UUID?
    @ObservationIgnored private var assistantHost: HanlinAssistantConversationHost?
    @ObservationIgnored private var composedHost: OtzariaHanlinComposedHost?
    @ObservationIgnored private var currentToolReferences: [HanlinSkillToolReference] = []
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var turnStop: OtzariaHanlinTurnStop?
    @ObservationIgnored private var stopOperation: Task<Void, Never>?
    @ObservationIgnored private var sourceNavigation: Task<Void, Error>?
    @ObservationIgnored private var revocationTask: Task<Void, Error>?
    @ObservationIgnored private var closed = false

    init(identity: HanlinHostSession, host: OtzariaHanlinHostAdapter,
         store: OtzariaHanlinScopedConversationStore,
         currentWorkReadOffer: OtzariaHanlinCurrentWorkReadScope? = nil,
         openBookTitle: String? = nil,
         currentWorkReadScope: OtzariaHanlinCurrentWorkReadScope? = nil,
         requiredConfigurationID: UUID? = nil,
         prepareOriginalLibraryTools: (@MainActor () async throws -> Void)? = nil,
         onConnectionConfigured: @escaping @MainActor (UUID) throws -> Void = { _ in },
         onRequestReadConnection: @escaping @MainActor (OtzariaHanlinConnectionRequest, OtzariaHanlinCurrentWorkReadScope) throws -> Void = { _, _ in throw HanlinHostError.denied },
         onReadSetupFailed: @escaping @MainActor (OtzariaHanlinConnectionRequest) -> Void,
         setupRecovery: OtzariaHanlinSetupRecovery? = nil,
         sourceDestination: @escaping @MainActor (OtzariaHanlinSourceRequest) throws -> URL?,
         validateOwner: @escaping @MainActor () throws -> Void,
         onClose: @escaping @MainActor () -> Void,
         onNavigate: @escaping @MainActor (URL) async throws -> Void,
         onPrepareNoteDraft: @escaping @MainActor (String) throws -> Void = { _ in throw HanlinHostError.denied }) throws {
        self.identity = identity; self.host = host; self.store = store; self.sourceDestination = sourceDestination
        self.validateOwner = validateOwner; self.onClose = onClose; self.onNavigate = onNavigate
        self.onPrepareNoteDraft = onPrepareNoteDraft
        self.openBookTitle = openBookTitle
        self.currentWorkReadOffer = currentWorkReadOffer; self.currentWorkReadScope = currentWorkReadScope
        self.requiredConfigurationID = requiredConfigurationID
        self.prepareOriginalLibraryTools = prepareOriginalLibraryTools
        self.onConnectionConfigured = onConnectionConfigured; self.onRequestReadConnection = onRequestReadConnection
        self.onReadSetupFailed = onReadSetupFailed; self.setupRecovery = setupRecovery
        guard (currentWorkReadScope == nil) == (requiredConfigurationID == nil) else { throw HanlinHostError.denied }
        let descriptor = try OpenUICatalogs.host(appID: identity.context.namespace.app, research: true)
        presentationDescriptor = descriptor
        selectedProfile = descriptor.defaultProfile
        // Observable draft and profile setters can checkpoint. Restore the
        // entire snapshot before either setter may write to its original file.
        isMutatingHistory = true
        defer { isMutatingHistory = false }
        if let (history, revision) = try store.history() {
            _ = try ProfileResolver.resolve(host: descriptor, conversationID: identity.conversationID,
                assignment: .init(conversationID: identity.conversationID, profile: history.selectedProfile))
            for snapshot in history.presentations.values {
                let original = try ProfileResolver.resolve(host: descriptor, conversationID: identity.conversationID,
                    assignment: .init(conversationID: identity.conversationID, profile: snapshot.profile.profile.reference))
                guard original == snapshot.profile else { throw HanlinHostError.invalidRecord }
            }
            historyRevision = revision
            draft = history.draft; selectedProfile = history.selectedProfile
            messages = history.messages; reasoning = history.reasoning; sources = history.sources
            draftCapabilities = history.draftCapabilities ?? []
            messageCapabilities = history.messageCapabilities ?? [:]
            structuredRuns = history.structuredRuns ?? [:]
            activities = history.activities.map {
                var value = $0
                if value.isActive { value.isActive = false; value.status = String(localized: "Interrupted") }
                return value
            }
            for (id, snapshot) in history.presentations { messageStates[id] = MessageOpenUIStateStore(snapshot: snapshot) }
            if let record = try store.load(identity.conversationID, namespace: identity.context.namespace) {
                try restoreStructuredAnswers(history, from: record)
                for source in history.sources {
                    let receipts = history.activities.compactMap { activity -> OtzariaHanlinRestoredCatalogSource? in
                        guard activity.messageID == source.messageID, !activity.isActive,
                              activity.name == "otzaria_catalog_resolve_reference",
                              let result = activity.result else { return nil }
                        return try? OtzariaHanlinSourceReceipt.restoredCatalog(resultID: source.id,
                            providerCallID: activity.id, alias: activity.name, resultJSON: result,
                            record: record, session: identity)
                    }
                    if receipts.count == 1, let receipt = receipts.first {
                        restoredCatalogSources[source.id] = .init(link: source, receipt: receipt)
                    }
                }
            }
        }
        for state in messageStates.values { observe(state) }
    }

    private func observe(_ state: MessageOpenUIStateStore) {
        state.onChange = { [weak self] _ in self?.historyChanged() }
    }

    private func checkpoint() throws {
        // Merely opening the native conversation picker does not create an
        // empty saved chat. A user draft, message or appearance choice does.
        if historyRevision == nil, draft.isEmpty, draftCapabilities.isEmpty, messages.isEmpty,
           selectedProfile == presentationDescriptor.defaultProfile { return }
        let history = OtzariaHanlinHistory(draft: draft, selectedProfile: selectedProfile, messages: messages,
            presentations: messageStates.mapValues(\.snapshot), activities: activities, reasoning: reasoning, sources: sources,
            draftCapabilities: draftCapabilities.isEmpty ? nil : draftCapabilities,
            messageCapabilities: messageCapabilities.isEmpty ? nil : messageCapabilities,
            structuredRuns: structuredRuns.isEmpty ? nil : structuredRuns)
        historyRevision = try store.saveHistory(history, replacing: historyRevision)
    }

    private func historyChanged() {
        guard !closed, !storageFailed, !isMutatingHistory else { return }
        do { try checkpoint() }
        catch {
            storageFailed = true
            operation?.cancel()
            errorMessage = String(localized: "The conversation could not be saved. Close and reopen it before continuing; the previous saved conversation is preserved.")
        }
    }

    /// A live read of this presentation's original draft owner, never a render snapshot.
    func readCurrentDraftTextState() -> NativeMultilineTextEditor.TextState? {
        guard !closed else { return nil }
        do { try validateOwner() }
        catch { return nil }
        return .init(ownerID: identity.id, revision: draftRevision, text: draft)
    }

    /// A retained native callback cannot write after this original owner is revoked.
    func updateDraftFromEditor(_ value: String) {
        guard !storageFailed, readCurrentDraftTextState() != nil else { return }
        draft = value
    }

    private var canBeginTurn: Bool {
        isConfigured && !closed && !storageFailed && !isStreaming && !isConnecting && !isNavigating
            && operation == nil && stopOperation == nil && turnStop == nil && sourceNavigation == nil && messages.count <= 254
            && (!supportsStructuredResponses || structuredAdmission.canBeginTurn)
    }

    var structuredAnswerRequiresReopen: Bool {
        supportsStructuredResponses && !closed && !isStreaming && operation == nil && stopOperation == nil
            && !structuredAdmission.canBeginTurn
    }

    var canSend: Bool {
        canBeginTurn
            && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && draft.utf8.count <= 32_768
            && (supportsModelTools || draftCapabilities.isEmpty)
            && draftCapabilities.allSatisfy { attachment in
                capabilityCatalog.first(where: { $0.id == attachment.reference.id })?
                    .validationIssues(for: attachment).isEmpty == true
            }
    }

    var profile: ResolvedPresentationProfile? {
        try? ProfileResolver.resolve(host: presentationDescriptor, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: selectedProfile))
    }

    private func requireCurrent() async throws {
        guard !closed else { throw HanlinHostError.staleContext }
        try validateOwner()
        let current = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !closed, current == identity.context else { throw HanlinHostError.staleContext }
        try validateOwner()
    }
}

// MARK: - Model selection and connection

extension OtzariaHanlinChatSession {
    /// Only the current native presentation opens the original settings or
    /// picker. App-wide provider preferences outlive this session; its access
    /// and model execution callbacks do not.
    @discardableResult
    func prepareModelCatalog() -> Bool {
        guard !closed, !storageFailed, !isStreaming, !isConnecting else { return false }
        do {
            try validateOwner()
            let context = try OtzariaHanlinApplicationCatalog.context()
            try validateOwner()
            guard !closed else { throw HanlinHostError.staleContext }
            modelCatalog = context
            return true
        } catch {
            if !closed { errorMessage = String(localized: "Model settings are unavailable for this study window.") }
            return false
        }
    }

    /// Select through the original catalog and prepare its original engine;
    /// selecting or connecting still never sends a message. Preparation freezes
    /// the SDK's provider/credential generation BEFORE a book-consent handoff.
    func configureCatalogModel(_ modelID: UUID, allowCurrentWorkRead: Bool = false) {
        guard !closed, !storageFailed, !isConfigured, !isConnecting, operation == nil else { return }
        setupRecovery = nil
        let attempt = UUID()
        connectionOperationID = attempt
        isConnecting = true
        operation = Task { @MainActor [weak self] in
            guard let self else { return }
            let binding = OtzariaHanlinCatalogHostBinding(origin: self.identity) { [weak self] in
                guard let self, !self.closed else { throw HanlinHostError.staleContext }
                try self.validateOwner()
            }
            self.preparingCatalogBinding = binding
            defer {
                if self.connectionOperationID == attempt {
                    self.preparingCatalogBinding = nil
                    self.isConnecting = false; self.operation = nil; self.connectionOperationID = nil
                }
            }
            do {
                try await self.requireCurrent()
                let context = try OtzariaHanlinApplicationCatalog.context()
                self.modelCatalog = context
                await context.prepareApplication()
                try await self.requireCurrent()
                let prepared = try await context.prepareModelForHost(modelID) {
                    try binding.requireCurrent()
                }
                let provider = await prepared.engine.providerDescriptor.kind
                // Respect the original model's declared capability. Its local
                // factories additionally constrain localLLM and Apple System;
                // a custom Apple tool bridge is not narrowed by provider alone.
                let supportsTools = prepared.model.supportsTools && provider != .localLLM
                    && !(provider == .appleOnDevice
                         && prepared.reference.modelID == HanlinAppleOnDeviceProvider.modelID)
                try await self.requireCurrent()
                guard self.connectionOperationID == attempt else { throw HanlinHostError.staleContext }
                let request = OtzariaHanlinConnectionRequest(model: prepared, binding: binding, supportsTools: supportsTools)
                // Access is on by default, so a model found here to be text-only
                // connects without it. The chat then says that it is text-only.
                if OtzariaHanlinBookAccess.shouldRequest(isOn: allowCurrentWorkRead,
                    hasOpenBook: self.currentWorkReadOffer != nil, supportsTools: supportsTools) {
                    guard self.currentWorkReadScope == nil, let offer = self.currentWorkReadOffer else {
                        throw HanlinHostError.denied
                    }
                    try binding.suspendForOriginalHandoff()
                    // No native work remains in this preparation. The existing
                    // owner now carries this exact request through dismissal.
                    self.preparingCatalogBinding = nil
                    self.isConnecting = false; self.operation = nil; self.connectionOperationID = nil
                    try self.onRequestReadConnection(request, offer)
                } else {
                    self.preparingCatalogBinding = nil
                    self.isConnecting = false; self.operation = nil; self.connectionOperationID = nil
                    self.configure(request)
                }
            } catch {
                binding.revoke()
                if !self.closed {
                    if allowCurrentWorkRead, let hostError = error as? HanlinHostError,
                       case .unsupportedProviderCapability = hostError {
                        self.errorMessage = String(localized: "This model cannot use book access. Turn off book access and connect again.")
                    } else {
                        self.errorMessage = String(localized: "The selected model changed or is unavailable. Open Models or Providers and select it again.")
                    }
                }
            }
        }
    }

    /// The user's answer after connecting with book access failed. Continuing
    /// without the book covers this chat only; it does not store "off".
    func recoverSetup(_ choice: OtzariaHanlinSetupRecovery.Choice) {
        guard !closed, !storageFailed, !isConfigured, !isConnecting, operation == nil,
              let recovery = setupRecovery else { return }
        setupRecovery = nil; errorMessage = nil
        switch recovery.action(for: choice) {
        case .catalogModel(let id, let readsBook): configureCatalogModel(id, allowCurrentWorkRead: readsBook)
        case .connect(let request): configure(request)
        case .requestBook(let request):
            do {
                guard let offer = currentWorkReadOffer else { throw HanlinHostError.staleContext }
                try validateOwner()
                try onRequestReadConnection(request, offer)
            } catch { if !closed { setupRecovery = recovery } }
        }
    }

    /// Explicit native input only. Reading is OFF unless this exact connection
    /// form action requests the displayed current work. That action only queues
    /// a source-bound dismissal/reopen; it never sends a model message.
    func configure(endpoint: String, modelID: String, credential: String, allowCurrentWorkRead: Bool = false,
                   allowBackgroundUse: Bool = false) {
        OtzariaHanlinConnectionDiagnostic.record(.connectEntered, flags: [
            .closed: closed, .storageFailed: storageFailed, .configured: isConfigured,
            .connecting: isConnecting, .hasOperation: operation != nil,
            .allowRead: allowCurrentWorkRead, .hasReadOffer: currentWorkReadOffer != nil,
            .hasReadScope: currentWorkReadScope != nil, .credentialPresent: !credential.isEmpty,
        ])
        guard !closed, !storageFailed, !isConfigured, !isConnecting, operation == nil else {
            OtzariaHanlinConnectionDiagnostic.record(.connectRejected)
            return
        }
        setupRecovery = nil
        do {
            let request = try OtzariaHanlinConnectionRequest(endpoint: endpoint, modelID: modelID, credential: credential,
                allowsBackgroundUse: allowBackgroundUse)
            OtzariaHanlinConnectionDiagnostic.record(.requestValidated)
            if allowCurrentWorkRead {
                guard currentWorkReadScope == nil, let offer = currentWorkReadOffer else { throw HanlinHostError.denied }
                try validateOwner()
                OtzariaHanlinConnectionDiagnostic.record(.readRequestValidated)
                try onRequestReadConnection(request, offer)
                OtzariaHanlinConnectionDiagnostic.record(.readRequestReturned, flags: [.closed: closed])
            } else {
                configure(request)
            }
        } catch {
            OtzariaHanlinConnectionDiagnostic.record(.connectFailed, reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
            if !closed { errorMessage = String(localized: "The connection could not be configured. Check the address, model and key.") }
        }
    }

    /// Only the original owner may carry the same immutable request through an
    /// actual sheet dismissal. A different request cannot reuse its read grant.
    func configure(_ request: OtzariaHanlinConnectionRequest) {
        OtzariaHanlinConnectionDiagnostic.record(.carriedConfigureEntered, flags: [
            .closed: closed, .storageFailed: storageFailed, .configured: isConfigured,
            .connecting: isConnecting, .hasOperation: operation != nil,
            .hasReadScope: currentWorkReadScope != nil,
        ])
        guard !closed, !storageFailed, !isConfigured, !isConnecting, operation == nil else {
            OtzariaHanlinConnectionDiagnostic.record(.carriedConfigureRejected)
            return
        }
        guard requiredConfigurationID == nil || requiredConfigurationID == request.id else {
            OtzariaHanlinConnectionDiagnostic.record(.carriedConfigurationMismatch)
            onClose(); return
        }
        let attempt = UUID()
        connectionOperationID = attempt
        isConnecting = true
        operation = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.connectionOperationID == attempt {
                    self.isConnecting = false; self.operation = nil; self.connectionOperationID = nil
                }
            }
            do {
                try Task.checkCancellation()
                try self.validateOwner()
                guard request.supportsTools || self.currentWorkReadScope == nil else {
                    throw HanlinHostError.unsupportedProviderCapability
                }
                let engine: HanlinAISDKAgentEngine
                let reference: HanlinModelReference
                let systemPrompt: String?
                switch request.source {
                case .temporary(let configuration):
                    engine = try HanlinAISDKAgentEngine(configuration: configuration,
                        fetch: HanlinAISDKProviderFactory.makeFetch(sessionConfiguration: .ephemeral))
                    reference = .init(provider: HanlinAISDKProviderFactory.descriptor(for: configuration).kind.rawValue,
                                      modelID: configuration.baseModelID)
                    systemPrompt = nil
                case .catalog(let prepared, _):
                    engine = prepared.engine; reference = prepared.reference; systemPrompt = prepared.systemPrompt
                }
                let structuredResponses = HanlinNativeStructuredResponse.supports(await engine.providerDescriptor)
                try await OtzariaHanlinConnectionActivation.run(checkOwner: {
                    try Task.checkCancellation()
                    guard !self.closed else { throw HanlinHostError.staleContext }
                    try self.validateOwner()
                    OtzariaHanlinConnectionDiagnostic.record(.engineConstructed)
                }, recordConnection: {
                    try self.onConnectionConfigured(request.id)
                    if case .catalog(_, let binding) = request.source {
                        try binding.activate(identity: self.identity) { [weak self] in
                            guard let self, !self.closed else { throw HanlinHostError.staleContext }
                            try self.validateOwner()
                        }
                        self.catalogHostBinding = binding
                    }
                    OtzariaHanlinConnectionDiagnostic.record(.configurationActivated)
                }, checkHost: { try await self.requireCurrent() })
                // Same retained configuration operation, after original consent
                // activation and before the FIRST original catalog/SDK Session.
                try await self.prepareOriginalLibraryBeforeCatalog()
                let composed = try await self.configureAssistantHost()
                // The owner may close while the original assistant prepares.
                // A closed presentation must not issue a late SDK Session after
                // its revocation task captured the existing original work.
                try Task.checkCancellation()
                guard !self.closed else { throw HanlinHostError.staleContext }
                let modelHost: any HanlinHostNavigationTransitionSource & HanlinHostCapabilitySource
                if request.supportsTools { modelHost = composed }
                else { modelHost = OtzariaHanlinTextOnlyHost(identity: self.identity, original: composed) }
                let session = HanlinAgentSession(identity: self.identity, host: modelHost, engine: engine,
                    store: self.store, capabilities: modelHost, interactions: OtzariaHanlinConversationInteractionSource())
                session.onProviderToolApproval = { [weak self] approval in
                    guard let self, self.supportsModelTools, !self.closed, self.isStreaming,
                          self.turnStop?.isRequested != true, approval.session == self.identity,
                          (try? self.validateOwner()) != nil else { return false }
                    return await self.assistantConsent.request(approval)
                }
                session.onHostResult = { [weak self] event in
                    var hostSucceeded = false
                    if case .completed = event.result.result.outcome { hostSucceeded = true }
                    OtzariaHanlinConnectionDiagnostic.record(.hostResultObserved, flags: [
                        .closed: self?.closed ?? true, .streaming: self?.isStreaming ?? false,
                        .matchingSession: self.map { event.call.session == $0.identity } ?? false,
                        .referenceResult: event.call.logicalToolID.localToolID.rawValue == "catalog.resolve-reference",
                        .hostSucceeded: hostSucceeded,
                    ])
                    guard let self, !self.closed, self.isStreaming, self.turnStop?.isRequested != true,
                          event.call.session == self.identity else { return }
                    let key = event.call.runID.uuidString + ":" + event.call.providerCallID
                    guard self.pendingHostResults.count < 256 else {
                        OtzariaHanlinConnectionDiagnostic.record(.hostResultLimitReached)
                        self.operation?.cancel(); return
                    }
                    self.pendingHostResults[key] = event
                    OtzariaHanlinConnectionDiagnostic.record(.hostResultRetained)
                }
                session.onRunCompletion = { [weak self] completion in
                    OtzariaHanlinConnectionDiagnostic.observeRunCompletion(completion,
                        matchingSession: self.map { completion.session == $0.identity } ?? false)
                    guard let self, !self.closed, completion.session == self.identity else { return }
                    if let consumer = self.structuredConsumer {
                        self.structuredAdmission.observeOriginalRun(completion.runID)
                        consumer.completed(completion)
                    }
                    if case .completed = completion.outcome, self.turnStop?.isRequested != true {
                        self.completedSourceRuns.insert(completion.runID)
                    } else {
                        self.revokeSourceControls(runID: completion.runID)
                        self.revokeConversationControls(runID: completion.runID)
                    }
                }
                session.onSessionInvalidated = { [weak self] original in
                    OtzariaHanlinConnectionDiagnostic.record(.sessionInvalidated, flags: [.closed: self?.closed ?? true])
                    guard let self, !self.closed else { return }
                    self.structuredConsumer?.invalidate(original)
                    self.onClose()
                }
                if request.allowsBackgroundUse {
                    guard case .temporary(let configuration) = request.source else {
                        throw HanlinHostError.denied
                    }
                    try self.validateOwner()
                    try MaktabahHanlinConnections.enable(namespace: self.identity.context.namespace,
                        title: self.backgroundConnectionTitle(), configuration: configuration)
                }
                self.agent = session
                self.model = reference
                self.modelSystemPrompt = systemPrompt
                self.supportsStructuredResponses = structuredResponses
                if structuredResponses {
                    self.structuredConsumer = HanlinA2UIPresentationConsumer(session: session) { [weak self] request, key in
                        self?.requestStructuredContinuation(request, key: key)
                    }
                }
                self.supportsModelTools = request.supportsTools
                if !request.supportsTools { self.capabilityCatalog.removeAll(); self.currentToolReferences.removeAll() }
                self.isConfigured = true
                self.errorMessage = nil
                OtzariaHanlinConnectionDiagnostic.record(.configurationCompleted)
            } catch {
                if case .catalog(_, let binding) = request.source { binding.revoke() }
                self.catalogHostBinding = nil
                OtzariaHanlinConnectionDiagnostic.record(.configureFailed,
                    reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
                if !self.closed {
                    // A failed granted connection cannot be retried with a new
                    // endpoint/key while retaining the previous user's consent.
                    // The owner reopens the chat without it and offers a retry;
                    // only closing here would lose the chat without a word.
                    if self.currentWorkReadScope != nil { self.onReadSetupFailed(request) }
                    else { self.errorMessage = String(localized: "The connection could not be configured. Check the address, model and key.") }
                }
            }
        }
    }

    static func configuration(endpoint: String, modelID: String, credential: String) throws -> HanlinChatModelConfiguration {
        try OtzariaHanlinModelConnectionPolicy.configuration(endpoint: endpoint, modelID: modelID, credential: credential)
    }

    func hasBackgroundConnection() -> Bool {
        guard !closed, (try? validateOwner()) != nil,
              let scope = try? MaktabahHanlinConnectionScope(namespace: identity.context.namespace) else { return false }
        return (try? MaktabahHanlinConnections.load(scope)) != nil
    }

    func disableBackgroundConnection() throws {
        guard !closed else { throw HanlinHostError.staleContext }
        try validateOwner()
        try MaktabahHanlinConnections.disable(namespace: identity.context.namespace)
    }

    private func backgroundConnectionTitle() throws -> String {
        let namespace = identity.context.namespace
        let snapshot = StudyWorkspaceStore.forCurrentProcess().snapshot
        guard let profile = snapshot?.profiles.first(where: { $0.id.uuidString == namespace.account }),
              let group = snapshot?.groups.first(where: {
                  $0.id.uuidString == namespace.workspace && $0.profileID == profile.id
              }), let backend = BackendID(rawValue: namespace.space) else { throw HanlinHostError.staleContext }
        let library = backend.maayanotName.text(hebrew: LibraryPresentationPolicy.prefersHebrew())
        return [profile.name, group.name, library].joined(separator: " · ")
    }
}

// MARK: - Assistant host and capability catalog

extension OtzariaHanlinChatSession {
    private func prepareOriginalLibraryBeforeCatalog() async throws {
        if originalLibraryPrepared { return }
        guard !closed, !originalLibraryPreparationAttempted else { throw HanlinHostError.staleContext }
        originalLibraryPreparationAttempted = true
        try await requireCurrent()
        try await prepareOriginalLibraryTools?()
        try Task.checkCancellation()
        guard !closed else { throw HanlinHostError.staleContext }
        try await requireCurrent()
        originalLibraryPrepared = true
    }

    private func configureAssistantHost() async throws -> OtzariaHanlinComposedHost {
        try await requireCurrent()
        let nativeCatalog = try await host.catalog(for: identity.context)
        try await requireCurrent()
        // Otherwise the chat would say that it reads the book and could not.
        guard currentWorkReadScope == nil || OtzariaHanlinHostAdapter.readsOpenBook(
            toolIDs: nativeCatalog.tools.map(\.route.logicalToolID.localToolID.rawValue)) else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        updateToolReferences(nativeCatalog)
        guard let appIdentifier = Bundle.main.bundleIdentifier else { throw HanlinHostError.invalidContext }
        // The original runtime must retain this same model container even
        // when a temporary connection or MiniApp is the first entry point.
        _ = try OtzariaHanlinApplicationCatalog.context()
        let services = try HanlinAssistantServices.sharedRuntime(
            runtimeConfiguration: .applicationSupport(appIdentifier: appIdentifier),
            availableTools: { [weak self] in
                guard let self, !self.closed, (try? self.validateOwner()) != nil else { return [] }
                return self.currentToolReferences
            },
            validateConversation: { [weak self] conversationID in
                guard let self, !self.closed, conversationID == self.identity.conversationID else {
                    throw HanlinHostError.staleContext
                }
                try self.validateOwner()
            })
        let capabilityHost = services.makeConversationHost(identity: identity,
            validateCurrent: { [weak self] in
                guard let self, !self.closed else { throw HanlinHostError.staleContext }
                try self.validateOwner()
            }, consent: assistantConsent)
        let composed = OtzariaHanlinComposedHost(identity: identity, library: host, assistant: capabilityHost)
        if let catalog = miniAppsCatalog { dismissMiniAppsCatalog(catalog.id) }
        assistantServices = services
        assistantHost = capabilityHost
        composedHost = composed
        await services.prepare()
        try await requireCurrent()
        capabilityCatalog = try capabilityHost.capabilityCatalog()
        return composed
    }

    private func updateToolReferences(_ catalog: HanlinHostCatalog) {
        currentToolReferences = catalog.tools.map {
            HanlinSkillToolReference(name: $0.route.alias, title: $0.descriptor.title.resolved(locale: .current))
        }
    }

    /// Original capability metadata and management remain in the selected facade.
    /// Opening a picker does not prepare a request or execute a tool.
    @discardableResult
    func refreshCapabilityCatalog() -> Bool {
        guard supportsModelTools, !closed, !isStreaming, let assistantHost else { return false }
        do {
            try validateOwner()
            capabilityCatalog = try assistantHost.capabilityCatalog()
            return true
        } catch {
            errorMessage = String(localized: "Capabilities are unavailable for the current conversation.")
            return false
        }
    }

    func attachCapability(_ descriptor: HanlinComposerCapabilityDescriptor, actionID: String?) {
        guard supportsModelTools, !closed, !isStreaming, !storageFailed else { return }
        do {
            try validateOwner()
            guard let current = capabilityCatalog.first(where: { $0.id == descriptor.id }),
                  current == descriptor,
                  actionID == nil || current.actions.contains(where: { $0.id == actionID }) else {
                throw HanlinHostError.staleContext
            }
            let value = current.makeAttachment(actionID: actionID)
            guard !draftCapabilities.contains(where: { $0.selectionKey == value.selectionKey }) else { return }
            guard draftCapabilities.count < 32 else { throw HanlinHostError.storageLimitExceeded }
            draftCapabilities.append(value)
        } catch {
            errorMessage = String(localized: "This capability changed or could not be added. Open the picker again.")
        }
    }

    func updateCapability(_ attachment: HanlinCapabilityAttachment) {
        guard supportsModelTools, !closed, !isStreaming, !storageFailed,
              let index = draftCapabilities.firstIndex(where: { $0.id == attachment.id }) else { return }
        do {
            try validateOwner()
            let prior = draftCapabilities[index]
            guard prior.reference == attachment.reference, prior.title == attachment.title,
                  prior.configurationVersion == attachment.configurationVersion,
                  !draftCapabilities.enumerated().contains(where: {
                      $0.offset != index && $0.element.selectionKey == attachment.selectionKey
                  }) else { throw HanlinHostError.invalidArguments }
            // Preserve invalid/intermediate edits for the original configuration
            // view to explain; its original descriptor validator gates Send.
            draftCapabilities[index] = attachment
        } catch {
            errorMessage = String(localized: "The capability could not be updated in this conversation.")
        }
    }

    func removeCapability(_ id: UUID) {
        guard !closed, !isStreaming, !storageFailed, (try? validateOwner()) != nil else { return }
        draftCapabilities.removeAll { $0.id == id }
    }

    func answerToolConsent(id: UUID, allowed: Bool) {
        guard !closed, isStreaming, assistantConsent.pending?.id == id,
              (try? validateOwner()) != nil else {
            assistantConsent.answer(id: id, allowed: false)
            return
        }
        assistantConsent.answer(id: id, allowed: allowed)
    }
}

// MARK: - Mini app presentation

extension OtzariaHanlinChatSession {
    var canOpenMiniAppsCatalog: Bool {
        isConfigured && !closed && !storageFailed && !isStreaming && !isConnecting && !isNavigating
            && operation == nil && sourceNavigation == nil && assistantServices != nil && miniAppsCatalog == nil
    }

    func openMiniAppsCatalog() {
        guard canOpenMiniAppsCatalog, let services = assistantServices else { return }
        do {
            try validateOwner()
            let presentationID = UUID()
            let identity = self.identity
            miniAppsCatalog = OtzariaMiniAppsCatalogSession(id: presentationID, identity: identity,
                assistantServices: services,
                validateParent: { [weak self, weak services] in
                    guard let self, let services else { throw HanlinHostError.staleContext }
                    try self.validateMiniAppsCatalog(presentationID, identity: identity, services: services)
                }, requireParent: { [weak self, weak services] in
                    guard let self, let services else { throw HanlinHostError.staleContext }
                    try self.validateMiniAppsCatalog(presentationID, identity: identity, services: services)
                    try await self.requireCurrent()
                    try self.validateMiniAppsCatalog(presentationID, identity: identity, services: services)
                })
        } catch {
            errorMessage = String(localized: "\(MaayanotName.hanlin.text) \(MaayanotName.addOns.text) could not be opened.")
        }
    }

    private func validateMiniAppsCatalog(_ presentationID: UUID, identity: HanlinHostSession,
                                         services: HanlinAssistantServices) throws {
        guard !closed, !storageFailed, isConfigured, !isConnecting, !isNavigating,
              self.identity == identity, assistantServices === services,
              miniAppsCatalog?.id == presentationID else { throw HanlinHostError.staleContext }
        try validateOwner()
    }

    /// Dismissal from an old sheet must never retire a newly opened catalog.
    func dismissMiniAppsCatalog(_ presentationID: UUID) {
        guard let catalog = miniAppsCatalog, catalog.id == presentationID else { return }
        catalog.retire()
        miniAppsCatalog = nil
    }
}

// MARK: - Turn lifecycle and streaming

extension OtzariaHanlinChatSession {
    func send() {
        OtzariaHanlinConnectionDiagnostic.record(.sendEntered, flags: [
            .closed: closed, .storageFailed: storageFailed, .configured: isConfigured,
            .streaming: isStreaming, .connecting: isConnecting, .hasOperation: operation != nil,
        ])
        guard canSend else {
            OtzariaHanlinConnectionDiagnostic.record(.sendRejected)
            return
        }
        if !beginTurn(prompt: draft, selectedCapabilities: draftCapabilities, interaction: nil) {
            OtzariaHanlinConnectionDiagnostic.record(.sendRejected)
        }
    }

    /// Composer and user-triggered continuation share this one original
    /// stream/checkpoint lifecycle. SDK continuation appends its input once.
    @discardableResult
    private func beginTurn(prompt: String, selectedCapabilities: [HanlinCapabilityAttachment],
                           interaction: HanlinHostInteractionRequest?) -> Bool {
        guard canBeginTurn, let agent, let model, let profile, let assistantHost,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              prompt.utf8.count <= 32_768,
              supportsModelTools || selectedCapabilities.isEmpty,
              interaction == nil || selectedCapabilities.isEmpty else { return false }
        let userMessage = HanlinChatMessage.user(prompt)
        isMutatingHistory = true
        defer { isMutatingHistory = false }
        // Suggested actions do not consume the user's unsent composer text or
        // capability attachments and do not attach those choices implicitly.
        if interaction == nil { draft = ""; draftCapabilities = [] }
        let history = messages.map { HanlinAISDKMessage(role: $0.role == "user" ? .user : .assistant, text: $0.content) }
            + (interaction == nil ? [.init(role: .user, text: prompt)] : [])
        messages.append(userMessage)
        if !selectedCapabilities.isEmpty { messageCapabilities[userMessage.id] = selectedCapabilities }
        let answerID = UUID()
        messages.append(.init(id: answerID, role: "assistant", content: ""))
        let messageIdentity = PresentationMessageIdentity(appID: identity.context.namespace.app,
            conversationID: identity.conversationID, messageID: answerID)
        messageStates[answerID] = MessageOpenUIStateStore(snapshot: .init(identity: messageIdentity, profile: profile))
        if let state = messageStates[answerID] { observe(state) }
        do { try checkpoint() }
        catch {
            OtzariaHanlinConnectionDiagnostic.record(.sendCheckpointFailed,
                reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
            messages.removeLast(2); messageStates[answerID] = nil
            messageCapabilities[userMessage.id] = nil
            storageFailed = true
            if interaction == nil { draftCapabilities = selectedCapabilities; draft = prompt }
            errorMessage = String(localized: "The message could not be saved, so it was not sent. Close and reopen this conversation.")
            return false
        }
        OtzariaHanlinConnectionDiagnostic.beginStreamObservation()
        OtzariaHanlinConnectionDiagnostic.record(.sendCheckpointed)
        pendingHostResults.removeAll()
        pendingSourceReceipts.removeAll()
        completedSourceRuns.removeAll()
        let stop = OtzariaHanlinTurnStop()
        turnStop = stop
        isStreaming = true
        errorMessage = nil
        operation = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                assistantHost.finishRequest()
                // An interrupted consumer can finish before the original stop's
                // worker/receipt drain. That same stop still owns Send admission.
                if !stop.isRequested {
                    self.isStreaming = false; self.operation = nil; self.turnStop = nil
                }
                OtzariaHanlinConnectionDiagnostic.record(.sendSettled, flags: [
                    .closed: self.closed, .hasSources: !self.sources.isEmpty, .hasActivities: !self.activities.isEmpty,
                    .hasAssistantText: self.messages.first(where: { $0.id == answerID })?.content.isEmpty == false,
                    .hasReasoning: self.reasoning[answerID]?.isEmpty == false,
                ])
            }
            do {
                try await self.requireCurrent()
                if self.supportsModelTools {
                    let nativeCatalog = try await self.host.catalog(for: self.identity.context)
                    try await self.requireCurrent()
                    self.updateToolReferences(nativeCatalog)
                    try await assistantHost.beginRequest(hostCatalog: nativeCatalog, attachments: selectedCapabilities)
                }
                try await self.requireCurrent()
                let readInstructions = try self.currentWorkReadScope?.modelInstructions()
                    ?? "This conversation has no permission to read a book or selection or modify library data."
                let presentationInstructions = self.supportsStructuredResponses
                    ? HanlinMediaCatalog.modelGuidance
                        + "\nUse only A2UI action name continue_conversation with context {message: the exact follow-up shown to the user}. No action may execute a tool or change application data directly."
                    : OpenUICatalogs.instructions(for: profile)
                let hostRules = presentationInstructions
                    + "\nUse only the host's current advertised catalog. " + readInstructions
                    + " Do not invent citations or application actions."
                    + " The host adds an Open source control for successful catalog.resolveReference and reader.getSection receipts."
                    + (self.supportsStructuredResponses ? "" :
                        " An optional original OpenUI Button may use {type: \"open_source\", params: {resultID: \"the exact requestId of that successful receipt in this answer\"}} as its action."
                        + " For a user-selected conversational follow-up, an original OpenUI Button may use {type: \"continue_conversation\", params: {message: \"the exact follow-up question shown to the user\"}}. This starts another conversation turn only after the user activates it.")
                    + " The host resolves the destination; do not generate application URLs or emit tool, note, or write actions."
                let instructions = MaayanotHanlinNames.chatInstructions(
                    agentPrompt: self.modelSystemPrompt, hostRules: hostRules)
                OtzariaHanlinConnectionDiagnostic.record(.streamOpening)
                guard !stop.isRequested else { throw CancellationError() }
                let structuredResponse: HanlinNativeStructuredResponse?
                if self.supportsStructuredResponses {
                    structuredResponse = .init(messageID: answerID) { [weak self] parts in
                        guard let self, !self.closed, !self.storageFailed, self.agent === agent,
                              self.turnStop?.isRequested != true else { throw HanlinHostError.staleContext }
                        try self.validateOwner()
                        try HanlinA2UIPresentationConsumer.validateCompleteParts(parts)
                        try OtzariaHanlinStructuredReplayPlan.validateCompleteHostText(parts, messageID: answerID)
                    }
                } else { structuredResponse = nil }
                let stream: AsyncThrowingStream<HanlinAgentEvent, Error>
                if let interaction {
                    stream = try await agent.continueInteraction(interaction, messages: history,
                        modelReference: model, maxSteps: 8, systemPrompt: instructions,
                        structuredResponse: structuredResponse, presentationReference: profile.profile.reference.key)
                } else {
                    stream = try await agent.stream(messages: history, systemPrompt: instructions,
                        modelReference: model, maxSteps: 8, structuredResponse: structuredResponse,
                        presentationReference: profile.profile.reference.key)
                }
                OtzariaHanlinConnectionDiagnostic.record(.streamOpened)
                var sourceRunID: UUID?
                for try await event in stream {
                    try Task.checkCancellation()
                    try await self.requireCurrent()
                    guard event.session == self.identity else { throw HanlinHostError.staleContext }
                    // Keep consuming the original cancellation/completion path,
                    // but never admit late output after the user's Stop request.
                    if stop.isRequested { continue }
                    if let sourceRunID {
                        guard sourceRunID == event.runID else { throw HanlinHostError.resultMismatch }
                    } else { sourceRunID = event.runID }
                    try self.receive(event, messageID: answerID)
                    try self.checkpoint()
                }
                try Task.checkCancellation()
                try await self.requireCurrent()
                guard !stop.isRequested else { throw CancellationError() }
                guard let sourceRunID, self.completedSourceRuns.remove(sourceRunID) != nil else {
                    throw HanlinHostError.staleContext
                }
                // Producer completion can precede buffered tool events. Admit
                // controls only after this consumer drains that completed run.
                try self.admitSourceControls(messageID: answerID, runID: sourceRunID, agent: agent)
                if self.structuredRuns[answerID] != nil {
                    guard self.structuredRuns[answerID] == sourceRunID,
                          self.structuredConsumer?.producerStreamDrained(runID: sourceRunID) == true else {
                        self.structuredAdmission.originalConsumerFailed()
                        throw HanlinHostError.resultMismatch
                    }
                    self.completedStructuredRuns.insert(sourceRunID)
                } else {
                    try self.admitConversationControls(messageID: answerID, runID: sourceRunID, agent: agent)
                }
                self.completedNoteMessages.insert(answerID)
                OtzariaHanlinConnectionDiagnostic.record(.streamFinished)
            } catch {
                self.completedNoteMessages.remove(answerID)
                self.discardStructuredAnswer(messageID: answerID)
                self.revokeSourceControls(messageID: answerID)
                self.revokeConversationControls(messageID: answerID)
                if let interaction { self.revokeConversationControls(origin: interaction.origin) }
                OtzariaHanlinConnectionDiagnostic.record(.streamFailed,
                    reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
                if !self.closed {
                    self.errorMessage = Task.isCancelled
                        ? String(localized: "The response was stopped.")
                        : String(localized: "The request could not be completed. The original conversation context may have changed.")
                }
            }
            for index in self.activities.indices where self.activities[index].messageID == answerID && self.activities[index].isActive {
                self.activities[index].isActive = false
                self.activities[index].status = String(localized: "Stopped")
            }
            self.pendingHostResults.removeAll()
            self.pendingSourceReceipts.removeAll()
            self.completedSourceRuns.removeAll()
            if !self.closed { self.historyChanged() }
        }
        return true
    }

    private func receive(_ original: HanlinAgentEvent, messageID: UUID) throws {
        let event = original.event, runID = original.runID
        OtzariaHanlinConnectionDiagnostic.observeStreamEvent(event)
        switch event {
        case .textDelta(let delta):
            guard let index = messages.firstIndex(where: { $0.id == messageID }),
                  messages[index].content.utf8.count + delta.utf8.count <= 262_144 else { throw HanlinHostError.outputLimitExceeded }
            messages[index].content += delta
        case .reasoningDelta(let delta):
            let prior = reasoning[messageID] ?? ""
            guard prior.utf8.count + delta.utf8.count <= 262_144 else { throw HanlinHostError.outputLimitExceeded }
            reasoning[messageID] = prior + delta
        case .toolCall(let call):
            OtzariaHanlinConnectionDiagnostic.record(.streamToolCallObserved)
            guard call.argumentsJSON.utf8.count <= 65_536, activities.count < 256 else { throw HanlinHostError.outputLimitExceeded }
            if let index = activities.firstIndex(where: { $0.id == call.id && $0.messageID == messageID }) {
                activities[index].arguments = call.argumentsJSON
            } else {
                activities.append(.init(id: call.id, messageID: messageID, name: call.name,
                    status: String(localized: "Running"), arguments: call.argumentsJSON, isActive: true))
            }
        case .toolResult(let callID, let name, let text, _, let isError):
            OtzariaHanlinConnectionDiagnostic.record(.streamToolResultObserved, flags: [.toolFailed: isError])
            guard text.utf8.count <= 262_144 else { throw HanlinHostError.outputLimitExceeded }
            guard let index = activities.firstIndex(where: { $0.id == callID && $0.messageID == messageID }) else {
                OtzariaHanlinConnectionDiagnostic.record(.streamToolResultUnmatched)
                return
            }
            activities[index].name = name
            activities[index].status = isError ? String(localized: "Failed") : String(localized: "Completed")
            activities[index].result = text
            activities[index].isActive = false
            let resultKey = runID.uuidString + ":" + callID
            OtzariaHanlinConnectionDiagnostic.record(.sourceResultObserved, flags: [
                .hasOriginalResult: pendingHostResults[resultKey] != nil, .toolFailed: isError,
            ])
            if let original = pendingHostResults.removeValue(forKey: resultKey), !isError,
               let destination = try sourceDestination(.live(original)) {
                guard sources.count < 256 else { throw HanlinHostError.outputLimitExceeded }
                guard original.call.runID == runID, original.call.providerCallID == callID,
                      !sources.contains(where: { $0.id == original.resultID }) else {
                    throw HanlinHostError.resultMismatch
                }
                sources.append(.init(id: original.resultID, messageID: messageID, destination: destination))
                pendingSourceReceipts[original.resultID] = original
                OtzariaHanlinConnectionDiagnostic.record(.sourceLinkCreated)
            }
        case .toolOutputDenied(let callID, _):
            OtzariaHanlinConnectionDiagnostic.record(.streamToolOutputDenied)
            if let index = activities.firstIndex(where: { $0.id == callID && $0.messageID == messageID }) {
                activities[index].status = String(localized: "Denied"); activities[index].isActive = false
            }
        case .structuredPart(let part):
            guard supportsStructuredResponses, original.session == identity, part.messageID == messageID,
                  let consumer = structuredConsumer,
                  let index = messages.firstIndex(where: { $0.id == messageID && $0.role == "assistant" }),
                  structuredRuns[messageID].map({ $0 == runID }) ?? true,
                  !structuredRuns.contains(where: { $0.key != messageID && $0.value == runID }) else {
                throw HanlinHostError.resultMismatch
            }
            structuredAdmission.observeOriginalRun(runID)
            do {
                guard try consumer.receive(original) else { return }
                guard let projection = consumer.source?.registeredProjection(runID: runID, messageID: messageID),
                      projection.plainText.utf8.count <= 262_144 else { throw HanlinHostError.outputLimitExceeded }
                structuredRuns[messageID] = runID
                messages[index].content = projection.plainText
                if consumer.hasRenderableModelPart(runID: runID, part: part) {
                    visibleStructuredMessages.insert(messageID)
                }
                // Pure A2UI can change size without changing its plaintext.
                structuredDisplayRevision &+= 1
            } catch {
                // Earlier aggregate frame/wire/message exhaustion is also
                // terminal for host admission; preserve the original SDK error.
                structuredAdmission.originalConsumerFailed()
                throw error
            }
        case .file:
            // File attachments still require their original media owner.
            throw HanlinHostError.unsupportedProviderCapability
        default: break
        }
    }

    func stop() {
        sourceNavigation?.cancel()
        assistantConsent.revoke()
        guard stopOperation == nil else { return }
        guard !closed, isStreaming, let operation, let agent, let stop = turnStop else {
            operation?.cancel()
            assistantHost?.finishRequest()
            return
        }
        let host = host, identity = identity
        let drain = stop.request(agent: agent, consumer: operation) {
            try await host.waitForOriginalSessionWorkers(identity)
        }
        assistantHost?.finishRequest()
        stopOperation = Task { @MainActor [weak self] in
            do {
                _ = try await drain.value
                guard let self, !self.closed else { return }
                try self.validateOwner()
                self.errorMessage = String(localized: "The response was stopped.")
                self.stopOperation = nil; self.turnStop = nil
                self.operation = nil; self.isStreaming = false
            } catch {
                // A changed owner or unresolved original write cannot turn a
                // failed Stop into permission to send another request.
                guard let self, !self.closed else { return }
                self.onClose()
            }
        }
    }
}

// MARK: - Source and conversation controls

extension OtzariaHanlinChatSession {
    private func admitSourceControls(messageID: UUID, runID: UUID, agent: HanlinAgentSession) throws {
        for link in sources where link.messageID == messageID {
            guard let event = pendingSourceReceipts[link.id], event.call.runID == runID,
                  event.call.session == identity else { throw HanlinHostError.resultMismatch }
            let origin = try agent.admitHostResultInteraction(event, messageID: messageID)
            liveSources[link.id] = .init(link: link, event: event, origin: origin)
        }
    }

    private func revokeSourceControls(runID: UUID? = nil, messageID: UUID? = nil) {
        for (id, source) in liveSources.filter({
            (runID == nil || $0.value.event.call.runID == runID)
                && (messageID == nil || $0.value.link.messageID == messageID)
        }) {
            agent?.revokeInteraction(source.origin)
            liveSources[id] = nil
        }
        if let runID { completedSourceRuns.remove(runID) }
    }

    private func admitConversationControls(messageID: UUID, runID: UUID, agent: HanlinAgentSession) throws {
        guard let state = messageStates[messageID],
              let message = messages.first(where: { $0.id == messageID && $0.role == "assistant" }) else {
            throw HanlinHostError.invalidRecord
        }
        let parts = OpenUIInlineParts.split(message.content, identity: state.identity,
            catalogs: state.profile.catalogs.map(\.reference), isStreaming: false).filter {
                guard $0.isComplete else { return false }
                if case .openUI = $0.payload { return true }; return false
            }
        guard parts.count <= 64, liveConversationInteractions.count + parts.count <= 256 else {
            throw HanlinHostError.outputLimitExceeded
        }
        for part in parts {
            let key = PresentationPartKey(messageID: messageID, partID: part.id)
            guard liveConversationInteractions[key] == nil else { throw HanlinHostError.duplicateInvocation }
            let origin = HanlinHostInteractionOrigin(session: identity, runID: runID,
                messageID: messageID, partID: UUID())
            try agent.admitInlinePresentation(origin)
            liveConversationInteractions[key] = origin
        }
    }

    private func revokeConversationControls(runID: UUID? = nil, messageID: UUID? = nil,
                                            origin: HanlinHostInteractionOrigin? = nil) {
        for (key, value) in liveConversationInteractions.filter({
            (runID == nil || $0.value.runID == runID) && (messageID == nil || $0.key.messageID == messageID)
                && (origin == nil || $0.value == origin)
        }) {
            agent?.revokeInteraction(value)
            liveConversationInteractions[key] = nil
        }
    }
}

// MARK: - Note drafts

extension OtzariaHanlinChatSession {
    /// The proposal is exactly one displayed prose part, never an OpenUI
    /// payload or a model-supplied locator/selection. The native producer owns
    /// the actual reader selection when the user activates this control.
    private func noteDraftText(messageID: UUID, partID: String) -> String? {
        guard completedNoteMessages.contains(messageID),
              let state = messageStates[messageID],
              let message = messages.first(where: { $0.id == messageID && $0.role == "assistant" }),
              let part = OpenUIInlineParts.split(message.content, identity: state.identity,
                catalogs: state.profile.catalogs.map(\.reference), isStreaming: false).first(where: { $0.id == partID }),
              part.isComplete, case .markdown(let text) = part.payload,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.unicodeScalars.count <= 10_000, text.utf8.count <= 32_768 else { return nil }
        return text
    }

    func canPrepareNoteDraft(messageID: UUID, partID: String) -> Bool {
        !closed && !storageFailed && !isStreaming && !isConnecting && !isNavigating
            && operation == nil && sourceNavigation == nil
            && noteDraftText(messageID: messageID, partID: partID) != nil
    }

    func requestNoteDraft(messageID: UUID, partID: String) {
        do {
            try Task.checkCancellation()
            guard canPrepareNoteDraft(messageID: messageID, partID: partID) else { throw HanlinHostError.denied }
            try validateOwner()
            guard canPrepareNoteDraft(messageID: messageID, partID: partID),
                  let text = noteDraftText(messageID: messageID, partID: partID) else { throw HanlinHostError.staleContext }
            // Preserve the unsent original composer and capability attachments
            // before the owner's synchronous revoke and actual sheet dismissal.
            isNavigating = true
            defer { if !closed { isNavigating = false } }
            try checkpoint()
            try onPrepareNoteDraft(text)
        } catch {
            if !closed { errorMessage = String(localized: "The note draft could not be opened for the original reader selection.") }
        }
    }
}

// MARK: - Source navigation

extension OtzariaHanlinChatSession {
    func canOpenSource(_ source: OtzariaHanlinSourceLink) -> Bool {
        !closed && !storageFailed && !isStreaming && !isConnecting && !isNavigating
            && operation == nil && sourceNavigation == nil
            && sources.contains(source)
            && (liveSources[source.id]?.link == source || restoredCatalogSources[source.id]?.link == source)
    }

    /// A URL rendered in prose has no authority. It must name an existing live
    /// source of this exact row; the receipt supplies the eventual destination.
    @discardableResult
    func requestNavigation(_ url: URL, messageID: UUID) -> Bool {
        guard let source = sources.first(where: {
            $0.messageID == messageID && $0.destination.absoluteString == url.absoluteString
                && liveSources[$0.id]?.link == $0 && canOpenSource($0)
        }) else { return false }
        requestNavigation(source)
        return true
    }

    func requestNavigation(_ source: OtzariaHanlinSourceLink) {
        do {
            let task = try beginSourceNavigation(source)
            Task { @MainActor [weak self] in
                do { try await task.value }
                catch { self?.sourceNavigationFailed() }
            }
        } catch { sourceNavigationFailed() }
    }

    private func sourceNavigationFailed() {
        if !closed { errorMessage = String(localized: "This source could not be opened in the original window.") }
    }

    private func beginSourceNavigation(_ link: OtzariaHanlinSourceLink) throws -> Task<Void, Error> {
        guard canOpenSource(link) else { throw HanlinHostError.denied }
        let live = liveSources[link.id]
        let restored = restoredCatalogSources[link.id]
        isNavigating = true
        let task = Task { @MainActor [weak self] in
            guard let self else { throw HanlinHostError.staleContext }
            defer { self.sourceNavigation = nil; self.isNavigating = false }
            try await self.requireCurrent()
            let request: OtzariaHanlinSourceRequest
            if let live {
                guard self.liveSources[link.id]?.link == link, let agent = self.agent else {
                    throw HanlinHostError.staleContext
                }
                try agent.admitInteraction(live.origin)
                request = .live(live.event)
            } else if let restored {
                guard self.restoredCatalogSources[link.id]?.link == link,
                      self.restoredCatalogSources[link.id]?.receipt == restored.receipt else {
                    throw HanlinHostError.staleContext
                }
                request = .restoredCatalog(restored.receipt)
            } else { throw HanlinHostError.denied }
            guard let destination = try self.sourceDestination(request) else {
                throw HanlinHostError.resultMismatch
            }
            try Task.checkCancellation()
            // The original owner queues one host.open and performs Core's native
            // transition after actual sheet dismissal. No presented claim here.
            try await self.onNavigate(destination)
        }
        sourceNavigation = task
        return task
    }
}

// MARK: - Structured answers and presentation actions

extension OtzariaHanlinChatSession {
    /// Original OpenUI supplies the message/part identity and invokes this only
    /// for a user action. Neither a model URL nor arbitrary tool arguments are
    /// forwarded. Navigation uses the live receipt; conversation follow-ups use
    /// the original SDK's separately admitted current inline-part origin.
    func performPresentationAction(_ action: PresentationAction) async throws -> PresentationValue {
        guard try JSONEncoder().encode(action).count <= 65_536,
              action.name == "action", action.identity.appID == identity.context.namespace.app,
              action.identity.conversationID == identity.conversationID,
              let state = messageStates[action.identity.messageID], state.identity == action.identity,
              let message = messages.first(where: { $0.id == action.identity.messageID && $0.role == "assistant" }),
              OpenUIInlineParts.split(message.content, identity: state.identity,
                  catalogs: state.profile.catalogs.map(\.reference), isStreaming: isStreaming).contains(where: {
                    guard $0.id == action.partID, $0.isComplete else { return false }
                    if case .openUI = $0.payload { return true }; return false
                  }),
              Set(action.parameters.keys).isSubset(of: ["kind", "event"]),
              action.parameters["kind"] == nil || action.parameters["kind"] == .string("action"),
              let event = action.parameters["event"]?.object,
              Set(event.keys).isSubset(of: ["type", "params", "humanFriendlyMessage", "formName", "formState"]),
              let parameters = event["params"]?.object else { throw HanlinHostError.denied }
        let source: OtzariaHanlinSourceLink?
        switch event["type"]?.string {
        case "continue_conversation":
            guard canBeginTurn, let agent, Set(parameters.keys) == ["message"],
                  let message = parameters["message"]?.string,
                  let origin = liveConversationInteractions[.init(messageID: action.identity.messageID, partID: action.partID)] else {
                throw HanlinHostError.denied
            }
            let request = HanlinHostInteractionRequest(origin: origin, actionID: "continue_conversation",
                arguments: .object(["message": .string(message)]))
            let prompt = try OtzariaHanlinConversationInteractionSource.userMessage(for: request)
            try await requireCurrent()
            try agent.admitInteraction(origin)
            guard beginTurn(prompt: prompt, selectedCapabilities: [], interaction: request) else {
                throw HanlinHostError.denied
            }
            return .object(["status": .string("queued")])
        case "open_source":
            guard Set(parameters.keys) == ["resultID"], let raw = parameters["resultID"]?.string,
                  let id = UUID(uuidString: raw) else { throw HanlinHostError.invalidArguments }
            source = liveSources[id]?.link
        case "open_url":
            guard Set(parameters.keys) == ["url"], let url = parameters["url"]?.string else {
                throw HanlinHostError.invalidArguments
            }
            source = liveSources.values.first(where: {
                $0.link.messageID == message.id && $0.link.destination.absoluteString == url
            })?.link
        default: throw HanlinHostError.denied
        }
        guard let source, source.messageID == message.id else { throw HanlinHostError.denied }
        let task = try beginSourceNavigation(source)
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: { task.cancel() }
        return .object(["status": .string("queued")])
    }

    /// Read-only replay uses only the SDK's original canonical record. The host
    /// persists addresses, never frames, renderer state, grants or live callbacks.
    private func restoreStructuredAnswers(_ history: OtzariaHanlinHistory, from record: HanlinConversationRecord) throws {
        let plan = try OtzariaHanlinStructuredReplayPlan.make(history, from: record,
            namespace: identity.context.namespace, conversationID: identity.conversationID)
        structuredRuns = plan.structuredRuns
        let recent = plan.messages
        guard !recent.isEmpty else { return }
        let reader = HanlinA2UIPresentationConsumer(readOnly: identity)
        var accepted = false
        defer { if !accepted { reader.invalidate(identity) } }
        for message in recent {
            guard let run = structuredRuns[message.id] else { throw HanlinHostError.invalidRecord }
            // Explicit SDK metadata deletion can leave host text without frames.
            // That row stays visible with an unavailable-content explanation.
            guard try !record.structuredEntries(runID: run, messageID: message.id).isEmpty else { continue }
            try reader.replay(record, runID: run, messageID: message.id)
            guard let projection = reader.source?.registeredProjection(runID: run, messageID: message.id),
                  let index = messages.firstIndex(where: { $0.id == message.id }) else {
                throw HanlinHostError.invalidRecord
            }
            messages[index].content = try OtzariaHanlinHistory.recoveredStructuredText(
                saved: message.content, canonical: projection.plainText)
        }
        structuredHistory = reader
        accepted = true
    }

    func structuredProjection(for message: HanlinChatMessage) -> HanlinChatContentProjection? {
        guard !closed, let run = structuredRuns[message.id] else { return nil }
        let projection = structuredConsumer?.source?.registeredProjection(runID: run, messageID: message.id)
            ?? structuredHistory?.source?.registeredProjection(runID: run, messageID: message.id)
        guard let projection, projection.plainText.utf8.elementsEqual(message.content.utf8) else { return nil }
        return projection
    }

    func canUseStructuredAnswer(messageID: UUID) -> Bool {
        guard canBeginTurn, let run = structuredRuns[messageID],
              completedStructuredRuns.contains(run) else { return false }
        return (try? validateOwner()) != nil
    }

    private func requestStructuredContinuation(_ request: HanlinHostInteractionRequest, key: HanlinA2UIResultKey) {
        do {
            guard canUseStructuredAnswer(messageID: request.origin.messageID),
                  request.origin.session == identity, structuredRuns[request.origin.messageID] == request.origin.runID,
                  key.runID == request.origin.runID, key.resultID == request.origin.partID,
                  key.origin == .model(messageID: request.origin.messageID),
                  let consumer = structuredConsumer, consumer.isCurrent(key),
                  let message = messages.first(where: { $0.id == request.origin.messageID }),
                  let projection = structuredProjection(for: message),
                  let part = projection.parts.first(where: { $0.id == request.origin.partID }),
                  let surface = projection.surface(for: part), surface.key == key,
                  surface.isReceivingFinished, !surface.isReadOnly,
                  let agent else { throw HanlinHostError.staleContext }
            let prompt = try OtzariaHanlinConversationInteractionSource.userMessage(for: request)
            try validateOwner()
            try agent.admitInteraction(request.origin)
            guard beginTurn(prompt: prompt, selectedCapabilities: [], interaction: request) else {
                throw HanlinHostError.staleContext
            }
        } catch {
            if !closed { errorMessage = String(localized: "The request could not be completed. The original conversation context may have changed.") }
        }
    }

    private func discardStructuredAnswer(messageID: UUID) {
        guard let run = structuredRuns[messageID] else { return }
        completedStructuredRuns.remove(run)
        visibleStructuredMessages.remove(messageID)
        guard let consumer = structuredConsumer,
              let projection = consumer.source?.registeredProjection(runID: run, messageID: messageID) else { return }
        for part in projection.parts {
            if case .surface(let key) = part.content { _ = consumer.discard(key) }
        }
    }
}

// MARK: - Session dismissal and revocation

extension OtzariaHanlinChatSession {
    func close() { onClose() }

    /// Revocation is synchronous before async SDK cancellation or sheet dismissal.
    func revoke() {
        guard !closed else { return }
        closed = true
        preparingCatalogBinding?.revoke(); preparingCatalogBinding = nil
        catalogHostBinding?.revoke(); catalogHostBinding = nil
        connectionOperationID = nil; modelSystemPrompt = nil; modelCatalog = nil
        if let catalog = miniAppsCatalog { dismissMiniAppsCatalog(catalog.id) }
        assistantHost?.revoke()
        assistantConsent.revoke()
        // Mutations already checkpoint through this exact lease. Flush once
        // while it is still current, then revoke before asynchronous SDK work.
        if !storageFailed { try? checkpoint() }
        store.revoke()
        let pendingOperation = operation
        let pendingStop = stopOperation
        let pendingNavigation = sourceNavigation
        pendingOperation?.cancel(); operation = nil
        stopOperation = nil; turnStop = nil
        pendingNavigation?.cancel(); sourceNavigation = nil
        revokeSourceControls()
        revokeConversationControls()
        structuredConsumer?.invalidate(identity); structuredConsumer = nil
        structuredHistory?.invalidate(identity); structuredHistory = nil
        completedStructuredRuns.removeAll(); visibleStructuredMessages.removeAll()
        supportsStructuredResponses = false
        let prior = agent
        let priorHost = composedHost
        let originalLibrary = host
        let originalIdentity = identity
        agent = nil; model = nil
        assistantHost = nil; composedHost = nil; assistantServices = nil
        capabilityCatalog.removeAll(); currentToolReferences.removeAll()
        draft = ""; messages.removeAll(); messageStates.removeAll(); activities.removeAll(); reasoning.removeAll(); sources.removeAll()
        pendingHostResults.removeAll()
        pendingSourceReceipts.removeAll(); completedSourceRuns.removeAll()
        completedNoteMessages.removeAll()
        restoredCatalogSources.removeAll()
        draftCapabilities.removeAll(); messageCapabilities.removeAll(); structuredRuns.removeAll()
        isConfigured = false; isConnecting = false; isStreaming = false; isNavigating = false
        // Retain the SAME original cancellation work. Joining the real SDK
        // producer, tool executions and ordered persistence may fail closed;
        // a cancellation request alone is never a successor-admission receipt.
        revocationTask = Task { @MainActor in
            await priorHost?.revoke()
            var drainFailure: (any Error)?
            do { try await prior?.invalidateAndDrain() }
            catch { drainFailure = error }
            await pendingOperation?.value
            await pendingStop?.value
            _ = await pendingNavigation?.result
            // Original Core deadline races may return before a port actually
            // stops. Observe those same workers after SDK admission/execute
            // tasks ended; do not terminally retire the prequeued Return owner.
            do { try await originalLibrary.waitForOriginalSessionWorkers(originalIdentity) }
            catch { drainFailure = drainFailure ?? error }
            if let drainFailure { throw drainFailure }
        }
    }

    /// Called by the owner's separate dismissal task, never by an original
    /// producer or navigation task joining itself. Revocation remains immediate.
    func revokeAndDrain() async throws {
        revoke()
        try await revocationTask?.value
    }
}
#endif
