import Foundation
import HanlinPlatformContracts
import HanlinHostContracts
import HanlinTorahTools
import OtzariaActionCore

/// Supplied by the existing app/scene authority, never decoded from model input.
/// A producer must read the canonical owner on every call and revoke generation
/// for account, backend, scene, selection, rights or source-revision changes.
public struct OtzariaHanlinBinding: Sendable, Equatable {
    public let context: HanlinHostContext
    public let executionContext: ActionExecutionContext
    /// Optional host-issued content authority for search only. Metadata and
    /// navigation keep their original context; model arguments cannot select it.
    public let searchExecutionContext: ActionExecutionContext?
    /// The same explicit current-work consent may separately authorize the
    /// original reader's text, contents, navigation, edition and scoped link queries.
    /// Only the fixed reader action set below may consume this context.
    public let readerExecutionContext: ActionExecutionContext?
    public let backend: ActionBackendSnapshot
    public let catalogRevision: HanlinCatalogRevision
    public let availableReadActions: Set<String>

    public init(context: HanlinHostContext, executionContext: ActionExecutionContext,
                backend: ActionBackendSnapshot, catalogRevision: HanlinCatalogRevision,
                availableReadActions: Set<String>, searchExecutionContext: ActionExecutionContext? = nil,
                readerExecutionContext: ActionExecutionContext? = nil) {
        self.context = context; self.executionContext = executionContext
        self.backend = backend; self.catalogRevision = catalogRevision
        self.availableReadActions = availableReadActions
        self.searchExecutionContext = searchExecutionContext
        self.readerExecutionContext = readerExecutionContext
    }

    // This dispatch is a fixed host mapping, never an argument or model field.
    fileprivate func executionContext(for action: String) -> ActionExecutionContext {
        if action == "search.query" { return searchExecutionContext ?? executionContext }
        if OtzariaHanlinHostAdapter.currentWorkReaderActions.contains(action) {
            return readerExecutionContext ?? executionContext
        }
        return executionContext
    }
}

/// A live SDK action and an explicit native click on saved public metadata
/// have different provenance. Neither value is a native navigation grant.
enum OtzariaHanlinSourceRequest: Sendable {
    case live(HanlinHostResultEvent)
    case restoredCatalog(OtzariaHanlinRestoredCatalogSource)
}

/// Historical correlation only. This cannot reconstruct an SDK event, origin,
/// read grant or execution lease. Only the checked extractor below issues it.
struct OtzariaHanlinRestoredCatalogSource: Sendable, Equatable {
    let resultID: UUID
    let call: HanlinHostCallIdentity
    let locator: ActionTextRef

    fileprivate init(resultID: UUID, call: HanlinHostCallIdentity, locator: ActionTextRef) {
        self.resultID = resultID; self.call = call; self.locator = locator
    }
}

/// Extracts a public locator from correlated original Core/SDK receipts. Live
/// controls still require SDK admission; restored catalog metadata is eligible
/// only for a NEW user-triggered native request, validated by the current Core.
enum OtzariaHanlinSourceReceipt {
    static func restoredCatalog(resultID: UUID, providerCallID: String, alias: String,
                                resultJSON: String, record: HanlinConversationRecord,
                                session: HanlinHostSession) throws -> OtzariaHanlinRestoredCatalogSource {
        guard alias == "otzaria_catalog_resolve_reference", !providerCallID.isEmpty,
              providerCallID.utf8.count <= 256, resultJSON.utf8.count <= 262_144 else {
            throw HanlinHostError.resultMismatch
        }
        let result = try JSONDecoder().decode(ActionResult.self, from: Data(resultJSON.utf8))
        guard result.apiVersion == 1, result.requestId == resultID,
              result.action == "catalog.resolveReference", result.status == .completed,
              result.error == nil, result.effects?.isEmpty != false,
              let backend = result.backend, result.backendGeneration != nil,
              let locator = try result.data?["locator"]?.decoded(as: ActionTextRef.self),
              locator.backend == backend else { throw HanlinHostError.resultMismatch }
        try record.validate()
        guard record.namespace == session.context.namespace, record.conversationID == session.conversationID else {
            throw HanlinHostError.staleContext
        }
        let identities = record.entries.compactMap { entry -> (HanlinTranscriptEntry, HanlinHostCallIdentity)? in
            guard case .hostResultIdentity(let id, let call) = entry.payload, id == resultID else { return nil }
            return (entry, call)
        }
        guard identities.count == 1, let (identity, call) = identities.first else {
            throw HanlinHostError.resultMismatch
        }
        let backendName = backend == .sefariaEmbedded ? "sefaria-embedded" : backend.rawValue
        guard call.providerCallID == providerCallID,
              call.logicalToolID.providerInstanceID.rawValue == "otzaria.actioncore." + backendName,
              call.logicalToolID.localToolID.rawValue == "catalog.resolve-reference" else {
            throw HanlinHostError.resultMismatch
        }
        let calls = record.entries.filter { entry in
            guard entry.runID == call.runID, entry.step == call.step,
                  case .toolCall(let id, let name, let arguments) = entry.payload else { return false }
            return id == providerCallID && name == alias && arguments == .null
        }
        let results = record.entries.compactMap { entry -> (HanlinTranscriptEntry, HanlinHostExecutionResult)? in
            guard entry.runID == call.runID, entry.step == call.step,
                  case .toolResult(let id, let receipt) = entry.payload,
                  id == providerCallID else { return nil }
            return (entry, receipt)
        }
        guard calls.count == 1, let pending = calls.first, pending.sequence < identity.sequence,
              results.count == 1, let (completed, receipt) = results.first,
              completed.sequence > identity.sequence,
              receipt.context == call.session.context,
              receipt.result.invocationID == call.invocationID,
              receipt.result.logicalToolID == call.logicalToolID,
              receipt.effectState == .confirmedNoEffect,
              case .completed(let contents) = receipt.result.outcome, contents.isEmpty else {
            throw HanlinHostError.resultMismatch
        }
        // Interrupted output is display-only. A persisted finish is historical
        // evidence, never the live producer/consumer admission used by the SDK.
        let run = record.entries.filter { $0.runID == call.runID }
        guard run.contains(where: {
            if case .finished = $0.payload { return $0.sequence > completed.sequence }; return false
        }), !run.contains(where: {
            switch $0.payload { case .cancelled, .failed: return true; default: return false }
        }) else { throw HanlinHostError.denied }
        return .init(resultID: resultID, call: call, locator: locator)
    }

    static func locator(from saved: OtzariaHanlinRestoredCatalogSource, session: HanlinHostSession,
                        binding: OtzariaHanlinBinding) throws -> ActionTextRef {
        guard binding.context == session.context,
              saved.call.session.context.namespace == session.context.namespace,
              saved.call.session.conversationID == session.conversationID else { throw HanlinHostError.staleContext }
        // Deliberately use the CURRENT binding, not the historical generation
        // or read consent. Core revalidates the public locator at native commit.
        guard saved.locator.backend == binding.backend.backend,
              binding.executionContext.allowedBackends.contains(saved.locator.backend),
              binding.executionContext.scopes.contains(.navigation) else { throw HanlinHostError.denied }
        return saved.locator
    }

    static func locator(from event: HanlinHostResultEvent, session: HanlinHostSession,
                        binding: OtzariaHanlinBinding) throws -> ActionTextRef? {
        guard binding.context == session.context, event.call.session == session,
              event.result.context == session.context else { throw HanlinHostError.staleContext }
        let action: String
        let field: String
        switch event.call.logicalToolID.localToolID.rawValue {
        case "catalog.resolve-reference": (action, field) = ("catalog.resolveReference", "locator")
        case "reader.get-section": (action, field) = ("reader.getSection", "sectionLocator")
        case "torah_get_section", "torah_cite":
            return try sharedLocator(from: event, session: session, binding: binding)
        // Work metadata, edition lists and prose have no section destination.
        default: return nil
        }
        let backendName = binding.backend.backend == .sefariaEmbedded
            ? "sefaria-embedded" : binding.backend.backend.rawValue
        guard event.call.logicalToolID.providerInstanceID.rawValue == "otzaria.actioncore." + backendName,
              !event.call.providerCallID.isEmpty, event.call.step >= 0,
              binding.availableReadActions.contains(action) else { throw HanlinHostError.resultMismatch }
        guard event.result.effectState == .confirmedNoEffect,
              case .completed(let contents) = event.result.result.outcome else { return nil }
        let context = binding.executionContext(for: action)
        guard contents.count == 1, case .text(let text) = contents[0],
              text.utf8.count <= context.maxResultBytes else { throw HanlinHostError.resultMismatch }
        let result = try JSONDecoder().decode(ActionResult.self, from: Data(text.utf8))
        guard result.apiVersion == 1, result.requestId == event.resultID, result.action == action,
              result.status == .completed, result.error == nil,
              result.effects?.isEmpty != false,
              result.backend == binding.backend.backend,
              result.backendGeneration == binding.backend.generation,
              let locator = try result.data?[field]?.decoded(as: ActionTextRef.self),
              locator.backend == binding.backend.backend else { throw HanlinHostError.resultMismatch }
        if action == "reader.getSection" {
            // A past read receipt cannot survive withdrawal of the exact work
            // grant. Do not fall back to metadata or a search-only context.
            guard let read = binding.readerExecutionContext,
                  read.scopes.contains(.contentRead), read.contentRights.contains(locator.backend),
                  read.allowedBackends.contains(locator.backend),
                  read.allowedWorkKeys == [locator.backend: [locator.workKey]] else {
                throw HanlinHostError.denied
            }
        }
        return locator
    }
}

/// The one open book of any library, confirmed by the native reader owner. A license
/// string, opening a chat, selection text, or model argument never constructs
/// this permission. The explicit native connection consent is its issuer.
struct OtzariaHanlinCurrentWorkReadScope: Sendable, Equatable {
    let workRef: ActionWorkRef
    let title: String

    init(workRef: ActionWorkRef, title: String) throws {
        guard workRef.catalogRevision == nil, Self.isBookKey(workRef),
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              title.utf8.count <= 4_096 else { throw HanlinHostError.denied }
        self.workRef = workRef; self.title = title
    }

    /// Otzaria names a book by number, both Sefaria libraries by title.
    private static func isBookKey(_ workRef: ActionWorkRef) -> Bool {
        let key = workRef.workKey
        guard workRef.backend == .otzaria else {
            return !key.hasPrefix("book:") && key.utf8.count <= 512
                && !key.isEmpty && key == key.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard key.hasPrefix("book:"), let bookID = Int64(key.dropFirst(5)), bookID > 0 else { return false }
        return Int(exactly: bookID) != nil && key == "book:" + String(bookID)
    }

    func searchContext(from metadata: ActionExecutionContext) throws -> ActionExecutionContext {
        try readContext(from: metadata)
    }

    /// This is the original work-scoped content authority, shared by search
    /// and the fixed read-only reader surface; it never grants navigation.
    func readContext(from metadata: ActionExecutionContext) throws -> ActionExecutionContext {
        let library = workRef.backend
        guard metadata.origin == .internalAI, metadata.allowedBackends == [library],
              metadata.scopes.contains(.discovery),
              let scene = metadata.foregroundSceneID, !scene.isEmpty,
              metadata.contentRights.isEmpty, !metadata.scopes.contains(.contentRead) else {
            throw HanlinHostError.denied
        }
        return .init(subjectID: metadata.subjectID, correlationID: metadata.correlationID,
            origin: metadata.origin, allowedBackends: [library], contentRights: [library],
            // Original Core discovery executes system.listBackends before it
            // advertises search. Retain that existing permission, without
            // carrying the metadata context's navigation authority.
            scopes: [.discovery, .contentRead], allowedWorkKeys: [library: [workRef.workKey]],
            foregroundSceneID: scene, maxActions: min(metadata.maxActions, 20),
            maxResultBytes: min(metadata.maxResultBytes, 32_768))
    }

    func modelInstructions() throws -> String {
        let scope = String(decoding: try JSONEncoder().encode([workRef]), as: UTF8.self)
        return "The user authorized bounded read-only access to exactly the current work for this connection. "
            + "Use search.query only with backend \"" + workRef.backend.rawValue + "\" and scopeWorkRefs " + scope
            + ". Include this exact scope in every search. Reader text, table-of-contents, navigation-structure, navigation-item and version queries must use this same work in their workRef or sectionLocator. "
            + "Do not read selections, change library data, or infer access to other works. "
            + "Catalog metadata actions retain their original public metadata scope."
    }
}

/// A transient user-action continuation, not Codable and never persisted. The
/// native owner supplies its full original source observation as Source. Only
/// its exact sheet dismissal may consume this witness, once, for the exact
/// immutable model configuration selected at the user action.
@MainActor
final class OtzariaHanlinCurrentWorkReadConsent<Source: Equatable> {
    let session: HanlinHostSession
    let scope: OtzariaHanlinCurrentWorkReadScope
    let configurationID: UUID
    private let source: Source
    private var available = true

    init(session: HanlinHostSession, scope: OtzariaHanlinCurrentWorkReadScope,
         configurationID: UUID, source: Source) {
        self.session = session; self.scope = scope
        self.configurationID = configurationID; self.source = source
    }

    func consume(dismissedSessionID: UUID, currentSource: Source,
                 namespace: HanlinConversationNamespace, configurationID: UUID) throws -> OtzariaHanlinCurrentWorkReadScope {
        guard available else { throw HanlinHostError.staleContext }
        // A late dismissal belonging to another sheet must not retire this one.
        guard dismissedSessionID == session.id else { throw HanlinHostError.staleContext }
        available = false
        guard currentSource == source, namespace == session.context.namespace,
              configurationID == self.configurationID else { throw HanlinHostError.staleContext }
        return scope
    }

    func revoke() { available = false }
}

/// App-owned seam, deliberately not an SDK permission store or second executor.
/// The installed producer must project the SAME ActionCore/backend/scene owner.
/// open must use the existing registry/orchestrator and actual native receipt;
/// queued is never a synthetic presented acknowledgment.
public protocol OtzariaHanlinHostAuthority: Sendable {
    func current(for session: HanlinHostSession) async throws -> OtzariaHanlinBinding
    func current(for context: HanlinHostContext) async throws -> OtzariaHanlinBinding
    func open(_ destination: HanlinHostDestination,
              binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationResult
}

/// Additive native-owner capability. A transition may only acknowledge the
/// original scene's observed destination and host-issued successor session.
public protocol OtzariaHanlinNavigationAuthority: OtzariaHanlinHostAuthority {
    func openWithContextTransition(_ destination: HanlinHostDestination,
        session: HanlinHostSession, binding: OtzariaHanlinBinding) async throws -> HanlinHostNavigationReceipt
}

/// Compatible with the real Hanlin HostIntegration contract. No chat, agent loop,
/// credentials, MCP transport, persistence or new business/permission engine.
/// The app links the original pinned SDK packages; runtime authority is supplied
/// only by its actual scene owner. Package linkage is not native acceptance.
public actor OtzariaHanlinHostAdapter: HanlinHostNavigationTransitionSource {
    public nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 2)
    private let core: ActionExecutor
    private let authority: any OtzariaHanlinHostAuthority
    private let registry: ActionRegistry
    private var workers: [HanlinToolInvocationID: Task<ActionResult, Never>] = [:]
    private var seen = Set<HanlinToolInvocationID>()
    private var pending = Set<HanlinToolInvocationID>()
    private var cancelled = Set<HanlinToolInvocationID>()
    private var pendingSessions: [HanlinToolInvocationID: HanlinHostSession] = [:]
    private struct CoreExecution: Sendable {
        let session: HanlinHostSession
        let request: ActionRequest
        let context: ActionExecutionContext
    }
    private var coreExecutions: [HanlinToolInvocationID: CoreExecution] = [:]
    private var retiredSessions: [UUID: HanlinHostSession] = [:]
    private var retirementTasks: [UUID: Task<Void, any Error>] = [:]
    private var retirementWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    private var catalogWasRequested = false
    private var torahInstallationAttempted = false
    private var torah: OtzariaHanlinTorahContribution?
    private struct NavigationKey: Hashable { let session: UUID; let request: UUID }
    private var navigationRequests = Set<NavigationKey>()
    private var navigationReceipts: [NavigationKey: HanlinHostNavigationReceipt] = [:]
    private let maximumInvocations = 256
    private let maximumConcurrentInvocations = 8

    /// Original risk-tier-zero actions suitable for the native metadata session.
    /// Core still decides availability for the active backend and scene.
    public static let metadataReadActions: Set<String> = [
        "system.listBackends", "catalog.listAuthors", "catalog.resolveWork", "catalog.resolveReference",
    ]

    /// Original risk-tier-one actions covered by explicit access to one book.
    /// Related-source metadata stays inside this same work grant through the
    /// original Core output filter. Linked-work reads, note operations, navigation
    /// and package mutations are not granted. Core retains its schema and budget.
    public static let currentWorkReaderActions: Set<String> = [
        "reader.getSection", "reader.getTOC", "reader.getNavigationStructures",
        "reader.navigationItems", "reader.listVersions", "reader.relatedSources",
    ]
    public static let currentWorkReadActions = currentWorkReaderActions.union(["search.query"])

    /// Whether the open book can really be read now. A permission alone does not
    /// show it: a library that is not ready offers no reading tool.
    static func readsOpenBook(toolIDs: [String]) -> Bool {
        toolIDs.contains("reader.get-section") || toolIDs.contains("torah_get_section")
    }

    /// Resolve a canonical action only against the tools issued for this scene.
    static func metadataAction(for wireName: String) -> String? {
        guard let action = names[wireName], metadataReadActions.contains(action) else { return nil }
        return action
    }

    // Explicit transport names. Do not sanitize arbitrary untrusted identifiers.
    private static let names: [String: String] = [
        "system.list-backends": "system.listBackends",
        "catalog.list-authors": "catalog.listAuthors",
        "catalog.resolve-work": "catalog.resolveWork",
        "catalog.resolve-reference": "catalog.resolveReference",
        "search.query": "search.query",
        "reader.get-section": "reader.getSection",
        "reader.get-toc": "reader.getTOC",
        "reader.get-navigation-structures": "reader.getNavigationStructures",
        "reader.navigation-items": "reader.navigationItems",
        "reader.list-versions": "reader.listVersions",
        "reader.related-sources": "reader.relatedSources",
    ]

    public init(core: ActionExecutor, authority: any OtzariaHanlinHostAuthority) throws {
        self.core = core; self.authority = authority; registry = try ActionRegistry()
    }

    /// Install the actual prepared Inspector registry before publishing a catalog.
    /// This grants no book access; every operation still requires original native
    /// current-work consent and the original Core's own execution admission.
    public func installReadOnlyTorah(_ installation: OtzariaHanlinTorahInstallation,
                                    for session: HanlinHostSession) async throws {
        guard !torahInstallationAttempted, !catalogWasRequested, seen.isEmpty, pending.isEmpty,
              retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        torahInstallationAttempted = true
        let binding = try await authority.current(for: session)
        try validateAuthority(binding)
        guard binding.context == session.context, binding.backend.backend == .otzaria else { throw HanlinHostError.staleContext }
        try await installation.validateSource()
        guard !catalogWasRequested, seen.isEmpty, pending.isEmpty, retiredSessions[session.id] == nil,
              try await checkedBinding(binding.context) == binding else { throw HanlinHostError.staleContext }
        guard !catalogWasRequested, seen.isEmpty, pending.isEmpty, retiredSessions[session.id] == nil else {
            throw HanlinHostError.staleContext
        }
        let access = HanlinTorahHostAuthority(
            catalogAccess: { [weak self] context in
                guard let self else { throw HanlinHostError.staleContext }
                return try await self.torahAccess(context)
            }, invocationAccess: { [weak self] invocation, operation in
                guard let self else { throw HanlinHostError.staleContext }
                return try await self.torahAccess(invocation, operation: operation)
            })
        torah = .init(installation: installation,
            contributor: try HanlinTorahToolContributor(registry: installation.registry, authority: access))
    }

    public func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try Task.checkCancellation()
        guard retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        let binding = try await authority.current(for: session)
        try validateAuthority(binding)
        guard binding.context.namespace == session.context.namespace,
              binding.context.sceneID == session.context.sceneID,
              retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        try Task.checkCancellation()
        return binding.context
    }

    public func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        catalogWasRequested = true
        let binding = try await checkedBinding(context)
        // Policy and current backend readiness belong to the SAME original Core.
        // A local name allowlist is only this transport's read-only surface.
        let advertised = await core.advertisedActions(for: binding.backend.backend, context: binding.executionContext)
        var actionIDs = Set(advertised.map(\.id))
        var sharedReadActions: [ActionDescriptor]?
        if let searchContext = binding.searchExecutionContext {
            // Only the fixed search action may use this separately issued grant.
            // Ask the same Core policy/readiness implementation, not a host copy.
            actionIDs.remove("search.query")
            let readActions = await core.advertisedActionsWithExistingSearchPreparation(for: binding.backend.backend, context: searchContext)
            if readActions.contains(where: { $0.id == "search.query" }) { actionIDs.insert("search.query") }
            if binding.readerExecutionContext == searchContext { sharedReadActions = readActions }
        }
        if let readerContext = binding.readerExecutionContext {
            actionIDs.subtract(Self.currentWorkReaderActions)
            // One consent issues identical contexts. Reuse only this call's
            // exact Core projection, without consuming another action budget.
            let readerActions: [ActionDescriptor]
            if let sharedReadActions { readerActions = sharedReadActions }
            else { readerActions = await core.advertisedActions(for: binding.backend.backend, context: readerContext) }
            actionIDs.formUnion(readerActions.map(\.id).filter(Self.currentWorkReaderActions.contains))
        }
        let original = try makeCatalog(binding, advertised: actionIDs)
        let catalog = try await contributedCatalog(original, binding: binding,
            readerAvailable: actionIDs.contains("reader.getSection"))
        // A projection is not a permission grant. Recheck after the Core await.
        guard try await checkedBinding(context) == binding else { throw HanlinHostError.staleContext }
        return catalog
    }

    public func execute(_ invocation: HanlinHostInvocation,
                        progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        try Task.checkCancellation()
        guard invocation.writeGuarantee == .readOnly else { throw HanlinHostError.unsupportedConditionalWrite }
        guard retiredSessions[invocation.session.id] == nil else { throw HanlinHostError.staleContext }
        let invocationID = invocation.request.id
        guard !seen.contains(invocationID), !pending.contains(invocationID) else {
            throw HanlinHostError.duplicateInvocation
        }
        guard seen.count < maximumInvocations, pending.count < maximumConcurrentInvocations else {
            throw HanlinHostError.storageLimitExceeded
        }
        // Admission itself may suspend. Bound it and remember explicit cancellation
        // before any canonical authority lookup, not only after a worker exists.
        pending.insert(invocationID)
        pendingSessions[invocationID] = invocation.session
        defer { finishPending(invocationID) }
        let binding = try await authority.current(for: invocation.session)
        try checkPendingCancellation(invocationID)
        try validateAuthority(binding)
        guard binding.context == invocation.session.context else { throw HanlinHostError.staleContext }
        if let revision = invocation.expectedRevision, !binding.context.matchesRevision(revision) {
            throw HanlinHostError.staleContext
        }
        let catalog = try await contributedCatalog(try makeCatalog(binding), binding: binding,
            readerAvailable: binding.availableReadActions.contains("reader.getSection"))
        try checkPendingCancellation(invocationID)
        let request = invocation.request
        guard request.routingTableRevision == catalog.revision,
              let tool = catalog.tools.first(where: { $0.route.logicalToolID == request.logicalToolID }),
              tool.route.alias.utf8.elementsEqual(request.aliasUsed.utf8), tool.route.descriptorRevision == request.descriptorRevision else {
            throw HanlinHostError.unknownTool
        }
        let domain = torah?.contributor.recognizes(invocation) == true ? torah : nil
        let action: String
        let plan: OtzariaHanlinTorahPlan?
        if let domain {
            plan = try await domain.prepare(invocation, tool: tool)
            action = "reader.getSection"
        } else {
            guard let original = Self.names[request.logicalToolID.localToolID.rawValue] else { throw HanlinHostError.unknownTool }
            action = original; plan = nil
        }
        try checkPendingCancellation(invocationID)
        guard let raw = invocation.originalArgumentsJSON, !raw.isEmpty, raw.count <= 65_536 else {
            throw HanlinHostError.invalidArguments
        }
        // Never reconstruct source arguments from Hanlin's numeric projection.
        // The canonical wire decoder validates duplicate keys, sizes and numbers.
        let now = Date()
        let remaining = request.deadline.map { $0.timeIntervalSince(now) * 1000 } ?? 30_000
        guard remaining.isFinite else { throw HanlinHostError.invalidArguments }
        let milliseconds = min(30_000, request.limits.timeoutMilliseconds, Int64(max(0, min(30_000, remaining))))
        guard milliseconds > 0 else { throw HanlinHostError.deadlineExceeded }
        let coreArguments: Data
        if let plan {
            let arguments: ActionObject = [
                "sectionLocator": try .encoded(plan.reference.locator),
                "maxSegments": .integer(Int64(plan.reference.maximumSegments))]
            coreArguments = try JSONEncoder().encode(arguments)
        } else { coreArguments = raw }
        let envelope = try actionEnvelope(invocation, action: action, binding: binding,
                                          arguments: coreArguments, deadline: Int(milliseconds))
        let canonical = try ActionWireCodec.decodeRequest(envelope)
        // Reservation occurs after the final await, before creating any worker.
        guard try await checkedBinding(binding.context) == binding else { throw HanlinHostError.staleContext }
        try checkPendingCancellation(invocationID)
        guard !seen.contains(request.id) else { throw HanlinHostError.duplicateInvocation }
        guard seen.count < maximumInvocations, workers.count < maximumConcurrentInvocations else {
            throw HanlinHostError.storageLimitExceeded
        }
        seen.insert(request.id)
        let executionContext = binding.executionContext(for: action)
        coreExecutions[request.id] = .init(session: invocation.session, request: canonical, context: executionContext)
        let hostID = ObjectIdentifier(self)
        let task = Task { [core] in
            if let domain, let plan {
                do {
                    return try await core.executeSourceTextContribution(canonical, context: executionContext) { input in
                        try await domain.execute(invocation, binding: binding, input: input, plan: plan, host: hostID)
                    }
                } catch {
                    return ActionResult(request: canonical, status: error is CancellationError ? .cancelled : .failed,
                        error: .init(code: "native_source_unavailable", message: "The original source operation could not finish."))
                }
            }
            return await core.execute(canonical, context: executionContext)
        }
        workers[request.id] = task
        defer { workers.removeValue(forKey: request.id) }
        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
        guard try await checkedBinding(binding.context) == binding else { throw HanlinHostError.staleContext }
        guard retiredSessions[invocation.session.id] == nil else { throw CancellationError() }
        if cancelled.contains(invocationID), result.status != .cancelled { throw CancellationError() }
        let encoded = try JSONEncoder().encode(result)
        guard encoded.count <= min(request.limits.maximumOutputBytes, executionContext.maxResultBytes) else {
            throw HanlinHostError.outputLimitExceeded
        }
        if domain != nil, result.status == .completed {
            guard let payload = result.data?[ActionSourceTextContribution.resultField] else { throw HanlinHostError.resultMismatch }
            let original = try payload.decoded(as: HanlinHostExecutionResult.self)
            guard original.context == binding.context, original.result.invocationID == invocationID,
                  original.result.logicalToolID == request.logicalToolID,
                  original.effectState == .confirmedNoEffect else { throw HanlinHostError.resultMismatch }
            try await domain?.installation.validateSource()
            try checkPendingCancellation(invocationID)
            guard try await checkedBinding(binding.context) == binding else { throw HanlinHostError.staleContext }
            try checkPendingCancellation(invocationID)
            return original
        }
        let outcome: HanlinToolOutcome
        if result.status == .completed {
            // Canonical JSON text preserves exact integer and metadata values.
            // Hanlin treats this as tool output, not trusted instructions.
            outcome = .completed([.text(String(decoding: encoded, as: UTF8.self))])
        } else {
            let code: HanlinErrorCode = result.status == .cancelled ? .cancelled
                : result.status == .failed ? .nativeFailure : .operationUnavailable
            outcome = .failed(.init(code: code, userMessage: result.error?.message ?? result.status.rawValue,
                details: .object(["actionStatus": .string(result.status.rawValue),
                                  "actionCode": .string(result.error?.code ?? result.status.rawValue)])))
        }
        return .init(result: .init(invocationID: request.id, logicalToolID: request.logicalToolID,
            outcome: outcome, startedAt: now, completedAt: Date()),
            effectState: .confirmedNoEffect, context: binding.context)
    }

    public func cancel(_ invocation: HanlinToolInvocationID) async {
        guard pending.contains(invocation) else { return }
        cancelled.insert(invocation)
        workers[invocation]?.cancel()
    }

    private func checkPendingCancellation(_ invocation: HanlinToolInvocationID) throws {
        try Task.checkCancellation()
        if cancelled.contains(invocation) || pendingSessions[invocation].map({ retiredSessions[$0.id] != nil }) == true {
            throw CancellationError()
        }
    }

    private func finishPending(_ invocation: HanlinToolInvocationID) {
        let session = pendingSessions.removeValue(forKey: invocation)
        pending.remove(invocation); cancelled.remove(invocation)
        guard let session, !pendingSessions.values.contains(where: { $0.id == session.id }) else { return }
        let waiters = retirementWaiters.removeValue(forKey: session.id) ?? []
        for waiter in waiters { waiter.resume() }
    }

    /// Retires ONLY this exact original session. The immutable adapter and its
    /// bounded replay/quota history remain available to a genuinely new session.
    /// The native owner must revoke its registration before entering this method.
    public func drainRetiredSession(_ session: HanlinHostSession) async throws {
        if let original = retiredSessions[session.id] {
            guard original == session, let task = retirementTasks[session.id] else { throw HanlinHostError.staleContext }
            return try await task.value
        }
        guard retiredSessions.count < maximumInvocations else { throw HanlinHostError.storageLimitExceeded }
        guard pendingSessions.values.filter({ $0.id == session.id }).allSatisfy({ $0 == session }),
              coreExecutions.values.filter({ $0.session.id == session.id }).allSatisfy({ $0.session == session }) else {
            throw HanlinHostError.staleContext
        }
        retiredSessions[session.id] = session
        for (id, original) in pendingSessions where original.id == session.id {
            guard original == session else { throw HanlinHostError.staleContext }
            cancelled.insert(id); workers[id]?.cancel()
        }
        let task = Task<Void, any Error> { [self] in
            try await waitForOriginalSessionWorkers(session)
            // P3 exposes these tools, not native navigation. A native caller that
            // did enter navigation still needs the original actual presentation ACK.
            for key in navigationRequests where key.session == session.id {
                guard navigationReceipts[key]?.presentationAcknowledged == true else {
                    throw HanlinHostError.resultMismatch
                }
            }
        }
        retirementTasks[session.id] = task
        try await task.value
    }

    /// Observational join for the ORIGINAL local chat close sequence. Its owner
    /// must first stop SDK admission and join that SDK's execute tasks. This does
    /// not revoke native authority or acknowledge navigation: the original
    /// prequeued Return may still use the same Session after physical dismissal.
    /// External ownership transfer must use drainRetiredSession instead.
    public func waitForOriginalSessionWorkers(_ session: HanlinHostSession) async throws {
        guard pendingSessions.values.filter({ $0.id == session.id }).allSatisfy({ $0 == session }),
              coreExecutions.values.filter({ $0.session.id == session.id }).allSatisfy({ $0.session == session }) else {
            throw HanlinHostError.staleContext
        }
        if pendingSessions.values.contains(where: { $0.id == session.id }) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                retirementWaiters[session.id, default: []].append(continuation)
            }
        }
        for original in coreExecutions.values where original.session.id == session.id {
            guard original.session == session else { throw HanlinHostError.staleContext }
            try await core.waitForOriginalWorker(original.request, context: original.context)
        }
    }

    private func contributedCatalog(_ original: HanlinHostCatalog, binding: OtzariaHanlinBinding,
                                    readerAvailable: Bool) async throws -> HanlinHostCatalog {
        guard readerAvailable, let torah, binding.readerExecutionContext != nil else { return original }
        do { try validateTorahReadAuthority(binding, installation: torah.installation) }
        catch HanlinHostError.denied { return original }
        let additions = try await torah.contributor.tools(for: binding.context, alongside: original.tools)
        guard !additions.isEmpty else { return original }
        // One text reader, one existing scoped search. Shared search is not granted
        // until the original provider supports the same before-query work filter.
        let replacesRead = additions.contains { $0.route.alias == HanlinTorahOperation.read.rawValue }
        let kept = original.tools.filter { !replacesRead || $0.route.logicalToolID.localToolID.rawValue != "reader.get-section" }
        let result = HanlinHostCatalog(apiVersion: original.apiVersion, revision: original.revision,
            context: original.context, tools: kept + additions)
        try result.validate()
        return result
    }

    private func validateTorahReadAuthority(_ binding: OtzariaHanlinBinding,
                                            installation: OtzariaHanlinTorahInstallation) throws {
        guard binding.backend.backend == .otzaria, binding.availableReadActions.contains("reader.getSection"),
              let read = binding.readerExecutionContext, read.allowedBackends == [.otzaria],
              read.contentRights.contains(.otzaria), read.scopes.contains(.contentRead),
              let works = read.allowedWorkKeys, works.count == 1, let keys = works[.otzaria], keys.count == 1,
              keys.first?.utf8.elementsEqual(installation.workRef.workKey.utf8) == true else { throw HanlinHostError.denied }
    }

    private func torahAccess(_ context: HanlinHostContext) async throws -> HanlinTorahAccess {
        guard let torah else { throw HanlinHostError.denied }
        let original = try await checkedBinding(context)
        try validateTorahReadAuthority(original, installation: torah.installation)
        try await torah.installation.validateSource()
        guard try await checkedBinding(context) == original else { throw HanlinHostError.staleContext }
        try validateTorahReadAuthority(original, installation: torah.installation)
        return .init(context: context, providerIDs: ["otzaria"], operations: [.read, .cite], allowNetwork: false)
    }

    private func torahAccess(_ invocation: HanlinHostInvocation, operation: HanlinTorahOperation) async throws -> HanlinTorahAccess {
        guard let admission = OtzariaHanlinTorahAdmission.current,
              admission.matches(invocation, host: ObjectIdentifier(self), operation: operation),
              seen.contains(invocation.request.id), pendingSessions[invocation.request.id] == invocation.session else {
            throw HanlinHostError.denied
        }
        try checkPendingCancellation(invocation.request.id)
        guard try await checkedBinding(invocation.session.context) == admission.binding else { throw HanlinHostError.staleContext }
        let result = try await torahAccess(invocation.session.context)
        try checkPendingCancellation(invocation.request.id)
        guard try await checkedBinding(invocation.session.context) == admission.binding else { throw HanlinHostError.staleContext }
        try checkPendingCancellation(invocation.request.id)
        return result
    }

    public func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        let binding = try await checkedBinding(destination.context)
        guard binding.executionContext.scopes.contains(.navigation),
              let nativeSceneID = binding.executionContext.foregroundSceneID,
              !nativeSceneID.isEmpty, nativeSceneID.utf8.count <= 256 else {
            throw HanlinHostError.denied
        }
        // Native session identifiers are opaque strings, independent of the SDK
        // scene UUID. The trusted authority binds both lifetimes and the SAME
        // native registry/Core validates its real scene before any UI effect.
        // The existing scene owner performs its canonical final precommit/receipt
        // checks. This adapter cannot manufacture a native acknowledgment.
        let result = try await authority.open(destination, binding: binding)
        try result.validate(for: destination)
        return result
    }

    public func openWithContextTransition(_ destination: HanlinHostDestination,
                                          session: HanlinHostSession) async throws -> HanlinHostNavigationReceipt {
        try Task.checkCancellation()
        guard destination.context == session.context, retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        let binding = try await authority.current(for: session)
        try validateAuthority(binding)
        guard binding.context == session.context, retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        guard binding.executionContext.scopes.contains(.navigation),
              let scene = binding.executionContext.foregroundSceneID,
              !scene.isEmpty, scene.utf8.count <= 256 else { throw HanlinHostError.denied }
        guard let native = authority as? any OtzariaHanlinNavigationAuthority else {
            throw HanlinHostError.unsupportedVersion
        }
        try Task.checkCancellation()
        let key = NavigationKey(session: session.id, request: destination.requestID)
        guard !navigationRequests.contains(key) else { throw HanlinHostError.duplicateInvocation }
        guard navigationRequests.count < maximumInvocations else { throw HanlinHostError.storageLimitExceeded }
        navigationRequests.insert(key)
        // Once entered, the original native owner may already have changed UI.
        // Retain its reservation and correlated receipt even if delivery is
        // subsequently suppressed; callers must never retry an uncertain route.
        let receipt = try await native.openWithContextTransition(destination, session: session, binding: binding)
        try receipt.validate(for: destination, session: session)
        navigationReceipts[key] = receipt
        try Task.checkCancellation()
        guard retiredSessions[session.id] == nil else { throw HanlinHostError.staleContext }
        let next = receipt.successorSession ?? session
        let current = try await authority.current(for: next)
        try validateAuthority(current)
        try Task.checkCancellation()
        guard current.context == next.context, retiredSessions[session.id] == nil,
              retiredSessions[next.id] == nil else { throw HanlinHostError.staleContext }
        return receipt
    }

    /// Reconciliation evidence only; this does not establish current authority.
    public func navigationReceipt(for requestID: UUID, session: HanlinHostSession) -> HanlinHostNavigationReceipt? {
        navigationReceipts[.init(session: session.id, request: requestID)]
    }

    private func checkedBinding(_ context: HanlinHostContext) async throws -> OtzariaHanlinBinding {
        try Task.checkCancellation()
        let value = try await authority.current(for: context)
        try validateAuthority(value)
        guard value.context == context else { throw HanlinHostError.staleContext }
        try Task.checkCancellation()
        return value
    }

    private func validateAuthority(_ value: OtzariaHanlinBinding) throws {
        guard [.internalAI, .mcp, .guide].contains(value.executionContext.origin),
              value.executionContext.scopes.contains(.discovery),
              value.executionContext.allowedBackends.contains(value.backend.backend),
              value.executionContext.maxResultBytes > 0 else { throw HanlinHostError.denied }
        for read in [value.searchExecutionContext, value.readerExecutionContext].compactMap({ $0 }) {
            // A separate content context must still belong to this same native
            // subject, scene and invocation budget. Core alone checks its rights.
            guard read.subjectID == value.executionContext.subjectID,
                  read.correlationID == value.executionContext.correlationID,
                  read.origin == value.executionContext.origin,
                  read.foregroundSceneID == value.executionContext.foregroundSceneID,
                  read.allowedBackends == value.executionContext.allowedBackends else {
                throw HanlinHostError.denied
            }
        }
    }

    private func makeCatalog(_ binding: OtzariaHanlinBinding, advertised: Set<String>? = nil) throws -> HanlinHostCatalog {
        let backendName: String
        switch binding.backend.backend {
        case .otzaria: backendName = "otzaria"
        case .sefaria: backendName = "sefaria"
        case .sefariaEmbedded: backendName = "sefaria-embedded"
        }
        let provider = try HanlinProviderInstanceID(validating: "otzaria.actioncore." + backendName)
        let revision = try HanlinDescriptorRevision(1)
        var tools: [HanlinHostTool] = []
        for (wireName, action) in Self.names.sorted(by: { $0.key < $1.key }) {
            guard binding.availableReadActions.contains(action),
                  advertised?.contains(action) ?? true,
                  ActionRegistry.implemented.contains(action),
                  let descriptor = registry.descriptor(for: action), !descriptor.mutatesUserData else { continue }
            // Execution still uses Core's original schema/policy/readiness checks.
            // Do not reinterpret metadata risk tiers as a parallel permission policy.
            let logical = HanlinLogicalToolID(providerInstanceID: provider,
                localToolID: try HanlinToolID(validating: wireName))
            let schemaEncoder = JSONEncoder()
            // A composed host compares these original schema bytes when
            // deciding whether the catalog changed. Key order is not a change.
            schemaEncoder.outputFormatting = [.sortedKeys]
            let schemaBytes = try schemaEncoder.encode(descriptor.argumentsSchema)
            let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(schemaBytes, defaultDialect: .draft2020_12)
            let title = try LocalizedValue(["en": descriptor.title])
            let alias = "otzaria_" + wireName.replacingOccurrences(of: ".", with: "_")
                .replacingOccurrences(of: "-", with: "_")
            tools.append(.init(route: .init(alias: alias, logicalToolID: logical, descriptorRevision: revision),
                descriptor: .init(logicalID: logical, descriptorRevision: revision,
                    owner: .app(try HanlinAppID(validating: "otzaria")), title: title, summary: title,
                    inputSchema: schema, risk: .read, presentation: .init()),
                writeGuarantee: .readOnly, originalInputSchemaJSON: schemaBytes))
        }
        let value = HanlinHostCatalog(apiVersion: apiVersion, revision: binding.catalogRevision,
                                     context: binding.context, tools: tools)
        try value.validate()
        return value
    }

    private func actionEnvelope(_ invocation: HanlinHostInvocation, action: String,
                                binding: OtzariaHanlinBinding, arguments: Data, deadline: Int) throws -> Data {
        let encoder = JSONEncoder()
        func json<T: Encodable>(_ value: T) throws -> String {
            String(decoding: try encoder.encode(value), as: UTF8.self)
        }
        let prefix = try "{\"apiVersion\":1,\"requestId\":" + json(invocation.resultID)
            + ",\"action\":" + json(action) + ",\"arguments\":"
        let suffix = try ",\"expectedBackend\":" + json(binding.backend.backend)
            + ",\"expectedGeneration\":" + json(binding.backend.generation)
            + ",\"requestedPresentation\":\"headless\",\"deadlineMs\":" + json(deadline)
            + (try invocation.request.idempotencyKey.map { ",\"idempotencyKey\":" + (try json($0)) } ?? "")
            + "}"
        var bytes = Data(prefix.utf8)
        bytes.append(arguments); bytes.append(Data(suffix.utf8))
        return bytes
    }
}


/// Combines the two original authorities without executing tools or storing grants.
/// Only catalog routing revisions are translated; business input, permissions,
/// invocation/result identity and each owner's effect receipt stay unchanged.
actor OtzariaHanlinComposedHost: HanlinHostNavigationTransitionSource, HanlinHostCapabilitySource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 2)
    let identity: HanlinHostSession
    private let library: any HanlinHostIntegration
    private let assistant: any HanlinHostIntegration & HanlinHostCapabilitySource
    private enum Owner { case library, assistant }
    private struct Snapshot {
        let library: HanlinHostCatalog
        let assistant: HanlinHostCatalog
        let combined: HanlinHostCatalog
    }
    private var snapshot: Snapshot?
    private var revision: UInt64 = 0
    private var revoked = false
    private var pending = Set<HanlinToolInvocationID>()
    private var cancelled = Set<HanlinToolInvocationID>()
    private var routes: [HanlinToolInvocationID: Owner] = [:]

    init(identity: HanlinHostSession, library: any HanlinHostIntegration,
         assistant: any HanlinHostIntegration & HanlinHostCapabilitySource) {
        self.identity = identity; self.library = library; self.assistant = assistant
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try Task.checkCancellation()
        guard !revoked, session == identity else { throw HanlinHostError.staleContext }
        let local = try await library.context(for: session)
        let capabilities = try await assistant.context(for: session)
        try Task.checkCancellation()
        guard !revoked, local == identity.context, capabilities == identity.context else {
            throw HanlinHostError.staleContext
        }
        return identity.context
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try await currentSnapshot(for: context).combined
    }

    private func currentSnapshot(for context: HanlinHostContext) async throws -> Snapshot {
        guard context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await self.context(for: identity)
        let local = try await library.catalog(for: context)
        let capabilities = try await assistant.catalog(for: context)
        try local.validate(); try capabilities.validate()
        guard local.context == context, capabilities.context == context else { throw HanlinHostError.staleContext }
        _ = try await self.context(for: identity)
        if let snapshot, Self.sameCatalog(snapshot.library, local),
           Self.sameCatalog(snapshot.assistant, capabilities) {
            return snapshot
        }
        guard revision < UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        let combined = HanlinHostCatalog(apiVersion: apiVersion, revision: .init(revision + 1),
            context: context, tools: local.tools + capabilities.tools)
        // The original SDK rejects both duplicate aliases and duplicate logical identities.
        try combined.validate()
        revision += 1
        let value = Snapshot(library: local, assistant: capabilities, combined: combined)
        snapshot = value
        return value
    }

    private static func sameCatalog(_ lhs: HanlinHostCatalog, _ rhs: HanlinHostCatalog) -> Bool {
        guard lhs.apiVersion.major == rhs.apiVersion.major, lhs.apiVersion.minor == rhs.apiVersion.minor,
              lhs.revision == rhs.revision, lhs.context == rhs.context, lhs.tools.count == rhs.tools.count else { return false }
        return zip(lhs.tools, rhs.tools).allSatisfy { a, b in
            a.route == b.route && a.descriptor == b.descriptor
                && a.writeGuarantee == b.writeGuarantee && a.originalInputSchemaJSON == b.originalInputSchemaJSON
        }
    }

    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        _ = try await context(for: session)
        let prepared = try await assistant.prepareStep(step, session: session)
        let current = try await currentSnapshot(for: session.context)
        let allowed = Set(current.combined.tools.map(\.route.alias))
        guard prepared.activeAliases.allSatisfy(allowed.contains),
              Set(prepared.activeAliases).count == prepared.activeAliases.count else { throw HanlinHostError.unknownTool }
        // Existing Core metadata/read authority remains independent of skill/MCP exposure.
        let nativeAliases = current.library.tools.map(\.route.alias)
        let nativeSet = Set(nativeAliases)
        return .init(activeAliases: nativeAliases + prepared.activeAliases.filter { !nativeSet.contains($0) },
            skillIDs: prepared.skillIDs, instructions: prepared.instructions)
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        guard !revoked, invocation.session == identity else { throw HanlinHostError.staleContext }
        let id = invocation.request.id
        guard pending.insert(id).inserted else { throw HanlinHostError.duplicateInvocation }
        defer { pending.remove(id); cancelled.remove(id); routes[id] = nil }
        let current = try await currentSnapshot(for: invocation.session.context)
        try Task.checkCancellation()
        guard !revoked, !cancelled.contains(id) else { throw CancellationError() }
        guard invocation.request.routingTableRevision == current.combined.revision else { throw HanlinHostError.staleContext }
        let local = current.library.tools.first { $0.route.alias == invocation.request.aliasUsed }
        let tool = local ?? current.assistant.tools.first { $0.route.alias == invocation.request.aliasUsed }
        guard let tool, tool.route.logicalToolID == invocation.request.logicalToolID,
              tool.route.descriptorRevision == invocation.request.descriptorRevision,
              tool.writeGuarantee == invocation.writeGuarantee else { throw HanlinHostError.unknownTool }
        let owner: Owner = local == nil ? .assistant : .library
        let originalRevision = local == nil ? current.assistant.revision : current.library.revision
        let original = Self.forward(invocation, revision: originalRevision)
        routes[id] = owner
        // Original owners revalidate schemas, consent, context and cancellation
        // at their existing dispatch boundary. Do not infer rollback or replace
        // an uncertain/committed receipt after an operation has entered there.
        switch owner {
        case .library: return try await library.execute(original, progress: progress)
        case .assistant: return try await assistant.execute(original, progress: progress)
        }
    }

    private static func forward(_ invocation: HanlinHostInvocation,
                                revision: HanlinCatalogRevision) -> HanlinHostInvocation {
        let value = invocation.request
        let request = HanlinToolInvocationRequest(id: value.id, logicalToolID: value.logicalToolID,
            aliasUsed: value.aliasUsed, descriptorRevision: value.descriptorRevision,
            routingTableRevision: revision, arguments: value.arguments, origin: value.origin,
            appSessionID: value.appSessionID, runtimeSessionID: value.runtimeSessionID,
            grantIDs: value.grantIDs, idempotencyKey: value.idempotencyKey,
            deadline: value.deadline, limits: value.limits)
        return .init(request: request, session: invocation.session, runID: invocation.runID,
            step: invocation.step, providerCallID: invocation.providerCallID,
            writeGuarantee: invocation.writeGuarantee, expectedRevision: invocation.expectedRevision,
            originalArgumentsJSON: invocation.originalArgumentsJSON, resultID: invocation.resultID)
    }

    func cancel(_ invocation: HanlinToolInvocationID) async {
        guard pending.contains(invocation) else { return }
        cancelled.insert(invocation)
        switch routes[invocation] {
        case .library: await library.cancel(invocation)
        case .assistant: await assistant.cancel(invocation)
        case nil: break
        }
    }

    func revoke() async {
        guard !revoked else { return }
        revoked = true; snapshot = nil
        cancelled.formUnion(pending)
        let active = routes
        for (id, owner) in active {
            switch owner {
            case .library: await library.cancel(id)
            case .assistant: await assistant.cancel(id)
            }
        }
    }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        guard destination.context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await context(for: identity)
        return try await library.open(destination)
    }

    func openWithContextTransition(_ destination: HanlinHostDestination,
                                   session: HanlinHostSession) async throws -> HanlinHostNavigationReceipt {
        guard destination.context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await context(for: session)
        guard let native = library as? any HanlinHostNavigationTransitionSource else {
            throw HanlinHostError.unsupportedVersion
        }
        return try await native.openWithContextTransition(destination, session: session)
    }
}
