// Focused consumer controls. The driver prepends the hash-verified ORIGINAL
// producer fixture prefix and inserts exact production consumer declarations.
// Core, native directory/route and SDK presentation inputs below are explicit
// boundaries, not app, provider, native visibility or permission acceptance.
extension UIStableID: Hashable {}
extension String {
    init(localized value: String) { self = value }
    init(title: String, message: String) { self = title + ": " + message }
}
typealias MaktabahNativeSceneSession = SceneBoundary
typealias StudyWorkspaceMappingEpoch = Int
typealias StudyWorkspaceMappingProjection = String
typealias ActionReaderDestination = String
typealias UIUTF16Range = NSRange
struct MaktabahNativeSceneProjection { typealias HanlinCurrentWorkReadSource = String }
enum HanlinHostError: Error { case denied, staleContext, invalidArguments, duplicateInvocation, resultMismatch }
struct HanlinHostSession: Equatable { let id: UUID; let context: UUID }
enum ActionOrigin { case inApp }
enum Scope: Hashable { case navigation, discovery }
struct ActionExecutionContext: Equatable {
    let subjectID: String
    let origin: ActionOrigin
    let allowedBackends: Set<ActionBackendID>
    let scopes: Set<Scope>
    let foregroundSceneID: String?
}
struct SystemActionClock {
    @MainActor static var tick: UInt64 = 10_000_000_000
    @MainActor func now() -> UInt64 { Self.tick }
}
enum NativeObservationDeadline {
    @MainActor static func run<T>(until: UInt64, clock: SystemActionClock,
        operation: @MainActor () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        guard clock.now() < until else { throw ActionPortError.unavailable }
        return try await operation()
    }
}
struct ActionNavigationState {}
struct UISceneReceipt { let requestId: UUID }
enum ReceiptBoundary { case acknowledged(UISceneReceipt) }
struct UISceneCommand { init(route: Int, invocation: ActionPortInvocation, scene: Int) throws {} }
@MainActor final class RegistryBoundary { func validate(_ route: Int) throws -> Int { route } }
@MainActor final class AuthorityBoundary {
    func admit(context: ActionExecutionContext, sceneID: UIStableID) throws -> ActionNavigationState { .init() }
    func release(_ value: ActionNavigationState) {}
}
@MainActor final class DirectoryBoundary {
    var beforeRead: (() throws -> Void)?
    func currentScene(sceneID: UIStableID, context: ActionExecutionContext, invocation: ActionPortInvocation) async throws -> Int {
        try beforeRead?()
        return 1
    }
}
@MainActor final class MaktabahNativeReaderToolSource {
    var handoffs = 0
    var validations = 0
    func handOff(_ invocation: ActionPortInvocation) throws { handoffs += 1 }
    func validateSelection() throws { validations += 1 }
}
@MainActor struct SemanticJourneyInvocation {
    @MainActor final class Owner { var didAcknowledge: ((UISceneReceipt) -> Void)? }
    let owner: Owner
}
extension SceneBoundary {
    // Original route/directory mount is outside this portable consumer check.
    func prepareNoteDraftRoute(invocation: ActionPortInvocation, scene: Int) throws -> Int { 1 }
    // ORIGINAL_RELEASE_NOTE
}

@MainActor final class CompositionBoundary {
    // ORIGINAL_SOURCE_OBSERVATION
    // ORIGINAL_PREPARATION_ALIAS
    // ORIGINAL_NOTE_INVOCATION
    struct Active {
        let session: HanlinHostSession
        fileprivate let observed: HanlinSourceObservation
        var navigation: UUID?
    }
    struct Entry {
        let managerID: ObjectIdentifier
        let session: SceneBoundary
        var hanlin: Active?
    }
    var scenes: [UIStableID: Entry] = [:]
    var contexts: [UIStableID: ActionExecutionContext] = [:]
    private var noteDraftInvocations: [UUID: NoteDraftInvocation] = [:]
    fileprivate var observed: HanlinSourceObservation
    let world: World
    let hostSession: HanlinHostSession
    var beforeMount: (() throws -> Void)?
    var sourceReads = 0
    var records = 0
    let authority = AuthorityBoundary()
    let directory = DirectoryBoundary()
    let registry = RegistryBoundary()
    lazy var core = CoreBoundary(self)
    init(_ world: World) {
        self.world = world
        hostSession = .init(id: world.chat, context: UUID())
        observed = .init(backend: .init(backend: .otzaria, generation: 1),
            source: ObjectIdentifier(world.nativeWorkspace.mappingOwnershipSource), epoch: 1,
            projection: "original-workspace", readerContent: "original-reader", currentWorkReadSource: "original-content",
            selectedRange: world.reader.selectedSegmentRange, locale: "he_IL")
        scenes[world.scene.sceneID] = .init(managerID: ObjectIdentifier(world.manager), session: world.scene,
            hanlin: .init(session: hostSession, observed: observed))
    }
    func hanlinRegistration(for context: UUID) throws -> (UIStableID, Entry, Active) {
        guard let entry = scenes[world.scene.sceneID], let active = entry.hanlin,
              active.session.context == context, active.observed == observed else { throw HanlinHostError.staleContext }
        return (world.scene.sceneID, entry, active)
    }
    fileprivate func hanlinSource(sceneID: UIStableID, entry: Entry) throws -> HanlinSourceObservation {
        sourceReads += 1
        guard entry.session.mounted, entry.session.foreground else { throw HanlinHostError.staleContext }
        return observed
    }
    func waitForMount(managerID: ObjectIdentifier) async throws -> UIStableID {
        await Task.yield()
        try beforeMount?()
        guard managerID == ObjectIdentifier(world.manager) else { throw HanlinHostError.staleContext }
        return world.scene.sceneID
    }
    fileprivate func semanticJourneyInvocation(_ value: SemanticJourneyInvocation?, fallback: ActionRequest,
        context: ActionExecutionContext, sceneID: UIStableID, observed: HanlinSourceObservation) throws -> (ActionRequest, ActionExecutionContext) {
        guard value == nil else { throw ActionPortError.unavailable }
        return (fallback, context)
    }
    func record(_ value: ReceiptBoundary) { records += 1 }
    // ORIGINAL_CONTEXT
    // ORIGINAL_DEADLINE
    // ORIGINAL_ISSUE
    // ORIGINAL_FINISH
    // ORIGINAL_VALIDATE_HOST
    // ORIGINAL_CLOSE_HOST
    // ORIGINAL_CAPTURE_CONTINUATION
    // ORIGINAL_PUBLIC_PREPARE
    // ORIGINAL_PRIVATE_PREPARE
    // ORIGINAL_PREPARE_SINK

    // A controlled Core boundary drives the ACTUAL retained consumer sink.
    // It does not implement Core policy/grants. Original producer, retained
    // note binding, original owner and workspace setter execute below.
    func drivePrepared(_ request: ActionRequest, context: ActionExecutionContext,
        invocation: ActionPortInvocation, beforeApply: (() throws -> Void)?, beforeACK: (() throws -> Void)?) async throws {
        let draft = ActionNoteDraftRequest(locator: try request.arguments["locator"]!.decoded(as: ActionTextRef.self),
            selectedText: request.arguments["selectedText"]?.string, proposedText: request.arguments["proposedText"]?.string)
        try await prepareNoteDraft(draft, context: context, invocation: invocation)
        guard let pending = noteDraftInvocations[request.requestId], let bound = pending.binding else {
            throw ActionPortError.invalidResponse
        }
        try beforeApply?()
        try bound.apply()
        try beforeACK?()
        // Original retained binding invokes the producer's sourceFence again.
        try bound.validate()
        pending.receipt = .init(requestId: request.requestId)
    }
    func dismiss() {
        closeHanlinHostSession(hostSession)
        world.scene.finishStudyChatPresentation(hostSession.id)
    }
    var pendingCount: Int { noteDraftInvocations.count }
    func changeObservation(_ field: Int) {
        let old = observed
        observed = .init(backend: field == 0 ? .init(backend: .otzaria, generation: 2) : old.backend,
            source: field == 1 ? ObjectIdentifier(world.manager) : old.source,
            epoch: field == 2 ? old.epoch + 1 : old.epoch,
            projection: field == 3 ? "changed-workspace" : old.projection,
            readerContent: field == 4 ? "changed-reader" : old.readerContent,
            currentWorkReadSource: field == 5 ? "changed-content" : old.currentWorkReadSource,
            selectedRange: field == 6 ? NSRange(location: 0, length: 1) : old.selectedRange,
            locale: field == 7 ? "en_US" : old.locale)
    }
}
@MainActor final class CoreBoundary {
    unowned let composition: CompositionBoundary
    var beforePreparation: (() async throws -> Void)?
    var beforeApply: (() throws -> Void)?
    var beforeACK: (() throws -> Void)?
    var requests: [ActionRequest] = []
    var contexts: [ActionExecutionContext] = []
    init(_ composition: CompositionBoundary) { self.composition = composition }
    func execute(_ request: ActionRequest, context: ActionExecutionContext) async -> ActionResult {
        requests.append(request); contexts.append(context)
        do {
            await Task.yield()
            try await beforePreparation?()
            try Task.checkCancellation()
            let invocation = ActionPortInvocation(requestId: request.requestId,
                snapshot: .init(backend: request.expectedBackend!, generation: request.expectedGeneration!),
                deadlineUptimeNanoseconds: SystemActionClock().now() + UInt64(request.deadlineMs ?? 5_000) * 1_000_000)
            try await composition.drivePrepared(request, context: context, invocation: invocation,
                beforeApply: beforeApply, beforeACK: beforeACK)
            return .init(request: request, status: .completed)
        } catch {
            return .init(request: request, status: error is CancellationError ? .cancelled : .staleState)
        }
    }
}

// SDK/chat host shapes used by the actual owner dismissal methods. No model,
// navigation or store behavior is replaced or claimed as integration evidence.
@MainActor final class ChatPresentationBoundary {
    let identity: HanlinHostSession
    var id: UUID { identity.id }
    var isStreaming = false
    var isConnecting = false
    var revoked = false
    init(_ identity: HanlinHostSession) { self.identity = identity }
    func revoke() { revoked = true }
}
struct DestinationBoundary {}
struct NavigationReceiptBoundary {
    let presentationAcknowledged = false
    let successorSession: HanlinHostSession? = nil
    func validate(for: DestinationBoundary, session: HanlinHostSession) throws {}
}
@MainActor final class NavigationHostBoundary {
    func navigationReceipt(for id: UUID, session: HanlinHostSession) async -> NavigationReceiptBoundary? { nil }
}
@MainActor final class OtzariaHanlinNavigationHandoff {
    let destination = DestinationBoundary()
    let session = HanlinHostSession(id: UUID(), context: UUID())
    let host = NavigationHostBoundary()
    let requestID = UUID()
    func cancel() {}
    func consume() async throws -> NavigationReceiptBoundary { throw HanlinHostError.denied }
}
@MainActor final class ConsentBoundary { func revoke() {} }
@MainActor struct ReadReopenBoundary {
    let originalSessionID: UUID
    let conversationID: UUID
    let namespace: UUID
    let consent: ConsentBoundary?
    let connection: UUID?
}
enum OtzariaHanlinConnectionDiagnostic {
    enum Event { case closeRequested, dismissObserved, dismissAccepted, readReopenEntered }
    enum Flag { case hasPresentation, matchingSession, preservingContinuation, hasPendingReadReopen, isPresented, hasConsent, hasConnection }
    static func record(_ event: Event, flags: [Flag: Bool] = [:]) {}
}
@MainActor final class OwnerBoundary {
    var presentation: ChatPresentationBoundary?
    var isPresented = true
    var navigationReceipt: NavigationReceiptBoundary?
    weak var manager: iOSNavigationManager?
    weak var nativeSession: SceneBoundary?
    let composition: CompositionBoundary
    var host: Int?
    var presentedSceneID: String?
    var pendingNavigation: OtzariaHanlinNavigationHandoff?
    var pendingNoteDraft: (sessionID: UUID, consume: @MainActor () async throws -> ActionResult)?
    var pendingHistory: (namespace: UUID, id: UUID)?
    var pendingReadReopen: ReadReopenBoundary?
    var connectionAfterMount: Int?
    var navigationTask: Task<Void, Never>?
    var retired = false
    init(_ composition: CompositionBoundary) {
        self.composition = composition; manager = composition.world.manager; nativeSession = composition.world.scene
        presentation = .init(composition.hostSession); presentedSceneID = composition.world.scene.sceneID.rawValue
    }
    func openConversation(conversationID: UUID, expectedNamespace: UUID, readReopen: ReadReopenBoundary) {}
    func open(conversationID: UUID, expectedNamespace: UUID) {}
    // ORIGINAL_OWNER_VALIDATE
    // ORIGINAL_OWNER_QUEUE
    // ORIGINAL_OWNER_CLOSE
    // ORIGINAL_OWNER_DISMISS
    // ORIGINAL_OWNER_RETIRE
    func queue(_ text: String) throws { try queueNoteDraft(text, sessionID: composition.hostSession.id) }
    func settle() async { await navigationTask?.value }
}

// Original rendered-part inputs are supplied to the exact ChatSession methods;
// parser/renderer/SDK completion are NOT simulated acceptance in this program.
struct PartIdentityBoundary {}
struct CatalogBoundary { let reference: Int }
struct ProfileBoundary { let catalogs: [CatalogBoundary] = [] }
struct MessageStateBoundary { let identity = PartIdentityBoundary(); let profile = ProfileBoundary() }
struct MessageBoundary { let id: UUID; let role: String; let content: String }
enum PartPayloadBoundary { case markdown(String), openUI }
struct PartBoundary { let id: String; let isComplete: Bool; let payload: PartPayloadBoundary }
@MainActor enum OpenUIInlineParts {
    static var parts: [PartBoundary] = []
    static func split(_ content: String, identity: PartIdentityBoundary, catalogs: [Int], isStreaming: Bool) -> [PartBoundary] { parts }
}
@MainActor final class MessageConsumerBoundary {
    var closed = false, storageFailed = false, isStreaming = false, isConnecting = false, isNavigating = false
    var operation: Int?, sourceNavigation: Int?
    var completedNoteMessages: Set<UUID> = []
    var messageStates: [UUID: MessageStateBoundary] = [:]
    var messages: [MessageBoundary] = []
    var errorMessage: String?
    var validateOwner: () throws -> Void = {}
    var onPrepareNoteDraft: (String) throws -> Void = { _ in }
    var onCheckpoint: (() throws -> Void)?
    var draft = "original unsent Hebrew draft שלום"
    var draftCapabilities = ["original-skill-attachment"]
    var savedDraft: String?, savedCapabilities: [String]?
    func checkpoint() throws { try onCheckpoint?(); savedDraft = draft; savedCapabilities = draftCapabilities }
    // ORIGINAL_MESSAGE_TEXT
    // ORIGINAL_MESSAGE_PREDICATE
    // ORIGINAL_MESSAGE_REQUEST
}

@main @MainActor struct HanlinNoteConsumerControls {
    static var failed = 0
    static func require(_ value: @autoclosure () -> Bool, _ message: String = "assertion") throws {
        if !value() { throw FixtureFailure(message: message) }
    }
    static func check(_ name: String, _ body: () async throws -> Void) async {
        SystemActionClock.tick = 10_000_000_000
        do { try await body(); print("PASS \(name)") }
        catch { failed += 1; print("FAIL \(name) :: \(error)") }
    }
    static func refuses(_ body: () async throws -> Void) async throws {
        var refused = false
        do { try await body() } catch { refused = true }
        try require(refused, "operation unexpectedly accepted")
    }
    static func continuation(_ c: CompositionBoundary, text: String = "Displayed proposal שָׁלוֹם 😀") throws -> @MainActor () async throws -> ActionResult {
        try c.captureHanlinNoteDraftContinuation(proposedText: text, manager: c.world.manager, session: c.hostSession)
    }
    static func message(_ text: String = "Displayed prose שָׁלוֹם 😀") -> (MessageConsumerBoundary, UUID, String) {
        let c = MessageConsumerBoundary(), id = UUID(), part = "original-part"
        c.completedNoteMessages = [id]; c.messageStates[id] = .init()
        c.messages = [.init(id: id, role: "assistant", content: text)]
        OpenUIInlineParts.parts = [.init(id: part, isComplete: true, payload: .markdown(text))]
        return (c, id, part)
    }
    static func main() async {
        await check("original_capture_consumer_sink_unsaved_editor_positive") {
            let w = try World(), c = CompositionBoundary(w), text = "e\u{301} הצעה 😀"
            let use = try continuation(c, text: text), before = w.scene.readerToolEditorPublicationRevision
            c.dismiss()
            let result = try await use()
            try require(result.status == .completed && c.records == 1 && c.pendingCount == 0)
            try require(w.workspace.editingAnnotation?.id == nil && w.workspace.editingAnnotation != nil)
            try require(w.workspace.editingAnnotation?.note?.utf8.elementsEqual(text.utf8) == true)
            try require(w.workspace.editingAnnotation?.context.utf8.elementsEqual(w.selected.utf8) == true)
            try require(w.scene.readerToolEditorPublicationRevision != before)
            try require(c.core.requests.count == 1 && c.core.requests[0].action == "notes.prepareDraft")
            try require(c.core.contexts[0].origin == .inApp && c.core.contexts[0].scopes == [.navigation, .discovery])
        }
        await check("capture_without_exact_live_chat_refuses") {
            let w = try World(), c = CompositionBoundary(w)
            w.finish()
            try await refuses { _ = try continuation(c) }
            try require(c.core.requests.isEmpty && w.workspace.editingAnnotation == nil)
        }
        await check("before_actual_dismissal_is_one_shot_refusal") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            try await refuses { _ = try await use() }
            c.dismiss()
            try await refuses { _ = try await use() }
            try require(c.core.requests.isEmpty)
        }
        await check("completed_continuation_cannot_replay") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss(); _ = try await use()
            try await refuses { _ = try await use() }
            try require(c.core.requests.count == 1)
        }
        await check("all_captured_observation_fields_refuse_changes") {
            for field in 0..<8 {
                let c = CompositionBoundary(try World()), use = try continuation(c)
                c.dismiss(); c.changeObservation(field)
                try await refuses { _ = try await use() }
                try require(c.core.requests.isEmpty)
            }
        }
        await check("original_chat_ABA_after_dismissal_refuses_at_sink") {
            let w = try World(), c = CompositionBoundary(w), use = try continuation(c)
            c.dismiss(); let other = UUID()
            try w.scene.beginStudyChatPresentation(other); w.scene.finishStudyChatPresentation(other)
            let result = try await use()
            try require(result.status != .completed && w.workspace.editingAnnotation == nil && c.pendingCount == 0)
        }
        await check("source_changed_during_original_mount_await_refuses") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss(); c.beforeMount = { c.changeObservation(0) }
            try await refuses { _ = try await use() }
            try require(c.core.requests.isEmpty)
        }
        await check("source_changed_during_core_admission_refuses") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss(); c.core.beforePreparation = { c.changeObservation(5) }
            let result = try await use()
            try require(result.status != .completed && c.world.workspace.editingAnnotation == nil && c.pendingCount == 0)
        }
        await check("thrown_original_handoff_never_retains_or_presents") {
            let w = try World(), c = CompositionBoundary(w), use = try continuation(c)
            c.dismiss(); c.core.beforePreparation = { w.rootSettingsABA() }
            let result = try await use()
            try require(result.status != .completed && w.scene.noteDraftBinding == nil && w.workspace.editingAnnotation == nil)
            try await refuses { _ = try await use() }
        }
        await check("original_selection_fence_survives_unsaved_editor_apply") {
            let w = try World(), c = CompositionBoundary(w), use = try continuation(c)
            c.dismiss()
            c.core.beforeACK = { let old = w.reader.contentText; w.reader.contentText += "changed"; w.reader.contentText = old }
            let result = try await use()
            try require(result.status != .completed && c.records == 0 && c.pendingCount == 0)
            try require(w.workspace.editingAnnotation != nil && w.workspace.editingAnnotation?.id == nil,
                "partial unsaved effect must not be relabelled as no effect")
        }
        await check("ordinary_nil_callback_caller_retains_original_behavior") {
            let w = try World(), c = CompositionBoundary(w)
            c.dismiss()
            let locator = try ActionAppIdentityBridge.actionRef(w.locator)
            let result = try await c.prepareNoteDraft(locator: locator, proposedText: "ordinary", manager: w.manager)
            try require(result.status == .completed && w.workspace.editingAnnotation?.note == "ordinary")
            try require(c.core.requests[0].deadlineMs == nil && c.pendingCount == 0)
        }
        await check("cancelled_before_consume_retires_without_core") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss()
            let task = Task { @MainActor in withUnsafeCurrentTask { $0?.cancel() }; return try await use() }
            try await refuses { _ = try await task.value }
            try await refuses { _ = try await use() }
            try require(c.core.requests.isEmpty)
        }
        await check("cancellation_during_core_admission_never_presents") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss()
            c.core.beforePreparation = { withUnsafeCurrentTask { $0?.cancel() } }
            let task = Task { @MainActor in try await use() }
            let result = try await task.value
            try require(result.status == .cancelled && c.world.workspace.editingAnnotation == nil && c.pendingCount == 0)
        }
        await check("capture_deadline_is_not_refreshed_after_dismissal") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss(); SystemActionClock.tick += 5_000_000_000
            try await refuses { _ = try await use() }
            try require(c.core.requests.isEmpty)
        }
        await check("deadline_expires_during_core_await_before_handoff") {
            let c = CompositionBoundary(try World()), use = try continuation(c)
            c.dismiss(); c.core.beforePreparation = { SystemActionClock.tick += 5_000_000_000 }
            let result = try await use()
            try require(result.status != .completed && c.world.workspace.editingAnnotation == nil)
        }
        await check("owner_queues_once_retires_sdk_and_waits_actual_dismissal") {
            let w = try World(), c = CompositionBoundary(w), owner = OwnerBoundary(c)
            let presented = owner.presentation!
            try owner.queue("explicit user proposal")
            try require(!owner.isPresented && presented.revoked && c.scenes[w.scene.sceneID]?.hanlin == nil)
            try require(w.scene.studyChatPresentationID == w.chat && c.core.requests.isEmpty)
            owner.didDismiss(sessionID: UUID())
            try require(owner.pendingNoteDraft != nil && c.core.requests.isEmpty)
            owner.didDismiss(sessionID: w.chat); await owner.settle()
            try require(c.core.requests.count == 1 && c.records == 1 && owner.pendingNoteDraft == nil)
            owner.didDismiss(sessionID: w.chat)
            try require(c.core.requests.count == 1)
        }
        await check("owner_cancel_clears_pending_before_dismissal") {
            let w = try World(), c = CompositionBoundary(w), owner = OwnerBoundary(c)
            try owner.queue("proposal")
            owner.requestClose(sessionID: w.chat)
            owner.didDismiss(sessionID: w.chat); await owner.settle()
            try require(c.core.requests.isEmpty && w.workspace.editingAnnotation == nil)
        }
        await check("retired_owner_cannot_consume_pending_note") {
            let w = try World(), c = CompositionBoundary(w), owner = OwnerBoundary(c)
            try owner.queue("proposal"); owner.retire()
            owner.didDismiss(sessionID: w.chat); await owner.settle()
            try require(c.core.requests.isEmpty && owner.pendingNoteDraft == nil)
        }
        await check("message_action_preserves_exact_proposal_and_unsent_draft") {
            let text = "  e\u{301} displayed text 😀\n", (c, id, part) = message(text)
            var proposal: String?
            c.onPrepareNoteDraft = { proposal = $0 }
            c.requestNoteDraft(messageID: id, partID: part)
            try require(proposal?.utf8.elementsEqual(text.utf8) == true)
            try require(c.savedDraft == c.draft && c.savedCapabilities == c.draftCapabilities && !c.isNavigating)
        }
        await check("message_action_blocks_incomplete_failed_restored_or_openui_inputs") {
            let (c, id, part) = message()
            c.completedNoteMessages = []
            try require(!c.canPrepareNoteDraft(messageID: id, partID: part))
            c.completedNoteMessages = [id]; c.isStreaming = true
            try require(!c.canPrepareNoteDraft(messageID: id, partID: part))
            c.isStreaming = false
            OpenUIInlineParts.parts = [.init(id: part, isComplete: false, payload: .markdown("incomplete"))]
            try require(!c.canPrepareNoteDraft(messageID: id, partID: part))
            OpenUIInlineParts.parts = [.init(id: part, isComplete: true, payload: .openUI)]
            try require(!c.canPrepareNoteDraft(messageID: id, partID: part))
        }
        await check("message_checkpoint_failure_keeps_proposal_and_never_queues") {
            let (c, id, part) = message(); var calls = 0
            c.onPrepareNoteDraft = { _ in calls += 1 }
            c.onCheckpoint = { throw ActionPortError.unavailable }
            let draft = c.draft, attachments = c.draftCapabilities
            c.requestNoteDraft(messageID: id, partID: part)
            try require(calls == 0 && c.draft == draft && c.draftCapabilities == attachments && c.errorMessage != nil)
        }
        await check("message_checkpoint_reentry_cannot_queue_twice") {
            let (c, id, part) = message(); var calls = 0, entered = false
            c.onPrepareNoteDraft = { _ in calls += 1 }
            c.onCheckpoint = { if !entered { entered = true; c.requestNoteDraft(messageID: id, partID: part) } }
            c.requestNoteDraft(messageID: id, partID: part)
            try require(entered && calls == 1)
        }
        if failed != 0 { exit(1) }
    }
}
