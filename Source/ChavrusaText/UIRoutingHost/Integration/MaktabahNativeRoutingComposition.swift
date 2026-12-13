#if os(iOS)
import AppIntents
import Foundation
#if DEBUG
import CryptoKit
#endif
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost
import HanlinHostContracts
import HanlinPlatformContracts

/// One process composition using S's real singleton, one Core actor and I's
/// canonical resolver. No facade/cache/parser/permission implementation here.
@MainActor
final class MaktabahNativeRoutingComposition: UIDestinationEligibilityPort, OtzariaHanlinNavigationAuthority {
    static let futurePublicBindingsEnabled = true
    static let shared: MaktabahNativeRoutingComposition = {
        // Only programmer-defined finite capacities/validated static metadata
        // can fail construction. Runtime readiness is queried at invocation.
        do { return try MaktabahNativeRoutingComposition(backend: ActionLiveBackendBridge.shared) }
        catch { preconditionFailure("Invalid native routing composition: \(error)") }
    }()
    let registry: UIDestinationRegistry
    let directory: NativeSceneDirectory
    let authority: NativeNavigationAuthority
    let orchestrator: NativeSceneNavigationOrchestrator
    let core: ActionExecutor
    private let backend: any ActionSynchronousBackendStatePort & ActionResolverDataPort & ActionSearchPort
    private struct Registration {
        let managerID: ObjectIdentifier
        weak var manager: iOSNavigationManager?
        let session: MaktabahNativeSceneSession
        let driver: MaktabahNativePublicInvocationDriver
        let lease: NativeNavigationAuthority.Lease
        let windowNumber: Int
        var publicBinding: MaktabahNativePublicBindingAdapter? = nil
        let hanlinSceneID = UUID()
        var hanlin: HanlinRegistration?
        // Remains source-owned while the old chat is dismissed but its one-use
        // read consent has not yet been consumed. Foreground/source transitions
        // must revoke it even when the live SDK registration is already gone.
        var pendingHanlinReadConsent: HanlinReadConsent?
    }
    private var scenes: [UIStableID: Registration] = [:]
    private var contexts: [UIStableID: ActionExecutionContext] = [:]
    /// A bounded association to the SAME original scene and completed source.
    /// This is not a Core grant, a timer or another Library catalog. Weak owner
    /// references cannot extend a scene's lifetime. One entry per scene is
    /// consumed before service validation callbacks and never made ready again.
    @MainActor private final class BookInformationCompletion {
        enum Phase { case pending, acknowledged, validating, retired }
        let request: NativeBookInfoIntentService.OpenRequest
        let managerID: ObjectIdentifier
        let lease: NativeNavigationAuthority.Lease
        let end: UInt64
        weak var manager: iOSNavigationManager?
        weak var session: MaktabahNativeSceneSession?
        weak var owner: MaktabahNativeBookInfoPresentation?
        var phase = Phase.pending
        var acknowledgedReceipt: UISceneReceipt?
        init(request: NativeBookInfoIntentService.OpenRequest, original: Registration,
             manager: iOSNavigationManager, owner: MaktabahNativeBookInfoPresentation, end: UInt64) {
            self.request = request; managerID = original.managerID; lease = original.lease
            self.manager = manager; session = original.session; self.owner = owner; self.end = end
        }
        func retire() { phase = .retired; acknowledgedReceipt = nil }
    }
    private var bookInformationCompletions: [UIStableID: BookInformationCompletion] = [:]

    // Ephemeral association to the actual native registration, not another
    // account, workspace, permission store or scene-selection authority.
    fileprivate struct HanlinSourceObservation: Equatable {
        let backend: ActionBackendSnapshot
        let source: ObjectIdentifier
        let epoch: StudyWorkspaceMappingEpoch
        let projection: StudyWorkspaceMappingProjection
        let readerContent: ActionReaderDestination?
        let currentWorkReadSource: MaktabahNativeSceneProjection.HanlinCurrentWorkReadSource?
        let selectedRange: UIUTF16Range?
        let locale: String
    }
    private struct HanlinRegistration {
        let session: HanlinHostSession
        let binding: OtzariaHanlinBinding
        let observed: HanlinSourceObservation
        let invalidated: @MainActor () -> Void
        let readScope: OtzariaHanlinCurrentWorkReadScope?
        let requiredConfigurationID: UUID?
        var configuredConnectionID: UUID?
        var navigation: HanlinNavigationRequest?
    }
    /// Only the real native Connect action constructs this transient witness.
    /// It has no Codable/store path and cannot be supplied by the SDK/model.
    @MainActor final class HanlinReadConsent {
        fileprivate let witness: OtzariaHanlinCurrentWorkReadConsent<HanlinSourceObservation>
        private let invalidated: @MainActor () -> Void
        private var notified = false
        var originalSession: HanlinHostSession { witness.session }
        var scope: OtzariaHanlinCurrentWorkReadScope { witness.scope }
        var configurationID: UUID { witness.configurationID }
        fileprivate init(session: HanlinHostSession, scope: OtzariaHanlinCurrentWorkReadScope,
                         configurationID: UUID, observed: HanlinSourceObservation,
                         invalidated: @escaping @MainActor () -> Void) {
            witness = .init(session: session, scope: scope, configurationID: configurationID, source: observed)
            self.invalidated = invalidated
        }
        func revoke() { witness.revoke() }
        fileprivate func invalidate() {
            witness.revoke()
            guard !notified else { return }
            notified = true
            invalidated()
        }
    }
    private struct HanlinNavigationRequest {
        let destination: HanlinHostDestination
        let intent: PublicNavigationSpecV2
        let deadline: UInt64
    }

    private struct MountWaiter {
        let token: UUID
        let continuation: CheckedContinuation<UIStableID, any Error>
    }
    private var mountWaiters: [ObjectIdentifier: MountWaiter] = [:]
    private var intentsInstalled = false
    private var historyReaderCatalog: MaktabahNativeHistoryReaderCatalog?
    private lazy var searchContinuationIntentService: NativeSearchContinuationIntentService = {
        #if DEBUG
        let scheme = "maktabah-debug"
        #else
        let scheme = "maktabah"
        #endif
        return NativeSearchContinuationIntentService(snapshot: { [self] in
            try backend.currentBackendSnapshot()
        }, catalog: { [self] in
            try publicSearchContinuationTargets($0)
        }, navigate: { [self] in
            try await openPublicSearchContinuation($0)
        }, registry: registry, urlScheme: scheme)
    }()
    #if DEBUG
    private var acceptanceReaderIntentService: NativeReaderIntentService?
    private var semanticIntentAcceptanceObserver: (@MainActor (NativeReaderIntentService.OpenRequest, ActionSemanticJourneyResult, [UISceneReceipt]) -> Void)?
    #endif

    private final class ReaderInvocation {
        let route: UIValidatedRoute
        let context: ActionExecutionContext
        let sceneID: UIStableID
        var receipt: UISceneReceipt?
        var observedReceipt: UISceneReceipt?
        var retirement: UISceneAcknowledgement?
        weak var commentary: CommentaryInvocation?
        init(route: UIValidatedRoute, context: ActionExecutionContext, sceneID: UIStableID,
             commentary: CommentaryInvocation? = nil) {
            self.route = route; self.context = context; self.sceneID = sceneID
            self.commentary = commentary
        }
    }
    private var readerInvocations: [UUID: ReaderInvocation] = [:]
    private final class CommentaryInvocation {
        let sceneID: UIStableID
        let context: ActionExecutionContext
        let observation: HanlinSourceObservation
        let readerToolSource: MaktabahNativeReaderToolSource?
        var observedReceipt: UISceneReceipt?
        var cleanup: (@MainActor () -> Void)?
        init(sceneID: UIStableID, context: ActionExecutionContext, observation: HanlinSourceObservation,
             readerToolSource: MaktabahNativeReaderToolSource? = nil) {
            self.sceneID = sceneID; self.context = context; self.observation = observation
            self.readerToolSource = readerToolSource
        }
    }
    private var commentaryInvocations: [UUID: CommentaryInvocation] = [:]

    /// Ephemeral transport of the original SceneSession producer's callbacks.
    /// It adds no note owner, persistence or authority outside the native call.
    private typealias HanlinNoteDraftPreparation = (
        sceneID: UIStableID, session: MaktabahNativeSceneSession,
        observation: HanlinSourceObservation, deadline: UInt64,
        handOff: @MainActor () throws -> Void,
        validateSelection: @MainActor () throws -> Void
    )

    private final class NoteDraftInvocation {
        let sceneID: UIStableID
        let context: ActionExecutionContext
        let observation: HanlinSourceObservation
        let request: ActionNoteDraftRequest
        let readerToolSource: MaktabahNativeReaderToolSource?
        let hanlinPreparation: HanlinNoteDraftPreparation?
        var observedReceipt: UISceneReceipt?
        var binding: MaktabahNativeNoteDraftBinding?
        var command: UISceneCommand?
        var admitted: ActionNavigationState?
        var receipt: UISceneReceipt?
        var cleanup: (@MainActor () -> Void)?
        init(sceneID: UIStableID, context: ActionExecutionContext, observation: HanlinSourceObservation,
             request: ActionNoteDraftRequest, readerToolSource: MaktabahNativeReaderToolSource? = nil,
             hanlinPreparation: HanlinNoteDraftPreparation? = nil) {
            self.sceneID = sceneID; self.context = context; self.observation = observation; self.request = request
            self.readerToolSource = readerToolSource
            self.hanlinPreparation = hanlinPreparation
        }
    }
    private var noteDraftInvocations: [UUID: NoteDraftInvocation] = [:]
    private final class SearchResultsInvocation {
        let sceneID: UIStableID
        let context: ActionExecutionContext
        let observation: HanlinSourceObservation
        let query: ActionSearchResultsQuery
        var command: UISceneCommand?
        var admission: ActionNavigationState?
        var binding: MaktabahNativeSearchResultsBinding?
        var receipt: UISceneReceipt?
        var cleanup: (@MainActor () -> Void)?
        init(sceneID: UIStableID, context: ActionExecutionContext, observation: HanlinSourceObservation,
             query: ActionSearchResultsQuery) {
            self.sceneID = sceneID; self.context = context; self.observation = observation; self.query = query
        }
    }
    private var searchResultsInvocations: [UUID: SearchResultsInvocation] = [:]

    /// One bounded compound call retains the original source observation. Only
    /// an acknowledged commentary reader may advance it to the new tab.
    private final class SemanticJourneyOwner {
        let sceneID: UIStableID
        let managerID: ObjectIdentifier
        let context: ActionExecutionContext
        var observation: HanlinSourceObservation
        let didAcknowledge: (@MainActor (UISceneReceipt) -> Void)?
        init(sceneID: UIStableID, managerID: ObjectIdentifier, context: ActionExecutionContext,
             observation: HanlinSourceObservation, didAcknowledge: (@MainActor (UISceneReceipt) -> Void)? = nil) {
            self.sceneID = sceneID; self.managerID = managerID
            self.context = context; self.observation = observation
            self.didAcknowledge = didAcknowledge
        }
    }
    private struct SemanticJourneyInvocation {
        let owner: SemanticJourneyOwner
        let request: ActionRequest
    }


    init(backend: any ActionSynchronousBackendStatePort & ActionResolverDataPort & ActionSearchPort) throws {
        self.backend = backend
        authority = try NativeNavigationAuthority()
        directory = try NativeSceneDirectory(authority: backend)
        let readerSink = MaktabahNativeReaderCommandSink()
        core = try ActionExecutor(state: backend, resolver: CatalogActionResolver(data: backend, state: backend), search: backend,
                                  ui: readerSink, navigationAuthority: authority)
        orchestrator = try NativeSceneNavigationOrchestrator(core: core, backend: backend, authority: authority, directory: directory)
        func id(_ value: String) -> UIDestinationID { UIDestinationID(rawValue: value)! }
        let workspaceText = StudyWorkspaceText(locale: .current)
        registry = try UIDestinationRegistry(descriptors: [
            .init(id: id("native.library"), title: "Library".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab],
                  anchors: MaktabahNativeLibraryComponents.descriptors.map(\.anchor), requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab,
                      components: MaktabahNativeLibraryComponents.descriptors.map(\.anchor))])),
            .init(id: id("native.reader.toc"), title: "Table of Contents".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab],
                  anchors: MaktabahNativeTOCComponents.descriptors.map(\.anchor) + [MaktabahNativeTOCQueryFocusBinding.anchor], requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab,
                      components: MaktabahNativeTOCComponents.descriptors.map(\.anchor) + [MaktabahNativeTOCQueryFocusBinding.anchor])])),
            .init(id: id("native.history"), title: "History".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab], requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab)])),
            .init(id: id("native.search"), title: "Search".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab],
                  anchors: [id("native.search.query")] + MaktabahNativeSearchEntryBinding.descriptors.map(\.anchor),
                  requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab,
                      components: [id("native.search.query")] + MaktabahNativeSearchEntryBinding.descriptors.map(\.anchor))])),
            .init(id: MaktabahNativeSavedResultsBinding.destination, title: "Saved Results".localized,
                  implementation: .implemented, supportedBackends: [.otzaria], presentations: [.sheet],
                  requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet)])),
            .init(id: id("native.search.results"), title: "Search results".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab],
                  requiredCoreActions: ["search.openResults"]),
            .init(id: UIPublicSearchReferenceKindV2.result.destination, title: "Loaded search result".localized,
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.currentTab], publicNavigationV2: .init(
                    rules: [.init(presentation: .currentTab, allowsRoot: false)], searchReferenceKind: .result)),
            .init(id: UIPublicSearchReferenceKindV2.nextPage.destination, title: "Next search page".localized,
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.currentTab], publicNavigationV2: .init(
                    rules: [.init(presentation: .currentTab, allowsRoot: false)], searchReferenceKind: .nextPage)),
            // Exact original Library occurrence; private typed admission only.
            .init(id: MaktabahNativeLibrarySelectionBinding.destination, title: "Library item".localized,
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.currentTab], requiredCoreActions: []),
            // Private typed Library filter; query text never enters the route or public URL.
            .init(id: MaktabahNativeLibraryQueryBinding.destination, title: "Search".localized,
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.currentTab], requiredCoreActions: []),
            // The SAME cached Library book, through its private typed Info entry only.
            .init(id: MaktabahNativeBookInfoPresentation.destination, title: String(localized: "Open book information"),
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.sheet], requiredCoreActions: []),
            // Typed original-row selection only. No public-v2 root rule or
            // generic root discovery is supplied for this private destination.
            .init(id: MaktabahNativeAnnotationSelectionBinding.destination, title: "Annotation record".localized,
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.currentTab], requiredCoreActions: []),
            .init(id: id("native.annotations"), title: "Annotations".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab], requiredCoreActions: [], allowsPublicRoute: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab)])),
            // Same real cached annotation entity; only its typed Edit entry.
            .init(id: MaktabahNativeAnnotationEditorOpening.destination, title: String(localized: "Open annotation editor"),
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.sheet], requiredCoreActions: []),
            .init(id: MaktabahNativeAnnotationEditorControls.destination, title: String(localized: "Annotation editor"),
                  implementation: .implemented, supportedBackends: ActionBackendID.allCases,
                  presentations: [.sheet], anchors: MaktabahNativeAnnotationEditorControls.Anchor.allCases.map(\.id),
                  requiredCoreActions: [], publicNavigationV2: .init(rules: [.init(presentation: .sheet,
                      components: MaktabahNativeAnnotationEditorControls.Anchor.allCases.map(\.id))])),
            .init(id: id("native.settings"), title: "Settings".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.sheet],
                  anchors: MaktabahNativeSettingsComponents.descriptors.map(\.anchor), requiredCoreActions: [],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet,
                      components: MaktabahNativeSettingsComponents.descriptors.map(\.anchor))])),
            .init(id: MaktabahNativeWorkspacePresentationBinding.Parent.profiles.destination,
                  title: workspaceText("Study profile management", "ניהול פרופילי לימוד"), implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.sheet],
                  anchors: MaktabahNativeWorkspaceComponents.Profiles.allCases.map(\.id), requiredCoreActions: [],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet,
                      components: MaktabahNativeWorkspaceComponents.Profiles.allCases.map(\.id))])),
            .init(id: MaktabahNativeWorkspacePresentationBinding.Parent.overview.destination,
                  title: workspaceText("Study workspace overview", "סקירת סביבת הלימוד"), implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.sheet],
                  anchors: MaktabahNativeWorkspaceComponents.Overview.allCases.map(\.id), requiredCoreActions: [],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet,
                      components: MaktabahNativeWorkspaceComponents.Overview.allCases.map(\.id))])),
            .init(id: MaktabahNativeSefariaSurfaceBinding.destination,
                  title: String(localized: "bootstrap.source.sefaria.title"), implementation: .implemented,
                  supportedBackends: [.sefariaEmbedded], presentations: [.sheet], requiredCoreActions: [],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet)])),
            .init(id: id("native.sefariaEmbedded.library"), title: workspaceText("Sefaria Library", "ספריית ספריא"),
                  implementation: .implemented, supportedBackends: [.sefariaEmbedded], presentations: [.sheet],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet)])),
            .init(id: id("native.sefariaEmbedded.topics"), title: workspaceText("Sefaria Topics", "נושאים בספריא"),
                  implementation: .implemented, supportedBackends: [.sefariaEmbedded], presentations: [.sheet],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet)])),
            .init(id: id("native.sefariaEmbedded.learningSchedules"), title: workspaceText("Sefaria Learning Schedules", "לוח הלימוד של ספריא"),
                  implementation: .implemented, supportedBackends: [.sefariaEmbedded], presentations: [.sheet],
                  publicNavigationV2: .init(rules: [.init(presentation: .sheet)])),
            // Original inventory: guide-only semantic target. No public v1/v2
            // URL policy, system entity or current Hanlin public-URL exposure.
            .init(id: id("native.sefariaEmbedded.dedication"), title: workspaceText("Sefaria Dedication", "הקדשת ספריא"),
                  implementation: .implemented, supportedBackends: [.sefariaEmbedded], presentations: [.sheet]),
            .init(id: id("native.reader.inspector"), title: "Study Tools".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.inspector], requiredCoreActions: [],
                  publicNavigationV2: .init(rules: [.init(presentation: .inspector)])),
            .init(id: id("native.reader.noteDraft"), title: "Note Draft".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.sheet],
                  requiredCoreActions: ["notes.prepareDraft"]),
            .init(id: NativeWorkspaceSelectionIntentService.destination,
                  title: workspaceText("Study workspace selection", "בחירת סביבת לימוד"), implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab], requiredCoreActions: []),
            .init(id: NativeReaderTabIntentService.destination, title: "Reader tab".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab], requiredCoreActions: []),
            .init(id: id("native.reader"), title: "Reader".localized, implementation: .implemented,
                  supportedBackends: ActionBackendID.allCases, presentations: [.currentTab, .newTab],
                  requiredCoreActions: ["reader.open"], requiresContent: true,
                  publicNavigationV2: .init(rules: [.init(presentation: .currentTab), .init(presentation: .newTab)]))
        ])
        #if DEBUG
        let diagnosticArguments = ProcessInfo.processInfo.arguments
        func diagnosticValue(_ flag: String) -> String? {
            guard let index = diagnosticArguments.firstIndex(of: flag),
                  diagnosticArguments.indices.contains(index + 1) else { return nil }
            return diagnosticArguments[index + 1]
        }
        if OtzariaDataProfileRegistry.activeProfileID == "miniTest10",
           diagnosticValue("-nativeActionAcceptanceKind") == "commentary",
           let rawToken = diagnosticValue("-nativeActionAcceptanceToken"), UUID(uuidString: rawToken) != nil {
            orchestrator.debugFailureObserver = { observation in
                let dispatched = observation.didDispatch.map { $0 ? "true" : "false" } ?? "unobserved"
                let coreStarted = observation.coreStarted.map { $0 ? "true" : "false" } ?? "unobserved"
                // Capture monotonic values in the original catch, before the
                // existing serial file logger asynchronously writes its Date.
                OtzariaFileLogger.shared.log("[NativeReaderFailureObservation] boundary=\(observation.boundary.rawValue) status=\(observation.status.rawValue) code=\(observation.code) didDispatch=\(dispatched) coreStarted=\(coreStarted) taskCancelled=\(observation.taskCancelled) deadlineExpired=\(observation.deadlineExpired) uptimeNanoseconds=\(observation.uptimeNanoseconds)")
            }
        }
        #endif
        readerSink.deliver = { [weak self] command in
            guard let self else { throw ActionPortError.unavailable }
            return try await receiveReader(command)
        }
        readerSink.searchResultsAvailable = { [weak self] sceneID in
            guard let self, let id = UIStableID(rawValue: sceneID), let entry = scenes[id] else { return false }
            return entry.session.canPrepareSearchResults()
        }
        readerSink.prepareSearch = { [weak self] query, context, invocation in
            guard let self else { throw ActionPortError.unavailable }
            try await prepareSearchResults(query, context: context, invocation: invocation)
        }
        readerSink.deliverSearch = { [weak self] command in
            guard let self else { throw ActionPortError.unavailable }
            return try await receiveSearchResults(command)
        }
        readerSink.completeSearch = { [weak self] command, receipt in
            guard let self else { throw ActionPortError.unavailable }
            try validateSearchResultsCompletion(command, receipt: receipt)
        }
        readerSink.prepareCommentary = { [weak self] destination, context, invocation in
            guard let self else { throw ActionPortError.unavailable }
            try await prepareCommentaryReader(destination, context: context, invocation: invocation)
        }
        readerSink.noteDraftAvailable = { [weak self] sceneID in
            guard let self, let id = UIStableID(rawValue: sceneID), let entry = scenes[id] else { return false }
            return entry.session.canPrepareNoteDraft()
        }
        readerSink.prepareNote = { [weak self] draft, context, invocation in
            guard let self else { throw ActionPortError.unavailable }
            try await prepareNoteDraft(draft, context: context, invocation: invocation)
        }
        readerSink.presentNote = { [weak self] command in
            guard let self else { throw ActionPortError.unavailable }
            return try await receiveNoteDraft(command)
        }
        readerSink.validateNote = { [weak self] receipt, invocation in
            guard let self else { throw ActionPortError.unavailable }
            try validateNoteDraftCompletion(receipt, invocation: invocation)
        }
    }

    func mount(sceneID: UIStableID, manager: iOSNavigationManager, bindings: MaktabahNativeSceneBindings, foreground: Bool,
               workspaceSource: MaktabahNativeWorkspaceProjectionSource? = nil,
               project: @escaping @MainActor () throws -> MaktabahNativeSceneProjection) throws -> MaktabahNativeSceneSession {
        guard scenes[sceneID] == nil else { throw UIRouteError(.unavailable, "native_scene_already_registered") }
        guard let windowNumber = (1...16).first(where: { number in !scenes.values.contains(where: { $0.windowNumber == number }) }) else {
            throw UIRouteError(.unavailable, "native_scene_admission_rejected")
        }
        let session = MaktabahNativeSceneSession(sceneID: sceneID, directory: directory, bindings: bindings, workspaceSource: workspaceSource, project: project)
        session.foreground = foreground
        let lease = try authority.mount(sceneID: sceneID, foreground: foreground)
        session.configureComponentValidation { [weak self, weak session] command in
            guard let self, let session, command.scene.sceneID == sceneID else {
                throw UIRouteError(.staleState, "scene_lifetime_changed")
            }
            let original = try authority.navigationState(sceneID: sceneID.rawValue)
            guard original.active, original.lifetimeID == lease.lifetimeID,
                  contexts[sceneID] == original.context else {
                throw UIRouteError(.staleState, "native_context_changed")
            }
            // This is read-only liveness of an ALREADY COMMITTED UI projection,
            // not another authorization, preparation, admission or native receipt.
            return { [weak self, weak session] in
                try Task.checkCancellation()
                guard let self, let session,
                      SystemActionClock().now() < command.invocation.deadlineUptimeNanoseconds,
                      let entry = scenes[sceneID], entry.session === session, entry.lease == lease,
                      session.mounted, session.foreground else {
                    throw UIRouteError(.staleState, "scene_lifetime_changed")
                }
                let snapshot = try backend.currentBackendSnapshot()
                let current = try authority.navigationState(sceneID: sceneID.rawValue)
                guard snapshot == command.invocation.snapshot, current.active,
                      current.context == original.context, contexts[sceneID] == original.context,
                      current.lifetimeID == original.lifetimeID,
                      current.authorityRevision == original.authorityRevision else {
                    throw UIRouteError(.staleState, "native_component_source_changed")
                }
            }
        }
        do {
            try session.mount { [weak self, weak session] context in
                guard let self, let session, session.mounted, contexts[sceneID] == context, context.foregroundSceneID == sceneID.rawValue,
                      context.subjectID == "maktabah.scene:" + sceneID.rawValue else { throw UIRouteError(.staleState, "native_scene_context_changed") }
            }
            let driver = MaktabahNativePublicInvocationDriver(original: session)
            try orchestrator.register(driver)
            scenes[sceneID] = .init(managerID: ObjectIdentifier(manager), manager: manager, session: session,
                driver: driver, lease: lease, windowNumber: windowNumber)
            #if DEBUG
            OtzariaFileLogger.shared.log("[NativeSceneLifecycle] event=mount pid=\(ProcessInfo.processInfo.processIdentifier) foreground=\(foreground)")
            #endif
            if foreground {
                mountWaiters.removeValue(forKey: ObjectIdentifier(manager))?.continuation.resume(returning: sceneID)
            }
            return session
        } catch { session.unmount(); authority.unmount(lease); throw error }
    }
    func setForeground(_ value: Bool, session: MaktabahNativeSceneSession) throws {
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeSceneLifecycle] event=foreground pid=\(ProcessInfo.processInfo.processIdentifier) foreground=\(value)")
        #endif
        guard let entry = scenes[session.sceneID], entry.session === session else { throw UIRouteError(.staleState, "scene_lifetime_changed") }
        try authority.setForeground(value, lease: entry.lease); session.foreground = value
        invalidateHanlin(sceneID: session.sceneID)
        contexts.removeValue(forKey: session.sceneID)
        try session.nativeStateChanged()
        if !value { session.searchEntryBinding?.retire(); session.presentation.revoke() }
        else { mountWaiters.removeValue(forKey: entry.managerID)?.continuation.resume(returning: session.sceneID) }
    }
    func unmount(_ session: MaktabahNativeSceneSession) {
        guard let entry = scenes[session.sceneID], entry.session === session else { return }
        bookInformationCompletions.removeValue(forKey: session.sceneID)?.retire()
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeSceneLifecycle] event=unmount pid=\(ProcessInfo.processInfo.processIdentifier)")
        #endif
        mountWaiters.removeValue(forKey: entry.managerID)?.continuation.resume(throwing: UIRouteError(.staleState, "scene_lifetime_changed"))
        invalidateHanlin(sceneID: session.sceneID)
        entry.publicBinding?.cancel()
        orchestrator.unregister(entry.driver); entry.driver.retire()
        session.unmount(); authority.unmount(entry.lease); scenes.removeValue(forKey: session.sceneID)
        contexts.removeValue(forKey: session.sceneID)
    }
    /// Explicit future composition only; no current handler or registry opts in.
    /// The original scene registration/lease/Core/directory remain authoritative.
    @discardableResult
    func configureFuturePublicBinding(session: MaktabahNativeSceneSession, manager: iOSNavigationManager,
                                      workspace: StudyWorkspaceNavigationAdapter,
                                      workspaceOwner: MaktabahNativeWorkspaceOwner? = nil,
                                      enabled: Bool = false) throws -> MaktabahNativePublicBindingAdapter {
        guard enabled else { throw UIRouteError(.notSupported, "future_public_binding_disabled") }
        guard let workspaceOwner, workspaceOwner.current === workspace, session.usesWorkspaceOwner(workspaceOwner) else {
            throw UIRouteError(.unavailable, "authoritative_workspace_owner_not_installed")
        }
        guard let entry = scenes[session.sceneID], entry.session === session,
              entry.managerID == ObjectIdentifier(manager), entry.publicBinding == nil else {
            throw UIRouteError(.staleState, "public_binding_registration_changed")
        }
        let binding = try MaktabahNativePublicBindingAdapter(sceneID: session.sceneID, manager: manager,
            workspace: workspace, workspaceOwner: workspaceOwner, authority: authority, lease: entry.lease, directory: directory, backend: backend,
            presentation: { [weak session] in
                guard let session else { throw ActionPortError.unavailable }
                return try session.publicBindingPresentation()
            }, validateParentSource: { [weak session] destination, requestID in
                guard let session else { throw ActionPortError.unavailable }
                try session.validateParentSource(destination: destination, requestID: requestID)
            }, validateComponentSource: { [weak session] destination, anchor, requestID in
                guard let session else { throw ActionPortError.unavailable }
                try session.validateComponentSource(destination: destination, anchor: anchor, requestID: requestID)
            }, invalidated: { [weak self, weak session] in
                guard let self, let session, self.scenes[session.sceneID]?.session === session else { return }
                self.contexts.removeValue(forKey: session.sceneID)
                self.invalidateHanlin(sceneID: session.sceneID)
                do { try session.nativeStateChanged() } catch { session.unmount() }
                session.presentation.revoke()
            })
        scenes[session.sceneID]?.publicBinding = binding
        return binding
    }
    /// With a fixed producer installed, its typed synchronous fence owns
    /// invalidation. A coalesced SwiftUI notification must not revoke a new
    /// post-publication admission. Replacement owners retire the old binding.
    func workspaceProjectionDidUpdate(_ session: MaktabahNativeSceneSession, workspace: StudyWorkspaceNavigationAdapter?) throws {
        guard let entry = scenes[session.sceneID], entry.session === session else { throw ActionPortError.staleState }
        if let binding = entry.publicBinding {
            if let workspace, binding.ownsSource(workspace) { return }
            binding.cancel()
            scenes[session.sceneID]?.publicBinding = nil
            invalidateHanlin(sceneID: session.sceneID)
        } else { try invalidateContext(session) }
    }
    func installPublicBindingIfReady(session: MaktabahNativeSceneSession, manager: iOSNavigationManager,
                                     workspace: StudyWorkspaceNavigationAdapter?, owner: MaktabahNativeWorkspaceOwner?) throws {
        guard Self.futurePublicBindingsEnabled, scenes[session.sceneID]?.publicBinding == nil,
              let workspace, let owner, workspace.mappingOwnershipObservation()?.coverage == .liveNativeSetters else { return }
        _ = try configureFuturePublicBinding(session: session, manager: manager, workspace: workspace,
                                              workspaceOwner: owner, enabled: true)
    }

    func invalidateContext(_ session: MaktabahNativeSceneSession) throws {
        guard let entry = scenes[session.sceneID], entry.session === session else { throw UIRouteError(.staleState, "scene_lifetime_changed") }
        invalidateHanlin(sceneID: session.sceneID)
        contexts.removeValue(forKey: session.sceneID); try authority.invalidate(entry.lease)
        try session.nativeStateChanged(); session.presentation.revoke()
    }
    private func issue(_ context: ActionExecutionContext, sceneID: UIStableID) throws {
        guard contexts[sceneID] == nil else { throw UIRouteError(.unavailable, "native_scene_busy") }
        contexts[sceneID] = context
    }
    private func finish(_ context: ActionExecutionContext, sceneID: UIStableID) {
        if contexts[sceneID] == context { contexts.removeValue(forKey: sceneID) }
    }
    private func context(sceneID: UIStableID, origin: ActionOrigin, snapshot: ActionBackendSnapshot) -> ActionExecutionContext {
        // A local system/user navigation entry grants no content read or data
        // mutation. Scope enforcement remains in Core's canonical policy.
        .init(subjectID: "maktabah.scene:" + sceneID.rawValue, origin: origin,
              allowedBackends: [snapshot.backend], scopes: [.navigation, .discovery], foregroundSceneID: sceneID.rawValue)
    }
}

// MARK: - Hanlin session and source navigation

extension MaktabahNativeRoutingComposition {
    /// An immutable comparison key from the SAME private native projector.
    /// This is neither an SDK Session nor a permission/navigation witness.
    fileprivate struct HanlinSourcePreparationIdentity: Equatable {
        let composition: ObjectIdentifier
        let sceneID: UIStableID
        let manager: ObjectIdentifier
        let nativeSession: ObjectIdentifier
        let lease: NativeNavigationAuthority.Lease
        let hanlinSceneID: UUID
        let publicBinding: ObjectIdentifier
        let source: HanlinSourceObservation
    }

    /// A one-way, source-only preparation across an ORIGINAL owner handoff.
    /// The caller must still join dismissal/native workers and use the existing
    /// issuer. Nothing here creates, closes, revives or authorizes a Session.
    @MainActor final class HanlinSourcePreparation {
        fileprivate let identity: HanlinSourcePreparationIdentity
        nonisolated private let observations: [NativeComponentSourceObservation]
        private let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation

        fileprivate init(identity: HanlinSourcePreparationIdentity,
                         observations: [NativeComponentSourceObservation],
                         readCurrent: @escaping @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation) {
            self.identity = identity; self.observations = observations
            self.readCurrent = readCurrent
        }

        func validate(allowing session: HanlinHostSession? = nil) throws {
            do {
                try Task.checkCancellation()
                for observation in observations { try observation.validate() }
                let current = try readCurrent(session)
                for observation in observations { try observation.validate() }
                guard current == identity.source else { throw HanlinHostError.staleContext }
                try Task.checkCancellation()
            } catch {
                retire()
                throw error
            }
        }

        /// Deliberately compares initial identity only. A retired anchor can
        /// identify a NEW preparation after foreground recovery, but this method
        /// cannot validate either operand or make an old latch current again.
        func hasSameOriginalSource(as other: HanlinSourcePreparation) -> Bool {
            identity == other.identity
        }

        nonisolated func retire() {
            for observation in observations { observation.invalidate() }
        }

        deinit { retire() }
    }

    /// Capture BEFORE any drain/OAuth/foreground await. Only exact actual native
    /// associations and the existing private projector participate. The allowed
    /// Session, when present, must be the entire currently issued original value.
    func prepareHanlinSource(manager: iOSNavigationManager,
                             allowing allowed: HanlinHostSession? = nil) throws -> HanlinSourcePreparation {
        try Task.checkCancellation()
        let matches = scenes.filter { $0.value.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let (sceneID, entry) = matches.first,
              entry.manager === manager, let publicBinding = entry.publicBinding,
              entry.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
        let nativeSession = entry.session
        let managerID = entry.managerID, lease = entry.lease, hanlinSceneID = entry.hanlinSceneID
        let reader = manager.activeReaderViewModel

        // Reuse the ORIGINAL thread-safe one-shot latch. Register before every
        // callback below. These are passive original source reads, not a second
        // source projection: only hanlinSource() supplies the comparison value.
        // Do not observe studyChatPresentationID, readerInspectorVisible or the
        // replaceable project closure: their intentional owner dismissal is the
        // transition this preparation spans, and remains checked by readiness.
        let nativeSource = NativeComponentSourceObservation(
            publications: [manager.nativeModePresentationPublication]
        ) {
            _ = nativeSession.mounted; _ = nativeSession.foreground
            _ = manager.currentMode; _ = manager.activeTabId
            _ = manager.openTabs; _ = manager.selectedBook
            _ = reader?.currentBook; _ = reader?.currentLocator
            _ = reader?.currentDestination; _ = reader?.backendSection
            _ = reader?.backendRenderModel; _ = reader?.contentText
            _ = reader?.state; _ = reader?.selectedTextVersion
            _ = reader?.readerState.selectedRange
            _ = reader?.contentLoadCoordinator.currentRequestToken()
        }
        var observations = [nativeSource]
        var transferred = false
        defer {
            if !transferred { for observation in observations { observation.invalidate() } }
        }
        try nativeSource.validate()
        // The backend port is a callback. Arm native lifetime/source first, so
        // reentrant foreground or reader ABA inside that callback is terminal.
        // The original backend uses Combine, so Observation alone is not a
        // backend subscription. Keep its original generation/resource snapshot
        // comparison authoritative; do not advertise a nonexistent publisher.
        let initialBackend = try backend.currentBackendSnapshot()
        try nativeSource.validate()

        // Retain identities weakly; a preparation cannot keep a native owner,
        // manager or binding alive after its original scene has been replaced.
        let readCurrent: @MainActor (HanlinHostSession?) throws -> HanlinSourceObservation = {
            [weak self, weak manager, weak nativeSession, weak publicBinding] allowed in
            guard let self, let manager, let nativeSession, let publicBinding else {
                throw HanlinHostError.staleContext
            }
            @MainActor func originalRegistration() throws -> Registration {
                let matches = self.scenes.filter { $0.value.managerID == managerID }
                guard matches.count == 1, let current = self.scenes[sceneID],
                      current.managerID == managerID, current.manager === manager,
                      current.session === nativeSession, current.lease == lease,
                      current.hanlinSceneID == hanlinSceneID,
                      current.publicBinding === publicBinding,
                      current.hanlin?.session == allowed else { throw HanlinHostError.staleContext }
                return current
            }
            try Task.checkCancellation()
            let current = try originalRegistration()
            let result = try self.hanlinSource(sceneID: sceneID, entry: current,
                                              allowingHanlinSession: allowed?.id)
            _ = try originalRegistration()
            try Task.checkCancellation()
            return result
        }

        // The original workspace getter can reenter. The native latch is
        // already armed; recheck identities and latches after it returns.
        let initialObserved = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard let originalProjection = nativeSession.workspaceProjectionSource,
              originalProjection.isAuthoritative,
              let workspace = try originalProjection.read(), publicBinding.ownsSource(workspace),
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.owner == managerID,
              mapping.scene == sceneID.rawValue else { throw HanlinHostError.staleContext }
        for observation in observations { try observation.validate() }
        let originalMapping = mapping.source
        let mappingLatch = NativeComponentSourceObservation { _ = originalMapping.event }
        observations.append(mappingLatch)
        for observation in observations { try observation.validate() }

        // Capture the FULL original observation only after both one-way latches
        // are armed. Re-read once through validate() to fence all native getters.
        let observed = try readCurrent(allowed)
        for observation in observations { try observation.validate() }
        guard observed == initialObserved, observed.backend == initialBackend,
              observed.source == ObjectIdentifier(originalMapping),
              observed.epoch == mapping.epoch,
              originalMapping.event.phase == .available,
              originalMapping.event.epoch == observed.epoch else { throw HanlinHostError.staleContext }
        let prepared = HanlinSourcePreparation(
            identity: .init(composition: ObjectIdentifier(self), sceneID: sceneID,
                manager: managerID, nativeSession: ObjectIdentifier(nativeSession), lease: lease,
                hanlinSceneID: hanlinSceneID, publicBinding: ObjectIdentifier(publicBinding), source: observed),
            observations: observations, readCurrent: readCurrent)
        try prepared.validate(allowing: allowed)
        transferred = true
        return prepared
    }

    /// The existing profile/group and native mapping own the SDK namespace.
    /// The scene-owned chat composes the original SDK; this authority exposes
    /// metadata/navigation by default. Only the explicit current-work connection
    /// consent below can issue a separate bounded search context.
    func makeHanlinHostSession(manager: iOSNavigationManager, conversationID: UUID,
        readConnection: (consent: HanlinReadConsent, dismissedSessionID: UUID, configurationID: UUID)? = nil,
        invalidated: @escaping @MainActor () -> Void = {}) throws
        -> (host: OtzariaHanlinHostAdapter, session: HanlinHostSession) {
        try Task.checkCancellation()
        let matches = scenes.filter { $0.value.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let (sceneID, entry) = matches.first else { throw HanlinHostError.invalidContext }
        return try issueHanlinHostSession(sceneID: sceneID, entry: entry,
            conversationID: conversationID, readConnection: readConnection, invalidated: invalidated)
    }

    private func issueHanlinHostSession(sceneID: UIStableID, entry: Registration,
        conversationID: UUID,
        readConnection: (consent: HanlinReadConsent, dismissedSessionID: UUID, configurationID: UUID)? = nil,
        invalidated: @escaping @MainActor () -> Void)
        throws -> (host: OtzariaHanlinHostAdapter, session: HanlinHostSession) {
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        let namespace = try HanlinConversationNamespace(app: "otzaria",
            account: observed.projection.profileID.uuidString,
            workspace: observed.projection.groupID.uuidString, space: observed.backend.backend.rawValue)
        let readScope: OtzariaHanlinCurrentWorkReadScope?
        if let readConnection {
            OtzariaHanlinConnectionDiagnostic.record(.consentConsumeEntered)
            guard entry.pendingHanlinReadConsent === readConnection.consent,
                  readConnection.consent.originalSession.conversationID == conversationID,
                  readConnection.consent.originalSession.context.sceneID == entry.hanlinSceneID else {
                readConnection.consent.revoke()
                throw HanlinHostError.staleContext
            }
            readScope = try readConnection.consent.witness.consume(
                dismissedSessionID: readConnection.dismissedSessionID, currentSource: observed,
                namespace: namespace, configurationID: readConnection.configurationID)
            OtzariaHanlinConnectionDiagnostic.record(.consentConsumed)
            scenes[sceneID]?.pendingHanlinReadConsent = nil
        } else { readScope = nil }
        // Native UIKit identifiers remain strings. This UUID belongs only to the
        // SDK association and is discarded with this exact native registration.
        let objectReference = try observed.readerContent.map { content in
            let current = ActionReaderDestination(sectionLocator: content.sectionLocator,
                focusLocator: content.focusLocator, presentationMode: .sameTab)
            return try NativePublicNavigationURLV2.encode(.init(
                destination: UIDestinationID(rawValue: "native.reader")!, backend: observed.backend.backend,
                content: current, presentation: .currentTab), registry: registry).absoluteString
        }
        let sdkContext = HanlinHostContext(namespace: namespace, sceneID: entry.hanlinSceneID,
            generation: UUID(), objectReference: objectReference, sourceRevision: "backend:" + String(observed.backend.generation)
                + ";rpc:" + (observed.backend.rpcEpoch.map(String.init) ?? "none")
                + ";mapping:" + observed.epoch.sourceID.uuidString + ":" + String(observed.epoch.revision)
                + ";tab:" + (observed.projection.activeTabID?.uuidString ?? "none")
                + (readConnection.map { ";read-configuration:" + $0.configurationID.uuidString } ?? ""),
            localeIdentifier: observed.locale)
        let metadataContext = context(sceneID: sceneID, origin: .internalAI, snapshot: observed.backend)
        let binding = OtzariaHanlinBinding(context: sdkContext, executionContext: metadataContext,
            backend: observed.backend, catalogRevision: .init(observed.backend.generation),
            availableReadActions: OtzariaHanlinHostAdapter.metadataReadActions
                .union(readScope == nil ? [] : OtzariaHanlinHostAdapter.currentWorkReadActions),
            searchExecutionContext: try readScope?.searchContext(from: metadataContext),
            readerExecutionContext: try readScope?.readContext(from: metadataContext))
        let session = HanlinHostSession(conversationID: conversationID, context: sdkContext)
        // Replay/cancellation admission belongs to this exact SDK session.
        // Reuse the one original Core, not a process-wide transport budget that
        // can exhaust unrelated scenes or later conversations.
        let adapter = try OtzariaHanlinHostAdapter(core: core, authority: self)
        invalidateHanlin(sceneID: sceneID)
        scenes[sceneID]?.hanlin = .init(session: session, binding: binding, observed: observed,
            invalidated: invalidated, readScope: readScope,
            requiredConfigurationID: readConnection?.configurationID, configuredConnectionID: nil, navigation: nil)
        return (adapter, session)
    }

    /// Source metadata labels a bounded offer; it does not itself grant reading.
    /// Embedded search cannot scope by work; other backends are not enabled here.
    func hanlinCurrentWorkReadOffer(manager: iOSNavigationManager, session: HanlinHostSession)
        throws -> OtzariaHanlinCurrentWorkReadScope? {
        let (_, entry, active) = try hanlinRegistration(for: session.context)
        guard active.session == session, entry.managerID == ObjectIdentifier(manager) else { throw HanlinHostError.staleContext }
        guard active.observed.backend.backend == .otzaria,
              let source = active.observed.currentWorkReadSource,
              let tabID = active.observed.projection.activeTabID, manager.activeTabId == tabID,
              let mapped = active.observed.projection.targets[tabID],
              mapped.backend == .otzaria, mapped.readerOwner == source.readerOwner else { return nil }
        let tabs = manager.openTabs.filter { $0.id == tabID }
        guard tabs.count == 1, let tab = tabs.first, ObjectIdentifier(tab.viewModel) == source.readerOwner,
              let locator = tab.book.backendLocator, locator.backend == .otzaria,
              mapped.bookID == tab.book.id, mapped.workKey == locator.workKey,
              locator.workKey == source.loaded.sectionLocator.workKey else { return nil }
        return try .init(workRef: .init(backend: .otzaria, workKey: locator.workKey), title: tab.book.title)
    }

    func makeHanlinCurrentWorkReadConsent(manager: iOSNavigationManager, session: HanlinHostSession,
        displayedScope: OtzariaHanlinCurrentWorkReadScope, configurationID: UUID,
        invalidated: @escaping @MainActor () -> Void) throws -> HanlinReadConsent {
        let (sceneID, entry, active) = try hanlinRegistration(for: session.context)
        guard active.session == session, active.readScope == nil, active.configuredConnectionID == nil,
              entry.pendingHanlinReadConsent == nil,
              try hanlinCurrentWorkReadOffer(manager: manager, session: session) == displayedScope else {
            throw HanlinHostError.staleContext
        }
        let consent = HanlinReadConsent(session: session, scope: displayedScope,
            configurationID: configurationID, observed: active.observed, invalidated: invalidated)
        scenes[sceneID]?.pendingHanlinReadConsent = consent
        return consent
    }

    func hanlinCurrentWorkReadScope(for session: HanlinHostSession) throws -> OtzariaHanlinCurrentWorkReadScope? {
        let (_, _, active) = try hanlinRegistration(for: session.context)
        guard active.session == session else { throw HanlinHostError.staleContext }
        return active.readScope
    }

    /// The exact immutable native connection request owns this nonce. It is
    /// activated only after local original-engine construction and before the
    /// original SDK session exists. No provider request is made by this method.
    func hanlinConnectionConfigured(_ configurationID: UUID, session: HanlinHostSession) throws {
        let (sceneID, _, active) = try hanlinRegistration(for: session.context)
        guard active.session == session,
              active.configuredConnectionID == nil || active.configuredConnectionID == configurationID,
              active.requiredConfigurationID == nil || active.requiredConfigurationID == configurationID else {
            invalidateHanlin(sceneID: sceneID)
            throw HanlinHostError.staleContext
        }
        scenes[sceneID]?.hanlin?.configuredConnectionID = configurationID
    }

    private func requireHanlinReadConnection(_ active: HanlinRegistration) throws {
        if let required = active.requiredConfigurationID,
           active.configuredConnectionID != required { throw HanlinHostError.denied }
    }

    private func hanlinSource(sceneID: UIStableID, entry: Registration, allowingHanlinSession: UUID? = nil) throws -> HanlinSourceObservation {
        guard entry.session.mounted, entry.session.foreground,
              entry.session.isStudyChatContextReady(allowing: allowingHanlinSession), let publicBinding = entry.publicBinding,
              let source = entry.session.workspaceProjectionSource, source.isAuthoritative,
              let workspace = try source.read(), publicBinding.ownsSource(workspace),
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.scene == sceneID.rawValue,
              mapping.owner == entry.managerID, mapping.source.event.phase == .available,
              mapping.source.event.epoch == mapping.epoch else { throw HanlinHostError.staleContext }
        let snapshot = try backend.currentBackendSnapshot()
        guard mapping.projection.targets.values.allSatisfy({
            ActionAppIdentityBridge.actionBackend($0.backend) == snapshot.backend
        }) else { throw HanlinHostError.staleContext }
        let content = try entry.session.surface(.reader)?.content.map {
            ActionReaderDestination(sectionLocator: $0.sectionLocator, focusLocator: $0.focusLocator,
                presentationMode: .sameTab)
        }
        return .init(backend: snapshot, source: ObjectIdentifier(mapping.source),
            epoch: mapping.epoch, projection: mapping.projection, readerContent: content,
            currentWorkReadSource: try entry.session.hanlinCurrentWorkReadSource(),
            selectedRange: try entry.session.hanlinSelectionRange(), locale: Locale.current.identifier)
    }

    private func hanlinRegistration(for context: HanlinHostContext) throws -> (UIStableID, Registration, HanlinRegistration) {
        try Task.checkCancellation()
        let matches = scenes.filter { $0.value.hanlin?.binding.context == context }
        guard matches.count == 1, let (sceneID, entry) = matches.first, let active = entry.hanlin else {
            throw HanlinHostError.staleContext
        }
        do {
            let observed = try hanlinSource(sceneID: sceneID, entry: entry, allowingHanlinSession: active.session.id)
            guard observed == active.observed else {
                OtzariaHanlinConnectionDiagnostic.record(.sourceComparisonRejected, flags: [
                    .sameBackend: observed.backend == active.observed.backend,
                    .sameMappingSource: observed.source == active.observed.source,
                    .sameMappingEpoch: observed.epoch == active.observed.epoch,
                    .sameWorkspaceProjection: observed.projection == active.observed.projection,
                    .sameReaderContent: observed.readerContent == active.observed.readerContent,
                    .sameReadSource: observed.currentWorkReadSource == active.observed.currentWorkReadSource,
                    .sameSelection: observed.selectedRange == active.observed.selectedRange,
                    .sameLocale: observed.locale == active.observed.locale,
                ])
                throw HanlinHostError.staleContext
            }
        } catch {
            OtzariaHanlinConnectionDiagnostic.record(.sourceValidationFailed,
                reason: OtzariaHanlinConnectionDiagnostic.reason(for: error))
            invalidateHanlin(sceneID: sceneID)
            throw HanlinHostError.staleContext
        }
        return (sceneID, entry, active)
    }

    func current(for session: HanlinHostSession) async throws -> OtzariaHanlinBinding {
        let (_, _, active) = try hanlinRegistration(for: session.context)
        guard active.session == session else { throw HanlinHostError.staleContext }
        try requireHanlinReadConnection(active)
        return active.binding
    }

    func current(for context: HanlinHostContext) async throws -> OtzariaHanlinBinding {
        let active = try hanlinRegistration(for: context).2
        try requireHanlinReadConnection(active)
        return active.binding
    }

    private func invalidateHanlin(sceneID: UIStableID) {
        let prior = scenes[sceneID]?.hanlin
        let pending = scenes[sceneID]?.pendingHanlinReadConsent
        scenes[sceneID]?.hanlin = nil
        scenes[sceneID]?.pendingHanlinReadConsent = nil
        pending?.invalidate()
        prior?.invalidated()
    }

    func validateHanlinHostSession(_ session: HanlinHostSession) throws {
        guard try hanlinRegistration(for: session.context).2.session == session else {
            throw HanlinHostError.staleContext
        }
    }

    /// The presentation has already revoked itself synchronously. Retiring its
    /// exact registration must not notify it as a separate foreign invalidation.
    func closeHanlinHostSession(_ session: HanlinHostSession) {
        guard let (sceneID, _) = scenes.first(where: { $0.value.hanlin?.session == session }) else { return }
        scenes[sceneID]?.hanlin = nil
    }

    func open(_ destination: HanlinHostDestination, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationResult {
        let (sceneID, _, active) = try hanlinRegistration(for: destination.context)
        guard active.binding == binding, destination.blockReference == nil,
              let url = URL(string: destination.objectReference) else { throw HanlinHostError.invalidArguments }
        let intent = try NativePublicNavigationURLV2.decode(url, registry: registry)
        guard active.navigation == nil else { throw HanlinHostError.duplicateInvocation }
        // The actual chat sheet currently covers the native destination. Queue
        // this exact route without a UI effect; the app must revoke/dismiss the
        // SDK owner before consuming its original native handoff.
        scenes[sceneID]?.hanlin?.navigation = .init(destination: destination, intent: intent, deadline: deadline())
        return .queued(requestID: destination.requestID, context: destination.context)
    }

    /// Live controls carry their original SDK/Core receipt; a saved catalog
    /// button supplies checked public metadata for a NEW native request. Both
    /// use the current owner, original section/focus resolver and public codec.
    func hanlinSourceDestination(_ request: OtzariaHanlinSourceRequest, session: HanlinHostSession) throws -> URL? {
        let (_, _, active) = try hanlinRegistration(for: session.context)
        guard active.session == session else { throw HanlinHostError.staleContext }
        let locator: ActionTextRef
        switch request {
        case .live(let event):
            guard let current = try OtzariaHanlinSourceReceipt.locator(from: event,
                session: session, binding: active.binding) else { return nil }
            locator = current
        case .restoredCatalog(let saved):
            locator = try OtzariaHanlinSourceReceipt.locator(from: saved, session: session, binding: active.binding)
        }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        let resolved = ReaderDestinationResolver.resolve(locator: native)
        let content = ActionReaderDestination(sectionLocator: try ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
            focusLocator: try resolved.focusLocator.map(ActionAppIdentityBridge.actionRef), presentationMode: .sameTab)
        let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!,
            backend: active.binding.backend.backend, content: content, presentation: .currentTab)
        return try NativePublicNavigationURLV2.encode(intent, registry: registry)
    }

    /// The user explicitly chooses one displayed prose part as an editable
    /// proposal. Only the original renderer supplies its locator and selection.
    /// The returned one-use continuation grants no SDK read/write authority.
    func captureHanlinNoteDraftContinuation(proposedText: String, manager: iOSNavigationManager,
        session: HanlinHostSession) throws -> @MainActor () async throws -> ActionResult {
        try Task.checkCancellation()
        guard !proposedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              proposedText.unicodeScalars.count <= 10_000, proposedText.utf8.count <= 32_768 else {
            throw HanlinHostError.invalidArguments
        }
        let (sceneID, entry, active) = try hanlinRegistration(for: session.context)
        guard active.session == session, active.navigation == nil,
              entry.managerID == ObjectIdentifier(manager), contexts[sceneID] == nil else {
            throw HanlinHostError.staleContext
        }
        let end = deadline()
        let captured = try entry.session.captureHanlinNoteDraftSelection(sessionID: session.id)
        let (afterScene, afterEntry, afterActive) = try hanlinRegistration(for: session.context)
        guard afterScene == sceneID, afterEntry.session === entry.session,
              afterEntry.managerID == entry.managerID, afterActive.session == session,
              afterActive.observed == active.observed, afterActive.navigation == nil,
              captured.request.locator.backend == active.observed.backend.backend,
              captured.request.selectedText != nil, captured.request.proposedText == nil else {
            throw HanlinHostError.staleContext
        }
        let preparation: HanlinNoteDraftPreparation = (
            sceneID, entry.session, active.observed, end,
            {
                try Task.checkCancellation()
                guard SystemActionClock().now() < end else { throw UIRouteError(.unavailable, "deadline_exceeded") }
                try captured.handOff()
            },
            {
                try Task.checkCancellation()
                guard SystemActionClock().now() < end else { throw UIRouteError(.unavailable, "deadline_exceeded") }
                try captured.validateSelection()
            }
        )
        var available = true
        return { [weak self, weak manager] in
            guard available else { throw HanlinHostError.duplicateInvocation }
            available = false
            try Task.checkCancellation()
            guard let self, let manager, let current = self.scenes[sceneID],
                  current.managerID == ObjectIdentifier(manager), current.session === preparation.session,
                  current.hanlin == nil, current.session.studyChatPresentationID == nil,
                  self.contexts[sceneID] == nil,
                  SystemActionClock().now() < end,
                  try self.hanlinSource(sceneID: sceneID, entry: current) == preparation.observation else {
                throw HanlinHostError.staleContext
            }
            return try await self.prepareNoteDraft(locator: captured.request.locator,
                selectedText: captured.request.selectedText, proposedText: proposedText,
                manager: manager, continuing: nil, hanlinPreparation: preparation)
        }
    }

    /// Called only after the original chat sheet has actually dismissed. The
    /// original Core and scene orchestrator still own the one native mutation.
    func openWithContextTransition(_ destination: HanlinHostDestination,
        session: HanlinHostSession, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationReceipt {
        let (sceneID, entry, active) = try hanlinRegistration(for: destination.context)
        guard active.session == session, active.binding == binding,
              let pending = active.navigation, pending.destination == destination,
              entry.session.studyChatPresentationID == nil, entry.session.isPresentationReady else {
            throw HanlinHostError.staleContext
        }
        scenes[sceneID]?.hanlin?.navigation = nil
        let observed = active.observed
        try Task.checkCancellation()
        // `open(public:)` retains the original mapping owner and revalidates it
        // at the actual Core/native commit boundary; no alternate UI path exists.
        let result = try await open(public: pending.intent, sceneID: sceneID, managerID: entry.managerID,
            expectedSnapshot: observed.backend, origin: .internalAI, until: pending.deadline,
            requestID: destination.requestID)
        guard case .acknowledged(let receipt) = result,
              receipt.requestId == destination.requestID, receipt.sceneID == sceneID,
              receipt.backendSnapshot == observed.backend,
              receipt.route.destination == pending.intent.destination,
              receipt.route.content == pending.intent.content else {
            throw HanlinHostError.resultMismatch
        }
        guard let current = scenes[sceneID], current.session === entry.session,
              current.managerID == entry.managerID, current.hanlinSceneID == entry.hanlinSceneID else {
            throw HanlinHostError.staleContext
        }
        let after = try hanlinSource(sceneID: sceneID, entry: current)
        guard after.backend == observed.backend, after.source == observed.source,
              after.epoch.sourceID == observed.epoch.sourceID,
              after.projection.profileID == observed.projection.profileID,
              after.projection.groupID == observed.projection.groupID else {
            throw HanlinHostError.staleContext
        }
        // Only the observed same-scene result can create this fresh generation.
        // This is metadata/navigation authority, never permission to read text.
        let successor = try issueHanlinHostSession(sceneID: sceneID, entry: current,
            conversationID: session.conversationID, invalidated: active.invalidated).session
        let acknowledgement = HanlinHostNavigationReceipt(originalSession: session,
            result: .presented(requestID: destination.requestID, context: destination.context,
                objectReference: destination.objectReference, blockReference: destination.blockReference),
            successorSession: successor)
        try acknowledgement.validate(for: destination, session: session)
        return acknowledgement
    }
}

// MARK: - System navigation and foreground sessions

extension MaktabahNativeRoutingComposition {
    func open(destination: NativeIntentService.Destination) async throws -> UISceneAcknowledgement {
        guard MaktabahNativeSefariaSurfaceBinding.semanticTarget(for: destination.destination)?.isPublicNavigation != false else {
            throw UIRouteError(.notSupported, "native_sefaria_guide_only")
        }
        guard let entry = scenes[destination.sceneID], entry.session.foreground else { return .requiresForeground }
        let snapshot = try backend.currentBackendSnapshot()
        guard snapshot.backend == destination.backend else { return .requiresBackendSwitch(destination.backend) }
        if destination.component != nil || destination.destination.rawValue == "native.reader.inspector"
            || (!MaktabahApp.isIpad && destination.destination == MaktabahNativeTOCComponents.destination)
            || MaktabahNativeSefariaSurfaceBinding.accepts(destination.destination)
            || destination.destination == MaktabahNativeSavedResultsBinding.destination
            || destination.destination == MaktabahNativeAnnotationEditorControls.destination
            || MaktabahNativeWorkspacePresentationBinding.Parent(rawValue: destination.destination.rawValue) != nil {
            // The same live system entity uses the same public binder and
            // original Core fence as a component deep link. No second intent
            // executor or caller-supplied authority is added.
            return try await open(public: .init(destination: destination.destination, backend: destination.backend,
                presentation: destination.destination.rawValue == "native.reader.inspector" ? .inspector
                    : (destination.destination.rawValue == "native.settings"
                    || MaktabahNativeWorkspacePresentationBinding.Parent(rawValue: destination.destination.rawValue) != nil
                    || MaktabahNativeSefariaSurfaceBinding.accepts(destination.destination)
                    || destination.destination == MaktabahNativeSavedResultsBinding.destination
                    || destination.destination == MaktabahNativeAnnotationEditorControls.destination) ? .sheet : .currentTab,
                component: destination.component), sceneID: destination.sceneID,
                managerID: entry.managerID, expectedSnapshot: snapshot, origin: .appIntent, until: deadline())
        }
        let context = context(sceneID: destination.sceneID, origin: .appIntent, snapshot: snapshot)
        try issue(context, sceneID: destination.sceneID)
        defer { finish(context, sceneID: destination.sceneID) }
        let invocation = ActionPortInvocation(requestId: UUID(), snapshot: snapshot, deadlineUptimeNanoseconds: deadline())
        let scene = try await directory.currentScene(sceneID: destination.sceneID, context: context, invocation: invocation)
        let route = try entry.session.prepare(destination: destination.destination, invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        return result
    }

    /// Reuse the original manager-bound cold mount/foreground continuation.
    /// Returning a session grants no navigation or source mutation authority.
    func sessionForSystemNavigation(manager: iOSNavigationManager, until end: UInt64) async throws
        -> MaktabahNativeSceneSession {
        let managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID, entry.manager === manager,
              entry.session.mounted, entry.session.foreground else {
            throw UIRouteError(.unavailable, "native_system_navigation_window_unavailable")
        }
        return entry.session
    }

    func systemNavigationSnapshot() throws -> ActionBackendSnapshot {
        try backend.currentBackendSnapshot()
    }
}

// MARK: - Library selection and queries

extension MaktabahNativeRoutingComposition {
    private func librarySelectionCatalog(_ lookup: NativeLibrarySelectionIntentService.Lookup) throws -> NativeLibrarySelectionIntentService.Catalog {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var records: [NativeLibrarySelectionIntentService.Record] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.librarySelectionBinding,
                  original.sceneID == id else { continue }
            records += try original.catalog(lookup)
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return .init(snapshot: snapshot, records: records)
    }
    private func librarySelectionWindows() throws -> [NativeIntentService.Destination] {
        let snapshot = try backend.currentBackendSnapshot()
        let candidates = try intentRootEntities().filter { $0.destination.rawValue == "native.library" && $0.component == nil }
        var values: [NativeIntentService.Destination] = []
        for candidate in candidates {
            guard let entry = scenes[candidate.sceneID], entry.session.mounted,
                  let original = entry.session.librarySelectionBinding,
                  original.sceneID == candidate.sceneID, original.isAvailable,
                  !(try original.catalog(.suggested)).isEmpty else { continue }
            values.append(candidate)
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return values
    }
    private func libraryQueryScopeCatalog(_ lookup: NativeLibraryQueryIntentService.Lookup,
                                          sceneID: UIStableID? = nil) throws
        -> NativeLibraryQueryIntentService.ScopeCatalog {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var records: [NativeLibraryQueryIntentService.ScopeRecord] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted
            && (sceneID == nil || id == sceneID) {
            guard entry.session.sceneID == id, let original = entry.session.libraryQueryBinding,
                  original.sceneID == id else { continue }
            records += try original.scopeCatalog(lookup)
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return .init(snapshot: snapshot, records: records)
    }
    /// The same original service used by native intents. System navigation can
    /// restrict discovery to its exact receiving scene without replacing any
    /// original query admission, setters or completed-surface validation.
    func originalLibraryQueryService(sceneID: UIStableID? = nil) -> NativeLibraryQueryIntentService {
        NativeLibraryQueryIntentService(snapshot: { [self] in
            try backend.currentBackendSnapshot()
        }, scopes: { [self] in
            try libraryQueryScopeCatalog($0, sceneID: sceneID)
        }, windows: { [self] in
            try libraryQueryWindows().filter { sceneID == nil || $0.sceneID == sceneID }
        }, navigate: { [self] in
            do { return try await applyLibraryQuery($0) }
            catch { logIntentFailure(error, stage: "library_query"); throw error }
        })
    }

    private func libraryQueryWindows() throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        let candidates = try intentRootEntities().filter { $0.destination.rawValue == "native.library" && $0.component == nil }
        var values: [NativeIntentService.Destination] = []
        for candidate in candidates {
            guard let entry = scenes[candidate.sceneID], entry.session.mounted,
                  let original = entry.session.libraryQueryBinding,
                  original.sceneID == candidate.sceneID, original.isAvailable,
                  scenes[candidate.sceneID]?.session === entry.session,
                  entry.session.libraryQueryBinding === original else { continue }
            values.append(candidate)
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return values
    }

    private func revealLibraryItem(_ request: NativeLibrarySelectionIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try librarySelectionWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == request.expectedSnapshot.backend, window.destination.rawValue == "native.library",
              let original = scenes[window.sceneID],
              original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_window_changed")
        }
        let retained = try original.session.retainLibraryItem(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.librarySelectionBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.librarySelectionBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_source_changed")
        }
        let route = try original.session.prepareLibraryItem(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.librarySelectionBinding === retained,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "native_library_completion_changed")
                }
                try original.session.validateCompletedLibraryItem(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeLibrarySelectionIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return result
    }

    private func applyLibraryQuery(_ request: NativeLibraryQueryIntentService.OpenRequest) async throws
        -> NativeLibraryQueryIntentService.Execution {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try libraryQueryWindows().filter { $0 == window }
        guard matches.count == 1,
              (request.scope == nil || request.scope?.sceneID == window.sceneID),
              window.backend == request.expectedSnapshot.backend, window.destination.rawValue == "native.library",
              let original = scenes[window.sceneID],
              original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_query_window_changed")
        }
        let retained = try original.session.retainLibraryQuery(request.query, scope: request.scope, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.libraryQueryBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_query_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.libraryQueryBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_query_source_changed")
        }
        let route = try original.session.prepareLibraryQuery(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.libraryQueryBinding === retained,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "native_library_query_completion_changed")
                }
                try original.session.validateCompletedLibraryQuery(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.destination == NativeLibraryQueryIntentService.destination,
                      receipt.route.content == nil, receipt.route.focus == nil,
                      receipt.route.state.selectedItemID == nil, receipt.route.state.privateState == nil else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeLibraryQueryIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return makeLibraryQueryExecution(
            request, acknowledgement: result, session: original.session, owner: retained,
            manager: manager, managerID: original.managerID, lease: original.lease, end: end)
    }

    private func makeLibraryQueryExecution(
        _ request: NativeLibraryQueryIntentService.OpenRequest,
        acknowledgement: UISceneAcknowledgement,
        session: MaktabahNativeSceneSession, owner: MaktabahNativeLibraryQueryBinding,
        manager: iOSNavigationManager, managerID: ObjectIdentifier,
        lease: NativeNavigationAuthority.Lease, end: UInt64
    ) -> NativeLibraryQueryIntentService.Execution {
        NativeLibraryQueryIntentService.Execution(
            request: request, acknowledgement: acknowledgement
        ) { [weak self, weak session, weak manager, weak owner] in
            guard let self, let session, let manager, let owner,
                  case .acknowledged(let receipt) = acknowledgement else {
                throw UIRouteError(.staleState, "native_library_query_completion_source_released")
            }
            try self.validateLibraryQueryCompletion(
                request, receipt: receipt, session: session, owner: owner,
                manager: manager, managerID: managerID, lease: lease, end: end)
        }
    }

    /// Only the completion-bearing return retains this exact original source.
    /// Backend callbacks precede the last source proof; no later catalog read
    /// may substitute a new source or recreate a completed request.
    private func validateLibraryQueryCompletion(
        _ request: NativeLibraryQueryIntentService.OpenRequest, receipt: UISceneReceipt,
        session: MaktabahNativeSceneSession, owner: MaktabahNativeLibraryQueryBinding,
        manager: iOSNavigationManager, managerID: ObjectIdentifier,
        lease: NativeNavigationAuthority.Lease, end: UInt64
    ) throws {
        func requireOriginal() throws {
            guard let current = scenes[request.window.sceneID],
                  current.session === session, current.manager === manager,
                  current.managerID == managerID, ObjectIdentifier(manager) == managerID,
                  current.lease == lease, session.mounted, session.foreground,
                  session.sceneID == request.window.sceneID,
                  session.libraryQueryBinding === owner, owner.sceneID == session.sceneID,
                  request.window.destination.rawValue == "native.library",
                  receipt.route.destination == MaktabahNativeLibraryQueryBinding.destination,
                  receipt.requestId == request.requestID, receipt.sceneID == session.sceneID,
                  receipt.route.content == nil, receipt.route.focus == nil,
                  receipt.route.state.selectedItemID == nil, receipt.route.state.privateState == nil,
                  SystemActionClock().now() < end else {
                throw UIRouteError(.staleState, "native_library_query_completion_owner_changed")
            }
        }
        try Task.checkCancellation()
        try requireOriginal()
        guard try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_query_completion_backend_changed")
        }
        try session.validateReleasedLibraryQueryCompletion(receipt, original: owner)
        let finalSnapshot = try backend.currentBackendSnapshot()
        guard finalSnapshot == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_library_query_completion_backend_changed")
        }
        try session.validateReleasedLibraryQueryCompletion(receipt, original: owner)
        try Task.checkCancellation()
        try requireOriginal()
    }
}

// MARK: - Book information

extension MaktabahNativeRoutingComposition {
    private func bookInformationWindows() throws -> [NativeIntentService.Destination] {
        let snapshot = try backend.currentBackendSnapshot()
        let candidates = try librarySelectionWindows()
        var values: [NativeIntentService.Destination] = []
        for candidate in candidates {
            guard let entry = scenes[candidate.sceneID], entry.session.mounted,
                  let original = entry.session.bookInfoPresentation, original.isAvailable,
                  let library = entry.session.librarySelectionBinding,
                  (try library.catalog(.suggested)).contains(where: { $0.reference.kind == .book }),
                  scenes[candidate.sceneID]?.session === entry.session,
                  entry.session.bookInfoPresentation === original,
                  entry.session.librarySelectionBinding === library else { continue }
            values.append(candidate)
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return values
    }

    /// Identity-only association check. Every callback-bearing original source
    /// or backend read is separately bracketed by this same check. A validating
    /// entry remains in the map only to reject replacement/reentry; its receipt
    /// has already been consumed and cannot be submitted for validation twice.
    private func requireBookInformationCompletion(_ value: BookInformationCompletion,
        phase: BookInformationCompletion.Phase, foreground: Bool) throws
        -> (MaktabahNativeSceneSession, MaktabahNativeBookInfoPresentation) {
        try Task.checkCancellation()
        let sceneID = value.request.window.sceneID
        guard value.phase == phase, bookInformationCompletions[sceneID] === value,
              SystemActionClock().now() < value.end,
              let session = value.session, let owner = value.owner, let manager = value.manager,
              let current = scenes[sceneID], current.session === session,
              current.lease == value.lease, current.managerID == value.managerID,
              current.manager === manager, ObjectIdentifier(manager) == value.managerID,
              session.sceneID == sceneID, session.mounted, !foreground || session.foreground,
              session.bookInfoPresentation === owner else {
            throw UIRouteError(.staleState, "native_book_information_completion_changed")
        }
        return (session, owner)
    }

    private func openBookInformation(_ request: NativeBookInfoIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        // A new capture closes the previous weak association before any live
        // discovery callbacks. The owner itself controls its completed proof.
        bookInformationCompletions.removeValue(forKey: window.sceneID)?.retire()
        let matches = try bookInformationWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == request.expectedSnapshot.backend, window.destination.rawValue == "native.library",
              let original = scenes[window.sceneID], original.session.mounted,
              let manager = original.manager, ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_book_information_window_changed")
        }
        // Captures the exact setter publication BEFORE the original Library
        // getters and holds that same source before any foreground/Core await.
        let retained = try original.session.retainBookInformation(request.record, requestID: request.requestID)
        let completion = BookInformationCompletion(request: request, original: original,
            manager: manager, owner: retained, end: end)
        guard bookInformationCompletions[window.sceneID] == nil else {
            retained.releaseSource(requestID: request.requestID)
            throw UIRouteError(.staleState, "native_book_information_capture_reentered")
        }
        bookInformationCompletions[window.sceneID] = completion
        defer {
            retained.releaseSource(requestID: request.requestID)
            // Completed sources survive the navigation defer for the SAME
            // service callback. Failed/non-acknowledged navigation never does.
            if completion.phase != .acknowledged {
                if bookInformationCompletions[window.sceneID] === completion {
                    bookInformationCompletions.removeValue(forKey: window.sceneID)
                }
                completion.retire()
            }
        }
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: false)
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        guard activated == window.sceneID else {
            throw UIRouteError(.staleState, "native_book_information_activation_changed")
        }
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let activatedSnapshot = try backend.currentBackendSnapshot()
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        guard activatedSnapshot == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_book_information_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        try retained.validateSource(requestID: request.requestID)
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let sourceSnapshot = try backend.currentBackendSnapshot()
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        guard sourceSnapshot == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_book_information_source_changed")
        }
        let route = try original.session.prepareBookInformation(invocation: invocation, scene: scene)
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
                let snapshot = try backend.currentBackendSnapshot()
                _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
                guard snapshot == request.expectedSnapshot else {
                    throw UIRouteError(.staleState, "native_book_information_completion_changed")
                }
                try original.session.validateCompletedBookInformation(receipt, original: retained)
                _ = try requireBookInformationCompletion(completion, phase: .pending, foreground: true)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
                completion.acknowledgedReceipt = receipt
                completion.phase = .acknowledged
            } catch { throw NativeBookInfoIntentService.Failure(acknowledgement: result, underlying: error) }
        }
        return result
    }

    private func validateBookInformationCompletion(_ request: NativeBookInfoIntentService.OpenRequest,
        receipt: UISceneReceipt) throws {
        guard let value = bookInformationCompletions[request.window.sceneID], value.phase == .acknowledged,
              value.request.requestID == request.requestID, value.request.record == request.record,
              value.request.window == request.window, value.request.expectedSnapshot == request.expectedSnapshot,
              value.acknowledgedReceipt == receipt,
              receipt.requestId == request.requestID, receipt.sceneID == request.record.sceneID,
              receipt.sceneID == request.window.sceneID,
              receipt.route.state.selectedItemID == request.record.itemID else {
            throw UIRouteError(.staleState, "native_book_information_completion_changed")
        }
        // Consume BEFORE Task/source/backend/geometry callbacks. Keeping this
        // now-consumed object in the map until defer detects nested replacement
        // without rearming it or accepting a second validation invocation.
        value.phase = .validating
        defer {
            if bookInformationCompletions[request.window.sceneID] === value {
                bookInformationCompletions.removeValue(forKey: request.window.sceneID)
            }
            value.retire()
        }
        let (session, original) = try requireBookInformationCompletion(value, phase: .validating, foreground: true)
        let snapshot = try backend.currentBackendSnapshot()
        _ = try requireBookInformationCompletion(value, phase: .validating, foreground: true)
        guard snapshot == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_book_information_completion_changed")
        }
        // No Library catalog/window rediscovery after its own sheet coverage.
        // This exact completed source, original lease and absolute deadline
        // were retained before the FIRST await, not recaptured here.
        try session.validateCompletedBookInformation(receipt, original: original)
        _ = try requireBookInformationCompletion(value, phase: .validating, foreground: true)
        let finalSnapshot = try backend.currentBackendSnapshot()
        _ = try requireBookInformationCompletion(value, phase: .validating, foreground: true)
        guard finalSnapshot == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_book_information_completion_changed")
        }
        // That last external backend getter may retire the SAME completed
        // source without replacing its owner. Recheck the original source
        // after it, then finish with the callback-free identity/deadline join.
        try session.validateCompletedBookInformation(receipt, original: original)
        _ = try requireBookInformationCompletion(value, phase: .validating, foreground: true)
        // A service cancellation/shape failure BEFORE this callback cannot be
        // observed through the frozen API. Its weak single-scene association
        // instead expires fail-closed and is replaced on next capture/unmount.
        // The owner's completed source is deliberately not cleared here.
    }
}

// MARK: - Inspector selection

extension MaktabahNativeRoutingComposition {
    private func inspectorSelectionCatalog() throws -> NativeInspectorSelectionIntentService.Catalog {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var records: [NativeInspectorSelectionIntentService.Record] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.inspectorSelection,
                  original.sceneID == id else { continue }
            records += try original.catalog()
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return .init(snapshot: snapshot, records: records)
    }

    /// Typed metadata names only an existing original Reader/Inspector owner.
    /// It performs no selection, backend switch, Core action or public URL grant.
    private func inspectorSelectionWindows() throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        guard let descriptor = registry.descriptor(for: MaktabahNativeInspectorSelection.destination),
              descriptor.implementation == .implemented,
              descriptor.supportedBackends.contains(snapshot.backend),
              descriptor.presentations.contains(.inspector), descriptor.requiredCoreActions.isEmpty,
              !descriptor.requiresContent, !descriptor.mutatesUserData, !descriptor.allowsPrivateState else { return [] }
        var values: [NativeIntentService.Destination] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.inspectorSelection,
                  original.sceneID == id, original.isAvailable else { continue }
            let windowLabel = entry.session.windowLabel(number: entry.windowNumber)
            values.append(.init(backend: snapshot.backend, destination: descriptor.id,
                title: descriptor.title + " — " + windowLabel, sceneID: id))
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return values
    }

    private func revealInspectorSelection(_ request: NativeInspectorSelectionIntentService.Request) async throws
        -> NativeInspectorSelectionIntentService.Execution {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try inspectorSelectionWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == request.snapshot.backend,
              window.destination == MaktabahNativeInspectorSelection.destination,
              let original = scenes[window.sceneID], original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.snapshot else {
            throw UIRouteError(.staleState, "native_inspector_selection_window_changed")
        }
        let originalSession = original.session
        let originalManagerID = original.managerID
        let originalLease = original.lease
        let retained = try originalSession.retainInspectorSelection(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.inspectorSelection === retained,
              try backend.currentBackendSnapshot() == request.snapshot else {
            throw UIRouteError(.staleState, "native_inspector_selection_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.snapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.snapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.inspectorSelection === retained,
              try backend.currentBackendSnapshot() == request.snapshot else {
            throw UIRouteError(.staleState, "native_inspector_selection_source_changed")
        }
        let route = try original.session.prepareInspectorSelection(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.inspectorSelection === retained,
                      try backend.currentBackendSnapshot() == request.snapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "native_inspector_selection_completion_changed")
                }
                try original.session.validateCompletedInspectorSelection(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeInspectorSelectionIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return makeInspectorSelectionExecution(
            request, acknowledgement: result, session: originalSession, owner: retained,
            manager: manager, managerID: originalManagerID, lease: originalLease, end: end)
    }

    private func makeInspectorSelectionExecution(
        _ request: NativeInspectorSelectionIntentService.Request,
        acknowledgement: UISceneAcknowledgement,
        session: MaktabahNativeSceneSession, owner: MaktabahNativeInspectorSelection,
        manager: iOSNavigationManager, managerID: ObjectIdentifier,
        lease: NativeNavigationAuthority.Lease, end: UInt64
    ) -> NativeInspectorSelectionIntentService.Execution {
        NativeInspectorSelectionIntentService.Execution(
            request: request, acknowledgement: acknowledgement
        ) { [weak self, weak session, weak manager, weak owner] in
            guard let self, let session, let manager, let owner,
                  case .acknowledged(let receipt) = acknowledgement else {
                throw UIRouteError(.staleState, "native_inspector_completion_source_released")
            }
            try self.validateInspectorSelectionCompletion(
                request, receipt: receipt, session: session, owner: owner,
                manager: manager, managerID: managerID, lease: lease, end: end)
        }
    }

    /// Only the completion-bearing return retains this exact original source.
    /// Backend callbacks precede the last source proof; no later catalog read
    /// may substitute a new source or recreate a completed request.
    private func validateInspectorSelectionCompletion(
        _ request: NativeInspectorSelectionIntentService.Request, receipt: UISceneReceipt,
        session: MaktabahNativeSceneSession, owner: MaktabahNativeInspectorSelection,
        manager: iOSNavigationManager, managerID: ObjectIdentifier,
        lease: NativeNavigationAuthority.Lease, end: UInt64
    ) throws {
        func requireOriginal() throws {
            guard let current = scenes[request.window.sceneID],
                  current.session === session, current.manager === manager,
                  current.managerID == managerID, ObjectIdentifier(manager) == managerID,
                  current.lease == lease, session.mounted, session.foreground,
                  session.sceneID == request.window.sceneID,
                  session.inspectorSelection === owner, owner.sceneID == session.sceneID,
                  request.record.sceneID == session.sceneID,
                  request.window.destination == MaktabahNativeInspectorSelection.destination,
                  receipt.requestId == request.requestID, receipt.sceneID == session.sceneID,
                  receipt.route.state.selectedItemID == request.record.itemID,
                  SystemActionClock().now() < end else {
                throw UIRouteError(.staleState, "native_inspector_completion_owner_changed")
            }
        }
        try Task.checkCancellation()
        try requireOriginal()
        guard try backend.currentBackendSnapshot() == request.snapshot else {
            throw UIRouteError(.staleState, "native_inspector_completion_backend_changed")
        }
        try session.validateReleasedInspectorSelectionCompletion(receipt, original: owner)
        let finalSnapshot = try backend.currentBackendSnapshot()
        guard finalSnapshot == request.snapshot else {
            throw UIRouteError(.staleState, "native_inspector_completion_backend_changed")
        }
        try session.validateReleasedInspectorSelectionCompletion(receipt, original: owner)
        try Task.checkCancellation()
        try requireOriginal()
    }
}

// MARK: - Annotation selection and editing

extension MaktabahNativeRoutingComposition {
    private func annotationSelectionCatalog() throws -> NativeAnnotationSelectionIntentService.Catalog {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var records: [NativeAnnotationSelectionIntentService.Record] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.annotationSelectionBinding,
                  original.sceneID == id else { continue }
            records += try original.catalog()
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return .init(snapshot: snapshot, records: records)
    }
    private func annotationSelectionWindows() throws -> [NativeIntentService.Destination] {
        try intentRootEntities().filter { $0.destination.rawValue == "native.annotations" && $0.component == nil }
    }
    private func revealAnnotation(_ request: NativeAnnotationSelectionIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try annotationSelectionWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == request.expectedSnapshot.backend, window.destination.rawValue == "native.annotations",
              let original = scenes[window.sceneID],
              original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_annotation_window_changed")
        }
        let retained = try original.session.retainAnnotation(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.annotationSelectionBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_annotation_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.annotationSelectionBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_annotation_source_changed")
        }
        let route = try original.session.prepareAnnotation(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.annotationSelectionBinding === retained,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "native_annotation_completion_changed")
                }
                try original.session.validateCompletedAnnotation(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeAnnotationSelectionIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return result
    }

    private func openAnnotationEditor(_ request: NativeAnnotationEditorIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try annotationSelectionWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == request.expectedSnapshot.backend, window.destination.rawValue == "native.annotations",
              let original = scenes[window.sceneID],
              original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "original_annotation_opening_window_changed")
        }
        let retained = try original.session.retainAnnotationEditor(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.annotationEditorOpening === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "original_annotation_opening_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.annotationEditorOpening === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "original_annotation_opening_source_changed")
        }
        let route = try original.session.prepareAnnotationEditor(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.annotationEditorOpening === retained,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "original_annotation_opening_completion_changed")
                }
                try original.session.validateCompletedAnnotationEditor(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeAnnotationEditorIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return result
    }

    private func validateAnnotationEditorCompletion(_ request: NativeAnnotationEditorIntentService.OpenRequest,
        receipt: UISceneReceipt) throws {
        guard receipt.requestId == request.requestID, receipt.sceneID == request.record.sceneID,
              receipt.sceneID == request.window.sceneID,
              receipt.route.state.selectedItemID == request.record.itemID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot,
              let entry = scenes[receipt.sceneID], entry.session.mounted,
              let original = entry.session.annotationEditorOpening,
              original.sceneID == receipt.sceneID else {
            throw UIRouteError(.staleState, "original_annotation_opening_completion_changed")
        }
        try entry.session.validateCompletedAnnotationEditor(receipt, original: original)
        guard scenes[receipt.sceneID]?.session === entry.session,
              entry.session.annotationEditorOpening === original,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "original_annotation_opening_completion_changed")
        }
    }
}

// MARK: - Saved results and history

extension MaktabahNativeRoutingComposition {
    private func savedResultsCatalog() throws -> NativeSavedResultIntentService.Catalog {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        guard snapshot.backend == .otzaria else { return .init(snapshot: snapshot, records: []) }
        var records: [NativeSavedResultIntentService.Record] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.savedResultsBinding,
                  original.sceneID == id else { continue }
            records += try original.catalog()
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        return .init(snapshot: snapshot, records: records)
    }
    private func savedResultsWindows() throws -> [NativeIntentService.Destination] {
        try intentRootEntities().filter {
            $0.backend == .otzaria && $0.destination == MaktabahNativeSavedResultsBinding.destination
                && $0.component == nil
        }
    }
    private func revealSavedResult(_ request: NativeSavedResultIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let matches = try savedResultsWindows().filter { $0 == window }
        guard matches.count == 1, request.record.sceneID == window.sceneID,
              window.backend == .otzaria, let original = scenes[window.sceneID],
              original.session.mounted, let manager = original.manager,
              ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_saved_results_window_changed")
        }
        let retained = try original.session.retainSavedResult(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.manager === manager, current.session.mounted, current.session.foreground,
              current.session.savedResultsBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_saved_results_activation_changed")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              original.session.savedResultsBinding === retained,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "native_saved_results_source_changed")
        }
        let route = try original.session.prepareSavedResult(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      original.session.savedResultsBinding === retained,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "native_saved_results_completion_changed")
                }
                try original.session.validateCompletedSavedResult(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
            } catch {
                throw NativeSavedResultIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return result
    }

    /// One typed local record, one exact existing window, one original Core
    /// commit. Neither discovery nor the caller's entity is navigation authority.
    private func revealHistoryRecord(_ request: NativeHistoryRecordIntentService.OpenRequest) async throws
        -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let window = request.window, end = deadline()
        let windows = try intentHistoryRecordWindows().filter { $0.id == window.id && $0 == window }
        guard windows.count == 1, window.destination == MaktabahNativeHistoryRecords.destination,
              window.component == nil, let original = scenes[window.sceneID], original.session.mounted,
              window.backend == request.record.reference.locator.backend,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_record_window_changed")
        }
        // Retain the ORIGINAL qualified publication/card and parent counters
        // before foreground activation or any other suspension.
        let retained = try original.session.retainHistoryRecord(request.record, requestID: request.requestID)
        defer { retained.releaseSource(requestID: request.requestID) }
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        try Task.checkCancellation()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.session.foreground, current.session.mounted,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_window_changed_during_activation")
        }
        try retained.validateSource(requestID: request.requestID)
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: request.expectedSnapshot)
        try issue(context, sceneID: window.sceneID)
        defer { finish(context, sceneID: window.sceneID) }
        let invocation = ActionPortInvocation(requestId: request.requestID, snapshot: request.expectedSnapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: window.sceneID, context: context, invocation: invocation)
        try retained.validateSource(requestID: request.requestID)
        guard scenes[window.sceneID]?.session === original.session,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_record_source_changed")
        }
        let route = try original.session.prepareHistoryRecord(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        // Preserve the real canonical result even if later source revalidation
        // refuses completion. No requested state is emitted as record evidence.
        record(result)
        if case .acknowledged(let receipt) = result {
            do {
                try Task.checkCancellation()
                guard scenes[window.sceneID]?.session === original.session,
                      try backend.currentBackendSnapshot() == request.expectedSnapshot,
                      SystemActionClock().now() < end else {
                    throw UIRouteError(.staleState, "intent_record_completion_changed")
                }
                try original.session.validateCompletedHistoryRecord(receipt, original: retained)
                guard receipt.requestId == request.requestID, receipt.sceneID == window.sceneID,
                      receipt.route.state.selectedItemID == request.record.itemID else {
                    throw UIRouteError(.failed, "native_effect_uncertain")
                }
                // Opaque qualified identity only; no title, locator, query or
                // note contents. The generic canonical receipt format is intact.
                OtzariaFileLogger.shared.log("[NativeHistoryRecordReceipt] request=\(receipt.requestId) scene=\(receipt.sceneID.rawValue) item=\(request.record.itemID.rawValue)")
            } catch {
                throw NativeHistoryRecordIntentService.Failure(acknowledgement: result, underlying: error)
            }
        }
        return result
    }
}

// MARK: - Guides and Sefaria destinations

extension MaktabahNativeRoutingComposition {
    func makeGuide(_ definition: UIGuideDefinition, session: MaktabahNativeSceneSession,
                   manager: iOSNavigationManager) -> UIGuideRun {
        let sceneID = session.sceneID, managerID = ObjectIdentifier(manager)
        var verifiedPresentation: (request: UUID, activeTab: UIStableID?)?
        return .init(definition: definition, sceneID: sceneID, observe: { [weak self, weak session] in
            guard let self, let session, let entry = scenes[sceneID], entry.session === session,
                  entry.managerID == managerID, session.foreground,
                  let snapshot = try? backend.currentBackendSnapshot() else { return nil }
            let readContext = context(sceneID: sceneID, origin: .guide, snapshot: snapshot)
            do {
                try issue(readContext, sceneID: sceneID)
                defer { finish(readContext, sceneID: sceneID) }
                return try directory.synchronousScene(sceneID: sceneID, context: readContext, backend: snapshot)
            } catch { return nil }
        }, verifyVisible: { [weak self, weak session] receipt in
            guard let self, let session, scenes[sceneID]?.session === session,
                  let identity = try? session.guidePresentationIdentity(for: receipt.route) else { return false }
            if let prior = verifiedPresentation, prior.request == receipt.requestId {
                return prior.activeTab == identity.activeTabID
            }
            verifiedPresentation = (receipt.requestId, identity.activeTabID)
            return true
        }) { [weak self, weak session] intent, before, deadline in
            guard let self, let session, scenes[sceneID]?.session === session, before.sceneID == sceneID else {
                throw UIRouteError(.staleState, "guide_scene_lifetime_changed")
            }
            if MaktabahNativeSefariaSurfaceBinding.semanticTarget(for: intent.destination) == .dedication {
                guard intent.presentation == .sheet, intent.content == nil, intent.component == nil,
                      intent.backend == nil || intent.backend == before.backendSnapshot.backend else {
                    throw UIRouteError(.notSupported, "native_sefaria_guide_shape_invalid")
                }
                return try await openOriginalSefariaGuide(sceneID: sceneID, managerID: managerID,
                    expectedSnapshot: before.backendSnapshot, until: deadline)
            }
            return try await open(public: intent, sceneID: sceneID, managerID: managerID,
                                  expectedSnapshot: before.backendSnapshot, origin: .guide, until: deadline)
        }
    }

    /// The finite original dedication target is deliberately absent from all
    /// public URL policies/entities. This private Guide continuation retains its
    /// parent BEFORE the first await and uses the existing canonical Core commit.
    private func openOriginalSefariaGuide(sceneID: UIStableID, managerID: ObjectIdentifier,
        expectedSnapshot: ActionBackendSnapshot, until end: UInt64) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        guard let entry = scenes[sceneID], entry.managerID == managerID,
              entry.session.foreground, contexts[sceneID] == nil,
              expectedSnapshot.backend == .sefariaEmbedded,
              try backend.currentBackendSnapshot() == expectedSnapshot,
              SystemActionClock().now() < end else {
            throw UIRouteError(.unavailable, "native_sefaria_guide_source_unavailable")
        }
        let destination = UIDestinationID(rawValue: SefariaEmbeddedSemanticTarget.dedication.destinationID)!
        let invocation = ActionPortInvocation(requestId: UUID(), snapshot: expectedSnapshot,
                                               deadlineUptimeNanoseconds: end)
        try entry.session.retainParentSource(destination: destination, requestID: invocation.requestId)
        defer { entry.session.releaseParentSource(destination: destination, requestID: invocation.requestId) }
        let context = context(sceneID: sceneID, origin: .guide, snapshot: expectedSnapshot)
        try issue(context, sceneID: sceneID)
        defer { finish(context, sceneID: sceneID) }
        let scene = try await directory.currentScene(sceneID: sceneID, context: context, invocation: invocation)
        guard scenes[sceneID]?.session === entry.session, entry.managerID == managerID else {
            throw UIRouteError(.staleState, "native_sefaria_guide_owner_changed")
        }
        let route = try entry.session.prepareOriginalSefariaGuide(invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        record(result)
        return result
    }

    /// Public content uses the original current Reader or R's exact new-tab
    /// reservation. Core still authorizes the one native mutation.
    func open(public intent: PublicNavigationSpecV2, manager: iOSNavigationManager,
              origin: ActionOrigin = .deepLink, until end: UInt64) async throws -> UISceneAcknowledgement {
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: ObjectIdentifier(manager))
        }
        return try await open(public: intent, sceneID: sceneID, managerID: ObjectIdentifier(manager),
                              expectedSnapshot: nil, origin: origin, until: end)
    }

    /// A trusted menu/Spotlight caller retains its ORIGINAL invocation and
    /// source publication through activation, resolution and the native effect.
    /// The source predicate must only read that original publication. It must
    /// not navigate, renew authority or reconstruct a new source observation.
    func open(public intent: PublicNavigationSpecV2, manager: iOSNavigationManager,
              invocation: ActionPortInvocation, origin: ActionOrigin = .deepLink,
              forwardReaderRetirement: Bool = false,
              validateSource: @escaping @MainActor () throws -> Void) async throws -> UISceneAcknowledgement {
        // Capture weak lifetime bindings in one synchronous turn. The temporary
        // Registration copy dies before activation; no wrapper retains a scene.
        let captured: (sceneID: UIStableID, driver: MaktabahNativePublicInvocationDriver,
                       source: MaktabahNativePublicInvocation) = try {
            try Task.checkCancellation()
            let managerID = ObjectIdentifier(manager)
            let matches = scenes.filter { $0.value.managerID == managerID && $0.value.manager === manager }
            guard matches.count == 1, let (sceneID, entry) = matches.first,
                  entry.session.mounted, let binding = entry.publicBinding,
                  contexts[sceneID] == nil else {
                throw UIRouteError(.staleState, "public_invocation_window_unavailable")
            }
            let lease = entry.lease
            let source = MaktabahNativePublicInvocation(invocation: invocation, sceneID: sceneID,
                snapshot: { [weak self] in
                    guard let self else { throw ActionPortError.unavailable }
                    return try backend.currentBackendSnapshot()
                }, identity: { [weak self, weak manager, weak session = entry.session,
                                weak binding, weak driver = entry.driver] admitted, activated in
                    guard let self, let manager, let session, let binding, let driver,
                          let current = scenes[sceneID], current.manager === manager,
                          current.managerID == managerID, current.session === session,
                          current.lease == lease, current.publicBinding === binding,
                          current.driver === driver, session.mounted,
                          !activated || session.foreground,
                          contexts[sceneID] == admitted?.context else {
                        throw UIRouteError(.staleState, "public_invocation_window_changed")
                    }
                    if let admitted {
                        // This concrete original authority method reads only its
                        // private Entry and cannot invoke a source/UI callback.
                        let actual = try authority.navigationState(sceneID: sceneID.rawValue)
                        guard actual.active, actual.sceneID == admitted.sceneID,
                              actual.context == admitted.context, actual.lifetimeID == admitted.lifetimeID,
                              actual.authorityRevision == admitted.authorityRevision else {
                            throw UIRouteError(.staleState, "public_invocation_admission_changed")
                        }
                    }
                }, source: validateSource)
            try source.validate()
            return (sceneID, entry.driver, source)
        }()
        try captured.driver.retain(captured.source)
        defer { captured.driver.release(captured.source) }
        let managerID = ObjectIdentifier(manager)
        let mounted = try await NativeObservationDeadline.run(
            until: invocation.deadlineUptimeNanoseconds, clock: SystemActionClock()) { [self] in
                try await waitForMount(managerID: managerID)
            }
        try captured.source.didActivate(sceneID: mounted)
        return try await open(public: intent, sceneID: captured.sceneID, managerID: managerID,
            expectedSnapshot: invocation.snapshot, origin: origin,
            until: invocation.deadlineUptimeNanoseconds, requestID: invocation.requestId,
            publicInvocation: captured.source, forwardReaderRetirement: forwardReaderRetirement)
    }

    /// Stage 12 opens the exact live search result through the original
    /// section/focus resolver and canonical Core reader.open. A new original tab
    /// is reserved so an unrelated existing Reader is not repurposed.
    func performOriginalSefariaSearchResultAcceptance(locator: TextLocator, epoch: UInt64,
        manager: iOSNavigationManager) async throws -> SefariaEmbeddedAcceptanceDiagnosticRunner.ReaderEvidence {
        try Task.checkCancellation()
        let end = deadline(), managerID = ObjectIdentifier(manager)
        guard locator.backend == .sefariaEmbedded, epoch > 0,
              SefariaJSRPCBridge.shared.currentSessionEpoch == epoch else {
            throw UIRouteError(.staleState, "native_sefaria_search_source_changed")
        }
        let snapshot = try backend.currentBackendSnapshot()
        guard snapshot.backend == .sefariaEmbedded, snapshot.rpcEpoch == epoch else {
            throw UIRouteError(.staleState, "native_sefaria_search_source_changed")
        }
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID,
              entry.manager === manager, entry.session.mounted, entry.session.foreground else {
            throw UIRouteError(.unavailable, "native_sefaria_search_window_unavailable")
        }
        let original = ReaderDestinationResolver.resolve(locator: locator)
        let content = ActionReaderDestination(
            sectionLocator: try ActionAppIdentityBridge.actionRef(original.sectionLocator),
            focusLocator: try original.focusLocator.map(ActionAppIdentityBridge.actionRef),
            presentationMode: .newTab)
        let requestID = UUID()
        let result = try await open(public: .init(destination: UIDestinationID(rawValue: "native.reader")!,
            backend: .sefariaEmbedded, content: content, presentation: .newTab),
            sceneID: sceneID, managerID: managerID, expectedSnapshot: snapshot,
            origin: .inApp, until: end, requestID: requestID)
        try Task.checkCancellation()
        guard SystemActionClock().now() <= end,
              case .acknowledged(let receipt) = result, receipt.requestId == requestID,
              receipt.sceneID == sceneID, receipt.backendSnapshot == snapshot,
              receipt.route.destination.rawValue == "native.reader", receipt.route.content == content,
              receipt.appliedSceneRevision > receipt.basedOnSceneRevision,
              let coreReceipt = receipt.coreReceipt, coreReceipt.requestId == requestID,
              coreReceipt.sceneID == sceneID.rawValue, coreReceipt.snapshot == snapshot,
              coreReceipt.destination == content,
              let current = scenes[sceneID], current.session === entry.session,
              current.manager === manager, current.managerID == managerID,
              current.session.mounted, current.session.foreground,
              try backend.currentBackendSnapshot() == snapshot,
              SefariaJSRPCBridge.shared.currentSessionEpoch == epoch,
              let reader = MaktabahNativeInspectorBinding.currentReader(in: manager),
              reader.currentDestination == original.destination,
              let section = reader.backendSection, section.locator == original.sectionLocator,
              !section.segments.isEmpty,
              let rendered = reader.backendRenderModel,
              let visible = reader.isNativeReaderTextVisible else {
            throw UIRouteError(.failed, "native_sefaria_search_reader_not_acknowledged")
        }
        // Bind the completed request to the SAME actual original tab/surface,
        // including its independent witness. Equal content in another tab is
        // not a receipt for this navigation.
        try current.session.validateCompletedJourneySurface(receipt)
        // This is a fresh read of the existing TextKit viewport, not a second
        // renderer, test probe, inferred model-only success or delayed UI effect.
        let range: NSRange?
        if let focus = original.focusLocator {
            guard let segment = rendered.renderedSegment(for: focus) else {
                throw UIRouteError(.failed, "native_sefaria_search_focus_not_rendered")
            }
            range = segment.visualRange
        } else { range = nil }
        guard visible(sceneID.rawValue, range) else {
            throw UIRouteError(.failed, "native_sefaria_search_reader_not_visible")
        }
        return .init(nativeRequestID: receipt.requestId, nativeSceneID: receipt.sceneID.rawValue,
            backendID: receipt.backendSnapshot.backend.rawValue, sessionEpoch: epoch,
            backendGeneration: receipt.backendSnapshot.generation,
            basedOnSceneRevision: receipt.basedOnSceneRevision,
            appliedSceneRevision: receipt.appliedSceneRevision,
            requestedLocator: locator, sectionLocator: section.locator,
            focusLocator: reader.currentDestination?.focusLocator,
            displayRef: section.displayRef, segmentCount: section.segments.count)
    }

    /// Stage 13 uses the SAME finite public/Core route as a user navigation.
    /// Evidence comes only from its canonical receipt and actual original RN
    /// host. A pre-existing surface is not borrowed or dismissed by diagnostics.
    func performOriginalSefariaSurfaceAcceptance(manager: iOSNavigationManager) async throws -> SefariaEmbeddedSurfaceAcceptanceEvidence {
        let end = deadline(), managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID,
              let original = entry.session.sefariaSurfaceBinding,
              original.presentation == nil, !original.presentationFacets.mounted,
              entry.session.isPresentationReady(for: MaktabahNativeSefariaSurfaceBinding.destination) else {
            throw UIRouteError(.unavailable, "native_sefaria_diagnostic_requires_unpresented_source")
        }
        let requestID = UUID()
        defer { original.dismissNewSurface(requestID: requestID) }
        let result = try await open(public: .init(destination: MaktabahNativeSefariaSurfaceBinding.destination,
            backend: .sefariaEmbedded, presentation: .sheet), sceneID: sceneID, managerID: managerID,
            expectedSnapshot: nil, origin: .appIntent, until: end, requestID: requestID)
        guard case .acknowledged(let receipt) = result, receipt.requestId == requestID,
              scenes[sceneID]?.session === entry.session,
              entry.session.sefariaSurfaceBinding === original else {
            throw UIRouteError(.failed, "native_sefaria_surface_not_acknowledged")
        }
        let evidence = try entry.session.originalSefariaSurfaceAcceptanceEvidence(for: receipt)
        try Task.checkCancellation()
        guard SystemActionClock().now() <= end else {
            throw UIRouteError(.unavailable, "deadline_exceeded")
        }
        return evidence
    }

    private func open(public intent: PublicNavigationSpecV2, sceneID: UIStableID, managerID: ObjectIdentifier,
                      expectedSnapshot: ActionBackendSnapshot?, origin: ActionOrigin,
                      until end: UInt64, requestID: UUID = UUID(),
                      historySource: MaktabahNativeHistoryReaderSource? = nil,
                      publicInvocation: MaktabahNativePublicInvocation? = nil,
                      forwardReaderRetirement: Bool = false,
                      didObserveReader: (@MainActor (ActionResult?, UISceneReceipt?) -> Void)? = nil) async throws -> UISceneAcknowledgement {
        try publicInvocation?.validate()
        guard let entry = scenes[sceneID], entry.managerID == managerID,
              entry.session.foreground, let binding = entry.publicBinding else { return .requiresForeground }
        let snapshot = try backend.currentBackendSnapshot()
        guard expectedSnapshot == nil || expectedSnapshot == snapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        if let requested = intent.backend, requested != snapshot.backend { return .requiresBackendSwitch(requested) }
        guard contexts[sceneID] == nil else { throw UIRouteError(.unavailable, "native_scene_busy") }
        let invocation = ActionPortInvocation(requestId: requestID, snapshot: snapshot, deadlineUptimeNanoseconds: end)
        if let publicInvocation {
            guard publicInvocation.invocation == invocation, publicInvocation.sceneID == sceneID else {
                throw UIRouteError(.staleState, "public_invocation_command_changed")
            }
        }
        if let historySource {
            try historySource.validate()
            guard historySource.request.invocation.requestId == requestID,
                  historySource.request.invocation.snapshot == snapshot,
                  historySource.request.invocation.deadlineUptimeNanoseconds == end,
                  historySource.request.window.sceneID == sceneID,
                  intent.destination.rawValue == "native.reader" else {
                throw UIRouteError(.staleState, "history_reader_invocation_changed")
            }
        }
        // Retain the exact ORIGINAL parent first; a component must inherit
        // that same proof. Neither operation grants authority or changes UI.
        let tocQuery = intent.destination == MaktabahNativeTOCQueryFocusBinding.destination
            && intent.component == MaktabahNativeTOCQueryFocusBinding.anchor
        if tocQuery {
            guard intent.content == nil, intent.presentation == .currentTab else {
                throw UIRouteError(.notSupported, "native_toc_query_public_shape_changed")
            }
            // Register fixed root/mode histories first. The same common-source
            // capture installs its foreign latch before retaining original Phone.
            try entry.session.prepareTOCQueryParent(invocation: invocation)
        } else {
            try entry.session.retainParentSource(destination: intent.destination, requestID: requestID)
        }
        defer {
            entry.session.releaseParentSource(destination: intent.destination, requestID: requestID)
            if tocQuery { entry.session.releaseTOCQueryCapture(requestID: requestID) }
        }
        // Retain exact original component source BEFORE the first await. This
        // reads identity only; canonical Core still authorizes all navigation.
        let retainedComponent: MaktabahNativeComponentOwner?
        if let anchor = intent.component,
           intent.destination.rawValue != "native.search" || anchor == MaktabahNativeSearchEntryBinding.anchor {
            retainedComponent = try entry.session.retainComponentSource(destination: intent.destination,
                anchor: anchor, requestID: requestID)
        } else { retainedComponent = nil }
        defer { if let retainedComponent { entry.session.releaseComponentSource(retainedComponent, requestID: requestID) } }
        // Reserve actual native ownership before issuing/admitting authority;
        // R advances its epoch and invalidates any older mapping context.
        let retainedReader = try intent.content.map { content in
            try entry.session.retainReader(content, requestID: invocation.requestId,
                historySource: historySource) { [weak self, weak session = entry.session] in
                guard let self, let session else { return }
                try? invalidateContext(session)
            }
        }
        defer { if let retainedReader { entry.session.releaseReader(retainedReader) } }
        let context = context(sceneID: sceneID, origin: origin, snapshot: snapshot)
        try issue(context, sceneID: sceneID)
        defer { finish(context, sceneID: sceneID) }
        let admitted = try authority.admit(context: context, sceneID: sceneID)
        defer { authority.release(admitted) }
        try publicInvocation?.bindAdmission(admitted)
        if tocQuery {
            let originalLease = entry.lease
            let sameAdmission: @MainActor () throws -> Void = { [weak self, weak session = entry.session, weak manager = entry.manager] in
                try Task.checkCancellation()
                guard let self, let session, let manager,
                      SystemActionClock().now() < invocation.deadlineUptimeNanoseconds,
                      let current = scenes[sceneID], current.session === session,
                      current.manager === manager, current.managerID == managerID,
                      current.lease == originalLease, current.publicBinding === binding,
                      session.mounted, session.foreground, contexts[sceneID] == context else {
                    throw UIRouteError(.staleState, "native_toc_query_admitted_scene_changed")
                }
                // This original concrete method only reads its private Entry;
                // it invokes no backend, UI, user callback or renewed grant.
                let actual = try authority.navigationState(sceneID: sceneID.rawValue)
                guard actual.active, actual.sceneID == admitted.sceneID,
                      actual.context == admitted.context, actual.lifetimeID == admitted.lifetimeID,
                      actual.authorityRevision == admitted.authorityRevision else {
                    throw UIRouteError(.staleState, "native_toc_query_original_admission_changed")
                }
            }
            try entry.session.bindTOCQueryAdmission(requestID: requestID, validate: { [weak self] in
                try sameAdmission()
                guard let self, try backend.currentBackendSnapshot() == invocation.snapshot else {
                    throw UIRouteError(.staleState, "native_toc_query_backend_changed")
                }
                try sameAdmission()
            }, validateIdentity: sameAdmission)
        }
        let scene = try await directory.currentScene(sceneID: sceneID, context: context, invocation: invocation)
        try publicInvocation?.validate()
        let plan = try await registry.bindPublicV2(intent, scene: scene, context: context, invocation: invocation, core: core, host: binding)
        try publicInvocation?.validate()
        let result: UISceneAcknowledgement
        switch plan {
        case .surface(let prepared):
            guard historySource == nil else {
                throw UIRouteError(.failed, "history_reader_plan_not_reader")
            }
            result = await orchestrator.commitPrepared(prepared, admitted: admitted)
        case .reader(let route):
            guard retainedReader != nil, readerInvocations.count < 16, readerInvocations[invocation.requestId] == nil else {
                throw UIRouteError(.unavailable, "native_reader_admission_unavailable")
            }
            let pending = ReaderInvocation(route: route, context: context, sceneID: sceneID)
            readerInvocations[invocation.requestId] = pending
            var observedCoreResult: ActionResult?
            defer {
                // The actual Core return and native receipt survive a later
                // refusal or thrown cancellation. This callback grants nothing.
                didObserveReader?(observedCoreResult, pending.receipt)
                readerInvocations.removeValue(forKey: invocation.requestId)
            }
            let coreResult = try await orchestrator.executeReaderPlan(route, originalInvocation: invocation, admitted: admitted)
            observedCoreResult = coreResult
            guard coreResult.status == .completed, let receipt = pending.receipt else {
                // The sink reports unavailable to Core even when the original
                // reader was retired. Only the initiating menu needs that
                // negative acknowledgement. Never infer or issue a receipt.
                if forwardReaderRetirement, publicInvocation != nil, origin == .inApp,
                   coreResult.requestId == requestID, coreResult.status == .unavailable,
                   pending.observedReceipt == nil, let retirement = pending.retirement,
                   SystemActionClock().now() < end {
                    return retirement
                }
                throw UIRouteError(.failed, "canonical_reader_not_completed")
            }
            result = .acknowledged(receipt)
        }
        record(result)
        return result
    }
}

// MARK: - Semantic journeys

extension MaktabahNativeRoutingComposition {
    /// An explicit trusted caller must supply its live read authority. This API
    /// does not grant corpus access, expose a Hanlin tool, or send a message.
    func countThenOpenSearchResults(query: ActionOccurrenceQuery, manager: iOSNavigationManager,
                                    readAuthority: @escaping @MainActor () throws -> ActionExecutionContext) async throws -> ActionSemanticJourneyResult {
        let journey = try await semanticJourneys(manager: manager, readAuthority: readAuthority)
        return await journey.countThenOpenResults(query)
    }

    func openCommentaryThenPrepareDraft(baseLocator: ActionTextRef, workRef: ActionWorkRef? = nil,
                                        commentaryQuery: String? = nil, proposedText: String? = nil,
                                        manager: iOSNavigationManager) async throws -> ActionSemanticJourneyResult {
        let journey = try await semanticJourneys(manager: manager)
        return await journey.commentaryThenPrepareDraft(baseLocator: baseLocator, workRef: workRef,
            commentaryQuery: commentaryQuery, proposedText: proposedText)
    }

    func resolveCommentaryThenPrepareDraft(backend: ActionBackendID, baseWorkQuery: String, section: String,
                                           commentaryQuery: String, proposedText: String? = nil,
                                           manager: iOSNavigationManager) async throws -> ActionSemanticJourneyResult {
        let journey = try await semanticJourneys(manager: manager)
        return await journey.resolveCommentaryThenPrepareDraft(backend: backend, baseWorkQuery: baseWorkQuery,
            section: section, commentaryQuery: commentaryQuery, proposedText: proposedText)
    }

    private func semanticJourneys(manager: iOSNavigationManager,
                                  readAuthority: (@MainActor () throws -> ActionExecutionContext)? = nil) async throws -> ActionSemanticJourneys {
        let end = deadline(), managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID, contexts[sceneID] == nil else {
            throw UIRouteError(.unavailable, "native_scene_busy")
        }
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        let owner = SemanticJourneyOwner(sceneID: sceneID, managerID: managerID,
            context: context(sceneID: sceneID, origin: .inApp, snapshot: observed.backend), observation: observed)
        return semanticJourneys(owner: owner, manager: manager, readAuthority: readAuthority)
    }

    private func semanticJourneys(owner: SemanticJourneyOwner, manager: iOSNavigationManager,
                                  readAuthority: (@MainActor () throws -> ActionExecutionContext)? = nil) -> ActionSemanticJourneys {
        let navigation: ActionSemanticJourneys.Authority = { [self] in
            try validateSemanticJourney(owner)
            return .init(context: owner.context, snapshot: owner.observation.backend)
        }
        let read: ActionSemanticJourneys.Authority?
        if let readAuthority {
            read = { [self] in
                try validateSemanticJourney(owner)
                let context = try readAuthority()
                guard context.foregroundSceneID == owner.sceneID.rawValue else { throw ActionPortError.staleState }
                return .init(context: context, snapshot: owner.observation.backend)
            }
        } else { read = nil }
        return .init(core: core, navigationAuthority: navigation, readAuthority: read) { [self, manager] request, authority in
            try validateSemanticJourney(owner)
            guard authority.context == owner.context, authority.snapshot == owner.observation.backend else {
                throw ActionPortError.staleState
            }
            let continuing = SemanticJourneyInvocation(owner: owner, request: request)
            do {
                switch request.action {
                case "search.openResults":
                    let query = try ActionSearchResultsQuery.arguments(request.arguments, backend: authority.snapshot.backend)
                    return try await openSearchResults(query: query, manager: manager, continuing: continuing)
                case "reader.openCommentary":
                    guard let base = try request.arguments["baseLocator"]?.decoded(as: ActionTextRef.self) else { throw ActionPortError.invalidResponse }
                    return try await openCommentary(baseLocator: base,
                        workRef: request.arguments["workRef"]?.decoded(as: ActionWorkRef.self),
                        commentaryQuery: request.arguments["commentaryQuery"]?.string,
                        manager: manager, continuing: continuing)
                case "notes.prepareDraft":
                    guard let locator = try request.arguments["locator"]?.decoded(as: ActionTextRef.self) else { throw ActionPortError.invalidResponse }
                    return try await prepareNoteDraft(locator: locator, selectedText: nil,
                        proposedText: request.arguments["proposedText"]?.string,
                        manager: manager, continuing: continuing)
                default: throw ActionPortError.notSupported
                }
            } catch let error as UIRouteError {
                throw ActionNativeUIFailure(status: error.status,
                    failure: .init(code: error.code, message: ""))
            }
        }
    }

    private func validateSemanticJourney(_ owner: SemanticJourneyOwner) throws {
        try Task.checkCancellation()
        guard let entry = scenes[owner.sceneID], entry.managerID == owner.managerID,
              contexts[owner.sceneID] == nil else { throw ActionPortError.staleState }
        let current: HanlinSourceObservation
        do { current = try hanlinSource(sceneID: owner.sceneID, entry: entry) }
        catch {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=live-authority sourceAvailable=false")
            #endif
            throw ActionPortError.staleState
        }
        let expected = owner.observation
        guard current == expected else {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=live-authority"
                + " sameBackend=\(current.backend == expected.backend)"
                + " sameMappingSource=\(current.source == expected.source)"
                + " sameEpoch=\(current.epoch == expected.epoch)"
                + " sameProjection=\(current.projection == expected.projection)"
                + " sameReaderContent=\(current.readerContent == expected.readerContent)"
                + " sameReadSource=\(current.currentWorkReadSource == expected.currentWorkReadSource)"
                + " sameRange=\(current.selectedRange == expected.selectedRange)"
                + " sameLocale=\(current.locale == expected.locale)")
            #endif
            throw ActionPortError.staleState
        }
    }

    private func semanticJourneyInvocation(_ continuing: SemanticJourneyInvocation?, fallback: ActionRequest,
                                           context: ActionExecutionContext, sceneID: UIStableID,
                                           observed: HanlinSourceObservation) throws -> (ActionRequest, ActionExecutionContext) {
        guard let continuing else { return (fallback, context) }
        try validateSemanticJourney(continuing.owner)
        let request = continuing.request, encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let sameArguments = try encoder.encode(request.arguments) == encoder.encode(fallback.arguments)
        guard continuing.owner.sceneID == sceneID, continuing.owner.observation == observed,
              request.action == fallback.action, request.expectedBackend == fallback.expectedBackend,
              request.expectedGeneration == fallback.expectedGeneration,
              request.requestedPresentation == fallback.requestedPresentation, sameArguments else {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=continued-request"
                + " sameScene=\(continuing.owner.sceneID == sceneID)"
                + " sameObservation=\(continuing.owner.observation == observed)"
                + " sameAction=\(request.action == fallback.action)"
                + " sameBackend=\(request.expectedBackend == fallback.expectedBackend)"
                + " sameGeneration=\(request.expectedGeneration == fallback.expectedGeneration)"
                + " samePresentation=\(request.requestedPresentation == fallback.requestedPresentation)"
                + " sameArguments=\(sameArguments)")
            #endif
            throw ActionPortError.staleState
        }
        return (request, continuing.owner.context)
    }

    private func advanceSemanticJourney(_ owner: SemanticJourneyOwner, receipt: UISceneReceipt,
                                        finishing pending: CommentaryInvocation) throws {
        guard let entry = scenes[owner.sceneID], entry.managerID == owner.managerID,
              contexts[owner.sceneID] == owner.context, pending.sceneID == owner.sceneID,
              pending.context == owner.context, let release = pending.cleanup,
              receipt.sceneID == owner.sceneID, receipt.backendSnapshot == owner.observation.backend,
              let reader = receipt.coreReceipt, reader.destination.presentationMode == .newTab else {
            throw ActionPortError.staleState
        }
        let current = try directory.synchronousScene(sceneID: owner.sceneID, context: owner.context,
            backend: backend.currentBackendSnapshot())
        guard current.revision >= receipt.appliedSceneRevision,
              current.backendSnapshot == receipt.backendSnapshot else {
            throw ActionPortError.staleState
        }
        // The native observer retires the request-specific route after commit.
        // Verify the correlated receipt against the destination's live UIKit surface.
        do { try entry.session.validateCompletedJourneySurface(receipt) }
        catch {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=reader-receipt liveCompletedSurface=false")
            #endif
            throw error
        }
        let observed = try hanlinSource(sceneID: owner.sceneID, entry: entry)
        guard observed.backend == owner.observation.backend,
              observed.readerContent?.sectionLocator == reader.destination.sectionLocator,
              observed.readerContent?.focusLocator == reader.destination.focusLocator else {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=reader-source"
                + " sameBackend=\(observed.backend == owner.observation.backend)"
                + " sameSection=\(observed.readerContent?.sectionLocator == reader.destination.sectionLocator)"
                + " sameFocus=\(observed.readerContent?.focusLocator == reader.destination.focusLocator)")
            #endif
            throw ActionPortError.staleState
        }
        // The source owner publishes release synchronously, while the request
        // tears down its binding. Keep the exact source alive across that
        // boundary. The next admission observes the fresh scene again.
        guard let workspaceSource = entry.session.workspaceProjectionSource,
              let mapping = try workspaceSource.read()?.mappingOwnershipObservation(),
              ObjectIdentifier(mapping.source) == observed.source, mapping.epoch == observed.epoch else {
            throw ActionPortError.staleState
        }
        let (revision, overflow) = observed.epoch.revision.addingReportingOverflow(1)
        guard !overflow else { throw ActionPortError.staleState }
        let expectedEpoch = StudyWorkspaceMappingEpoch(sourceID: observed.epoch.sourceID, revision: revision)
        pending.cleanup = nil
        release()
        let publication = mapping.source.event
        guard publication.phase == .available, publication.epoch == expectedEpoch,
              publication.reasons == [.readerReservation] else {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=owned-reader-release"
                + " available=\(publication.phase == .available)"
                + " expectedEpoch=\(publication.epoch == expectedEpoch)"
                + " ownRelease=\(publication.reasons == [.readerReservation])")
            #endif
            throw ActionPortError.staleState
        }
        owner.observation = .init(backend: observed.backend, source: observed.source, epoch: expectedEpoch,
            projection: observed.projection, readerContent: observed.readerContent,
            currentWorkReadSource: observed.currentWorkReadSource, selectedRange: observed.selectedRange,
            locale: observed.locale)
    }

    /// A count remains withheld until its read authority is checked again after
    /// the results UI await. Only our exact observed search transition may move
    /// the scene witness; this never renews the caller's separate read grant.
    private func advanceSemanticSearchJourney(_ owner: SemanticJourneyOwner, receipt: UISceneReceipt) throws {
        guard let entry = scenes[owner.sceneID], entry.managerID == owner.managerID,
              contexts[owner.sceneID] == owner.context,
              receipt.sceneID == owner.sceneID, receipt.backendSnapshot == owner.observation.backend,
              receipt.coreReceipt == nil, receipt.route.destination.rawValue == "native.search.results" else {
            throw ActionPortError.staleState
        }
        let current = try directory.synchronousScene(sceneID: owner.sceneID, context: owner.context,
            backend: backend.currentBackendSnapshot())
        guard current.revision >= receipt.appliedSceneRevision,
              current.backendSnapshot == receipt.backendSnapshot else {
            throw ActionPortError.staleState
        }
        // The native observer retires the request-specific route after commit.
        // Verify the correlated receipt against the destination's live UIKit surface.
        do { try entry.session.validateCompletedJourneySurface(receipt) }
        catch {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=search-receipt liveCompletedSurface=false")
            #endif
            throw error
        }
        let observed = try hanlinSource(sceneID: owner.sceneID, entry: entry)
        let prior = owner.observation
        // The original Viewer -> Search mode switch does not change the mapping
        // projection or its epoch. Never adopt another profile/group/tab/reader
        // merely because the mapping-source object survived the UI await.
        // Off Viewer, its visible reader metadata can become unobservable (nil);
        // any metadata still observed must retain the original value. The
        // caller's separate live read authority is checked again before publish.
        guard observed.backend == prior.backend, observed.source == prior.source,
              observed.epoch == prior.epoch, observed.projection == prior.projection,
              observed.locale == prior.locale,
              observed.readerContent == nil || observed.readerContent == prior.readerContent,
              observed.currentWorkReadSource == nil || observed.currentWorkReadSource == prior.currentWorkReadSource,
              observed.selectedRange == nil || observed.selectedRange == prior.selectedRange else {
            #if DEBUG
            OtzariaFileLogger.shared.log("[SemanticJourneyWitness] stage=search-source"
                + " sameBackend=\(observed.backend == prior.backend)"
                + " sameMappingSource=\(observed.source == prior.source)"
                + " sameEpoch=\(observed.epoch == prior.epoch)"
                + " sameProjection=\(observed.projection == prior.projection)"
                + " sameLocale=\(observed.locale == prior.locale)"
                + " compatibleReader=\(observed.readerContent == nil || observed.readerContent == prior.readerContent)"
                + " compatibleReadSource=\(observed.currentWorkReadSource == nil || observed.currentWorkReadSource == prior.currentWorkReadSource)"
                + " compatibleRange=\(observed.selectedRange == nil || observed.selectedRange == prior.selectedRange)")
            #endif
            throw ActionPortError.staleState
        }
        owner.observation = observed
    }
}

// MARK: - Search results and continuation

extension MaktabahNativeRoutingComposition {
    /// Explicit local submission into the original global results UI. Paging
    /// and result ownership remain with that existing session and its engines.
    func openSearchResults(query: ActionSearchResultsQuery, manager: iOSNavigationManager) async throws -> ActionResult {
        try await openSearchResults(query: query, manager: manager, continuing: nil)
    }

    private func openSearchResults(query: ActionSearchResultsQuery, manager: iOSNavigationManager,
                                   continuing: SemanticJourneyInvocation?) async throws -> ActionResult {
        try await performSearchResults(query: query, manager: manager, continuing: continuing).result
    }

    /// Continue one already visible ORIGINAL search under one fixed deadline.
    /// The selector sees metadata only; it cannot supply a query or an offset.
    /// Retain the actual scene/window/list before the first await, then consume
    /// Core authority and the original source token for the same operation.
    func continueOriginalSearch(manager: iOSNavigationManager,
        choose: @MainActor (ActionSearchContinuationObservation) throws -> ActionSearchContinuationOperation
    ) async throws -> ActionSearchContinuationOutcome {
        try Task.checkCancellation()
        let end = deadline(), requestID = UUID(), managerID = ObjectIdentifier(manager)
        let matches = scenes.filter { $0.value.managerID == managerID }
        guard matches.count == 1, let (sceneID, entry) = matches.first,
              entry.manager === manager, entry.session.mounted, entry.session.foreground,
              contexts[sceneID] == nil else {
            throw UIRouteError(.unavailable, "native_search_continuation_scene_unavailable")
        }
        let snapshot = try backend.currentBackendSnapshot()
        let owner = try entry.session.retainSearchContinuation(requestID: requestID,
            currentSnapshot: { [self] in try backend.currentBackendSnapshot() })
        defer { entry.session.releaseSearchContinuation(owner) }
        let invocation = ActionPortInvocation(requestId: requestID, snapshot: snapshot,
                                             deadlineUptimeNanoseconds: end)
        return try await performOriginalSearchContinuation(manager: manager, entry: entry, sceneID: sceneID,
            owner: owner, invocation: invocation, origin: .inApp, selection: nil, choose: choose).outcome
    }

    /// Shared original Core/source executor. The caller has already retained
    /// the exact owner before this await. Public metadata only adds liveness
    /// checks and the finite chooser; the original grant and operation remain.
    private func performOriginalSearchContinuation(manager: iOSNavigationManager,
        entry: Registration, sceneID: UIStableID, owner: MaktabahNativeSearchContinuationOwner,
        invocation: ActionPortInvocation, origin: ActionOrigin,
        selection: MaktabahNativeSearchContinuationCatalog.Selection?,
        choose: @MainActor (ActionSearchContinuationObservation) throws -> ActionSearchContinuationOperation
    ) async throws -> NativeSearchContinuationIntentService.Execution {
        let end = invocation.deadlineUptimeNanoseconds, requestID = invocation.requestId
        let snapshot = invocation.snapshot, managerID = ObjectIdentifier(manager)
        try selection?.validateBefore()
        try entry.session.validateSearchContinuationOwner(owner)
        guard SystemActionClock().now() < end, contexts[sceneID] == nil,
              let live = scenes[sceneID], live.manager === manager, live.session === entry.session,
              live.lease == entry.lease, live.managerID == managerID,
              live.session.mounted, live.session.foreground,
              try backend.currentBackendSnapshot() == snapshot else { throw ActionPortError.staleState }
        let context = context(sceneID: sceneID, origin: origin, snapshot: snapshot)
        try issue(context, sceneID: sceneID)
        defer { finish(context, sceneID: sceneID) }
        let admitted = try authority.admit(context: context, sceneID: sceneID)
        defer { authority.release(admitted) }
        // This is the same original authority captured BEFORE observation. It
        // only proves freshness; it is never consumed as an operation grant.
        let observationAuthority = try core.prepareNavigationSynchronously(sceneID: sceneID.rawValue,
            invocation: invocation, context: context)
        let check: NativeSearchContinuationService.Check = { [weak self, weak manager, weak owner] in
            try Task.checkCancellation()
            try selection?.validate()
            guard let self, let manager, let owner,
                  SystemActionClock().now() < end,
                  let current = self.scenes[sceneID], current.session === entry.session, current.lease == entry.lease,
                  current.manager === manager, current.managerID == managerID,
                  current.session.mounted, current.session.foreground,
                  self.contexts[sceneID] == context,
                  owner.requestID == requestID, owner.sceneID == sceneID,
                  try self.backend.currentBackendSnapshot() == snapshot else {
                throw UIRouteError(.staleState, "native_search_continuation_lifetime_changed")
            }
            try current.session.validateSearchContinuationOwner(owner)
            try observationAuthority.validateFreshness()
            try current.session.validateSearchContinuationOwner(owner)
            try selection?.validate()
        }
        var retainedCommand: ActionSearchContinuationCommand?
        var grant: ActionSearchContinuationAuthority?
        defer { grant?.retire() }
        func refuse(_ command: ActionSearchContinuationCommand, _ error: any Error) -> ActionSearchContinuationOutcome {
            let reason: ActionSearchContinuationRefusal = error is CancellationError ? .cancelled
                : (SystemActionClock().now() >= end ? .deadlineExceeded : .staleSource)
            return .refused(.init(requestID: command.invocation.requestId, reason: reason, effects: [],
                                  source: command.source, operation: command.operation))
        }
        let service = NativeSearchContinuationService(observe: { scene, value in
            guard Data(scene.utf8) == Data(sceneID.rawValue.utf8), value == invocation else {
                throw ActionPortError.staleState
            }
            return try owner.binding.observe(invocation: value, retainAuthority: { check })
        }, apply: { command, serviceAuthority in
            guard retainedCommand == command, let grant else {
                return refuse(command, ActionPortError.staleState)
            }
            do {
                try check()
                try grant.authorizeOriginalOperation(command)
                try serviceAuthority()
                try grant.validateExecution(for: command)
            } catch { return refuse(command, error) }
            // The original binding consumes its own source token and uses this
            // SAME live callback before each mutation and after every await.
            return await owner.binding.perform(command, validateAuthority: {
                try serviceAuthority()
                try grant.validateExecution(for: command)
                try check()
            })
        }, validate: { command, receipt in
            guard retainedCommand == command, let grant else { throw ActionPortError.staleState }
            try grant.validateCompletion(for: command)
            try owner.binding.validateCompletion(command, receipt: receipt)
            try check()
        }, authority: { scene, value in
            guard Data(scene.utf8) == Data(sceneID.rawValue.utf8), value == invocation else {
                throw ActionPortError.staleState
            }
            try check()
            if let command = retainedCommand, let grant { try grant.validateFreshness(for: command) }
        })
        let observation = try service.observe(in: sceneID.rawValue, invocation: invocation)
        let operation = try choose(observation)
        try check()
        let command = ActionSearchContinuationCommand(source: observation.source,
            operation: operation, invocation: invocation)
        retainedCommand = command
        grant = try core.prepareSearchContinuationSynchronously(command, context: context)
        try check()
        // Service joins the exact response BEFORE late validation, preserving
        // actual partial effects and raw unqualified responses. No outer timeout
        // or post-effect throwing check may discard that evidence here.
        let outcome = await service.continueSearch(command)
        return .init(command: command, outcome: outcome)
    }

    private func publicSearchContinuationTargets(_ query: NativeSearchContinuationIntentService.Query)
        throws -> [NativeSearchContinuationIntentService.Target] {
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == query.snapshot else { throw ActionPortError.staleState }
        var values: [NativeSearchContinuationIntentService.Target] = []
        for (sceneID, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue })
            where entry.session.mounted && contexts[sceneID] == nil {
            let current = try entry.session.publicSearchContinuationTargets(query,
                windowTitle: entry.session.windowLabel(number: entry.windowNumber),
                currentSnapshot: { [self] in try backend.currentBackendSnapshot() })
            guard current.allSatisfy({ $0.source.sceneID == sceneID.rawValue && $0.source.snapshot == query.snapshot }) else {
                throw ActionPortError.invalidResponse
            }
            values.append(contentsOf: current.prefix(query.maximumResults - values.count))
            if values.count == query.maximumResults { break }
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == query.snapshot else { throw ActionPortError.staleState }
        return values
    }

    /// Retain the genuine original metadata/source BEFORE foreground waiting.
    /// No public scene/source/operation token can replace this retained owner.
    private func openPublicSearchContinuation(_ request: NativeSearchContinuationIntentService.OpenRequest)
        async throws -> NativeSearchContinuationIntentService.Execution {
        try Task.checkCancellation()
        guard let sceneID = UIStableID(rawValue: request.target.source.sceneID),
              let entry = scenes[sceneID], let manager = entry.manager,
              entry.managerID == ObjectIdentifier(manager), entry.session.mounted, contexts[sceneID] == nil,
              try backend.currentBackendSnapshot() == request.invocation.snapshot else { throw ActionPortError.staleState }
        let selection = try entry.session.retainPublicSearchContinuation(request)
        defer { selection.finish() }
        try selection.validateBefore()
        let mountedScene = try await NativeObservationDeadline.run(
            until: request.invocation.deadlineUptimeNanoseconds, clock: SystemActionClock()) { [self] in
                try await waitForMount(managerID: entry.managerID)
            }
        guard mountedScene == sceneID, let current = scenes[sceneID], current.session === entry.session,
              current.lease == entry.lease, current.manager === manager, current.managerID == entry.managerID,
              current.session.mounted, current.session.foreground, contexts[sceneID] == nil,
              try backend.currentBackendSnapshot() == request.invocation.snapshot else { throw ActionPortError.staleState }
        try selection.validateBefore()
        let owner = try entry.session.retainSearchContinuation(requestID: request.invocation.requestId,
            currentSnapshot: { [self] in try backend.currentBackendSnapshot() })
        defer { entry.session.releaseSearchContinuation(owner) }
        let origin: ActionOrigin
        switch request.origin { case .appIntent: origin = .appIntent; case .deepLink: origin = .deepLink }
        let execution = try await performOriginalSearchContinuation(manager: manager, entry: entry, sceneID: sceneID,
            owner: owner, invocation: request.invocation, origin: origin, selection: selection,
            choose: { try selection.choose($0) })
        #if DEBUG
        recordPublicSearchContinuationEvidence(request, execution: execution)
        #endif
        return execution
    }

    /// Called by the one original URL handler AFTER canonical v2 decoding.
    /// Return the real continuation receipt, never a generic surface receipt.
    func openPublicSearchContinuation(_ intent: PublicNavigationSpecV2,
        manager: iOSNavigationManager) async throws -> ActionSearchContinuationReceipt {
        let matches = scenes.filter { $0.value.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let (sceneID, entry) = matches.first,
              entry.manager === manager, entry.session.mounted else { throw ActionPortError.staleState }
        return try await searchContinuationIntentService.open(public: intent, receivingSceneID: sceneID)
    }

    /// A single typed branch inside the original URL handoff. False means only
    /// "not this finite destination" BEFORE decoding/effects. Once recognized,
    /// malformed/stale/refused input throws and cannot fall back to a root.
    func handlePublicSearchContinuationURL(_ url: URL, manager: iOSNavigationManager) async throws -> Bool {
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath
        guard UIPublicSearchReferenceKindV2.allCases.contains(where: { path == "/v2/" + $0.destination.rawValue }) else {
            return false
        }
        #if DEBUG
        let scheme = "maktabah-debug"
        #else
        let scheme = "maktabah"
        #endif
        let intent = try NativePublicNavigationURLV2.decode(url, scheme: scheme, registry: registry)
        _ = try await openPublicSearchContinuation(intent, manager: manager)
        return true
    }

    /// System entities identify an existing original window; they do not grant
    /// authority or authorize creation/selection of some other scene.
    private func openSearchIntent(_ request: NativeSearchIntentService.OpenRequest) async throws
        -> NativeSearchIntentService.Observation {
        let identities = try intentRootEntities().filter {
            $0.id == request.window.id && $0.destination.rawValue == "native.search" && $0.component == nil
        }
        guard identities.count == 1, let selected = identities.first,
              selected.sceneID == request.window.sceneID,
              let entry = scenes[selected.sceneID], let manager = entry.manager,
              entry.session.mounted, entry.managerID == ObjectIdentifier(manager) else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        guard selected.backend == request.query.search.backend,
              request.expectedSnapshot.backend == selected.backend,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return try await performSearchResults(query: request.query, manager: manager, continuing: nil,
            intent: request, selectedRegistration: entry)
    }

    /// The in-app, semantic journey and system entries share the SAME original
    /// pending owner, scope resolver, Core grant, native submission and receipt.
    /// Foreground preflight is bounded before that single Core admission exists.
    private func performSearchResults(query: ActionSearchResultsQuery, manager: iOSNavigationManager,
                                      continuing: SemanticJourneyInvocation?,
                                      intent: NativeSearchIntentService.OpenRequest? = nil,
                                      selectedRegistration: Registration? = nil) async throws
        -> NativeSearchIntentService.Observation {
        let end = deadline(), managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID, contexts[sceneID] == nil,
              searchResultsInvocations.count < 16,
              !searchResultsInvocations.values.contains(where: { $0.sceneID == sceneID }) else {
            throw UIRouteError(.unavailable, "native_scene_busy")
        }
        if let intent {
            guard continuing == nil, let selectedRegistration,
                  entry.session === selectedRegistration.session,
                  entry.managerID == selectedRegistration.managerID,
                  sceneID == intent.window.sceneID, entry.session.mounted, entry.session.foreground,
                  entry.session.isRootAvailable(intent.window.destination),
                  try backend.currentBackendSnapshot() == intent.expectedSnapshot else {
                throw UIRouteError(.staleState, "intent_window_changed_during_activation")
            }
        }
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        let localContext = context(sceneID: sceneID, origin: intent == nil ? .inApp : .appIntent, snapshot: observed.backend)
        let localRequest = ActionRequest(requestId: intent?.requestId ?? UUID(),
            action: "search.openResults", arguments: try query.actionArguments(),
            expectedBackend: query.search.backend, expectedGeneration: observed.backend.generation,
            requestedPresentation: .foreground)
        let (request, context) = try semanticJourneyInvocation(continuing, fallback: localRequest,
            context: localContext, sceneID: sceneID, observed: observed)
        let pending = SearchResultsInvocation(sceneID: sceneID, context: context, observation: observed, query: query)
        searchResultsInvocations[request.requestId] = pending
        defer {
            let cleanup = pending.cleanup; pending.cleanup = nil; cleanup?()
            searchResultsInvocations.removeValue(forKey: request.requestId)
        }
        let result = await core.execute(request, context: context)
        if result.status == .completed {
            guard let receipt = pending.receipt else {
                if intent != nil {
                    throw NativeSearchIntentService.Failure(.init(result: result, receipt: nil),
                        status: .failed, code: "native_effect_uncertain")
                }
                throw ActionPortError.invalidResponse
            }
            if let intent {
                // Re-read actual original visibility after Core returns, while
                // its original retained binding still exists. No fresh grant.
                do {
                    try Task.checkCancellation()
                    guard let current = scenes[sceneID], current.session === entry.session,
                          current.managerID == managerID,
                          searchResultsInvocations[request.requestId] === pending,
                          contexts[sceneID] == context,
                          try backend.currentBackendSnapshot() == intent.expectedSnapshot else {
                        throw ActionPortError.staleState
                    }
                    try current.session.validateSearchResultsCompletion(requestID: request.requestId)
                } catch {
                    throw NativeSearchIntentService.Failure(.init(result: result, receipt: receipt),
                        status: .failed, code: "native_effect_uncertain")
                }
            }
            record(.acknowledged(receipt))
            if let continuing {
                do { try advanceSemanticSearchJourney(continuing.owner, receipt: receipt) }
                catch { throw Self.uncertainNativeEffect(error) }
            }
        }
        return .init(result: result, receipt: pending.receipt)
    }

    private func prepareSearchResults(_ query: ActionSearchResultsQuery, context: ActionExecutionContext,
                                      invocation: ActionPortInvocation) async throws {
        guard let pending = searchResultsInvocations[invocation.requestId], pending.query == query,
              pending.context == context, pending.cleanup == nil, pending.sceneID.rawValue == context.foregroundSceneID,
              let entry = scenes[pending.sceneID], contexts[pending.sceneID] == nil,
              pending.observation.backend == invocation.snapshot,
              try hanlinSource(sceneID: pending.sceneID, entry: entry) == pending.observation else {
            throw ActionPortError.staleState
        }
        let retained = try entry.session.retainSearchResults(query, requestID: invocation.requestId)
        do {
            try issue(context, sceneID: pending.sceneID)
            let admitted = try authority.admit(context: context, sceneID: pending.sceneID)
            pending.admission = admitted; pending.binding = retained
            pending.cleanup = { [self, session = entry.session] in
                authority.release(admitted)
                finish(context, sceneID: pending.sceneID)
                session.releaseSearchResults(retained)
            }
            let scene = try await directory.currentScene(sceneID: pending.sceneID, context: context, invocation: invocation)
            let route = try entry.session.prepareSearchResults(invocation: invocation, scene: scene)
            pending.command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
            guard searchResultsInvocations[invocation.requestId] === pending, contexts[pending.sceneID] == context else {
                throw ActionPortError.staleState
            }
        } catch {
            if let cleanup = pending.cleanup { cleanup(); pending.cleanup = nil }
            else { finish(context, sceneID: pending.sceneID); entry.session.releaseSearchResults(retained) }
            throw error
        }
    }

    private func receiveSearchResults(_ search: ActionOpenSearchResultsCommand) async throws -> ActionSearchResultsAcknowledgement {
        guard let pending = searchResultsInvocations[search.invocation.requestId],
              pending.sceneID.rawValue == search.sceneID, pending.query == search.query,
              contexts[pending.sceneID] == pending.context,
              let command = pending.command, let admitted = pending.admission,
              let binding = pending.binding, binding.accepts(search.query, requestID: search.invocation.requestId) else {
            throw ActionPortError.staleState
        }
        let prepared = try command.prepareNavigation(searchResultsCommand: search)
        let result = await orchestrator.commitPrepared(prepared, admitted: admitted)
        guard case .acknowledged(let receipt) = result else {
            if case .requiresForeground = result { return .requiresForeground }
            throw Self.nativeUIFailure(result)
        }
        do {
            guard searchResultsInvocations[search.invocation.requestId] === pending, pending.cleanup != nil,
                  receipt.requestId == search.invocation.requestId, receipt.backendSnapshot == search.invocation.snapshot,
                  receipt.sceneID == pending.sceneID, receipt.route == command.route.route,
                  receipt.coreReceipt == nil else { throw ActionPortError.invalidResponse }
            try binding.validateCompleted()
            guard let revision = binding.submissionRevision else { throw ActionPortError.invalidResponse }
            pending.receipt = receipt
            return .acknowledged(.init(requestId: search.invocation.requestId, snapshot: search.invocation.snapshot,
                sceneID: search.sceneID, query: search.query, submissionRevision: revision))
        } catch { throw Self.uncertainNativeEffect(error) }
    }

    private func validateSearchResultsCompletion(_ search: ActionOpenSearchResultsCommand,
                                                  receipt: ActionSearchResultsReceipt) throws {
        guard let pending = searchResultsInvocations[search.invocation.requestId],
              pending.query == search.query, pending.sceneID.rawValue == search.sceneID,
              contexts[pending.sceneID] == pending.context, pending.receipt != nil,
              let binding = pending.binding, binding.submissionRevision == receipt.submissionRevision,
              let entry = scenes[pending.sceneID], entry.session.searchResultsBinding === binding else {
            throw ActionPortError.staleState
        }
        try entry.session.validateSearchResultsCompletion(requestID: search.invocation.requestId)
    }
}

// MARK: - Commentary and note drafts

extension MaktabahNativeRoutingComposition {
    /// Local, explicit commentary navigation. Resolution runs in the same Core;
    /// only the original scene owner may retain the resolved target. No Hanlin
    /// content scope, note write or new agent tool is granted by this entry.
    func openCommentary(baseLocator: ActionTextRef, workRef: ActionWorkRef? = nil,
                        commentaryQuery: String? = nil, manager: iOSNavigationManager) async throws -> ActionResult {
        try await openCommentary(baseLocator: baseLocator, workRef: workRef, commentaryQuery: commentaryQuery,
            manager: manager, continuing: nil)
    }

    private func openCommentary(baseLocator: ActionTextRef, workRef: ActionWorkRef?, commentaryQuery: String?,
                                manager: iOSNavigationManager, continuing: SemanticJourneyInvocation?) async throws -> ActionResult {
        let end = deadline(), managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID, contexts[sceneID] == nil,
              commentaryInvocations.count < 16,
              !commentaryInvocations.values.contains(where: { $0.sceneID == sceneID }) else { throw UIRouteError(.unavailable, "native_scene_busy") }
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        let localContext = context(sceneID: sceneID, origin: .inApp, snapshot: observed.backend)
        var arguments: ActionObject = ["baseLocator": try .encoded(baseLocator)]
        if let workRef { arguments["workRef"] = try .encoded(workRef) }
        if let commentaryQuery { arguments["commentaryQuery"] = .string(commentaryQuery) }
        let localRequest = ActionRequest(action: "reader.openCommentary", arguments: arguments,
            expectedBackend: baseLocator.backend, expectedGeneration: observed.backend.generation,
            requestedPresentation: .foreground)
        let (request, context) = try semanticJourneyInvocation(continuing, fallback: localRequest,
            context: localContext, sceneID: sceneID, observed: observed)
        let pending = CommentaryInvocation(sceneID: sceneID, context: context, observation: observed)
        commentaryInvocations[request.requestId] = pending
        defer {
            let cleanup = pending.cleanup; pending.cleanup = nil
            cleanup?()
            commentaryInvocations.removeValue(forKey: request.requestId)
        }
        let result = await core.execute(request, context: context)
        if result.status == .completed {
            guard let receipt = readerInvocations[request.requestId]?.receipt else { throw ActionPortError.invalidResponse }
            record(.acknowledged(receipt))
            if let continuing {
                do { try advanceSemanticJourney(continuing.owner, receipt: receipt, finishing: pending) }
                catch { throw Self.uncertainNativeEffect(error) }
                continuing.owner.didAcknowledge?(receipt)
            }
        }
        return result
    }

    private func prepareCommentaryReader(_ destination: ActionReaderDestination, context: ActionExecutionContext,
                                         invocation: ActionPortInvocation) async throws {
        guard let pending = commentaryInvocations[invocation.requestId], pending.context == context,
              pending.cleanup == nil, pending.sceneID.rawValue == context.foregroundSceneID,
              let entry = scenes[pending.sceneID], contexts[pending.sceneID] == nil,
              let binding = entry.publicBinding, readerInvocations[invocation.requestId] == nil,
              readerInvocations.count < 16, destination.presentationMode == .newTab,
              pending.observation.backend == invocation.snapshot,
              try hanlinSource(sceneID: pending.sceneID, entry: entry) == pending.observation else {
            throw ActionPortError.staleState
        }
        // The optional system source is consumed once inside the existing Core
        // preparation sink, immediately before original retention.
        try pending.readerToolSource?.handOff(invocation)
        // As in open(public:), reservation advances the original workspace
        // epoch BEFORE issuing/admitting the context used by the Core grant.
        let retained = try entry.session.retainReader(destination, requestID: invocation.requestId) { [weak self, weak session = entry.session] in
            guard let self, let session else { return }
            try? invalidateContext(session)
        }
        do {
            try issue(context, sceneID: pending.sceneID)
            let admitted = try authority.admit(context: context, sceneID: pending.sceneID)
            pending.cleanup = { [self, session = entry.session] in
                readerInvocations.removeValue(forKey: invocation.requestId)
                authority.release(admitted)
                finish(context, sceneID: pending.sceneID)
                session.releaseReader(retained)
            }
            let scene = try await directory.currentScene(sceneID: pending.sceneID, context: context, invocation: invocation)
            let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!,
                backend: invocation.snapshot.backend, content: destination, presentation: .newTab)
            let plan = try await registry.bindPublicV2(intent, scene: scene, context: context, invocation: invocation, core: core, host: binding)
            guard case .reader(let route) = plan else { throw ActionPortError.invalidResponse }
            guard commentaryInvocations[invocation.requestId] === pending, pending.cleanup != nil,
                  contexts[pending.sceneID] == context else { throw ActionPortError.staleState }
            try Task.checkCancellation()
            readerInvocations[invocation.requestId] = ReaderInvocation(route: route, context: context,
                sceneID: pending.sceneID, commentary: pending)
        } catch {
            if let cleanup = pending.cleanup { cleanup(); pending.cleanup = nil }
            else { finish(context, sceneID: pending.sceneID); entry.session.releaseReader(retained) }
            throw error
        }
    }

    /// Local editable proposal in the ORIGINAL note editor. It neither saves
    /// the Annotation nor exports selected text through a new agent tool.
    func prepareNoteDraft(locator: ActionTextRef, selectedText: String? = nil,
                          proposedText: String? = nil, manager: iOSNavigationManager) async throws -> ActionResult {
        try await prepareNoteDraft(locator: locator, selectedText: selectedText, proposedText: proposedText,
            manager: manager, continuing: nil)
    }

    private func prepareNoteDraft(locator: ActionTextRef, selectedText: String?, proposedText: String?,
                                  manager: iOSNavigationManager, continuing: SemanticJourneyInvocation?,
                                  hanlinPreparation: HanlinNoteDraftPreparation? = nil) async throws -> ActionResult {
        let end = hanlinPreparation?.deadline ?? deadline(), managerID = ObjectIdentifier(manager)
        let sceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        guard let entry = scenes[sceneID], entry.managerID == managerID, contexts[sceneID] == nil,
              noteDraftInvocations.count < 16,
              !noteDraftInvocations.values.contains(where: { $0.sceneID == sceneID }),
              entry.session.canPrepareNoteDraft() else { throw UIRouteError(.unavailable, "exact_note_selection_unavailable") }
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        if let captured = hanlinPreparation {
            guard continuing == nil, captured.sceneID == sceneID, captured.session === entry.session,
                  captured.observation == observed, entry.hanlin == nil,
                  entry.session.studyChatPresentationID == nil else { throw ActionPortError.staleState }
        }
        let localContext = context(sceneID: sceneID, origin: .inApp, snapshot: observed.backend)
        let draft = ActionNoteDraftRequest(locator: locator, selectedText: selectedText, proposedText: proposedText)
        var arguments: ActionObject = ["locator": try .encoded(locator)]
        if let selectedText { arguments["selectedText"] = .string(selectedText) }
        if let proposedText { arguments["proposedText"] = .string(proposedText) }
        let remainingMilliseconds: Int?
        if hanlinPreparation != nil {
            let now = SystemActionClock().now()
            guard now < end, (end - now) / 1_000_000 > 0 else { throw UIRouteError(.unavailable, "deadline_exceeded") }
            remainingMilliseconds = Int(min((end - now) / 1_000_000, 5_000))
        } else { remainingMilliseconds = nil }
        let localRequest = ActionRequest(action: "notes.prepareDraft", arguments: arguments,
            expectedBackend: locator.backend, expectedGeneration: observed.backend.generation,
            requestedPresentation: .foreground, deadlineMs: remainingMilliseconds)
        let (request, context) = try semanticJourneyInvocation(continuing, fallback: localRequest,
            context: localContext, sceneID: sceneID, observed: observed)
        let pending = NoteDraftInvocation(sceneID: sceneID, context: context, observation: observed, request: draft,
            hanlinPreparation: hanlinPreparation)
        noteDraftInvocations[request.requestId] = pending
        defer {
            let cleanup = pending.cleanup; pending.cleanup = nil
            cleanup?()
            noteDraftInvocations.removeValue(forKey: request.requestId)
        }
        let result = await core.execute(request, context: context)
        if result.status == .completed {
            guard let receipt = pending.receipt else { throw ActionPortError.invalidResponse }
            record(.acknowledged(receipt))
            continuing?.owner.didAcknowledge?(receipt)
        }
        return result
    }

    private func prepareNoteDraft(_ draft: ActionNoteDraftRequest, context: ActionExecutionContext,
                                  invocation: ActionPortInvocation) async throws {
        guard let pending = noteDraftInvocations[invocation.requestId], pending.context == context,
              pending.request == draft, pending.cleanup == nil, pending.sceneID.rawValue == context.foregroundSceneID,
              let entry = scenes[pending.sceneID], contexts[pending.sceneID] == nil,
              pending.observation.backend == invocation.snapshot,
              try hanlinSource(sceneID: pending.sceneID, entry: entry) == pending.observation else {
            throw ActionPortError.staleState
        }
        let sourceFence: (@MainActor () throws -> Void)?
        if let captured = pending.hanlinPreparation {
            guard pending.readerToolSource == nil, captured.sceneID == pending.sceneID,
                  captured.session === entry.session, captured.observation == pending.observation else {
                throw ActionPortError.staleState
            }
            sourceFence = captured.validateSelection
        } else if let source = pending.readerToolSource { sourceFence = { try source.validateSelection() } }
        else { sourceFence = nil }
        try pending.readerToolSource?.handOff(invocation)
        // The original producer must run at this synchronous sink, after Core
        // admission awaits and immediately before original retainNoteDraft.
        try pending.hanlinPreparation?.handOff()
        let retained = try entry.session.retainNoteDraft(draft, sourceFence: sourceFence)
        do {
            try issue(context, sceneID: pending.sceneID)
            let admitted = try authority.admit(context: context, sceneID: pending.sceneID)
            pending.binding = retained; pending.admitted = admitted
            pending.cleanup = { [self, session = entry.session] in
                authority.release(admitted)
                finish(context, sceneID: pending.sceneID)
                session.releaseNoteDraft(retained)
            }
            let scene = try await directory.currentScene(sceneID: pending.sceneID, context: context, invocation: invocation)
            let route = try entry.session.prepareNoteDraftRoute(invocation: invocation, scene: scene)
            let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
            guard noteDraftInvocations[invocation.requestId] === pending, pending.cleanup != nil,
                  contexts[pending.sceneID] == context else { throw ActionPortError.staleState }
            try Task.checkCancellation()
            pending.command = command
        } catch {
            if let cleanup = pending.cleanup { cleanup(); pending.cleanup = nil }
            else { finish(context, sceneID: pending.sceneID); entry.session.releaseNoteDraft(retained) }
            throw error
        }
    }

    private func receiveNoteDraft(_ note: ActionPrepareNoteDraftCommand) async throws -> ActionNoteDraftAcknowledgement {
        guard let pending = noteDraftInvocations[note.invocation.requestId], pending.request == note.draft,
              pending.sceneID.rawValue == note.sceneID, pending.observation.backend == note.invocation.snapshot,
              contexts[pending.sceneID] == pending.context, let command = pending.command,
              command.invocation == note.invocation, let admitted = pending.admitted,
              let bound = pending.binding, let entry = scenes[pending.sceneID] else { throw ActionPortError.staleState }
        let prepared = try command.prepareNavigation(noteDraftCommand: note)
        let result = await orchestrator.commitPrepared(prepared, admitted: admitted)
        // Preserve the actually observed native ACK even if the original final
        // source check below refuses. This is partial evidence, never authority.
        if case .acknowledged(let receipt) = result { pending.observedReceipt = receipt }
        guard case .acknowledged(let receipt) = result else {
            if case .requiresForeground = result { return .requiresForeground }
            throw Self.nativeUIFailure(result)
        }
        do {
            guard noteDraftInvocations[note.invocation.requestId] === pending, pending.cleanup != nil,
                  receipt.requestId == note.invocation.requestId, receipt.backendSnapshot == note.invocation.snapshot,
                  receipt.sceneID == pending.sceneID, receipt.route == command.route.route,
                  receipt.coreReceipt == nil else { throw ActionPortError.invalidResponse }
            try entry.session.validateNoteDraftCompletion(bound, route: receipt.route)
            pending.receipt = receipt
            guard let actual = bound.owner.current else { throw ActionPortError.staleState }
            return .acknowledged(.init(requestId: receipt.requestId, snapshot: receipt.backendSnapshot,
                sceneID: receipt.sceneID.rawValue, draft: bound.request, isUnsaved: actual.id == nil))
        } catch { throw Self.uncertainNativeEffect(error) }
    }

    private func validateNoteDraftCompletion(_ receipt: ActionNoteDraftReceipt, invocation: ActionPortInvocation) throws {
        guard let pending = noteDraftInvocations[invocation.requestId], pending.cleanup != nil,
              let native = pending.receipt, let bound = pending.binding,
              pending.request == receipt.draft, receipt.isUnsaved,
              receipt.requestId == invocation.requestId, receipt.snapshot == invocation.snapshot,
              native.requestId == invocation.requestId, native.backendSnapshot == invocation.snapshot,
              receipt.sceneID == pending.sceneID.rawValue, native.sceneID == pending.sceneID,
              contexts[pending.sceneID] == pending.context, let entry = scenes[pending.sceneID] else {
            throw ActionPortError.staleState
        }
        // Called synchronously on MainActor immediately AFTER Core's final
        // backend/authority read. Re-read original source/editor/UIKit here;
        // do not introduce another callback/await or invent a scene snapshot.
        try entry.session.validateNoteDraftCompletion(bound, route: native.route)
    }
}

// MARK: - Reader delivery and scene mounting

extension MaktabahNativeRoutingComposition {
    private static func uncertainNativeEffect(_ error: any Error) -> ActionNativeUIFailure {
        let status = (error as? UIRouteError)?.status ?? (error as? ActionNavigationError)?.status
            ?? (error as? ActionNativeUIFailure)?.status
            ?? ((error as? ActionPortError) == .staleState ? .staleState : (error is CancellationError ? .cancelled : .failed))
        return .init(status: status, failure: .init(code: "native_effect_uncertain", message: "", retryable: false))
    }

    private static func nativeUIFailure(_ result: UISceneAcknowledgement) -> ActionNativeUIFailure {
        let status: ActionStatus, failure: ActionFailure
        switch result {
        case .notSupported(let value): status = .notSupported; failure = value
        case .unavailable(let value): status = .unavailable; failure = value
        case .staleState(let value): status = .staleState; failure = value
        case .failed(let value): status = .failed; failure = value
        case .requiresConfirmation(let value): status = .requiresConfirmation; failure = value
        case .cancelled: status = .cancelled; failure = .init(code: "cancelled", message: "")
        default: status = .failed; failure = .init(code: "native_ui_failed", message: "")
        }
        return .init(status: status, failure: failure)
    }

    private func receiveReader(_ reader: ActionOpenReaderCommand) async throws -> ActionUIAcknowledgement {
        guard let pending = readerInvocations[reader.invocation.requestId],
              pending.sceneID.rawValue == reader.sceneID, pending.route.route.content == reader.destination,
              contexts[pending.sceneID] == pending.context else { throw ActionPortError.staleState }
        try scenes[pending.sceneID]?.driver.bindCoreReader(reader)
        let scene = try await directory.currentScene(sceneID: pending.sceneID, context: pending.context, invocation: reader.invocation)
        let command = try UISceneCommand(route: pending.route, invocation: reader.invocation, scene: scene)
        let result = await orchestrator.commit(command, readerCommand: reader, context: pending.context)
        if case .acknowledged(let receipt) = result {
            pending.observedReceipt = receipt
            pending.commentary?.observedReceipt = receipt
        }
        guard case .acknowledged(let receipt) = result, let coreReceipt = receipt.coreReceipt else {
            if case .requiresForeground = result { return .requiresForeground }
            if readerInvocations[reader.invocation.requestId] === pending,
               SystemActionClock().now() < reader.invocation.deadlineUptimeNanoseconds {
                switch result {
                case .staleState, .cancelled: pending.retirement = result
                default: break
                }
            }
            throw ActionPortError.unavailable
        }
        pending.receipt = receipt
        return .acknowledged(coreReceipt)
    }

    func open(url: URL, manager: iOSNavigationManager) async throws -> UISceneAcknowledgement? {
        #if DEBUG
        let scheme = "maktabah-debug"
        #else
        let scheme = "maktabah"
        #endif
        if URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath.hasPrefix("/v2/") == true {
            let intent = try NativePublicNavigationURLV2.decode(url, scheme: scheme, registry: registry)
            return try await open(public: intent, manager: manager, until: deadline())
        }
        guard case .route(let route) = try NativeRouteURL.decode(url, scheme: scheme, registry: registry) else { return nil }
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeSceneLifecycle] event=url pid=\(ProcessInfo.processInfo.processIdentifier)")
        #endif
        let end = deadline(), managerID = ObjectIdentifier(manager)
        let exactSceneID = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: managerID)
        }
        let matches = scenes.values.filter { $0.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let entry = matches.first, entry.session.sceneID == exactSceneID,
              entry.session.foreground else { return .requiresForeground }
        let snapshot = try backend.currentBackendSnapshot()
        if let requested = route.backend, requested != snapshot.backend { return .requiresBackendSwitch(requested) }
        if !MaktabahApp.isIpad && route.destination == MaktabahNativeTOCComponents.destination {
            guard route.content == nil, route.presentation == .currentTab else {
                throw UIRouteError(.notSupported, "public_native_variant_not_installed")
            }
            // Preserve the original v1 request/deadline while using the same
            // retained parent/Core path as v2 links and system intents.
            return try await open(public: .init(destination: route.destination, backend: route.backend,
                presentation: .currentTab), sceneID: exactSceneID, managerID: managerID,
                expectedSnapshot: snapshot, origin: .deepLink, until: end, requestID: route.requestId)
        }
        let context = context(sceneID: entry.session.sceneID, origin: .deepLink, snapshot: snapshot)
        try issue(context, sceneID: entry.session.sceneID)
        defer { finish(context, sceneID: entry.session.sceneID) }
        let invocation = ActionPortInvocation(requestId: route.requestId, snapshot: snapshot, deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: entry.session.sceneID, context: context, invocation: invocation)
        let prepared = try entry.session.prepare(route, invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(.init(route: registry.validate(prepared), invocation: invocation, scene: scene), context: context)
        record(result)
        return result
    }
    private func waitForMount(managerID: ObjectIdentifier) async throws -> UIStableID {
        try Task.checkCancellation()
        let existing = scenes.values.filter { $0.managerID == managerID }
        #if DEBUG
        OtzariaFileLogger.shared.log("[NativeSceneLifecycle] event=await-mount pid=\(ProcessInfo.processInfo.processIdentifier) matches=\(existing.count) foreground=\(existing.first?.session.foreground == true)")
        #endif
        if existing.count == 1, let value = existing.first, value.session.foreground { return value.session.sceneID }
        // A system URL can arrive after mount but before scenePhase becomes
        // active. Await only this manager's activation, within the original
        // URL deadline; never pick a different foreground window or re-admit.
        guard existing.count <= 1, mountWaiters[managerID] == nil, mountWaiters.count < 16 else { throw UIRouteError(.unavailable, "native_mount_admission_rejected") }
        let token = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()) }
                else { mountWaiters[managerID] = .init(token: token, continuation: continuation) }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in
                guard let self, self.mountWaiters[managerID]?.token == token else { return }
                self.mountWaiters.removeValue(forKey: managerID)?.continuation.resume(throwing: CancellationError())
            }
        }
    }
}

// MARK: - Intent destinations and metadata

extension MaktabahNativeRoutingComposition {
    func destinations() async throws -> [NativeIntentService.Destination] {
        var values: [NativeIntentService.Destination] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.foreground {
            let snapshot = try backend.currentBackendSnapshot(), context = context(sceneID: id, origin: .appIntent, snapshot: snapshot)
            try issue(context, sceneID: id)
            defer { finish(context, sceneID: id) }
            let admitted = try authority.admit(context: context, sceneID: id)
            defer { authority.release(admitted) }
            let invocation = ActionPortInvocation(requestId: UUID(), snapshot: snapshot, deadlineUptimeNanoseconds: deadline())
            let scene = try await directory.currentScene(sceneID: id, context: context, invocation: invocation)
            let descriptors = try await registry.discover(scene: scene, context: context, invocation: invocation, core: core, host: self)
            let windowLabel = entry.session.windowLabel(number: entry.windowNumber)
            values += descriptors.filter {
                MaktabahNativeSefariaSurfaceBinding.semanticTarget(for: $0.id)?.isPublicNavigation != false
            }.map { .init(backend: snapshot.backend, destination: $0.id, title: $0.title + " — " + windowLabel, sceneID: id) }
            if let binding = entry.publicBinding {
                let variants = try await registry.discoverPublicV2(scene: scene, context: context, invocation: invocation,
                                                                  core: core, host: binding)
                for variant in variants {
                    if variant.destination.rawValue == "native.search", variant.presentation == .currentTab,
                       variant.component?.rawValue == "native.search.query" {
                        values.append(.init(backend: snapshot.backend, destination: variant.destination,
                            title: "Search field".localized + " — " + windowLabel, sceneID: id, component: variant.component))
                    } else if let anchor = variant.component,
                              let owner = entry.session.componentOwner(for: variant.destination),
                              let descriptor = owner.descriptors.first(where: { $0.anchor == anchor }) {
                        values.append(.init(backend: snapshot.backend, destination: variant.destination,
                            title: descriptor.title + " — " + windowLabel, sceneID: id, component: anchor))
                    }
                }
            }
        }
        return values
    }
    /// Resolve the identity of an existing mounted window before the system
    /// brings it to the foreground. Use original Registry metadata and actual
    /// capability/state checks; do not issue a context, grant or native receipt.
    private func intentRootEntities() throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var values: [NativeIntentService.Destination] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            let windowLabel = entry.session.windowLabel(number: entry.windowNumber)
            for descriptor in registry.descriptors where descriptor.implementation == .implemented
                && descriptor.supportedBackends.contains(snapshot.backend)
                && descriptor.requiredCoreActions.isEmpty && !descriptor.requiresContent
                && !descriptor.mutatesUserData && !descriptor.allowsPrivateState
                && MaktabahNativeSefariaSurfaceBinding.semanticTarget(for: descriptor.id)?.isPublicNavigation != false {
                guard descriptor.id.rawValue == "native.settings" || entry.session.isRootAvailable(descriptor.id) else { continue }
                values.append(.init(backend: snapshot.backend, destination: descriptor.id,
                    title: descriptor.title + " — " + windowLabel, sceneID: id))
                if !entry.session.foreground, let owner = entry.session.componentOwner(for: descriptor.id) {
                    // Existing scene/source identity may resolve before the
                    // system foregrounds it. Execution still discovers afresh.
                    values += owner.descriptors.filter { owner.isAvailable($0.anchor) }.map {
                        .init(backend: snapshot.backend, destination: descriptor.id,
                              title: $0.title + " — " + windowLabel, sceneID: id, component: $0.anchor)
                    }
                }
            }
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return values
    }

    /// Record-specific window metadata preserves the original History query.
    /// Generic root discovery keeps its existing empty-query contract. This
    /// catalog grants no navigation and never advertises an empty/foreign card.
    private func intentHistoryRecordWindows() throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        guard let descriptor = registry.descriptor(for: MaktabahNativeHistoryRecords.destination),
              descriptor.implementation == .implemented,
              descriptor.supportedBackends.contains(snapshot.backend),
              descriptor.presentations.contains(.currentTab),
              descriptor.requiredCoreActions.isEmpty, !descriptor.requiresContent,
              !descriptor.mutatesUserData, !descriptor.allowsPrivateState else { return [] }
        let records = try MaktabahNativeHistoryRecords.catalog()
        guard !records.isEmpty,
              records.allSatisfy({ $0.reference.locator.backend == snapshot.backend }) else { return [] }
        var values: [NativeIntentService.Destination] = []
        for (id, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            guard entry.session.sceneID == id, let original = entry.session.historyRecordBinding,
                  original.sceneID == id, original.isAvailable else { continue }
            let windowLabel = entry.session.windowLabel(number: entry.windowNumber)
            values.append(.init(backend: snapshot.backend, destination: descriptor.id,
                title: descriptor.title + " — " + windowLabel, sceneID: id))
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot,
              try MaktabahNativeHistoryRecords.catalog() == records else {
            throw UIRouteError(.staleState, "intent_record_window_source_changed")
        }
        return values
    }

    private func intentEntities() async throws -> [NativeIntentService.Destination] {
        let snapshot = try backend.currentBackendSnapshot()
        var values = try intentRootEntities()
        // General system entities still require live discovery for controls and
        // the Inspector. Reader-window identity resolution does not use this path.
        values += try await destinations().filter { $0.component != nil || $0.destination.rawValue == "native.reader.inspector" }
        guard try backend.currentBackendSnapshot() == snapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return values
    }

    /// System entity metadata executes only the original Core catalog actions.
    /// The observation carries the exact backend/generation/RPC epoch to native
    /// commit; it is not an authority and cannot be used to fabricate a receipt.
    private func readerIntentMetadata(_ request: ActionRequest) async throws -> NativeReaderIntentService.CoreObservation {
        guard ["catalog.resolveWork", "catalog.resolveReference"].contains(request.action) else {
            throw UIRouteError(.notSupported, "intent_metadata_action_not_supported")
        }
        let snapshot = try backend.currentBackendSnapshot()
        if let requested = request.expectedBackend, requested != snapshot.backend {
            throw UIRouteError(.requiresBackendSwitch, "backend_selection_required")
        }
        let request = ActionRequest(requestId: request.requestId, action: request.action, arguments: request.arguments,
            expectedBackend: snapshot.backend, expectedGeneration: snapshot.generation, requestedPresentation: .headless,
            deadlineMs: request.deadlineMs)
        let context = ActionExecutionContext(subjectID: "maktabah.intent.metadata", origin: .appIntent,
            allowedBackends: [snapshot.backend], scopes: [.discovery])
        let result = await core.execute(request, context: context)
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return .init(result: result, snapshot: snapshot)
    }
    private func awaitIntentForeground(_ destination: NativeIntentService.Destination) async throws {
        guard let original = scenes[destination.sceneID], original.session.mounted,
              try backend.currentBackendSnapshot().backend == destination.backend else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        let snapshot = try backend.currentBackendSnapshot(), end = deadline()
        let activated = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: original.managerID)
        }
        guard activated == destination.sceneID, let current = scenes[destination.sceneID],
              current.session === original.session, current.managerID == original.managerID,
              current.session.mounted, current.session.foreground,
              try backend.currentBackendSnapshot() == snapshot else {
            throw UIRouteError(.staleState, "intent_window_changed_during_activation")
        }
        // No context, grant, mutation or receipt exists before this boundary.
        // The caller must still discover and authorize the current destination.
    }
}

// MARK: - History and reader tools

extension MaktabahNativeRoutingComposition {
    private func originalHistoryReaderCatalog() -> MaktabahNativeHistoryReaderCatalog {
        if let historyReaderCatalog { return historyReaderCatalog }
        let value = MaktabahNativeHistoryReaderCatalog(snapshot: { [weak self] in
            guard let self else { throw ActionPortError.unavailable }
            return try backend.currentBackendSnapshot()
        })
        historyReaderCatalog = value
        return value
    }

    private func openHistoryReading(_ request: NativeHistoryReaderIntentService.OpenRequest) async throws
        -> NativeHistoryReaderIntentService.Execution {
        try Task.checkCancellation()
        let window = request.window, invocation = request.invocation
        let matches = try intentRootEntities().filter { $0 == window }
        guard matches.count == 1, window.destination.rawValue == "native.library",
              window.component == nil, window.backend == invocation.snapshot.backend,
              let original = scenes[window.sceneID], original.session.mounted,
              let manager = original.manager, ObjectIdentifier(manager) == original.managerID,
              try backend.currentBackendSnapshot() == invocation.snapshot else {
            throw UIRouteError(.staleState, "history_reader_window_no_longer_available")
        }
        let catalog = originalHistoryReaderCatalog()
        let source = try catalog.retain(request)
        defer { catalog.finish(source) }
        let validateWindow = try original.session.captureHistoryReaderWindow()
        try source.validate()
        let activated = try await NativeObservationDeadline.run(
            until: invocation.deadlineUptimeNanoseconds, clock: SystemActionClock()) { [self] in
                try await waitForMount(managerID: original.managerID)
            }
        try source.validate(); try validateWindow()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.manager === manager,
              current.managerID == original.managerID, current.session.mounted, current.session.foreground,
              try backend.currentBackendSnapshot() == invocation.snapshot else {
            throw UIRouteError(.staleState, "history_reader_window_changed_during_activation")
        }
        let locator = try ActionAppIdentityBridge.appLocator(source.locator)
        let resolved = ReaderDestinationResolver.resolve(locator: locator)
        let content = ActionReaderDestination(
            sectionLocator: try ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
            focusLocator: try resolved.focusLocator.map(ActionAppIdentityBridge.actionRef),
            presentationMode: request.newTab ? .newTab : .sameTab)
        let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!,
            backend: invocation.snapshot.backend, content: content,
            presentation: request.newTab ? .newTab : .currentTab)
        var execution: NativeHistoryReaderIntentService.Execution?
        var repeatedReport = false
        do {
            // No await separates the frozen original window check above from
            // the existing public binder's retained Reader/mapping reservation.
            let acknowledgement = try await open(public: intent, sceneID: window.sceneID,
                managerID: original.managerID, expectedSnapshot: invocation.snapshot, origin: .appIntent,
                until: invocation.deadlineUptimeNanoseconds, requestID: invocation.requestId,
                historySource: source, didObserveReader: { core, receipt in
                    if execution != nil { repeatedReport = true; return }
                    execution = .init(coreResult: core, acknowledgement: nil, nativeReceipt: receipt)
                })
            // Only the existing binder's actual returned acknowledgement is
            // authoritative. A pending native receipt alone cannot become ACK.
            execution = .init(coreResult: execution?.coreResult, acknowledgement: acknowledgement,
                nativeReceipt: execution?.nativeReceipt)
            guard let actual = execution, !repeatedReport else {
                throw UIRouteError(.failed, "native_effect_uncertain")
            }
            if case .acknowledged(let receipt) = acknowledgement {
                guard source.didApply, let current = scenes[window.sceneID],
                      current.session === original.session, current.manager === manager,
                      current.managerID == original.managerID,
                      try backend.currentBackendSnapshot() == invocation.snapshot else {
                    throw UIRouteError(.staleState, "history_reader_completion_owner_changed")
                }
                // The original Reader/TextKit witness must belong to this
                // exact request; a visible unrelated Reader is not evidence.
                try current.session.validateCompletedJourneySurface(receipt)
            }
            return actual
        } catch {
            if let execution {
                throw NativeHistoryReaderIntentService.Failure(execution: execution, underlying: error)
            }
            throw error
        }
    }

    /// Retain the explicit existing system window before any catalog await.
    /// No chooser, new window, reader mutation, note factory or Core admission
    /// runs here; the retained value is an in-process source witness only.
    private func retainReaderToolWindow(_ start: NativeReaderToolIntentService.Start) throws
        -> NativeReaderToolIntentService.RetainedWindow {
        let matches = try intentRootEntities().filter {
            $0.id == start.windowIdentifier && $0.destination.rawValue == "native.library" && $0.component == nil
        }
        guard matches.count == 1, let window = matches.first,
              window.backend == start.invocation.snapshot.backend,
              let original = scenes[window.sceneID], original.session.mounted,
              let manager = original.manager, original.managerID == ObjectIdentifier(manager),
              contexts[window.sceneID] == nil,
              try backend.currentBackendSnapshot() == start.invocation.snapshot else {
            throw UIRouteError(.staleState, "reader_tool_window_no_longer_available")
        }
        let validateOwner: @MainActor @Sendable () throws -> Void = { [weak self, weak manager] in
            guard let self, let manager, let current = self.scenes[window.sceneID],
                  current.session === original.session, current.manager === manager,
                  current.managerID == original.managerID, current.session.mounted,
                  current.publicBinding === original.publicBinding,
                  self.contexts[window.sceneID] == nil,
                  try self.backend.currentBackendSnapshot() == start.invocation.snapshot,
                  try self.intentRootEntities().filter({ $0 == window }).count == 1 else {
                throw UIRouteError(.staleState, "reader_tool_original_window_changed")
            }
        }
        let source = try original.session.captureReaderToolSource(start, validateOwner: validateOwner)
        let validate: @MainActor @Sendable () throws -> Void = { try source.validate() }
        try validate()
        return .init(sceneID: window.sceneID, validate: validate, execute: { [weak self] request in
            guard let self else { throw ActionPortError.unavailable }
            try validate()
            return try await self.executeReaderTool(request, window: window, original: original,
                source: source, validateBeforeHandoff: validate)
        }, release: { source.release() })
    }

    private func executeReaderTool(_ input: NativeReaderToolIntentService.Request,
        window: NativeIntentService.Destination, original: Registration, source: MaktabahNativeReaderToolSource,
        validateBeforeHandoff: @escaping @MainActor @Sendable () throws -> Void) async throws
        -> NativeReaderToolIntentService.Execution {
        let start = input.start, invocation = start.invocation
        guard invocation == source.start.invocation, start.locator == source.start.locator,
              start.operation == source.start.operation, start.windowIdentifier == source.start.windowIdentifier,
              source.sceneID == window.sceneID else {
            throw UIRouteError(.staleState, "reader_tool_original_request_changed")
        }
        try validateBeforeHandoff()
        let activated = try await NativeObservationDeadline.run(
            until: invocation.deadlineUptimeNanoseconds, clock: SystemActionClock()) { [self] in
                try await waitForMount(managerID: original.managerID)
            }
        try validateBeforeHandoff()
        guard activated == window.sceneID, let current = scenes[window.sceneID],
              current.session === original.session, current.session.foreground,
              contexts[window.sceneID] == nil else {
            throw UIRouteError(.staleState, "reader_tool_window_changed_during_activation")
        }
        let observed = try hanlinSource(sceneID: window.sceneID, entry: original)
        guard observed.backend == invocation.snapshot else {
            throw UIRouteError(.staleState, "reader_tool_original_backend_changed")
        }
        let context = context(sceneID: window.sceneID, origin: .appIntent, snapshot: invocation.snapshot)
        let now = DispatchTime.now().uptimeNanoseconds
        guard now < invocation.deadlineUptimeNanoseconds else { throw UIRouteError(.unavailable, "deadline_exceeded") }
        let remaining = (invocation.deadlineUptimeNanoseconds - now) / 1_000_000
        guard remaining > 0 else { throw UIRouteError(.unavailable, "deadline_exceeded") }
        let request = ActionRequest(requestId: invocation.requestId, action: start.operation.action,
            arguments: try input.arguments(), expectedBackend: invocation.snapshot.backend,
            expectedGeneration: invocation.snapshot.generation, requestedPresentation: .foreground,
            deadlineMs: Int(min(remaining, 5_000)))

        switch start.operation {
        case .commentary:
            guard commentaryInvocations.count < 16, readerInvocations.count < 16,
                  commentaryInvocations[request.requestId] == nil, readerInvocations[request.requestId] == nil,
                  !commentaryInvocations.values.contains(where: { $0.sceneID == window.sceneID }) else {
                throw UIRouteError(.unavailable, "native_scene_busy")
            }
            let pending = CommentaryInvocation(sceneID: window.sceneID, context: context,
                observation: observed, readerToolSource: source)
            commentaryInvocations[request.requestId] = pending
            defer {
                let cleanup = pending.cleanup; pending.cleanup = nil
                cleanup?()
                if commentaryInvocations[request.requestId] === pending {
                    commentaryInvocations.removeValue(forKey: request.requestId)
                }
            }
            let result = await core.execute(request, context: context)
            let actual = NativeReaderToolIntentService.Execution(request: request, result: result,
                nativeReceipt: pending.observedReceipt ?? readerInvocations[request.requestId]?.observedReceipt)
            do {
                if result.status == .completed {
                    let receipt = try validateReaderToolCompletion(actual, original: original, source: source, context: context)
                    try original.session.validateCompletedJourneySurface(receipt)
                    record(.acknowledged(receipt))
                }
                return actual
            } catch { throw NativeReaderToolIntentService.Failure(execution: actual, underlying: error) }
        case .noteDraft(let proposal):
            guard noteDraftInvocations.count < 16, noteDraftInvocations[request.requestId] == nil,
                  !noteDraftInvocations.values.contains(where: { $0.sceneID == window.sceneID }),
                  original.session.canPrepareNoteDraft() else {
                throw UIRouteError(.unavailable, "exact_note_selection_unavailable")
            }
            let draft = ActionNoteDraftRequest(locator: start.locator, proposedText: proposal)
            let pending = NoteDraftInvocation(sceneID: window.sceneID, context: context,
                observation: observed, request: draft, readerToolSource: source)
            noteDraftInvocations[request.requestId] = pending
            defer {
                let cleanup = pending.cleanup; pending.cleanup = nil
                cleanup?()
                if noteDraftInvocations[request.requestId] === pending {
                    noteDraftInvocations.removeValue(forKey: request.requestId)
                }
            }
            let result = await core.execute(request, context: context)
            let actual = NativeReaderToolIntentService.Execution(request: request, result: result,
                nativeReceipt: pending.observedReceipt)
            do {
                if result.status == .completed {
                    let receipt = try validateReaderToolCompletion(actual, original: original, source: source, context: context)
                    guard let bound = pending.binding else { throw ActionPortError.staleState }
                    try original.session.validateNoteDraftCompletion(bound, route: receipt.route)
                    record(.acknowledged(receipt))
                }
                return actual
            } catch { throw NativeReaderToolIntentService.Failure(execution: actual, underlying: error) }
        }
    }

    /// Core has returned, but the original retention/authority cleanup has not
    /// run yet. Recheck this exact owner and actual native effect synchronously.
    private func validateReaderToolCompletion(_ actual: NativeReaderToolIntentService.Execution,
        original: Registration, source: MaktabahNativeReaderToolSource, context: ActionExecutionContext) throws -> UISceneReceipt {
        try Task.checkCancellation()
        let invocation = source.start.invocation
        guard source.isHandedOff, DispatchTime.now().uptimeNanoseconds < invocation.deadlineUptimeNanoseconds,
              let current = scenes[source.sceneID], current.session === original.session,
              let manager = original.manager, current.manager === manager,
              current.managerID == original.managerID, current.publicBinding === original.publicBinding,
              current.session.mounted, current.session.foreground, contexts[source.sceneID] == context,
              try backend.currentBackendSnapshot() == invocation.snapshot,
              let receipt = actual.nativeReceipt, receipt.requestId == invocation.requestId,
              receipt.backendSnapshot == invocation.snapshot, receipt.sceneID == source.sceneID else {
            throw UIRouteError(.staleState, "reader_tool_completed_owner_changed")
        }
        return receipt
    }
}

// MARK: - Reader and workspace intents

extension MaktabahNativeRoutingComposition {
    private func openReaderIntent(_ request: NativeReaderIntentService.OpenRequest) async throws -> UISceneAcknowledgement {
        let identities = try intentRootEntities().filter {
            $0.destination.rawValue == "native.library" && $0.id == request.windowIdentifier
        }
        guard identities.count == 1, let selected = identities.first else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        let selectedEntry = scenes[selected.sceneID]
        do { try await awaitIntentForeground(selected) }
        catch {
            logIntentFailure(error, stage: "reader_foreground")
            throw error
        }
        // Re-resolve the explicit user-selected window. Never pick a first scene
        // or open another one when a cached system entity has become stale.
        let windows = try await destinations().filter {
            $0.destination.rawValue == "native.library" && $0.id == request.windowIdentifier
        }
        guard windows.count == 1, let window = windows.first, let entry = scenes[window.sceneID],
              entry.session.foreground, entry.session.mounted else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        guard window.backend == request.locator.backend,
              try backend.currentBackendSnapshot() == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        if request.commentaryDraft != nil {
            guard let selectedEntry, selectedEntry.session === entry.session,
                  selectedEntry.managerID == entry.managerID else {
                throw UIRouteError(.staleState, "intent_window_changed_during_activation")
            }
            return try await openReaderCommentaryDraftIntent(request, sceneID: window.sceneID, entry: entry)
        }
        // Use R's ORIGINAL bounded-section/focus resolver, then the existing
        // public binder and Core reader.open with the original retained owner.
        let native = try ActionAppIdentityBridge.appLocator(request.locator)
        let resolved = ReaderDestinationResolver.resolve(locator: native)
        let content = ActionReaderDestination(sectionLocator: try ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
            focusLocator: try resolved.focusLocator.map(ActionAppIdentityBridge.actionRef),
            presentationMode: request.newTab ? .newTab : .sameTab)
        let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!,
            backend: window.backend, content: content, presentation: request.newTab ? .newTab : .currentTab)
        return try await open(public: intent, sceneID: window.sceneID, managerID: entry.managerID,
            expectedSnapshot: request.expectedSnapshot, origin: .appIntent, until: deadline())
    }
    private func openReaderCommentaryDraftIntent(_ request: NativeReaderIntentService.OpenRequest,
        sceneID: UIStableID, entry: Registration) async throws -> UISceneAcknowledgement {
        guard let draft = request.commentaryDraft, request.newTab,
              let manager = entry.manager, ObjectIdentifier(manager) == entry.managerID,
              contexts[sceneID] == nil else {
            throw UIRouteError(.unavailable, "native_scene_busy")
        }
        let observed = try hanlinSource(sceneID: sceneID, entry: entry)
        guard observed.backend == request.expectedSnapshot else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        var receipts: [UISceneReceipt] = []
        let owner = SemanticJourneyOwner(sceneID: sceneID, managerID: entry.managerID,
            context: context(sceneID: sceneID, origin: .appIntent, snapshot: observed.backend),
            observation: observed, didAcknowledge: { receipt in
                // Keep one excess item so a duplicate fails the exact-two guard.
                if receipts.count < 3 { receipts.append(receipt) }
            })
        let journey = await semanticJourneys(owner: owner, manager: manager).commentaryThenPrepareDraft(
            baseLocator: request.locator, workRef: draft.workRef, proposedText: draft.proposedText)
        let acknowledgement = try NativeReaderIntentService.commentaryDraftAcknowledgement(
            journey, receipts: receipts, request: request)
        do {
            try validateReaderIntentJourneyOwner(owner, initial: observed, entry: entry, manager: manager)
        } catch {
            let status: ActionStatus = error is CancellationError ? .cancelled : .staleState
            throw NativeReaderIntentService.CommentaryDraftFailure(journey: journey, receipts: receipts,
                status: status, code: "native_effect_uncertain")
        }
        #if DEBUG
        semanticIntentAcceptanceObserver?(request, journey, receipts)
        #endif
        return acknowledgement
    }

    /// The original Core owns each final visible acknowledgement. After the
    /// aggregate await, independently retain the exact source/window owner while
    /// the note sheet legitimately makes generic chat readiness false.
    private func validateReaderIntentJourneyOwner(_ owner: SemanticJourneyOwner,
        initial: HanlinSourceObservation, entry: Registration, manager: iOSNavigationManager) throws {
        try Task.checkCancellation()
        guard let current = scenes[owner.sceneID], current.session === entry.session,
              current.managerID == owner.managerID, current.manager === manager,
              current.session.mounted, current.session.foreground, contexts[owner.sceneID] == nil,
              try backend.currentBackendSnapshot() == owner.observation.backend,
              let source = current.session.workspaceProjectionSource, source.isAuthoritative,
              let workspace = try source.read(), let binding = current.publicBinding,
              let originalBinding = entry.publicBinding, binding === originalBinding,
              binding.ownsSource(workspace), let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters, mapping.scene == owner.sceneID.rawValue,
              mapping.owner == owner.managerID, mapping.source.event.phase == .available,
              mapping.source.event.epoch == mapping.epoch,
              ObjectIdentifier(mapping.source) == owner.observation.source,
              mapping.epoch == owner.observation.epoch, mapping.projection == owner.observation.projection,
              owner.observation.source == initial.source,
              owner.observation.epoch.sourceID == initial.epoch.sourceID,
              owner.observation.locale == initial.locale, Locale.current.identifier == initial.locale,
              mapping.projection.profileID == initial.projection.profileID,
              mapping.projection.groupID == initial.projection.groupID,
              mapping.projection.profileIDs == initial.projection.profileIDs,
              mapping.projection.groupIDs == initial.projection.groupIDs,
              initial.projection.targets.allSatisfy({ mapping.projection.targets[$0.key] == $0.value }) else {
            throw ActionPortError.staleState
        }
    }

    /// Existing live tabs in the original mounted scene/profile/group. This is
    /// metadata only: no foreground change, context, grant or Reader allocation.
    private func readerTabIntentEntities() throws -> [NativeReaderTabIntentService.Tab] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var values: [NativeReaderTabIntentService.Tab] = []
        for (_, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            values += try entry.session.readerTabCatalog(
                windowTitle: entry.session.windowLabel(number: entry.windowNumber))
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot,
              values.allSatisfy({ $0.backend == snapshot.backend }) else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return values
    }

    /// Keep the exact existing tab source across activation and Core awaits.
    /// Only the original native selection owner may publish its one planned
    /// mapping transition; the canonical orchestrator still owns all authority.
    private func openReaderTabIntent(_ target: NativeReaderTabIntentService.Tab,
                                     requestID: UUID) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        guard target.backend == snapshot.backend, let entry = scenes[target.sceneID],
              entry.session.mounted, let manager = entry.manager,
              entry.managerID == ObjectIdentifier(manager), contexts[target.sceneID] == nil else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        let bound = try entry.session.retainReaderTabSelection(target, requestID: requestID)
        defer { entry.session.releaseReaderTabSelection(bound) }
        let end = deadline()
        func validateSource(context expectedContext: ActionExecutionContext?) throws {
            try Task.checkCancellation()
            guard let current = scenes[target.sceneID], current.managerID == entry.managerID,
                  current.manager === manager, current.session === entry.session,
                  current.session.mounted, current.session.foreground,
                  contexts[target.sceneID] == expectedContext,
                  try backend.currentBackendSnapshot() == snapshot else {
                throw UIRouteError(.staleState, "intent_window_changed_during_activation")
            }
            try bound.validate()
        }
        let mountedScene = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: entry.managerID)
        }
        guard mountedScene == target.sceneID else {
            throw UIRouteError(.staleState, "intent_window_changed_during_activation")
        }
        try validateSource(context: nil)
        // Retire prior mapping contracts BEFORE acquiring this request's Core
        // authority. The same retained source, tab and deadline remain in force.
        try entry.session.reserveReaderTabSelection(bound)
        try validateSource(context: nil)
        let context = context(sceneID: target.sceneID, origin: .appIntent, snapshot: snapshot)
        try issue(context, sceneID: target.sceneID)
        defer { finish(context, sceneID: target.sceneID) }
        let invocation = ActionPortInvocation(requestId: requestID, snapshot: snapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: target.sceneID, context: context, invocation: invocation)
        try validateSource(context: context)
        let route = try entry.session.prepareReaderTabRoute(bound, invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        if case .acknowledged(let receipt) = result {
            do {
                try validateSource(context: context)
                try entry.session.validateReaderTabCompletion(bound, receipt: receipt)
                try validateSource(context: context)
            } catch {
                // Preserve an observed effect if source/visibility/cancellation
                // changes after ACK; never invent a new successful receipt.
                throw NativeReaderTabIntentService.Failure(receipt: receipt, code: "native_effect_uncertain")
            }
        }
        record(result)
        return result
    }

    /// Metadata is taken from the original mounted scene and its current
    /// committed library. Discovery cannot switch a profile, group or backend.
    private func workspaceSelectionIntentEntities() throws -> [NativeWorkspaceSelectionIntentService.Selection] {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        var values: [NativeWorkspaceSelectionIntentService.Selection] = []
        for (_, entry) in scenes.sorted(by: { $0.key.rawValue < $1.key.rawValue }) where entry.session.mounted {
            values += try entry.session.workspaceSelectionCatalog(
                windowTitle: entry.session.windowLabel(number: entry.windowNumber))
        }
        try Task.checkCancellation()
        guard try backend.currentBackendSnapshot() == snapshot,
              values.allSatisfy({ $0.backend == snapshot.backend }) else {
            throw UIRouteError(.staleState, "intent_source_generation_changed")
        }
        return values
    }

    /// Retain the exact original selection before activation. Original staging,
    /// Core authorization and native publication share this one fixed deadline.
    private func openWorkspaceSelectionIntent(_ target: NativeWorkspaceSelectionIntentService.Selection,
                                             requestID: UUID) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let snapshot = try backend.currentBackendSnapshot()
        guard target.backend == snapshot.backend, let entry = scenes[target.sceneID],
              entry.session.mounted, let manager = entry.manager,
              entry.managerID == ObjectIdentifier(manager), contexts[target.sceneID] == nil else {
            throw UIRouteError(.staleState, "intent_window_no_longer_available")
        }
        let bound = try entry.session.retainWorkspaceSelection(target, requestID: requestID)
        defer { entry.session.releaseWorkspaceSelection(bound) }
        let end = deadline()
        func validateSource(context expectedContext: ActionExecutionContext?) throws {
            try Task.checkCancellation()
            guard DispatchTime.now().uptimeNanoseconds < end else {
                throw UIRouteError(.cancelled, "deadline_exceeded")
            }
            guard let current = scenes[target.sceneID], current.managerID == entry.managerID,
                  current.manager === manager, current.session === entry.session,
                  current.session.mounted, current.session.foreground,
                  contexts[target.sceneID] == expectedContext,
                  try backend.currentBackendSnapshot() == snapshot else {
                throw UIRouteError(.staleState, "intent_window_changed_during_activation")
            }
            try bound.validate()
        }
        let mountedScene = try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { [self] in
            try await waitForMount(managerID: entry.managerID)
        }
        guard mountedScene == target.sceneID else {
            throw UIRouteError(.staleState, "intent_window_changed_during_activation")
        }
        try validateSource(context: nil)
        try entry.session.reserveWorkspaceSelection(bound)
        try validateSource(context: nil)
        // Use the retained record and the original owners to stage/reuse its
        // readers. A later first-group lookup would silently retarget the intent.
        try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) { @MainActor in
            try await entry.session.prepareWorkspaceSelection(bound) {
                try validateSource(context: nil)
            }
        }
        try validateSource(context: nil)
        let context = context(sceneID: target.sceneID, origin: .appIntent, snapshot: snapshot)
        try issue(context, sceneID: target.sceneID)
        defer { finish(context, sceneID: target.sceneID) }
        let invocation = ActionPortInvocation(requestId: requestID, snapshot: snapshot,
                                             deadlineUptimeNanoseconds: end)
        let scene = try await directory.currentScene(sceneID: target.sceneID, context: context, invocation: invocation)
        try validateSource(context: context)
        let route = try entry.session.prepareWorkspaceSelectionRoute(bound, invocation: invocation, scene: scene)
        let command = try UISceneCommand(route: registry.validate(route), invocation: invocation, scene: scene)
        let result = try await orchestrator.commit(command, context: context)
        if case .acknowledged(let receipt) = result {
            do {
                try validateSource(context: context)
                try entry.session.validateWorkspaceSelectionCompletion(bound, receipt: receipt)
                try validateSource(context: context)
            } catch {
                throw NativeWorkspaceSelectionIntentService.Failure(receipt: receipt, code: "native_effect_uncertain")
            }
        }
        record(result)
        return result
    }
}

// MARK: - Intent registration and diagnostics

extension MaktabahNativeRoutingComposition {
    func installIntentDependency() {
        guard !intentsInstalled else { return }
        let service = NativeIntentService(discover: { [self] in
            do { return try await destinations() }
            catch { logIntentFailure(error, stage: "discovery"); throw error }
        }, resolveEntities: { [self] in
            do { return try await intentEntities() }
            catch { logIntentFailure(error, stage: "entities"); throw error }
        }, resolveReaderWindows: { [self] in
            do { return try intentRootEntities() }
            catch { logIntentFailure(error, stage: "reader_windows"); throw error }
        }, awaitForeground: { [self] in
            do { try await awaitIntentForeground($0) }
            catch { logIntentFailure(error, stage: "foreground"); throw error }
        }, navigate: { [self] in
            do { return try await open(destination: $0) }
            catch { logIntentFailure(error, stage: "navigation"); throw error }
        })
        AppDependencyManager.shared.add(dependency: service)
        let historyService = NativeHistoryRecordIntentService(read: { [self] in
            let snapshot = try backend.currentBackendSnapshot()
            let records = try MaktabahNativeHistoryRecords.catalog()
            guard try backend.currentBackendSnapshot() == snapshot else {
                throw UIRouteError(.staleState, "intent_source_generation_changed")
            }
            return .init(snapshot: snapshot, records: records)
        }, windows: { [self] in
            try intentHistoryRecordWindows()
        }, navigate: { [self] in
            do { return try await revealHistoryRecord($0) }
            catch { logIntentFailure(error, stage: "history_record"); throw error }
        })
        AppDependencyManager.shared.add(dependency: historyService)
        let inspectorService = NativeInspectorSelectionIntentService(read: { [self] in
            try inspectorSelectionCatalog()
        }, windows: { [self] in
            try inspectorSelectionWindows()
        }, reveal: { [self] in
            do { return try await revealInspectorSelection($0) }
            catch { logIntentFailure(error, stage: "inspector_selection"); throw error }
        })
        AppDependencyManager.shared.add(dependency: inspectorService)
        let annotationService = NativeAnnotationSelectionIntentService(read: { [self] in
            try annotationSelectionCatalog()
        }, windows: { [self] in
            try annotationSelectionWindows()
        }, navigate: { [self] in
            do { return try await revealAnnotation($0) }
            catch { logIntentFailure(error, stage: "annotation_record"); throw error }
        })
        AppDependencyManager.shared.add(dependency: annotationService)
        let annotationEditorService = NativeAnnotationEditorIntentService(read: { [self] in
            try annotationSelectionCatalog()
        }, windows: { [self] in
            try annotationSelectionWindows()
        }, navigate: { [self] in
            do { return try await openAnnotationEditor($0) }
            catch { logIntentFailure(error, stage: "annotation_editor"); throw error }
        }, validateCompletion: { [self] request, receipt in
            try validateAnnotationEditorCompletion(request, receipt: receipt)
        })
        AppDependencyManager.shared.add(dependency: annotationEditorService)
        let libraryService = NativeLibrarySelectionIntentService(read: { [self] in
            try librarySelectionCatalog($0)
        }, windows: { [self] in
            try librarySelectionWindows()
        }, navigate: { [self] in
            do { return try await revealLibraryItem($0) }
            catch { logIntentFailure(error, stage: "library_item"); throw error }
        })
        AppDependencyManager.shared.add(dependency: libraryService)
        let libraryQueryService = originalLibraryQueryService()
        AppDependencyManager.shared.add(dependency: libraryQueryService)
        let bookInformationService = NativeBookInfoIntentService(read: { [self] in
            try librarySelectionCatalog($0)
        }, windows: { [self] in
            try bookInformationWindows()
        }, navigate: { [self] in
            do { return try await openBookInformation($0) }
            catch { logIntentFailure(error, stage: "book_information"); throw error }
        }, validateCompletion: { [self] request, receipt in
            try validateBookInformationCompletion(request, receipt: receipt)
        })
        AppDependencyManager.shared.add(dependency: bookInformationService)
        let savedService = NativeSavedResultIntentService(read: { [self] in
            try savedResultsCatalog()
        }, windows: { [self] in
            try savedResultsWindows()
        }, navigate: { [self] in
            do { return try await revealSavedResult($0) }
            catch { logIntentFailure(error, stage: "saved_result"); throw error }
        })
        AppDependencyManager.shared.add(dependency: savedService)
        let historyReaderService = NativeHistoryReaderIntentService(snapshot: { [self] in
            try backend.currentBackendSnapshot()
        }, catalog: { [self] in
            try originalHistoryReaderCatalog().records($0)
        }, windows: { [self] in
            try intentRootEntities()
        }, navigate: { [self] in
            do { return try await openHistoryReading($0) }
            catch { logIntentFailure(error, stage: "history_reader"); throw error }
        })
        AppDependencyManager.shared.add(dependency: historyReaderService)
        let readerService = NativeReaderIntentService(execute: { [self] in
            do { return try await readerIntentMetadata($0) }
            catch { logIntentFailure(error, stage: "reader_metadata"); throw error }
        }, navigate: { [self] in
            do { return try await openReaderIntent($0) }
            catch { logIntentFailure(error, stage: "reader_navigation"); throw error }
        })
        AppDependencyManager.shared.add(dependency: readerService)
        let readerToolService = NativeReaderToolIntentService(snapshot: { [self] in
            try backend.currentBackendSnapshot()
        }, execute: { [self] in
            do { return try await readerIntentMetadata($0) }
            catch { logIntentFailure(error, stage: "reader_tool_metadata"); throw error }
        }, retain: { [self] in
            do { return try retainReaderToolWindow($0) }
            catch { logIntentFailure(error, stage: "reader_tool_source"); throw error }
        })
        AppDependencyManager.shared.add(dependency: readerToolService)
        let tabService = NativeReaderTabIntentService(discover: { [self] in
            do { return try readerTabIntentEntities() }
            catch { logIntentFailure(error, stage: "reader_tab_metadata"); throw error }
        }, navigate: { [self] target, requestID in
            do { return try await openReaderTabIntent(target, requestID: requestID) }
            catch { logIntentFailure(error, stage: "reader_tab_navigation"); throw error }
        })
        AppDependencyManager.shared.add(dependency: tabService)
        let workspaceSelectionService = NativeWorkspaceSelectionIntentService(discover: { [self] in
            do { return try workspaceSelectionIntentEntities() }
            catch { logIntentFailure(error, stage: "workspace_selection_metadata"); throw error }
        }, navigate: { [self] target, requestID in
            do { return try await openWorkspaceSelectionIntent(target, requestID: requestID) }
            catch { logIntentFailure(error, stage: "workspace_selection_navigation"); throw error }
        })
        AppDependencyManager.shared.add(dependency: workspaceSelectionService)
        let searchService = NativeSearchIntentService(snapshot: { [self] in
            try backend.currentBackendSnapshot()
        }, windows: { [self] in
            try intentRootEntities()
        }, reader: readerService, navigate: { [self] in
            do { return try await openSearchIntent($0) }
            catch { logIntentFailure(error, stage: "search_navigation"); throw error }
        })
        AppDependencyManager.shared.add(dependency: searchService)
        let continuationService = searchContinuationIntentService
        AppDependencyManager.shared.add(dependency: continuationService)
        #if DEBUG
        acceptanceReaderIntentService = readerService
        #endif
        intentsInstalled = true
    }

    private func logIntentFailure(_ error: any Error, stage: StaticString) {
        #if DEBUG
        // Only fixed internal codes cross this diagnostic boundary. Never log
        // the request, source, scene identity, token, query or error description.
        let route = error as? UIRouteError
        let journey = error as? NativeReaderIntentService.CommentaryDraftFailure
        let knownCodes: Set<String> = [
            "native_scene_busy", "native_scene_context_changed", "scene_changed_during_observation",
            "scene_lifetime_changed", "scene_not_foreground", "scene_not_mounted",
            "backend_generation_changed", "intent_source_generation_changed",
            "intent_window_no_longer_available", "intent_window_changed_during_activation",
            "intent_entity_no_longer_available", "deadline_exceeded", "native_effect_uncertain",
            "exact_note_selection_unavailable", "semantic_journey_not_completed",
            "backend_unavailable", "capability_unavailable", "invalid_backend_response",
            "note_draft_editor_unavailable", "scene_or_backend_changed"
        ]
        let rawCode = route?.code ?? journey?.code
        let code = rawCode.flatMap { knownCodes.contains($0) ? $0 : nil }
            ?? (error is CancellationError ? "cancelled" : "unclassified")
        let status = (route?.status ?? journey?.status)?.rawValue
            ?? (error is CancellationError ? "cancelled" : "unclassified")
        OtzariaFileLogger.shared.log("[NativeIntentFailure] stage=\(stage) status=\(status) code=\(code)")
        if let journey {
            let stepStatuses = journey.journey.steps.map { $0.status.rawValue }.joined(separator: ",")
            OtzariaFileLogger.shared.log(
                "[NativeIntentJourneyFailure] receipts=\(journey.receipts.count) stepStatuses=\(stepStatuses)")
        }
        #endif
    }
}

// MARK: - Destination eligibility and receipts

extension MaktabahNativeRoutingComposition {
    func currentScene(sceneID: UIStableID, context: ActionExecutionContext, invocation: ActionPortInvocation) async throws -> UISceneSnapshot {
        try await directory.currentScene(sceneID: sceneID, context: context, invocation: invocation)
    }
    func assess(_ descriptor: UIDestinationDescriptor, scene: UISceneSnapshot, context: ActionExecutionContext, invocation: ActionPortInvocation) async throws -> UIRouteEligibility {
        let current = try await directory.currentScene(sceneID: scene.sceneID, context: context, invocation: invocation)
        guard current == scene, let entry = scenes[scene.sceneID] else { throw UIRouteError(.staleState, "scene_or_backend_changed") }
        let supported = descriptor.id.rawValue == "native.reader.inspector"
            ? try entry.session.publicBindingPresentation().inspectorAvailable
            : descriptor.id.rawValue == "native.settings" || entry.session.isRootAvailable(descriptor.id)
        return .init(sceneID: scene.sceneID, sceneRevision: current.revision, backendSnapshot: current.backendSnapshot,
                     supported: supported,
                     ready: entry.session.foreground && entry.session.mounted
                        && entry.session.isPresentationReady(for: descriptor.id), allowed: true)
    }
    private func deadline() -> UInt64 {
        let (value, overflow) = SystemActionClock().now().addingReportingOverflow(5_000_000_000)
        return overflow ? UInt64.max : value
    }
    private func record(_ result: UISceneAcknowledgement) {
        guard case .acknowledged(let receipt) = result else { return }
        // Only validated native acknowledgement reaches here. No private query,
        // note text, selected text or model arguments enter diagnostic logs.
        if let focus = receipt.route.focus, focus.kind == .component,
           focus.locator == nil, focus.range == nil, let anchor = focus.anchor,
           registry.descriptor(for: receipt.route.destination)?.anchors.contains(anchor) == true {
            OtzariaFileLogger.shared.log("[NativeFocusReceipt] request=\(receipt.requestId) scene=\(receipt.sceneID.rawValue) component=\(anchor.rawValue)")
        }
        OtzariaFileLogger.shared.log("[NativeNavigationReceipt] request=\(receipt.requestId) scene=\(receipt.sceneID.rawValue) backend=\(receipt.backendSnapshot.backend.rawValue) generation=\(receipt.backendSnapshot.generation) epoch=\(receipt.backendSnapshot.rpcEpoch.map(String.init) ?? "none") revision=\(receipt.basedOnSceneRevision)->\(receipt.appliedSceneRevision) destination=\(receipt.route.destination.rawValue) presentation=\(receipt.route.presentation.kind.rawValue)")
    }
}

// BEGIN ORIGINAL PUBLIC INVOCATION FENCE
/// Additive downstream observation port implemented by the SAME original Session.
/// It carries only the captured caller predicate; Core remains the grant owner.
@MainActor private protocol MaktabahNativeOriginalEffectSceneDriver: NativeParentSelectionSceneDriver {
    func retainOriginalPublicEffect(_ command: UISceneCommand,
        validateBeforeEffect: @escaping @MainActor () throws -> Void,
        beforeEffect: @escaping @MainActor () throws -> Void) throws
    func releaseOriginalPublicEffect(requestID: UUID)
}

/// Transient caller authority for one existing native public-route request.
/// It grants nothing and never refreshes the caller's snapshot or deadline.
@MainActor private final class MaktabahNativePublicInvocation {
    private enum Phase {
        case ready, checking, applying, awaitingEffect, applyingParent, parentApplied, applyingSelection, applied, retired
    }
    let invocation: ActionPortInvocation
    let sceneID: UIStableID
    private var phase = Phase.ready
    private var activated = false
    private var admitted: ActionNavigationState?
    private var parentCommand: UISceneCommand?
    private var originalEffectsCommand: UISceneCommand?
    private var originalEffectStarted = false
    private struct ReaderDelivery {
        let invocation: ActionPortInvocation
        let destination: ActionReaderDestination
    }
    private var readerDelivery: ReaderDelivery?
    private let snapshot: @MainActor () throws -> ActionBackendSnapshot
    private let identity: @MainActor (ActionNavigationState?, Bool) throws -> Void
    private let source: @MainActor () throws -> Void

    init(invocation: ActionPortInvocation, sceneID: UIStableID,
         snapshot: @escaping @MainActor () throws -> ActionBackendSnapshot,
         identity: @escaping @MainActor (ActionNavigationState?, Bool) throws -> Void,
         source: @escaping @MainActor () throws -> Void) {
        self.invocation = invocation; self.sceneID = sceneID
        self.snapshot = snapshot; self.identity = identity; self.source = source
    }

    private func owned() throws {
        try Task.checkCancellation()
        let now = SystemActionClock().now()
        guard now < invocation.deadlineUptimeNanoseconds,
              readerDelivery.map({ now < $0.invocation.deadlineUptimeNanoseconds }) ?? true else {
            throw UIRouteError(.cancelled, "deadline_exceeded")
        }
        try identity(admitted, activated)
    }

    func validate(command: UISceneCommand? = nil) throws {
        do {
            if let command {
                // Surface preparation retains the caller's exact invocation.
                // A semantic reader command instead retains the ONE genuine
                // Core-delivered transport tuple; the original absolute caller
                // budget remains independently mandatory in owned().
                let expected = readerDelivery?.invocation ?? invocation
                guard command.invocation == expected, command.scene.sceneID == sceneID,
                      readerDelivery.map({ command.route.route.content == $0.destination }) ?? true else {
                    throw UIRouteError(.staleState, "public_invocation_command_changed")
                }
                if let parentCommand, command != parentCommand {
                    throw UIRouteError(.staleState, "public_parent_preparation_changed")
                }
            }
            switch phase {
            case .ready, .awaitingEffect:
                let returnPhase = phase
                // Consume this validation turn before any caller callback.
                // Even a caught recursive call permanently retires the request.
                phase = .checking
                try owned()
                guard try snapshot() == invocation.snapshot else {
                    throw UIRouteError(.staleState, "intent_source_generation_changed")
                }
                try owned()
                // The original source predicate is synchronous and read-only.
                // It runs AFTER the backend read that may publish new resources.
                try source()
                try owned()
                guard phase == .checking else {
                    throw UIRouteError(.staleState, "public_invocation_retired")
                }
                phase = returnPhase
            case .parentApplied:
                // Original Core owns the single parent-to-selection continuation.
                // Its own parent publication consumes the old source predicate,
                // but never renews the captured backend, window or time budget.
                guard parentCommand != nil else {
                    throw UIRouteError(.staleState, "public_parent_preparation_changed")
                }
                phase = .checking
                try owned()
                guard try snapshot() == invocation.snapshot else {
                    throw UIRouteError(.staleState, "intent_source_generation_changed")
                }
                try owned()
                guard phase == .checking else {
                    throw UIRouteError(.staleState, "public_invocation_retired")
                }
                phase = .parentApplied
            case .applied:
                // The original action may legitimately change its publication.
                // The original observer/Core own completion; the old source
                // predicate can never be reused to authorize another effect.
                try owned()
            case .checking, .applying, .applyingParent, .applyingSelection, .retired:
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
        } catch {
            phase = .retired
            throw error
        }
    }

    func didActivate(sceneID: UIStableID) throws {
        guard phase == .ready, self.sceneID == sceneID else {
            retire()
            throw UIRouteError(.staleState, "public_invocation_window_changed")
        }
        activated = true
        try validate()
    }

    func bindAdmission(_ value: ActionNavigationState) throws {
        guard phase == .ready, activated, admitted == nil,
              value.active, value.sceneID == sceneID.rawValue else {
            retire()
            throw UIRouteError(.staleState, "public_invocation_admission_changed")
        }
        admitted = value
        try validate()
    }

    func bindCoreReader(_ reader: ActionOpenReaderCommand) throws {
        do {
            try validate()
            guard phase == .ready, activated, admitted != nil, readerDelivery == nil,
                  reader.invocation.requestId == invocation.requestId,
                  reader.invocation.snapshot == invocation.snapshot,
                  reader.sceneID == sceneID.rawValue else {
                throw UIRouteError(.staleState, "public_reader_invocation_changed")
            }
            // This is called only by the existing exact pending Core sink.
            // Do not create an invocation or replace the caller's authority.
            readerDelivery = .init(invocation: reader.invocation, destination: reader.destination)
            try owned()
        } catch {
            phase = .retired
            throw error
        }
    }

    func bindOriginalEffects(_ command: UISceneCommand) throws {
        try validate(command: command)
        guard phase == .ready, activated, admitted != nil, originalEffectsCommand == nil else {
            retire()
            throw UIRouteError(.staleState, "public_effect_observation_changed")
        }
        originalEffectsCommand = command
    }

    func validateOriginalEffect(_ command: UISceneCommand, consume: Bool) throws {
        do {
            guard originalEffectsCommand == command, activated, admitted != nil,
                  phase == .applying || phase == .awaitingEffect || phase == .applied
                    || phase == .applyingParent || phase == .parentApplied || phase == .applyingSelection else {
                throw UIRouteError(.staleState, "public_effect_not_authorized")
            }
            let returnPhase = phase
            // Claim before callbacks. A caught recursive attempt retires this
            // request; neither metadata-only apply nor validation consumes it.
            phase = .checking
            try owned()
            guard try snapshot() == invocation.snapshot else {
                throw UIRouteError(.staleState, "intent_source_generation_changed")
            }
            try owned()
            if !originalEffectStarted { try source() }
            try owned()
            guard phase == .checking else {
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
            if consume { originalEffectStarted = true }
            phase = returnPhase == .awaitingEffect && originalEffectStarted ? .applied : returnPhase
        } catch {
            phase = .retired
            throw error
        }
    }

    func apply(_ command: UISceneCommand, operation: () throws -> Void) throws {
        try validate(command: command)
        guard phase == .ready, activated, admitted != nil else {
            retire()
            throw UIRouteError(.staleState, "public_invocation_already_applied")
        }
        phase = .applying
        do {
            // No await or new grant between the final source/owner checks and
            // the SAME original synchronous SceneSession native operation.
            try operation()
            guard phase == .applying else {
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
            // The original component may only have scheduled its render.
            // Keep the old source predicate live until its actual first effect.
            phase = originalEffectsCommand != nil && !originalEffectStarted ? .awaitingEffect : .applied
        } catch {
            phase = .retired
            throw error
        }
    }

    func applyOriginalParent(_ command: UISceneCommand, operation: () throws -> Void) throws {
        try validate(command: command)
        guard phase == .ready, activated, admitted != nil, parentCommand == nil else {
            retire()
            throw UIRouteError(.staleState, "public_parent_already_applied")
        }
        parentCommand = command
        phase = .applyingParent
        do {
            try operation()
            guard phase == .applyingParent else {
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
            originalEffectStarted = true
            phase = .parentApplied
        } catch {
            phase = .retired
            throw error
        }
    }

    func applyOriginalSelection(_ command: UISceneCommand, operation: () throws -> Void) throws {
        try validate(command: command)
        guard phase == .parentApplied, parentCommand == command else {
            retire()
            throw UIRouteError(.staleState, "public_parent_selection_out_of_order")
        }
        phase = .applyingSelection
        do {
            // This is the SAME original prepared command, after the original
            // Core's one-use terminal-selection authorization. No new grant.
            try operation()
            guard phase == .applyingSelection else {
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
            phase = .applied
        } catch {
            phase = .retired
            throw error
        }
    }

    func retire() { phase = .retired }
}

/// One stable forwarding object per original Registration lifetime. Both the
/// original session and its optional request are weak: registration still owns
/// the session, and only the bounded public call owns its transient predicate.
/// All default protocol operations delegate to the original native owner.
@MainActor private final class MaktabahNativePublicInvocationDriver: NativeParentSelectionSceneDriver {
    let sceneID: UIStableID
    private weak var original: (any NativeParentSelectionSceneDriver)?
    private weak var retained: MaktabahNativePublicInvocation?
    private var retainedRequestID: UUID?
    private var retired = false

    init(original: any NativeParentSelectionSceneDriver) {
        self.original = original; sceneID = original.sceneID
    }

    func retain(_ value: MaktabahNativePublicInvocation) throws {
        guard !retired, original != nil, retainedRequestID == nil, retained == nil,
              value.sceneID == sceneID else {
            throw UIRouteError(.unavailable, "public_invocation_owner_busy")
        }
        retainedRequestID = value.invocation.requestId
        retained = value
    }

    func release(_ value: MaktabahNativePublicInvocation) {
        guard retained === value, retainedRequestID == value.invocation.requestId else { return }
        (original as? any MaktabahNativeOriginalEffectSceneDriver)?
            .releaseOriginalPublicEffect(requestID: value.invocation.requestId)
        value.retire(); retained = nil; retainedRequestID = nil
    }

    func retire() {
        retired = true
        if let retainedRequestID {
            (original as? any MaktabahNativeOriginalEffectSceneDriver)?
                .releaseOriginalPublicEffect(requestID: retainedRequestID)
        }
        retained?.retire(); retained = nil; retainedRequestID = nil
    }

    func bindCoreReader(_ reader: ActionOpenReaderCommand) throws {
        // Preserve every existing caller that has no new retained public
        // invocation. Only the exact current request can use this additive hook.
        guard let retainedRequestID else { return }
        guard !retired, let original, original.sceneID == sceneID,
              reader.sceneID == sceneID.rawValue,
              reader.invocation.requestId == retainedRequestID,
              let retained, retained.invocation.requestId == retainedRequestID else {
            throw UIRouteError(.staleState, "public_reader_invocation_changed")
        }
        try retained.bindCoreReader(reader)
    }

    private func owner(for command: UISceneCommand) throws -> any NativeParentSelectionSceneDriver {
        guard !retired, let original, original.sceneID == sceneID else {
            throw UIRouteError(.staleState, "scene_lifetime_changed")
        }
        if let retainedRequestID {
            guard let retained, retained.invocation.requestId == retainedRequestID else {
                throw UIRouteError(.staleState, "public_invocation_retired")
            }
            try retained.validate(command: command)
        }
        return original
    }

    func validateSurface(_ command: UISceneCommand) throws {
        let original = try owner(for: command)
        try original.validateSurface(command)
        _ = try owner(for: command)
    }

    func beginObservation(_ command: UISceneCommand) throws {
        let original = try owner(for: command)
        let effects = original as? any MaktabahNativeOriginalEffectSceneDriver
        var began = false
        do {
            if let retained, let effects {
                try retained.bindOriginalEffects(command)
                try effects.retainOriginalPublicEffect(command,
                    validateBeforeEffect: { [weak retained] in
                        guard let retained else { throw UIRouteError(.staleState, "public_invocation_retired") }
                        try retained.validateOriginalEffect(command, consume: false)
                    }, beforeEffect: { [weak retained] in
                        guard let retained else { throw UIRouteError(.staleState, "public_invocation_retired") }
                        try retained.validateOriginalEffect(command, consume: true)
                    })
            }
            try original.beginObservation(command); began = true
            _ = try owner(for: command)
        } catch {
            effects?.releaseOriginalPublicEffect(requestID: command.invocation.requestId)
            if began { original.endObservation(requestID: command.invocation.requestId) }
            throw error
        }
    }

    func apply(_ command: UISceneCommand) throws {
        let original = try owner(for: command)
        if let retained {
            try retained.apply(command) { try original.apply(command) }
        } else {
            try original.apply(command)
        }
    }

    func waitUntilVisible(_ command: UISceneCommand) async throws -> NativeSurfaceState {
        let original = try owner(for: command)
        let actual = try await original.waitUntilVisible(command)
        _ = try owner(for: command)
        return actual
    }

    func endObservation(requestID: UUID) {
        // Cleanup must still reach the original owner after cancellation,
        // revocation or unmount; it never needs a fresh source authorization.
        (original as? any MaktabahNativeOriginalEffectSceneDriver)?
            .releaseOriginalPublicEffect(requestID: requestID)
        original?.endObservation(requestID: requestID)
    }

    func originalParentSelectionKind(for command: UISceneCommand) throws -> UIOriginalParentSelectionKind? {
        let original = try owner(for: command)
        let kind = try original.originalParentSelectionKind(for: command)
        _ = try owner(for: command)
        return kind
    }

    func applyOriginalParent(_ command: UISceneCommand) throws {
        let original = try owner(for: command)
        if let retained {
            try retained.applyOriginalParent(command) { try original.applyOriginalParent(command) }
        } else {
            try original.applyOriginalParent(command)
        }
    }

    func waitUntilOriginalParentReady(_ command: UISceneCommand) async throws -> NativeOriginalParentObservation {
        let original = try owner(for: command)
        let actual = try await original.waitUntilOriginalParentReady(command)
        _ = try owner(for: command)
        return actual
    }

    func validateOriginalParent(_ observation: NativeOriginalParentObservation, for command: UISceneCommand) throws {
        let original = try owner(for: command)
        try original.validateOriginalParent(observation, for: command)
        _ = try owner(for: command)
    }

    func applyOriginalSelection(_ command: UISceneCommand) throws {
        let original = try owner(for: command)
        if let retained {
            try retained.applyOriginalSelection(command) { try original.applyOriginalSelection(command) }
        } else {
            try original.applyOriginalSelection(command)
        }
    }
}
// END ORIGINAL PUBLIC INVOCATION FENCE

extension MaktabahNativeSceneSession: MaktabahNativeOriginalEffectSceneDriver {}

/// Only forwards Core's original, opaque, one-use reader command to its
/// retained native owner. It cannot create grants, resolve or mint receipts.
@MainActor private final class MaktabahNativeReaderCommandSink: ActionCommentaryUICommandSink, ActionNoteDraftUICommandSink, ActionSearchResultsUICommandSink {

    var searchResultsAvailable: (@MainActor @Sendable (String) -> Bool)?
    func canOpenSearchResults(in sceneID: String) -> Bool { searchResultsAvailable?(sceneID) == true }
    var prepareSearch: (@MainActor (ActionSearchResultsQuery, ActionExecutionContext, ActionPortInvocation) async throws -> Void)?
    var deliverSearch: (@MainActor (ActionOpenSearchResultsCommand) async throws -> ActionSearchResultsAcknowledgement)?
    var completeSearch: (@MainActor (ActionOpenSearchResultsCommand, ActionSearchResultsReceipt) throws -> Void)?
    func prepareSearchResults(_ query: ActionSearchResultsQuery, context: ActionExecutionContext,
                              invocation: ActionPortInvocation) async throws {
        guard let prepareSearch else { throw ActionPortError.unavailable }
        try await prepareSearch(query, context, invocation)
    }
    func openSearchResults(_ command: ActionOpenSearchResultsCommand) async throws -> ActionSearchResultsAcknowledgement {
        guard let deliverSearch else { throw ActionPortError.unavailable }
        return try await deliverSearch(command)
    }
    func validateSearchResultsCompletion(_ command: ActionOpenSearchResultsCommand, receipt: ActionSearchResultsReceipt) throws {
        guard let completeSearch else { throw ActionPortError.unavailable }
        try completeSearch(command, receipt)
    }

    var deliver: (@MainActor @Sendable (ActionOpenReaderCommand) async throws -> ActionUIAcknowledgement)?
    var prepareCommentary: (@MainActor @Sendable (ActionReaderDestination, ActionExecutionContext, ActionPortInvocation) async throws -> Void)?
    var noteDraftAvailable: (@MainActor @Sendable (String) -> Bool)?
    var prepareNote: (@MainActor @Sendable (ActionNoteDraftRequest, ActionExecutionContext, ActionPortInvocation) async throws -> Void)?
    var presentNote: (@MainActor @Sendable (ActionPrepareNoteDraftCommand) async throws -> ActionNoteDraftAcknowledgement)?
    var validateNote: (@MainActor @Sendable (ActionNoteDraftReceipt, ActionPortInvocation) throws -> Void)?
    func canPrepareNoteDraft(in sceneID: String) -> Bool { noteDraftAvailable?(sceneID) == true }
    func prepareNoteDraft(_ draft: ActionNoteDraftRequest, context: ActionExecutionContext,
                          invocation: ActionPortInvocation) async throws {
        guard let prepareNote else { throw ActionPortError.unavailable }
        try await prepareNote(draft, context, invocation)
    }
    func presentNoteDraft(_ command: ActionPrepareNoteDraftCommand) async throws -> ActionNoteDraftAcknowledgement {
        guard let presentNote else { throw ActionPortError.unavailable }
        return try await presentNote(command)
    }
    func validateNoteDraftCompletion(_ receipt: ActionNoteDraftReceipt, invocation: ActionPortInvocation) throws {
        guard let validateNote else { throw ActionPortError.unavailable }
        try validateNote(receipt, invocation)
    }
    func prepareCommentaryReader(_ destination: ActionReaderDestination, context: ActionExecutionContext,
                                 invocation: ActionPortInvocation) async throws {
        guard let prepareCommentary else { throw ActionPortError.unavailable }
        try await prepareCommentary(destination, context, invocation)
    }
    func open(_ command: ActionOpenReaderCommand) async throws -> ActionUIAcknowledgement {
        guard let deliver else { throw ActionPortError.unavailable }
        return try await deliver(command)
    }
}

#if DEBUG
/// Explicit local acceptance trigger only. Production actions still run through
/// the original Composition -> Core -> Registry -> native owner and witnesses.
/// Each test provides a unique UUID and its own file in this app's Documents.
@MainActor struct MaktabahNativeActionAcceptanceProbe {
    let kind: String
    let token: UUID
    private let documents: URL

    init?(kind: String) {
        guard ["notes", "search", "commentary", "count", "journey-count-results",
               "journey-commentary-draft", "journey-catalog-stop",
               "search-continuation-hit", "search-continuation-page",
               "search-public-hit", "search-public-page"].contains(kind) else { return nil }
        let args = ProcessInfo.processInfo.arguments
        func value(_ key: String) -> String? {
            guard let i = args.firstIndex(of: key), args.indices.contains(i + 1) else { return nil }
            return args[i + 1]
        }
        guard OtzariaDataProfileRegistry.activeProfileID == "miniTest10",
              UUID(uuidString: UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace") ?? "") != nil,
              value("-nativeActionAcceptanceKind") == kind,
              let raw = value("-nativeActionAcceptanceToken"), let token = UUID(uuidString: raw),
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        self.kind = kind; self.token = token; self.documents = documents
    }
    func argument(_ key: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: key), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }
    func json<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    private var stem: String { "native-action-\(kind)-\(token.uuidString)" }
    private var trigger: URL { documents.appendingPathComponent(stem + "-trigger.txt") }
    private var result: URL { documents.appendingPathComponent(stem + "-result.json") }
    var hasResult: Bool { FileManager.default.fileExists(atPath: result.path) }

    func consumeTrigger() throws -> Bool {
        guard !FileManager.default.fileExists(atPath: result.path),
              FileManager.default.fileExists(atPath: trigger.path) else { return false }
        let attributes = try FileManager.default.attributesOfItem(atPath: trigger.path)
        guard (attributes[.size] as? NSNumber)?.intValue == token.uuidString.utf8.count,
              try String(contentsOf: trigger, encoding: .utf8) == token.uuidString else { return false }
        try FileManager.default.removeItem(at: trigger)
        return true
    }
    func write(phase: String = "result", payload: [String: Any]) throws {
        guard phase == "result" || phase == "closed" else { throw ProbeError.invalidPhase }
        let destination = documents.appendingPathComponent(stem + "-" + phase + ".json")
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        let bytes = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        try bytes.write(to: destination, options: .atomic)
    }
    private enum ProbeError: Error { case invalidPhase }
}

// These DEBUG calls are opt-in for the exact disposable miniTest10 fixture.
// They invoke production entry points and observe original owners; they cannot
// supply a resolver answer, render text, mutate a receipt or save an Annotation.
extension MaktabahNativeRoutingComposition {
    private func actionAcceptanceSession(manager: iOSNavigationManager) -> MaktabahNativeSceneSession? {
        let matches = scenes.values.filter { $0.managerID == ObjectIdentifier(manager) }
        guard matches.count == 1, let session = matches.first?.session,
              session.mounted, session.foreground else { return nil }
        return session
    }

    func runNoteDraftAcceptanceProbe(manager: iOSNavigationManager, reader: ReaderViewModel,
                                    currentDraft: @escaping @MainActor () -> Annotation?) async {
        guard let probe = MaktabahNativeActionAcceptanceProbe(kind: "notes") else { return }
        do {
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                if MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                   let session = actionAcceptanceSession(manager: manager), session.canPrepareNoteDraft(),
                   AnnotationRepository.shared.db != nil, let locator = reader.selectedSegmentLocator,
                   try probe.consumeTrigger() {
                    let ref = try ActionAppIdentityBridge.actionRef(locator)
                    let original = try AnnotationRepository.shared.loadAllAnnotations()
                    let proposal = "טיוטה ללא שמירה \(probe.token.uuidString)"
                    let result = try await prepareNoteDraft(locator: ref, proposedText: proposal, manager: manager)
                    let draft = currentDraft()
                    var payload: [String: Any] = [
                        "coreResult": try probe.json(result),
                        "originalStoreUnchanged": try AnnotationRepository.shared.loadAllAnnotations() == original,
                        "originalUnsavedEditor": draft != nil && draft?.id == nil,
                        "originalEditorOwnsProposal": draft?.note == proposal,
                        "processID": ProcessInfo.processInfo.processIdentifier,
                    ]
                    if let actual = draft?.backendLocator {
                        payload["originalDraftLocator"] = try probe.json(ActionAppIdentityBridge.actionRef(actual))
                    }
                    try probe.write(payload: payload)
                    // Only UITest's actual Cancel button dismisses the editor.
                    // Binding=nil alone is insufficient; await original onDismiss.
                    for _ in 0..<300 {
                        try Task.checkCancellation()
                        if currentDraft() == nil, session.isPresentationReady {
                            try probe.write(phase: "closed", payload: [
                                "originalStoreUnchanged": try AnnotationRepository.shared.loadAllAnnotations() == original,
                                "originalEditorDismissed": true,
                                "originalSceneReady": session.mounted && session.foreground && session.isPresentationReady,
                            ])
                            return
                        }
                        try await Task.sleep(for: .milliseconds(100))
                    }
                    try probe.write(phase: "closed", payload: ["probeError": "original_editor_dismissal_not_observed"])
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "original_note_source_or_trigger_not_ready"])
        } catch is CancellationError {
            // An unmounted inactive reader must not overwrite the active owner's proof.
        } catch {
            try? probe.write(payload: ["probeError": "note_action_failed", "errorType": String(describing: type(of: error))])
        }
    }

    func runSearchResultsAcceptanceProbe(manager: iOSNavigationManager) async {
        for kind in ["search-continuation-hit", "search-continuation-page"] {
            if let probe = MaktabahNativeActionAcceptanceProbe(kind: kind) {
                await runSearchContinuationAcceptanceProbe(probe, manager: manager)
                return
            }
        }
        guard let probe = MaktabahNativeActionAcceptanceProbe(kind: "search") else { return }
        do {
            guard let text = probe.argument("-nativeActionAcceptanceQuery"), !text.isEmpty else {
                try probe.write(payload: ["probeError": "missing_independent_query"]); return
            }
            let query = try ActionSearchResultsQuery(.init(backend: .otzaria, text: text))
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                if manager.currentMode == .search,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   try probe.consumeTrigger() {
                    let session = manager.unifiedSearchSession
                    let before = session.submissionRevision
                    let result = try await openSearchResults(query: query, manager: manager)
                    let rows: [[String: Any]] = try session.results.prefix(20).map { item in
                        var row: [String: Any] = ["stableID": item.stableID]
                        if let locator = item.backendLocator {
                            row["locator"] = try probe.json(ActionAppIdentityBridge.actionRef(locator))
                        }
                        return row
                    }
                    var payload: [String: Any] = [
                        "coreResult": try probe.json(result),
                        "originalQuery": session.query,
                        "originalSubmissionBefore": before,
                        "originalSubmissionAfter": session.submissionRevision,
                        "originalHasSubmitted": session.hasSubmitted,
                        "originalIsSearching": session.isSearching,
                        "originalResultsAreDirty": session.resultsAreDirty,
                        "originalBookIDs": session.selectedBookIds.sorted(),
                        "originalRows": rows,
                        "processID": ProcessInfo.processInfo.processIdentifier,
                    ]
                    if let error = session.errorMessage { payload["originalError"] = error }
                    try probe.write(payload: payload)
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "original_search_scene_or_trigger_not_ready"])
        } catch is CancellationError {
        } catch {
            try? probe.write(payload: ["probeError": "search_action_failed", "errorType": String(describing: type(of: error))])
        }
    }


    /// Disposable miniTest10 acceptance caller only. It grants read access to
    /// the actual current Reader work, then uses the public Core contract.
    /// The registry, managed coverage policy, cached-engine lease and original
    /// Rust analyzer remain production code; this probe cannot open an index.
    private func runOccurrenceCountAcceptanceProbe(_ probe: MaktabahNativeActionAcceptanceProbe,
                                                    manager: iOSNavigationManager,
                                                    reader: ReaderViewModel) async {
        do {
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                let search = manager.unifiedSearchSession
                if manager.currentMode == .viewer,
                   MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   search.hasSubmitted, !search.isSearching, !search.resultsAreDirty,
                   search.errorMessage == nil, search.query == "אברהם",
                   search.selectedBookIds.isEmpty, !search.results.isEmpty,
                   let locator = reader.selectedSegmentLocator, try probe.consumeTrigger() {
                    guard let entry = scenes[scene.sceneID], entry.session === scene else {
                        throw UIRouteError(.staleState, "count_acceptance_scene_changed")
                    }
                    let ref = try ActionAppIdentityBridge.actionRef(locator)
                    let source = try hanlinSource(sceneID: scene.sceneID, entry: entry)
                    guard ref.backend == .otzaria, ref.workKey == "book:1", source.backend.backend == .otzaria else {
                        throw UIRouteError(.unavailable, "count_acceptance_original_work_required")
                    }
                    let context = ActionExecutionContext(
                        subjectID: "maktabah.acceptance.count:" + probe.token.uuidString,
                        correlationID: probe.token, origin: .inApp,
                        allowedBackends: [.otzaria], contentRights: [.otzaria],
                        scopes: [.discovery, .contentRead],
                        allowedWorkKeys: [.otzaria: [ref.workKey]],
                        foregroundSceneID: scene.sceneID.rawValue, maxActions: 3)
                    try issue(context, sceneID: scene.sceneID)
                    defer { finish(context, sceneID: scene.sceneID) }
                    let submission = search.submissionRevision
                    let originalRows = search.results.map(\.stableID)
                    func requireSameOriginalSource() throws {
                        try Task.checkCancellation()
                        guard contexts[scene.sceneID] == context,
                              let live = scenes[scene.sceneID], live.session === scene,
                              manager.currentMode == .viewer,
                              MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                              try hanlinSource(sceneID: scene.sceneID, entry: live) == source,
                              let current = reader.selectedSegmentLocator,
                              try ActionAppIdentityBridge.actionRef(current) == ref,
                              search.query == "אברהם", search.submissionRevision == submission,
                              search.hasSubmitted, !search.isSearching, !search.resultsAreDirty,
                              search.errorMessage == nil, search.selectedBookIds.isEmpty,
                              search.results.map(\.stableID) == originalRows else {
                            throw UIRouteError(.staleState, "count_acceptance_original_source_changed")
                        }
                    }
                    let work = ActionWorkRef(backend: ref.backend, workKey: ref.workKey)
                    func request(text: String, id: UUID = UUID()) throws -> ActionRequest {
                        .init(requestId: id, action: "search.countOccurrences", arguments: [
                            "text": .string(text), "scopeWorkRefs": try .encoded([work]),
                            "matchMode": .string("exact"), "countUnit": .string("matching_occurrences"),
                        ], expectedBackend: source.backend.backend, expectedGeneration: source.backend.generation,
                           requestedPresentation: .headless, deadlineMs: 10_000)
                    }
                    let countRequest = try request(text: "אברהם", id: probe.token)
                    let result = await core.execute(countRequest, context: context)
                    try requireSameOriginalSource()
                    // The original analyzer, not a whitespace check in this
                    // caller, must refuse two analyzed tokens without a scalar.
                    let unsupportedRequest = try request(text: "אברהם שלום")
                    let unsupported = await core.execute(unsupportedRequest, context: context)
                    try requireSameOriginalSource()
                    let cancelledRequest = try request(text: "אברהם")
                    // Both statements run on MainActor before the child can
                    // enter Core. This proves pre-cancelled admission only;
                    // it is not an in-flight engine cancellation assertion.
                    let cancelledTask = Task { @MainActor in
                        await self.core.execute(cancelledRequest, context: context)
                    }
                    cancelledTask.cancel()
                    let cancelled = await cancelledTask.value
                    try requireSameOriginalSource()
                    try probe.write(payload: [
                        "coreRequest": try probe.json(countRequest), "coreResult": try probe.json(result),
                        "unsupportedRequest": try probe.json(unsupportedRequest),
                        "unsupportedResult": try probe.json(unsupported),
                        "preCancelledRequest": try probe.json(cancelledRequest),
                        "preCancelledResult": try probe.json(cancelled),
                        "originalReaderLocator": try probe.json(ref),
                        "originalSourceUnchanged": true,
                        "originalBackendGeneration": source.backend.generation,
                        "originalSearchQuery": search.query,
                        "originalSearchSubmission": submission,
                        "originalSearchHasSubmitted": search.hasSubmitted,
                        "originalSearchIsSearching": search.isSearching,
                        "originalSearchResultsAreDirty": search.resultsAreDirty,
                        "originalSearchBookIDs": search.selectedBookIds.sorted(),
                        "originalSearchRowIDs": originalRows,
                        "originalSearchUnchanged": true,
                        "processID": ProcessInfo.processInfo.processIdentifier,
                    ])
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "original_count_source_or_search_or_trigger_not_ready"])
        } catch is CancellationError {
            // An inactive Reader cannot publish another owner's result.
        } catch {
            try? probe.write(payload: ["probeError": "count_action_failed",
                                      "errorType": String(describing: type(of: error))])
        }
    }

    /// Only the explicitly launched disposable fixture can invoke this caller.
    /// The live one-work read authority is local to this invocation; it neither
    /// alters production discovery nor issues a Hanlin/model content grant.
    private func runSemanticCountResultsAcceptanceProbe(_ probe: MaktabahNativeActionAcceptanceProbe,
                                                        manager: iOSNavigationManager,
                                                        reader: ReaderViewModel) async {
        do {
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                let search = manager.unifiedSearchSession
                if manager.currentMode == .viewer,
                   MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   search.hasSubmitted, !search.isSearching, !search.resultsAreDirty,
                   search.errorMessage == nil, search.query == "אברהם",
                   search.selectedBookIds.isEmpty, !search.results.isEmpty,
                   let locator = reader.selectedSegmentLocator,
                   let tabID = manager.activeTabId, try probe.consumeTrigger() {
                    // As in the original commentary probe, this explicit request
                    // belongs to Composition when its source View disappears.
                    await Task { @MainActor in
                        do {
                            guard let entry = self.scenes[scene.sceneID], entry.session === scene else {
                                throw ActionPortError.staleState
                            }
                            let ref = try ActionAppIdentityBridge.actionRef(locator)
                            let source = try self.hanlinSource(sceneID: scene.sceneID, entry: entry)
                            guard ref.backend == .otzaria, ref.workKey == "book:1",
                                  source.backend.backend == .otzaria,
                                  let loaded = source.currentWorkReadSource,
                                  loaded.readerOwner == ObjectIdentifier(reader) else {
                                throw ActionPortError.unavailable
                            }
                            let read = ActionExecutionContext(
                                subjectID: "maktabah.acceptance.journey:" + probe.token.uuidString,
                                correlationID: probe.token, origin: .inApp,
                                allowedBackends: [.otzaria], contentRights: [.otzaria],
                                scopes: [.discovery, .contentRead],
                                allowedWorkKeys: [.otzaria: [ref.workKey]],
                                foregroundSceneID: scene.sceneID.rawValue, maxActions: 1)
                            let query = ActionOccurrenceQuery(backend: ref.backend, text: "אברהם",
                                scopeWorkRefs: [.init(backend: ref.backend, workKey: ref.workKey)])
                            let submission = search.submissionRevision
                            var authorityObservations = 0
                            var authorityAfterSearch = 0
                            let observeRead: @MainActor () throws -> ActionExecutionContext = { [self] in
                                try Task.checkCancellation()
                                guard let live = scenes[scene.sceneID], live.session === scene,
                                      scene.mounted, scene.foreground,
                                      manager.activeTabId == tabID else { throw ActionPortError.staleState }
                                let tabs = manager.openTabs.filter { $0.id == tabID }
                                guard tabs.count == 1, tabs[0].viewModel === reader,
                                      reader.contentLoadCoordinator.currentRequestToken() == loaded.requestToken,
                                      reader.currentDestination == loaded.requested,
                                      reader.backendSection?.locator == loaded.loaded.sectionLocator,
                                      reader.selectedSegmentLocator == locator,
                                      case .loaded = reader.state else { throw ActionPortError.staleState }
                                let observed = try hanlinSource(sceneID: scene.sceneID, entry: live)
                                guard observed.backend == source.backend, observed.source == source.source,
                                      observed.epoch == source.epoch, observed.projection == source.projection,
                                      observed.locale == source.locale else { throw ActionPortError.staleState }
                                authorityObservations += 1
                                if manager.currentMode == .search { authorityAfterSearch += 1 }
                                return read
                            }
                            let journey = try await self.countThenOpenSearchResults(
                                query: query, manager: manager, readAuthority: observeRead)
                            let rows: [[String: Any]] = try search.results.prefix(20).map { item in
                                var row: [String: Any] = ["stableID": item.stableID]
                                if let actual = item.backendLocator {
                                    row["locator"] = try probe.json(ActionAppIdentityBridge.actionRef(actual))
                                }
                                return row
                            }
                            var payload: [String: Any] = [
                                "plannedActions": journey.plannedActions,
                                "steps": try probe.json(journey.steps),
                                "journeyComplete": journey.isComplete,
                                "originalReaderLocator": try probe.json(ref),
                                "originalBackendGeneration": source.backend.generation,
                                "readAuthorityObservations": authorityObservations,
                                "readAuthorityAfterSearch": authorityAfterSearch,
                                "originalQuery": search.query,
                                "originalExactScope": search.scope == .exact,
                                "originalSort": search.otzariaOrder.rawValue,
                                "originalSubmissionBefore": submission,
                                "originalSubmissionAfter": search.submissionRevision,
                                "originalHasSubmitted": search.hasSubmitted,
                                "originalIsSearching": search.isSearching,
                                "originalResultsAreDirty": search.resultsAreDirty,
                                "originalBookIDs": search.selectedBookIds.sorted(),
                                "originalModelBookIDs": manager.searchViewModel.selectedBookIds.sorted(),
                                "originalRows": rows,
                                "processID": ProcessInfo.processInfo.processIdentifier,
                            ]
                            if let error = search.errorMessage { payload["originalError"] = error }
                            try probe.write(payload: payload)
                        } catch {
                            try? probe.write(payload: ["probeError": "semantic_count_results_failed",
                                "errorType": String(describing: type(of: error))])
                        }
                    }.value
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "semantic_count_source_or_trigger_not_ready"])
        } catch is CancellationError {
        } catch {
            try? probe.write(payload: ["probeError": "semantic_count_probe_failed"])
        }
    }

    private func runSemanticCommentaryDraftAcceptanceProbe(_ probe: MaktabahNativeActionAcceptanceProbe,
                                                           manager: iOSNavigationManager,
                                                           reader: ReaderViewModel) async {
        do {
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                if MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   AnnotationRepository.shared.db != nil,
                   let base = reader.selectedSegmentLocator, try probe.consumeTrigger() {
                    await Task { @MainActor in
                        do {
                            let ref = try ActionAppIdentityBridge.actionRef(base)
                            let original = try AnnotationRepository.shared.loadAllAnnotations()
                            let proposal = "טיוטת מסע \(probe.token.uuidString)"
                            let journey: ActionSemanticJourneyResult
                            var intentReceipts: [UISceneReceipt] = []
                            if probe.kind == "journey-catalog-stop" {
                                guard let work = probe.argument("-nativeActionAcceptanceBaseWorkQuery"),
                                      let section = probe.argument("-nativeActionAcceptanceSection"),
                                      let commentary = probe.argument("-nativeActionAcceptanceCommentaryQuery") else {
                                    throw ActionPortError.invalidResponse
                                }
                                journey = try await self.resolveCommentaryThenPrepareDraft(
                                    backend: ref.backend, baseWorkQuery: work, section: section,
                                    commentaryQuery: commentary, proposedText: proposal, manager: manager)
                            } else {
                                guard let target = probe.argument("-nativeActionAcceptanceTargetWorkKey"),
                                      let service = self.acceptanceReaderIntentService,
                                      self.semanticIntentAcceptanceObserver == nil else {
                                    throw ActionPortError.invalidResponse
                                }
                                let windows = try self.intentRootEntities().filter {
                                    $0.destination.rawValue == "native.library" && $0.sceneID == scene.sceneID
                                        && $0.backend == ref.backend
                                }
                                guard windows.count == 1, let window = windows.first else { throw ActionPortError.staleState }
                                let baseWork = try NativeReaderIntentService.Work(reference:
                                    .init(backend: ref.backend, workKey: ref.workKey, catalogRevision: ref.catalogRevision), title: "")
                                let location = try NativeReaderIntentService.Location(reference: ref, title: "")
                                let targetWork = ActionWorkRef(backend: ref.backend, workKey: target)
                                let commentary = try NativeReaderIntentService.Work(reference: targetWork, title: "")
                                var observed: ActionSemanticJourneyResult?
                                var duplicateObservation = false
                                self.semanticIntentAcceptanceObserver = { request, result, receipts in
                                    guard request.locator == ref, request.windowIdentifier == window.id,
                                          let draft = request.commentaryDraft, draft.workRef == targetWork,
                                          draft.proposedText.utf8.elementsEqual(proposal.utf8) else { return }
                                    if observed != nil { duplicateObservation = true; return }
                                    observed = result; intentReceipts = receipts
                                }
                                defer { self.semanticIntentAcceptanceObserver = nil }
                                // This is the exact instance registered with AppDependencyManager.
                                // It re-resolves both entities and uses the production intent host.
                                let acknowledgement = try await service.open(workIdentifier: baseWork.id,
                                    locationIdentifier: location.id, windowIdentifier: window.id, newTab: true,
                                    commentaryWorkIdentifier: commentary.id, proposedText: proposal)
                                try NativeIntentOutcome.requireVisibleAcknowledgement(acknowledgement)
                                guard !duplicateObservation, let observed, intentReceipts.count == 2,
                                      case .acknowledged(let final) = acknowledgement,
                                      intentReceipts.last == final else { throw ActionPortError.invalidResponse }
                                journey = observed
                            }
                            let currentReader = MaktabahNativeInspectorBinding.currentReader(in: manager)
                            let editor = currentReader.flatMap { scene.noteDraftAcceptanceState(reader: $0) }
                            let draft = editor?.draft
                            var payload: [String: Any] = [
                                "plannedActions": journey.plannedActions,
                                "steps": try probe.json(journey.steps),
                                "journeyComplete": journey.isComplete,
                                "originalBaseLocator": try probe.json(ref),
                                "originalStoreUnchanged": try AnnotationRepository.shared.loadAllAnnotations() == original,
                                "originalEditorOwnerObserved": editor != nil,
                                "originalUnsavedEditor": draft != nil && draft?.id == nil,
                                "originalEditorOwnsProposal": draft?.note == proposal,
                                "originalEditorPresentationActive": editor?.presentationActive == true,
                                "processID": ProcessInfo.processInfo.processIdentifier,
                            ]
                            if probe.kind == "journey-commentary-draft" {
                                payload["productionConsumer"] = "NativeReaderIntentService.open"
                                payload["appIntentsSystemExecution"] = "NOT_RUN"
                                payload["nativeReceiptRequestIDs"] = intentReceipts.map { $0.requestId.uuidString }
                                payload["nativeReceiptSceneIDs"] = intentReceipts.map { $0.sceneID.rawValue }
                            }
                            if let actual = draft?.backendLocator {
                                payload["originalDraftLocator"] = try probe.json(ActionAppIdentityBridge.actionRef(actual))
                            }
                            try probe.write(payload: payload)
                            guard journey.isComplete, let currentReader, let editor, draft != nil else { return }
                            // Only the real UITest Cancel button closes the original
                            // editor. Unknown/replaced ownership can never certify nil.
                            for _ in 0..<300 {
                                try Task.checkCancellation()
                                if let observed = scene.noteDraftAcceptanceState(reader: currentReader),
                                   observed.ownerID == editor.ownerID, observed.draft == nil,
                                   !observed.presentationActive, scene.isPresentationReady {
                                    try probe.write(phase: "closed", payload: [
                                        "originalStoreUnchanged": try AnnotationRepository.shared.loadAllAnnotations() == original,
                                        "originalEditorDismissed": true,
                                        "originalSceneReady": scene.mounted && scene.foreground && scene.isPresentationReady,
                                        "originalEditorOwnerUnchanged": true,
                                    ])
                                    return
                                }
                                try await Task.sleep(for: .milliseconds(100))
                            }
                            try probe.write(phase: "closed", payload: ["probeError": "semantic_original_editor_dismissal_not_observed"])
                        } catch {
                            try? probe.write(payload: ["probeError": "semantic_commentary_draft_failed",
                                "errorType": String(describing: type(of: error))])
                        }
                    }.value
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "semantic_commentary_source_or_trigger_not_ready"])
        } catch is CancellationError {
        } catch {
            try? probe.write(payload: ["probeError": "semantic_commentary_probe_failed"])
        }
    }

    func runCommentaryAcceptanceProbe(manager: iOSNavigationManager, reader: ReaderViewModel) async {
        if let probe = MaktabahNativeActionAcceptanceProbe(kind: "journey-count-results") {
            await runSemanticCountResultsAcceptanceProbe(probe, manager: manager, reader: reader)
            return
        }
        for kind in ["journey-commentary-draft", "journey-catalog-stop"] {
            if let probe = MaktabahNativeActionAcceptanceProbe(kind: kind) {
                await runSemanticCommentaryDraftAcceptanceProbe(probe, manager: manager, reader: reader)
                return
            }
        }
        if let probe = MaktabahNativeActionAcceptanceProbe(kind: "count") {
            await runOccurrenceCountAcceptanceProbe(probe, manager: manager, reader: reader)
            return
        }
        guard let probe = MaktabahNativeActionAcceptanceProbe(kind: "commentary") else { return }
        do {
            guard let workKey = probe.argument("-nativeActionAcceptanceTargetWorkKey") else {
                try probe.write(payload: ["probeError": "missing_source_commentary_work"]); return
            }
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                if MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   let base = reader.selectedSegmentLocator, try probe.consumeTrigger() {
                    let ref = try ActionAppIdentityBridge.actionRef(base)
                    // The action changes the active tab. This explicit local
                    // request belongs to the composition, not the disappearing
                    // source View's task. Core owns its normal bounded lifetime.
                    await Task { @MainActor in
                        do {
                            let result = try await self.openCommentary(baseLocator: ref,
                                workRef: .init(backend: ref.backend, workKey: workKey), manager: manager)
                            try probe.write(payload: [
                                "coreResult": try probe.json(result),
                                "originalBaseLocator": try probe.json(ref),
                                "processID": ProcessInfo.processInfo.processIdentifier,
                            ])
                        } catch {
                            try? probe.write(payload: ["probeError": "commentary_action_failed",
                                "errorType": String(describing: type(of: error))])
                        }
                    }.value
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "original_commentary_source_or_trigger_not_ready"])
        } catch is CancellationError {
        } catch {
            try? probe.write(payload: ["probeError": "commentary_probe_failed"])
        }
    }
}

// One DEBUG invocation per process. This slot holds only the actual returned
// value and evidence metadata; it has no executable authority or UI reference.
// Retention precedes every fallible serialization/write and lasts for the
// process, including when the diagnostic cannot persist its checkpoint.
@MainActor
private final class MaktabahNativeSearchContinuationProbeReturn {
    private static var retained: MaktabahNativeSearchContinuationProbeReturn?
    private enum RetentionError: Error { case alreadyInvoked, alreadyReturned, invalidKind }
    let kind: String
    let token: UUID
    private(set) var returned: ActionSearchContinuationOutcome?
    private(set) var checkpointReference: [String: Any]?

    private init(kind: String, token: UUID) { self.kind = kind; self.token = token }

    static func reserve(kind: String, token: UUID) throws -> MaktabahNativeSearchContinuationProbeReturn {
        guard ["search-continuation-hit", "search-continuation-page"].contains(kind) else {
            throw RetentionError.invalidKind
        }
        guard retained == nil else { throw RetentionError.alreadyInvoked }
        let entry = MaktabahNativeSearchContinuationProbeReturn(kind: kind, token: token)
        retained = entry
        return entry
    }

    // Both closures only project/write evidence. Neither is a source validator,
    // a grant, an operation chooser, or a fallback executor.
    func publish(_ actualReturn: ActionSearchContinuationOutcome,
                 checkpoint: (ActionSearchContinuationOutcome) throws -> [String: Any],
                 envelope: ([String: Any]) throws -> Void) throws {
        guard returned == nil else { throw RetentionError.alreadyReturned }
        returned = actualReturn
        let reference = try checkpoint(actualReturn)
        checkpointReference = reference
        try envelope(reference)
    }
}

// DEBUG evidence only. This single process-lived slot stores an immutable
// return from the REAL public caller. It has no chooser, grant, source owner,
// trigger or executable fallback. Capture precedes all fallible projection.
@MainActor
private final class MaktabahNativePublicSearchProbeReturn {
    private static var retained: MaktabahNativePublicSearchProbeReturn?
    private enum RetentionError: Error { case invalidKind, alreadyCaptured, alreadyPublished }
    static var hasCaptured: Bool { retained != nil }
    let kind: String
    let token: UUID
    let request: NativeSearchContinuationIntentService.OpenRequest
    let execution: NativeSearchContinuationIntentService.Execution
    private(set) var checkpointReference: [String: Any]?
    private var attemptedPublication = false

    private init(kind: String, token: UUID, request: NativeSearchContinuationIntentService.OpenRequest,
                 execution: NativeSearchContinuationIntentService.Execution) {
        self.kind = kind; self.token = token; self.request = request; self.execution = execution
    }

    static func capture(kind: String, token: UUID, request: NativeSearchContinuationIntentService.OpenRequest,
                        execution: NativeSearchContinuationIntentService.Execution) throws -> MaktabahNativePublicSearchProbeReturn {
        let expected = request.target.reference.kind == .result ? "search-public-hit" : "search-public-page"
        guard kind == expected else { throw RetentionError.invalidKind }
        guard retained == nil else { throw RetentionError.alreadyCaptured }
        let value = MaktabahNativePublicSearchProbeReturn(kind: kind, token: token, request: request, execution: execution)
        retained = value
        return value
    }

    func publish(checkpoint: (NativeSearchContinuationIntentService.OpenRequest,
                              NativeSearchContinuationIntentService.Execution) throws -> [String: Any],
                 envelope: ([String: Any]) throws -> Void) throws {
        guard !attemptedPublication else { throw RetentionError.alreadyPublished }
        attemptedPublication = true
        let reference = try checkpoint(request, execution)
        checkpointReference = reference
        try envelope(reference)
    }
}

extension MaktabahNativeRoutingComposition {
    // This observer is reached ONLY after the actual public entry has returned
    // its typed execution. The old probe dispatcher never invokes these kinds.
    // A diagnostic failure must neither erase that return nor change it.
    private func recordPublicSearchContinuationEvidence(
        _ request: NativeSearchContinuationIntentService.OpenRequest,
        execution: NativeSearchContinuationIntentService.Execution
    ) {
        let kind = request.target.reference.kind == .result ? "search-public-hit" : "search-public-page"
        guard let probe = MaktabahNativeActionAcceptanceProbe(kind: kind),
              !probe.hasResult, !MaktabahNativePublicSearchProbeReturn.hasCaptured else { return }
        var captured: MaktabahNativePublicSearchProbeReturn?
        do {
            let retained = try MaktabahNativePublicSearchProbeReturn.capture(kind: kind, token: probe.token,
                request: request, execution: execution)
            captured = retained
            let evidence = MaktabahNativeSearchContinuationProbeEvidence(probe)
            try retained.publish(checkpoint: { request, actualExecution in
                try probe.writeSearchContinuationCheckpoint([
                    "schemaVersion": 1, "diagnosticToken": probe.token.uuidString, "probeKind": probe.kind,
                    "processID": ProcessInfo.processInfo.processIdentifier,
                    "publicRequest": try evidence.publicRequest(request),
                    "execution": try evidence.publicExecution(actualExecution)
                ])
            }, envelope: { checkpoint in
                try probe.write(payload: ["schemaVersion": 1, "diagnosticToken": probe.token.uuidString,
                    "probeKind": probe.kind, "processID": ProcessInfo.processInfo.processIdentifier,
                    "outcomeCheckpoint": checkpoint, "actualExecutionRetained": true,
                    "delivery": "original-public-entry-return", "triggerConsumed": false])
            })
        } catch {
            var failure: [String: Any] = ["schemaVersion": 1, "diagnosticToken": probe.token.uuidString,
                "probeKind": probe.kind, "processID": ProcessInfo.processInfo.processIdentifier,
                "probeError": "public_search_evidence_failed", "triggerConsumed": false,
                "actualExecutionRetained": captured != nil,
                "errorType": String(describing: type(of: error))]
            if let checkpoint = captured?.checkpointReference { failure["outcomeCheckpoint"] = checkpoint }
            else if captured != nil { failure["outcomeCheckpointError"] = "actual_execution_retained_but_checkpoint_incomplete" }
            try? probe.write(payload: failure)
        }
    }
}

// DEBUG acceptance projection only. It serializes the actual returned value;
// it cannot issue a grant, alter an original search or construct a UI witness.
@MainActor
private final class MaktabahNativeSearchContinuationProbeEvidence {
    private let probe: MaktabahNativeActionAcceptanceProbe
    private var blobs: Set<String> = []
    private var totalBytes = 0
    private enum EvidenceError: Error { case invalidKind, budget }

    init(_ probe: MaktabahNativeActionAcceptanceProbe) { self.probe = probe }

    private func optional<T>(_ value: T?) -> Any { value.map { $0 as Any } ?? NSNull() }

    // Original Data is retained losslessly outside the bounded JSON envelope.
    // Both filename and size are code-owned; no path is supplied by a caller.
    private func data(_ value: Data) throws -> [String: Any] {
        guard ["search-continuation-hit", "search-continuation-page", "search-public-hit", "search-public-page"].contains(probe.kind) else {
            throw EvidenceError.invalidKind
        }
        guard value.count <= 4 * 1024 * 1024 else { throw EvidenceError.budget }
        let digest = SHA256.hash(data: value).map { String(format: "%02x", $0) }.joined()
        if !blobs.contains(digest) {
            guard blobs.count < 512, totalBytes <= 8 * 1024 * 1024 - value.count else {
                throw EvidenceError.budget
            }
            try probe.writeSearchContinuationBlob(value, digest: digest)
            blobs.insert(digest); totalBytes += value.count
        }
        return ["sha256": digest, "bytes": value.count,
                "file": "native-action-\(probe.kind)-\(probe.token.uuidString)-data-\(digest).bin"]
    }

    private func nullableData(_ value: Data?) throws -> Any {
        if let value { return try data(value) }
        return NSNull()
    }

    func source(_ value: ActionSearchContinuationSource) throws -> [String: Any] {
        ["observationID": value.observationID.uuidString, "sceneID": value.sceneID,
         "snapshot": try probe.json(value.snapshot), "sessionID": value.sessionID.uuidString,
         "modelID": value.modelID.uuidString, "generation": value.generation,
         "sourceRevision": value.sourceRevision, "submissionRevision": value.submissionRevision,
         "cancellationRevision": value.cancellationRevision, "paginationRevision": value.paginationRevision,
         "pageRevision": value.pageRevision, "configuration": try data(value.configuration)]
    }

    func hit(_ value: ActionLoadedSearchHit) throws -> [String: Any] {
        ["token": value.token.uuidString, "stableID": value.stableID,
         "locator": optional(value.locator), "versionTitle": optional(value.versionTitle),
         "language": optional(value.language), "identity": try data(value.identity)]
    }

    func observation(_ value: ActionSearchContinuationObservation) throws -> [String: Any] {
        ["source": try source(value.source), "loadedHits": try value.loadedHits.map { try hit($0) },
         "nextPageToken": optional(value.nextPageToken?.uuidString)]
    }

    func operation(_ value: ActionSearchContinuationOperation) -> [String: Any] {
        switch value {
        case .revealLoadedHit(let token): return ["kind": "revealLoadedHit", "token": token.uuidString]
        case .nextOriginalPage(let token): return ["kind": "nextOriginalPage", "token": token.uuidString]
        }
    }

    private func page(_ value: ActionSearchOriginalPageReceipt) throws -> [String: Any] {
        ["attemptID": value.attemptID.uuidString, "modelID": value.modelID.uuidString,
         "generation": value.generation, "pageRevision": value.pageRevision,
         "request": try data(value.request), "requestOffset": value.requestOffset,
         "requestLimit": value.requestLimit, "rawRowCount": value.rawRowCount,
         "mappedRowCount": value.mappedRowCount, "consumedBefore": value.consumedBefore,
         "consumedAfter": value.consumedAfter, "cursorBefore": optional(value.cursorBefore),
         "rawNextOffset": optional(value.rawNextOffset), "normalizedNextOffset": optional(value.normalizedNextOffset),
         "hasMore": value.hasMore, "sourceEvidence": try nullableData(value.sourceEvidence)]
    }

    private func effect(_ value: ActionSearchContinuationEffect) throws -> [String: Any] {
        switch value {
        case .pageRequested(let id): return ["kind": "pageRequested", "attemptID": id.uuidString]
        case .pageCommitted(let receipt): return ["kind": "pageCommitted", "page": try page(receipt)]
        case .hitSelectionApplied(let value): return ["kind": "hitSelectionApplied", "hit": try hit(value)]
        }
    }

    private func command(_ value: ActionSearchContinuationCommand) throws -> [String: Any] {
        ["source": try source(value.source), "operation": operation(value.operation),
         "invocation": ["requestID": value.invocation.requestId.uuidString,
                        "snapshot": try probe.json(value.invocation.snapshot),
                        "deadlineUptimeNanoseconds": value.invocation.deadlineUptimeNanoseconds]]
    }

    // Immutable public metadata is evidence, never a substitute source token.
    func publicRequest(_ request: NativeSearchContinuationIntentService.OpenRequest) throws -> [String: Any] {
        let target = request.target, value = target.source
        let origin: [String: Any]
        switch request.origin {
        case .appIntent: origin = ["kind": "appIntent"]
        case .deepLink(let scene): origin = ["kind": "deepLink", "receivingSceneID": scene.rawValue]
        }
        var result: [String: Any] = [
            "referenceID": target.id, "kind": target.reference.kind.rawValue, "title": target.title,
            "origin": origin,
            "invocation": ["requestID": request.invocation.requestId.uuidString,
                "snapshot": try probe.json(request.invocation.snapshot),
                "deadlineUptimeNanoseconds": request.invocation.deadlineUptimeNanoseconds],
            "source": ["sceneID": value.sceneID, "snapshot": try probe.json(value.snapshot),
                "sessionID": value.sessionID.uuidString, "modelID": value.modelID.uuidString,
                "generation": value.generation, "sourceRevision": value.sourceRevision,
                "submissionRevision": value.submissionRevision, "cancellationRevision": value.cancellationRevision,
                "paginationRevision": value.paginationRevision, "pageRevision": value.pageRevision,
                "configuration": try data(value.configuration)]
        ]
        if let selected = target.hit {
            result["hit"] = ["stableID": selected.stableID, "locator": optional(selected.locator),
                "versionTitle": optional(selected.versionTitle), "language": optional(selected.language),
                "identity": try data(selected.identity)]
        } else { result["hit"] = NSNull() }
        return result
    }

    func publicExecution(_ value: NativeSearchContinuationIntentService.Execution) throws -> [String: Any] {
        ["command": try command(value.command), "outcome": try outcome(value.outcome)]
    }

    func outcome(_ value: ActionSearchContinuationOutcome, depth: Int = 0) throws -> [String: Any] {
        guard depth < 64 else { throw EvidenceError.budget }
        switch value {
        case .acknowledged(let receipt):
            return ["kind": "acknowledged", "receipt": [
                "requestID": receipt.requestID.uuidString, "before": try source(receipt.before),
                "after": try source(receipt.after), "operation": operation(receipt.operation),
                "effects": try receipt.effects.map { try effect($0) },
                "visible": ["witnessID": receipt.visible.witnessID.uuidString,
                            "listID": receipt.visible.listID.uuidString,
                            "rowID": optional(receipt.visible.rowID?.uuidString),
                            "layoutRevision": receipt.visible.layoutRevision,
                            "identity": try nullableData(receipt.visible.identity)]]]
        case .refused(let failure):
            return ["kind": "refused", "failure": [
                "requestID": failure.requestID.uuidString,
                "source": try failure.source.map { try source($0) } as Any? ?? NSNull(),
                "operation": failure.operation.map { operation($0) } as Any? ?? NSNull(),
                "reason": failure.reason.rawValue, "effects": try failure.effects.map { try effect($0) }]]
        case .unqualified(let attempted, let original):
            return ["kind": "unqualified", "command": try command(attempted),
                    "originalResponse": try outcome(original, depth: depth + 1)]
        }
    }
}

extension MaktabahNativeActionAcceptanceProbe {
    fileprivate func writeSearchContinuationCheckpoint(_ payload: [String: Any]) throws -> [String: Any] {
        guard ["search-continuation-hit", "search-continuation-page", "search-public-hit", "search-public-page"].contains(kind) else {
            throw CocoaError(.coderInvalidValue)
        }
        let bytes = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        guard bytes.count < 128 * 1024 else { throw CocoaError(.coderInvalidValue) }
        let filename = stem + "-outcome.json"
        let url = documents.appendingPathComponent(filename)
        // A prior checkpoint is never replaced, even after a reporting failure.
        try bytes.write(to: url, options: [.withoutOverwriting])
        return ["file": filename, "bytes": bytes.count,
                "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()]
    }

    fileprivate func writeSearchContinuationBlob(_ bytes: Data, digest: String) throws {
        guard ["search-continuation-hit", "search-continuation-page", "search-public-hit", "search-public-page"].contains(kind),
              bytes.count <= 4 * 1024 * 1024, digest.count == 64,
              digest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == digest else {
            throw CocoaError(.coderInvalidValue)
        }
        let url = documents.appendingPathComponent(stem + "-data-" + digest + ".bin")
        if FileManager.default.fileExists(atPath: url.path) {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values.isRegularFile == true, values.isSymbolicLink == false,
                  values.fileSize == bytes.count, try Data(contentsOf: url) == bytes else {
                throw CocoaError(.fileReadCorruptFile)
            }
        } else {
            try bytes.write(to: url, options: [.withoutOverwriting])
        }
    }
}

extension MaktabahNativeRoutingComposition {
    // The original SearchModeView task calls this through the existing DEBUG
    // dispatcher. Original UI submission happens before the nonce is consumed.
    private func runSearchContinuationAcceptanceProbe(_ probe: MaktabahNativeActionAcceptanceProbe,
                                                       manager: iOSNavigationManager) async {
        var consumed = false
        var selectedObservation: ActionSearchContinuationObservation?
        var selectedOperation: ActionSearchContinuationOperation?
        var retainedReturn: MaktabahNativeSearchContinuationProbeReturn?
        do {
            for _ in 0..<900 {
                try Task.checkCancellation()
                if probe.hasResult { return }
                let search = manager.unifiedSearchSession
                if manager.currentMode == .search,
                   let scene = actionAcceptanceSession(manager: manager), scene.isPresentationReady,
                   search.hasSubmitted, !search.isSearching, !search.isLoadingMore,
                   !search.nativeContinuationIsBusy, !search.resultsAreDirty,
                   search.errorMessage == nil, !search.results.isEmpty,
                   try probe.consumeTrigger() {
                    consumed = true
                    let retention = try MaktabahNativeSearchContinuationProbeReturn.reserve(kind: probe.kind,
                                                                                           token: probe.token)
                    retainedReturn = retention
                    let beforeIDs = search.results.map(\.stableID)
                    let beforeSubmission = search.submissionRevision
                    let beforeCancellation = search.cancellationRevision
                    let beforePagination = search.paginationRevision
                    let result = try await continueOriginalSearch(manager: manager) { observation in
                        selectedObservation = observation
                        let operation: ActionSearchContinuationOperation
                        if probe.kind == "search-continuation-hit" {
                            guard let last = observation.loadedHits.last, last.locator?.isEmpty == false else {
                                throw UIRouteError(.unavailable, "continuation_probe_no_qualified_loaded_hit")
                            }
                            operation = .revealLoadedHit(token: last.token)
                        } else {
                            guard probe.kind == "search-continuation-page", let token = observation.nextPageToken else {
                                throw UIRouteError(.unavailable, "continuation_probe_no_original_next_page")
                            }
                            operation = .nextOriginalPage(token: token)
                        }
                        selectedOperation = operation
                        return operation
                    }
                    let evidence = MaktabahNativeSearchContinuationProbeEvidence(probe)
                    try retention.publish(result, checkpoint: { actualReturn in
                        try probe.writeSearchContinuationCheckpoint([
                            "schemaVersion": 1, "triggerToken": probe.token.uuidString, "probeKind": probe.kind,
                            "processID": ProcessInfo.processInfo.processIdentifier,
                            "outcome": try evidence.outcome(actualReturn)
                        ])
                    }, envelope: { checkpoint in
                        var payload: [String: Any] = [
                        "schemaVersion": 1, "triggerToken": probe.token.uuidString, "probeKind": probe.kind,
                        "processID": ProcessInfo.processInfo.processIdentifier,
                        "outcomeCheckpoint": checkpoint, "actualReturnRetained": true,
                        "originalBeforeRowIDs": beforeIDs, "originalAfterRowIDs": search.results.map(\.stableID),
                        "originalSubmissionBefore": beforeSubmission, "originalSubmissionAfter": search.submissionRevision,
                        "originalCancellationBefore": beforeCancellation, "originalCancellationAfter": search.cancellationRevision,
                        "originalPaginationBefore": beforePagination, "originalPaginationAfter": search.paginationRevision,
                        "originalHasSubmitted": search.hasSubmitted, "originalIsSearching": search.isSearching,
                        "originalIsLoadingMore": search.isLoadingMore, "originalResultsAreDirty": search.resultsAreDirty,
                        "originalBookIDs": search.selectedBookIds.sorted(), "originalQuery": search.query,
                    ]
                        if let selectedObservation { payload["observation"] = try evidence.observation(selectedObservation) }
                        if let selectedOperation { payload["selectedOperation"] = evidence.operation(selectedOperation) }
                        if let error = search.errorMessage { payload["originalError"] = error }
                        let encoded = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
                        guard encoded.count < 128 * 1024 else { throw CocoaError(.coderInvalidValue) }
                        try probe.write(payload: payload)
                    })
                    return
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try probe.write(payload: ["probeError": "original_continuation_source_or_trigger_not_ready"])
        } catch {
            // A failure is never rewritten into a successful root receipt or
            // an assertion that the original operation had no earlier effects.
            if consumed || !(error is CancellationError) {
                var failure: [String: Any] = ["probeError": "continuation_probe_failed",
                                             "triggerConsumed": consumed,
                                             "actualReturnRetained": retainedReturn?.returned != nil,
                                             "errorType": String(describing: type(of: error))]
                if let checkpoint = retainedReturn?.checkpointReference {
                    failure["outcomeCheckpoint"] = checkpoint
                } else if retainedReturn?.returned != nil {
                    failure["outcomeCheckpointError"] = "actual_return_retained_but_checkpoint_incomplete"
                }
                try? probe.write(payload: failure)
            }
        }
    }
}

#endif

#endif
