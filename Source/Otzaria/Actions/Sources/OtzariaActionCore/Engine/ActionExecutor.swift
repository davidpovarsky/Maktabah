import Foundation

public actor ActionExecutor {
    private let registry: ActionRegistry
    private let state: any ActionBackendStatePort
    private let resolver: any ActionResolverPort
    private let search: any ActionSearchPort
    private let ui: (any ActionUICommandSink)?
    private let clock: any ActionClock
    private let navigationAuthority: (any ActionNavigationAuthority)?
    private let capacity: Int
    private var workers = 0
    private let maxWorkers = 8
    private var ledger: [RequestKey: Entry] = [:]
    // Retain only the request identity once a completed agent read leaves the
    // replay cache. A repeated UUID must never become a second operation.
    private var retiredAgentReads = Set<RequestKey>()
    private var completedAgentReads: [RequestKey] = []
    private var budgets: [BudgetKey: Int] = [:]
    private var resultBytes = 0
    private var nativeInvocations: [BudgetKey: NativeInvocation] = [:]
    private let maxRetainedResultBytes = 4 * 1024 * 1024

    private struct RequestKey: Hashable { let subject: String; let id: UUID }
    private struct BudgetKey: Hashable, Sendable { let subject: String; let correlation: UUID }
    private struct Authority: Equatable {
        let origin: ActionOrigin
        let allowed: Set<ActionBackendID>
        let rights: Set<ActionBackendID>
        let scopes: Set<ActionScope>
        let works: [ActionBackendID: Set<String>]?
        let scene: String?
        let paired: Bool
        let correlation: UUID
        let bytes: Int
        init(_ context: ActionExecutionContext) {
            origin = context.origin; allowed = context.allowedBackends; rights = context.contentRights; scopes = context.scopes
            works = context.allowedWorkKeys; scene = context.foregroundSceneID; paired = context.pairedDeviceAvailable
            correlation = context.correlationID; bytes = context.maxResultBytes
        }
    }
    private struct NativeInvocation {
        let authority: Authority
        var calls = 0
        var workers = 0
        var retirementRequested = false
        var foreignUsage = false
    }
    private struct Entry {
        let request: ActionRequest
        let authority: Authority
        let contributionID: UUID?
        var result: ActionResult?
        var snapshot: ActionBackendSnapshot?
        var retainedResultBytes = 0
        var activeWorkers = 0
        var workerWaiters: [CheckedContinuation<Void, Never>] = []
    }

    public init(state: any ActionBackendStatePort, resolver: any ActionResolverPort, search: any ActionSearchPort,
                ui: (any ActionUICommandSink)? = nil, registry: ActionRegistry? = nil,
                clock: any ActionClock = SystemActionClock(), ledgerCapacity: Int = 256,
                navigationAuthority: (any ActionNavigationAuthority)? = nil) throws {
        guard (1...256).contains(ledgerCapacity) else { throw ActionContractError.invalid("ledgerCapacity") }
        self.registry = try registry ?? ActionRegistry(); self.state = state; self.resolver = resolver
        self.search = search; self.ui = ui; self.clock = clock; capacity = ledgerCapacity
        self.navigationAuthority = navigationAuthority
    }

    /// Trusted native user-data operations. This is not a wire-catalog entry:
    /// generic execute still rejects mutatesUserData and risk tier >= 3. The
    /// original store port owns persistence and durable request replay.
    public func executeUserDataMutation(_ request: ActionUserDataMutationRequest,
                                        context: ActionExecutionContext,
                                        port: any ActionUserDataMutationPort) async throws -> ActionUserDataMutationReceipt {
        try ActionUserDataMutationRunner.validate(request, context: context, registry: registry, state: state)
        let budget = BudgetKey(subject: context.subjectID, correlation: context.correlationID)
        guard budgets[budget, default: 0] < context.maxActions else { throw ActionEngineFailure(.failed, "action_budget_exceeded") }
        guard budgets[budget] != nil || budgets.count < capacity else { throw ActionEngineFailure(.unavailable, "request_ledger_full") }
        guard workers < maxWorkers else { throw ActionEngineFailure(.unavailable, "executor_busy") }
        let nativeInvocation = try beginNativeInvocation(context, budget: budget, isNewBudget: budgets[budget] == nil)
        defer { endNativeCall(nativeInvocation) }
        budgets[budget, default: 0] += 1
        workers += 1
        beginNativeWorker(nativeInvocation)
        return try await ActionUserDataMutationRunner.perform(request, context: context,
            state: state, resolver: resolver, clock: clock, port: port,
            onPreparationFinished: { [weak self, nativeInvocation] in
                await self?.workerFinished(nativeInvocation: nativeInvocation)
            })
    }

    /// All untrusted transport adapters use this entry point and the same DTO.
    public func execute(data: Data, context: ActionExecutionContext) async -> ActionResult {
        do { return await execute(try ActionWireCodec.decodeRequest(data), context: context) }
        catch { return failure(ActionRequest(action: "system.invalid"), error: error) }
    }

    public func execute(_ request: ActionRequest, context: ActionExecutionContext) async -> ActionResult {
        let key = RequestKey(subject: context.subjectID, id: request.requestId)
        var nativeInvocation: BudgetKey?
        defer { endNativeCall(nativeInvocation) }
        do {
            try Task.checkCancellation()
            let action = try ActionValidation.request(request, registry: registry)
            try ActionPolicy.authorize(action, context: context, backend: action.explicitBackend)
            let contribution = ActionSourceTextContributionScope.current.flatMap {
                $0.matches(executor: ObjectIdentifier(self), request: request, context: context) ? $0 : nil
            }
            // Catalog metadata cannot create a count provider or a numeric result.
            if request.action == "search.countOccurrences", !(search is any ActionOccurrenceCountPort) {
                throw ActionEngineFailure(.notSupported, "exact_count_unavailable")
            }
            guard ActionRegistry.implemented.contains(request.action), !action.descriptor.mutatesUserData, action.descriptor.riskTier < 3 else {
                throw ActionEngineFailure(.notSupported, "action_not_implemented")
            }
            if request.action == "reader.openCommentary", !(await commentaryNavigationAvailable()) {
                throw ActionEngineFailure(.notSupported, "commentary_navigation_unavailable")
            }
            if request.action == "notes.prepareDraft", !(ui is any ActionNoteDraftUICommandSink) {
                throw ActionEngineFailure(.notSupported, "note_draft_editor_unavailable")
            }
            if request.action == "search.openResults", !(ui is any ActionSearchResultsUICommandSink) {
                throw ActionEngineFailure(.notSupported, "native_search_results_unavailable")
            }
            guard !retiredAgentReads.contains(key) else {
                throw ActionEngineFailure(.failed, "request_replay_conflict")
            }
            let agentRead = (context.origin == .internalAI || context.origin == .mcp)
                && action.descriptor.riskTier <= 1
            let existing = ledger[key]
            if let existing {
                guard try equivalent(existing.request, request), existing.authority == Authority(context),
                      existing.contributionID == contribution?.id else { throw ActionEngineFailure(.failed, "request_replay_conflict") }
                guard existing.result != nil else { throw ActionEngineFailure(.unavailable, "request_in_progress") }
                nativeInvocation = try beginNativeInvocation(context,
                    budget: .init(subject: context.subjectID, correlation: context.correlationID), isNewBudget: false)
            } else {
                let budget = BudgetKey(subject: context.subjectID, correlation: context.correlationID)
                guard budgets[budget, default: 0] < context.maxActions else { throw ActionEngineFailure(.failed, "action_budget_exceeded") }
                guard budgets[budget] != nil || budgets.count < capacity else { throw ActionEngineFailure(.unavailable, "request_ledger_full") }
                if ledger.count >= capacity, agentRead,
                   let index = completedAgentReads.firstIndex(where: {
                       $0.subject == key.subject && ledger[$0]?.activeWorkers == 0
                   }) {
                    let expired = completedAgentReads.remove(at: index)
                    if let entry = ledger.removeValue(forKey: expired) {
                        resultBytes -= entry.retainedResultBytes
                        retiredAgentReads.insert(expired)
                    }
                }
                guard ledger.count < capacity else { throw ActionEngineFailure(.unavailable, "request_ledger_full") }
                nativeInvocation = try beginNativeInvocation(context, budget: budget, isNewBudget: budgets[budget] == nil)
                budgets[budget, default: 0] += 1
                ledger[key] = Entry(request: request, authority: Authority(context), contributionID: contribution?.id)
            }
            guard workers < maxWorkers else {
                let result = failure(request, error: ActionEngineFailure(.unavailable, "executor_busy"))
                if existing == nil {
                    ledger[key]?.result = result
                    if agentRead { completedAgentReads.append(key) }
                }
                return result
            }
            workers += 1
            ledger[key]?.activeWorkers += 1
            beginNativeWorker(nativeInvocation)
            let duration = UInt64(request.deadlineMs ?? 5_000) * 1_000_000
            let (sum, overflow) = clock.now().addingReportingOverflow(duration)
            let deadline = overflow ? UInt64.max : sum
            let result: ActionResult
            do {
                result = try await ActionDeadline.run(until: deadline, clock: clock, operation: { [self] in
                    try await perform(action, context: context, deadline: deadline, cached: existing, contribution: contribution)
                }, onWorkerFinished: { [weak self, nativeInvocation, key] in
                    await self?.workerFinished(request: key, nativeInvocation: nativeInvocation)
                })
            } catch { result = failure(request, error: error) }
            let safe = checkedResult(result, request: request, context: context)
            if existing == nil {
                if agentRead { completedAgentReads.append(key) }
                let cost = (try? JSONEncoder().encode(safe).count) ?? 0
                if resultBytes + cost <= maxRetainedResultBytes {
                    resultBytes += cost; ledger[key]?.result = safe
                    ledger[key]?.retainedResultBytes = cost
                } else { ledger[key]?.result = failure(request, error: ActionEngineFailure(.unavailable, "result_budget_exceeded")) }
            }
            return safe
        } catch { return failure(request, error: error) }
    }

    /// Handoff-only join of the ORIGINAL worker, after the caller has stopped
    /// admission and joined its execute() call. Normal timeouts still return
    /// promptly; they do not imply that a cancellation-ignoring port has ended.
    public func waitForOriginalWorker(_ request: ActionRequest, context: ActionExecutionContext) async throws {
        let key = RequestKey(subject: context.subjectID, id: request.requestId)
        guard let original = ledger[key] else { return } // No worker was admitted.
        guard try equivalent(original.request, request), original.authority == Authority(context) else {
            throw ActionEngineFailure(.failed, "request_replay_conflict")
        }
        guard original.activeWorkers > 0 else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            ledger[key]?.workerWaiters.append(continuation)
        }
    }

    /// Native process adapters close each one-shot invocation after receiving
    /// its result. Durable write replay belongs to the original data store.
    /// Retirement never cancels or releases an original worker prematurely.
    public func finishNativeInvocation(_ context: ActionExecutionContext) {
        let key = BudgetKey(subject: context.subjectID, correlation: context.correlationID)
        guard context.origin == .appIntent, context.foregroundSceneID == nil,
              !context.scopes.contains(.navigation), var owner = nativeInvocations[key],
              owner.authority == Authority(context), !owner.foreignUsage else { return }
        owner.retirementRequested = true
        nativeInvocations[key] = owner
        retireNativeInvocationIfReady(key)
    }

    private func beginNativeInvocation(_ context: ActionExecutionContext, budget: BudgetKey,
                                       isNewBudget: Bool) throws -> BudgetKey? {
        guard context.origin == .appIntent, context.foregroundSceneID == nil,
              !context.scopes.contains(.navigation) else {
            // A foreign caller sharing a correlation keeps its original quota.
            if var owner = nativeInvocations[budget] {
                owner.foreignUsage = true; nativeInvocations[budget] = owner
            }
            return nil
        }
        let authority = Authority(context)
        if var owner = nativeInvocations[budget] {
            guard owner.authority == authority, !owner.retirementRequested else {
                throw ActionEngineFailure(.unavailable, "native_invocation_closed")
            }
            owner.calls += 1; nativeInvocations[budget] = owner
        } else {
            // A native adapter cannot acquire a preexisting foreign budget.
            guard isNewBudget else { return nil }
            nativeInvocations[budget] = .init(authority: authority, calls: 1)
        }
        return budget
    }

    private func beginNativeWorker(_ key: BudgetKey?) {
        guard let key, var owner = nativeInvocations[key] else { return }
        owner.workers += 1; nativeInvocations[key] = owner
    }

    private func endNativeCall(_ key: BudgetKey?) {
        guard let key, var owner = nativeInvocations[key] else { return }
        owner.calls -= 1; nativeInvocations[key] = owner
        retireNativeInvocationIfReady(key)
    }

    private func workerFinished(request requestKey: RequestKey? = nil, nativeInvocation key: BudgetKey? = nil) {
        workers -= 1
        if let requestKey, var original = ledger[requestKey] {
            original.activeWorkers -= 1
            let waiters = original.activeWorkers == 0 ? original.workerWaiters : []
            if original.activeWorkers == 0 { original.workerWaiters.removeAll() }
            ledger[requestKey] = original
            for waiter in waiters { waiter.resume() }
        }
        guard let key, var owner = nativeInvocations[key] else { return }
        owner.workers -= 1; nativeInvocations[key] = owner
        retireNativeInvocationIfReady(key)
    }

    private func retireNativeInvocationIfReady(_ key: BudgetKey) {
        guard let owner = nativeInvocations[key], owner.retirementRequested,
              owner.calls == 0, owner.workers == 0, !owner.foreignUsage else { return }
        // Match the full adapter-owned authority; another origin, work grant or
        // credential context must retain its own original entries and budget.
        guard !ledger.contains(where: {
            $0.key.subject == key.subject && $0.value.authority.correlation == key.correlation
                && $0.value.authority != owner.authority
        }) else { return }
        let owned = ledger.filter { $0.key.subject == key.subject && $0.value.authority == owner.authority }
        for (requestKey, entry) in owned {
            resultBytes -= entry.retainedResultBytes
            ledger.removeValue(forKey: requestKey)
        }
        budgets.removeValue(forKey: key)
        nativeInvocations.removeValue(forKey: key)
    }

    /// UI-only preparation. No descriptor advertisement is a commit grant.
    /// Content preparations are minted ONLY inside validated reader.open below.
    public func prepareNavigation(sceneID: String, invocation: ActionPortInvocation,
                                  context: ActionExecutionContext) async throws -> ActionNavigationPreparation {
        try await prepareNavigationSynchronously(sceneID: sceneID, invocation: invocation, context: context)
    }

    /// Capture the SAME injected native/backend authority before a host's first
    /// await. This is still surface-only; it cannot issue a content grant.
    @MainActor public func prepareNavigationSynchronously(sceneID: String, invocation: ActionPortInvocation,
                                                                      context: ActionExecutionContext) throws -> ActionNavigationPreparation {
        guard let backendAuthority = state as? any ActionSynchronousBackendStatePort else {
            throw ActionNavigationError(.unavailable, "synchronous_navigation_authority_unavailable")
        }
        guard let navigationAuthority else { throw ActionNavigationError(.unavailable, "navigation_context_authority_unavailable") }
        return try ActionNavigationPreparation(authority: navigationAuthority, backendAuthority: backendAuthority, invocation: invocation, sceneID: sceneID,
            context: context, destination: nil, clock: clock)
    }

    /// Issue one native operation grant for the exact retained search source.
    /// This trusted adapter seam accepts no wire query, offset or reader target.
    /// Original UI ownership and one-use source claims remain mandatory.
    @MainActor public func prepareSearchContinuationSynchronously(
        _ command: ActionSearchContinuationCommand,
        context: ActionExecutionContext
    ) throws -> ActionSearchContinuationAuthority {
        guard let backendAuthority = state as? any ActionSynchronousBackendStatePort else {
            throw ActionNavigationError(.unavailable, "synchronous_navigation_authority_unavailable")
        }
        guard let navigationAuthority else {
            throw ActionNavigationError(.unavailable, "navigation_context_authority_unavailable")
        }
        return try ActionSearchContinuationAuthority(command: command, context: context,
            authority: navigationAuthority, backendAuthority: backendAuthority, clock: clock)
    }

    /// Metadata only: verify policy AND actual live guard availability. No grant
    /// is returned/retained and no effect is authorized by discovery.
    public func checkNavigationDiscovery(sceneID: String, invocation: ActionPortInvocation,
                                        context: ActionExecutionContext) async throws {
        do { try ActionPolicy.navigation(context: context, backend: invocation.snapshot.backend, sceneID: sceneID, discovery: true) }
        catch let error as ActionEngineFailure { throw ActionNavigationError(error.status, error.code) }
        _ = try await prepareNavigation(sceneID: sceneID, invocation: invocation, context: context)
    }

    private func perform(_ action: ValidatedAction, context: ActionExecutionContext, deadline: UInt64, cached: Entry?,
                         contribution: ActionSourceTextContributionScope?) async throws -> ActionResult {
        let request = action.request
        try checkDeadline(deadline)
        let snapshot = try await state.snapshot()
        try checkDeadline(deadline)
        if snapshot.backend == .sefariaEmbedded && snapshot.rpcEpoch == nil { throw ActionEngineFailure(.unavailable, "rpc_unavailable") }
        let backend = action.explicitBackend ?? snapshot.backend
        try ActionPolicy.authorize(action, context: context, backend: backend)
        if backend != snapshot.backend {
            return ActionResult(request: request, status: .requiresBackendSwitch,
                data: ["activeBackend": .string(snapshot.backend.rawValue), "requestedBackend": .string(backend.rawValue)],
                error: safeError("backend_selection_required"), backend: backend)
        }
        if let generation = request.expectedGeneration, generation != snapshot.generation { throw ActionEngineFailure(.staleState, "backend_generation_changed") }
        if let cached, let result = cached.result {
            guard cached.snapshot == snapshot else { throw ActionEngineFailure(.staleState, "backend_generation_changed") }
            return result
        }
        let key = RequestKey(subject: context.subjectID, id: request.requestId)
        ledger[key]?.snapshot = snapshot
        let invocation = ActionPortInvocation(requestId: request.requestId, snapshot: snapshot, deadlineUptimeNanoseconds: deadline)
        func completed(_ data: ActionObject) -> ActionResult {
            ActionResult(request: request, status: .completed, data: data, backend: backend, backendGeneration: snapshot.generation)
        }
        if request.action == "system.listBackends" {
            // The report port has no variant contract yet. Refuse rather than
            // invent mode support from broad flags or silently ignore the flag.
            if request.arguments["includeModes"] == .bool(true) { throw ActionEngineFailure(.notSupported, "mode_discovery_unavailable") }
            let includeReadiness = request.arguments["includeReadiness"] == .bool(true)
            let commentaryAvailable = await commentaryNavigationAvailable()
            let notesSupported = ui is any ActionNoteDraftUICommandSink
            let notesReady = await noteDraftAvailable(context: context)
            let searchResultsSupported = ui is any ActionSearchResultsUICommandSink
            let occurrenceSupported = search is any ActionOccurrenceCountPort
            let searchResultsReady = await searchResultsAvailable(context: context)
            let cancellationPort = state as? any ActionOfflinePackageCancellationPort
            let packageCancellationReady: Bool
            if let cancellationPort, snapshot.backend == .sefaria, context.allowedWorkKeys == nil,
               let scene = ActionPolicy.foregroundScene(context),
               (try? await prepareNavigation(sceneID: scene, invocation: invocation, context: context)) != nil {
                packageCancellationReady = (try? await cancellationPort.offlinePackageCancellationAvailable(invocation: invocation)) == true
                try await recheck(snapshot, deadline: deadline)
            } else {
                packageCancellationReady = false
            }
            var reports: [ActionJSON] = []
            for target in ActionBackendID.allCases {
                let report: ActionBackendReport?
                if context.allowedBackends.contains(target) {
                    report = try await state.report(for: target)
                    guard report?.id == target else { throw ActionPortError.invalidResponse }
                    try await recheck(snapshot, deadline: deadline)
                } else { report = nil }
                var operations: ActionObject = [:]
                for descriptor in registry.descriptors {
                    let raw = report?.operations[descriptor.id]
                    let implemented = ActionRegistry.implemented.contains(descriptor.id)
                        && (descriptor.id != "reader.openCommentary" || commentaryAvailable)
                        && (descriptor.id != "notes.prepareDraft" || notesSupported)
                        && (descriptor.id != "search.openResults" || searchResultsSupported)
                        && (descriptor.id != "search.countOccurrences" || occurrenceSupported)
                        && (descriptor.id != "reader.getTOC" || state is any ActionTableOfContentsPort)
                        && (descriptor.id != "reader.getSection" || state is any ActionSourceTextPort)
                        && (descriptor.id != "reader.listVersions" || state is any ActionVersionListPort)
                        && (descriptor.id != "reader.relatedSources" || state is any ActionRelatedSourcesPort)
                        && (descriptor.id != "reader.relatedRefs" || state is any ActionRelatedRefsPort)
                        && (descriptor.id != "reader.relatedTopics" || state is any ActionRelatedTopicsPort)
                        && (descriptor.id != "reader.getNavigationStructures" || state is any ActionNavigationStructurePort)
                        && (descriptor.id != "reader.navigationItems" || state is any ActionNavigationItemsPort)
                        && (descriptor.id != "catalog.listAuthors" || state is any ActionCatalogAuthorsPort)
                        && (!descriptor.id.hasPrefix("packages.") || state is any ActionOfflinePackageObservationPort)
                        && (descriptor.id != "packages.cancel" || (cancellationPort != nil && navigationAuthority != nil))
                    let supported = implemented && raw?.registered == true && raw?.supported == true
                    var fields: ActionObject = ["registered": .bool(raw?.registered == true), "supported": .bool(supported)]
                    if includeReadiness { fields["availableNow"] = .bool(supported && raw?.availableNow == true && target == snapshot.backend
                        && (descriptor.id != "notes.prepareDraft" || notesReady)
                        && (descriptor.id != "search.openResults" || searchResultsReady)
                        && (descriptor.id != "packages.cancel" || packageCancellationReady)) }
                    if !supported { fields["reasonCode"] = .string(implemented ? "capability_unavailable" : "action_not_implemented") }
                    else if includeReadiness && target != snapshot.backend { fields["reasonCode"] = .string("backend_selection_required") }
                    else if includeReadiness && descriptor.id == "notes.prepareDraft" && !notesReady {
                        fields["reasonCode"] = .string("exact_note_selection_unavailable")
                    }
                    else if includeReadiness && descriptor.id == "search.openResults" && !searchResultsReady {
                        fields["reasonCode"] = .string("native_search_results_unavailable")
                    }
                    else if includeReadiness && descriptor.id == "packages.cancel" && !packageCancellationReady {
                        fields["reasonCode"] = .string("package_cancellation_unavailable")
                    }
                    else if includeReadiness && raw?.availableNow != true {
                        fields["reasonCode"] = .string(ActionPolicy.safeReason(raw?.reasonCode, fallback: "backend_unavailable"))
                    }
                    operations[descriptor.id] = .object(fields)
                }
                reports.append(.object(["id": .string(target.rawValue), "operations": .object(operations)]))
            }
            return completed(["backends": .array(reports)])
        }

        let openResultsQuery = request.action == "search.openResults" ? try ActionSearchResultsQuery.arguments(request.arguments, backend: backend) : nil
        let occurrenceQuery = request.action == "search.countOccurrences"
            ? try ActionOccurrenceQuery.arguments(request.arguments, backend: backend) : nil
        if let reason = occurrenceQuery?.unsupportedReason { throw ActionEngineFailure(.notSupported, reason) }
        let searchQuery = request.action == "search.query" ? try ActionValidation.search(request.arguments, backend: backend)
            : openResultsQuery?.search ?? occurrenceQuery?.permissionQuery
        if let searchQuery { try ActionPolicy.search(searchQuery, context: context) }
        // Assessment and execution see the same normalized arguments. Counts
        // retain their own unit/mode contract and never inherit pagination.
        let effectiveArguments: ActionObject
        if let occurrenceQuery { effectiveArguments = try ActionJSON.encoded(occurrenceQuery).object ?? [:] }
        else { effectiveArguments = try searchQuery.map { try ActionJSON.encoded($0).object ?? [:] } ?? request.arguments }
        var assessment = try await state.assess(action: request.action, arguments: effectiveArguments, invocation: invocation)
        try await recheck(snapshot, deadline: deadline)
        if ["search.query", "search.openResults"].contains(request.action),
           assessment.registered, assessment.supported, !assessment.availableNow,
           let searchQuery, let preparation = search as? any ActionSearchExecutionPreparationPort,
           preparation.hasSearchExecutionPreparation {
            // Explicit execution has already passed the original read/work
            // policy. Preparation grants no authority and supplies no result;
            // fresh assessment of this same snapshot remains the admission.
            try await preparation.prepareSearchExecution(searchQuery, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            assessment = try await state.assess(action: request.action, arguments: effectiveArguments, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
        }
        try ActionPolicy.capability(assessment)
        let result: ActionResult
        var navigationCompletion: ActionNavigationPreparation? = nil
        var noteCompletion: (any ActionNoteDraftUICommandSink, ActionNoteDraftReceipt)? = nil
        var searchCompletion: ((any ActionSearchResultsUICommandSink), ActionOpenSearchResultsCommand, ActionSearchResultsReceipt)?
        switch request.action {
        case "catalog.resolveWork":
            let ref = try request.arguments["workRef"]?.decoded(as: ActionWorkRef.self)
            if let ref { try ActionValidation.work(ref, backend: backend); try ActionPolicy.work(ref.workKey, backend: backend, context: context) }
            let query = ActionResolveWorkQuery(backend: backend, query: request.arguments["query"]?.string, workRef: ref,
                limit: try ActionValidation.integer(request.arguments, key: "limit", default: 25, range: 1...25))
            if let text = query.query, !ActionValidation.nonempty(text, max: 512) { throw ActionContractError.invalid("query") }
            let resolution = try await resolver.resolveWork(query, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            switch resolution {
            case .unique(let work):
                do { try ActionValidation.work(work, backend: backend) } catch { throw ActionPortError.invalidResponse }
                try ActionPolicy.work(work.workKey, backend: backend, context: context)
                guard ref == nil || ref?.workKey == work.workKey else { throw ActionPortError.invalidResponse }
                result = completed(["workRef": try ActionJSON.encoded(work)])
            case .ambiguous(let candidates): result = try ambiguity(candidates, limit: query.limit, request: request, context: context, snapshot: snapshot)
            case .notFound: throw ActionPortError.notFound
            }
        case "catalog.resolveReference":
            let ref = try request.arguments["workRef"]?.decoded(as: ActionWorkRef.self)
            if let ref { try ActionValidation.work(ref, backend: backend); try ActionPolicy.work(ref.workKey, backend: backend, context: context) }
            let query = ActionResolveReferenceQuery(backend: backend, text: request.arguments["text"]?.string, workRef: ref, section: request.arguments["section"]?.string)
            if let text = query.text, !ActionValidation.nonempty(text, max: 1000) { throw ActionContractError.invalid("text") }
            switch try await resolver.resolveReference(query, invocation: invocation) {
            case .unique(let resolved):
                do { try ActionValidation.text(resolved, backend: backend) } catch { throw ActionPortError.invalidResponse }
                try ActionPolicy.work(resolved.workKey, backend: backend, context: context)
                guard ref == nil || ref?.workKey == resolved.workKey else { throw ActionPortError.invalidResponse }
                result = completed(["locator": try ActionJSON.encoded(resolved)])
            case .ambiguous(let candidates): result = try ambiguity(candidates, limit: 25, request: request, context: context, snapshot: snapshot)
            case .notFound: throw ActionPortError.notFound
            }
        case "packages.cancel":
            guard backend == .sefaria, let provider = state as? any ActionOfflinePackageCancellationPort else {
                throw ActionEngineFailure(.notSupported, "package_cancellation_unavailable")
            }
            guard context.allowedWorkKeys == nil else { throw ActionEngineFailure(.failed, "permission_denied") }
            guard let scene = ActionPolicy.foregroundScene(context) else {
                throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
            let expectedHandle: UUID?
            if let raw = request.arguments["operationHandle"]?.string {
                guard let handle = UUID(uuidString: raw) else { throw ActionContractError.invalid("operationHandle") }
                expectedHandle = handle
            } else { expectedHandle = nil }
            let authorization = try await prepareNavigation(sceneID: scene, invocation: invocation, context: context)
            let handle = try await provider.cancelOfflinePackage(operationHandle: expectedHandle, sceneID: scene,
                invocation: invocation, authorization: authorization)
            guard expectedHandle == nil || expectedHandle == handle else { throw ActionPortError.invalidResponse }
            navigationCompletion = authorization
            result = completed(["operationHandle": .string(handle.uuidString), "cancellationRequested": .bool(true)])
        case "packages.list", "packages.status", "packages.checkUpdates":
            guard let provider = state as? any ActionOfflinePackageObservationPort else {
                throw ActionEngineFailure(.notSupported, "offline_packages_unavailable")
            }
            guard context.allowedWorkKeys == nil else {
                throw ActionEngineFailure(.failed, "permission_denied")
            }
            if let requested = request.arguments["backend"],
               try requested.decoded(as: ActionBackendID.self) != backend { throw ActionPortError.staleState }
            switch request.action {
            case "packages.list":
                let refresh = request.arguments["forceRefresh"]?.boolean ?? false
                let packages = try await provider.offlinePackages(forceRefresh: refresh, invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                guard packages.count <= 10_000, Set(packages.map(\.id)).count == packages.count,
                      packages.reduce(0, { $0 + ($1.indexTitles?.count ?? 0) }) <= 100_000,
                      packages.allSatisfy({ package in
                          ActionValidation.nonempty(package.id, max: 512)
                          && ActionValidation.nonempty(package.title, max: 1_000)
                          && (package.heTitle.map { ActionValidation.nonempty($0, max: 1_000) } ?? true)
                          && (package.parentID.map { ActionValidation.nonempty($0, max: 512) && $0 != package.id } ?? true)
                          && package.compressedSize >= 0
                          && (package.indexTitles.map { $0.count <= 100_000 && $0.allSatisfy { ActionValidation.nonempty($0, max: 512) } } ?? true)
                      }) else { throw ActionPortError.invalidResponse }
                result = completed(["packages": try .encoded(packages)])
            case "packages.status":
                let includeWorks = request.arguments["includeWorks"]?.boolean ?? false
                let status = try await provider.offlinePackageStatus(includeWorks: includeWorks, invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                guard validOfflineIDs(status.installedPackageIDs), (status.installedWorkKeys != nil) == includeWorks,
                      status.installedWorkKeys.map(validOfflineIDs) ?? true else { throw ActionPortError.invalidResponse }
                result = completed(try ActionJSON.encoded(status).object ?? [:])
            default:
                let updates = try await provider.offlinePackageUpdates(invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                guard updates.changedWorkCount >= 0,
                      validOfflineIDs(updates.affectedPackageIDs) else { throw ActionPortError.invalidResponse }
                result = completed(["changedWorkCount": .integer(Int64(updates.changedWorkCount)),
                                    "affectedPackageIDs": try .encoded(updates.affectedPackageIDs),
                                    "hasUpdates": .bool(updates.changedWorkCount > 0)])
            }
        case "reader.getSection":
            guard let rawLocator = request.arguments["sectionLocator"] else {
                throw ActionContractError.invalid("sectionLocator")
            }
            let locator = try rawLocator.decoded(as: ActionTextRef.self)
            try ActionPolicy.work(locator.workKey, backend: backend, context: context)
            guard let reader = state as? any ActionSourceTextPort else {
                throw ActionEngineFailure(.notSupported, "source_text_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "maxSegments", default: 20, range: 1...100)
            if let contribution {
                let source = try await contribution.invoke(locator: locator, limit: limit, invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                guard !source.references.isEmpty, source.references.count <= limit,
                      Set(source.references).count == source.references.count,
                      source.payloadJSON.count <= context.maxResultBytes else {
                    throw ActionPortError.invalidResponse
                }
                for ref in source.references {
                    try ActionValidation.text(ref, backend: backend)
                    guard ref.workKey.utf8.elementsEqual(locator.workKey.utf8),
                          locator.catalogRevision == nil || ref.catalogRevision.map({ Data($0.utf8) }) == locator.catalogRevision.map({ Data($0.utf8) }),
                          locator.dataRevision == nil || ref.dataRevision.map({ Data($0.utf8) }) == locator.dataRevision.map({ Data($0.utf8) }) else {
                        throw ActionPortError.invalidResponse
                    }
                }
                let payload = try JSONDecoder().decode(ActionJSON.self, from: source.payloadJSON)
                guard payload.object != nil else { throw ActionPortError.invalidResponse }
                result = completed([ActionSourceTextContribution.resultField: payload])
            } else {
                let section = try await reader.section(at: locator, maximumSegments: limit, invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                try validate(section, requested: locator, limit: limit, byteLimit: context.maxResultBytes)
                result = completed(try ActionJSON.encoded(section).object ?? [:])
            }
        case "reader.relatedRefs":
            guard let input = request.arguments["sourceLocator"] else {
                throw ActionContractError.invalid("sourceLocator")
            }
            let locator = try input.decoded(as: ActionTextRef.self)
            try ActionValidation.text(locator, backend: backend)
            try ActionPolicy.work(locator.workKey, backend: backend, context: context)
            guard let relationships = state as? any ActionRelatedRefsPort else {
                throw ActionEngineFailure(.notSupported, "related_refs_unavailable")
            }
            let original = try await relationships.relatedRefs(for: locator, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard original.count <= 10_000 else { throw ActionPortError.invalidResponse }
            var refs: [ActionTextRef] = []
            var seen = Set<ActionTextRef>()
            var truncated = false
            for (index, ref) in original.enumerated() {
                if index.isMultiple(of: 256) { try await recheck(snapshot, deadline: deadline) }
                do { try ActionValidation.text(ref, backend: backend) }
                catch { throw ActionPortError.invalidResponse }
                if let restricted = context.allowedWorkKeys, restricted[backend]?.contains(ref.workKey) != true { continue }
                guard seen.insert(ref).inserted else { continue }
                if refs.count < 100 { refs.append(ref) } else { truncated = true }
            }
            result = completed(["locators": try .encoded(refs), "truncated": .bool(truncated)])
        case "reader.relatedTopics":
            guard let input = request.arguments["sourceLocator"] else {
                throw ActionContractError.invalid("sourceLocator")
            }
            let locator = try input.decoded(as: ActionTextRef.self)
            try ActionValidation.text(locator, backend: backend)
            try ActionPolicy.work(locator.workKey, backend: backend, context: context)
            guard let relationships = state as? any ActionRelatedTopicsPort else {
                throw ActionEngineFailure(.notSupported, "related_topics_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "limit", default: 25, range: 1...100)
            let original = try await relationships.relatedTopics(for: locator, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard original.count <= 10_000 else { throw ActionPortError.invalidResponse }
            var topics: [ActionRelatedTopic] = []
            var seen = Set<String>()
            var truncated = false
            for (index, topic) in original.enumerated() {
                if index.isMultiple(of: 256) { try await recheck(snapshot, deadline: deadline) }
                guard ActionValidation.nonempty(topic.slug, max: 512),
                      topic.titleHe.map({ ActionValidation.nonempty($0, max: 512) }) ?? true,
                      topic.titleEn.map({ ActionValidation.nonempty($0, max: 512) }) ?? true else {
                    throw ActionPortError.invalidResponse
                }
                guard seen.insert(topic.slug).inserted else { continue }
                if topics.count < limit { topics.append(topic) } else { truncated = true }
            }
            result = completed(["topics": try .encoded(topics), "truncated": .bool(truncated)])
        case "reader.relatedSources":
            guard let input = request.arguments["sourceLocator"] else {
                throw ActionContractError.invalid("sourceLocator")
            }
            let locator = try input.decoded(as: ActionTextRef.self)
            try ActionValidation.text(locator, backend: backend)
            try ActionPolicy.work(locator.workKey, backend: backend, context: context)
            guard let relationships = state as? any ActionRelatedSourcesPort else {
                throw ActionEngineFailure(.notSupported, "related_sources_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "limit", default: 25, range: 1...100)
            let category = request.arguments["category"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let category, category.isEmpty { throw ActionContractError.invalid("category") }
            let original = try await relationships.relatedSources(for: locator, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard original.count <= 10_000 else { throw ActionPortError.invalidResponse }
            var results: [ActionRelatedSource] = []
            var seen = Set<ActionRelatedSource>()
            var truncated = false
            for (index, link) in original.enumerated() {
                if index.isMultiple(of: 256) { try await recheck(snapshot, deadline: deadline) }
                do { try ActionValidation.text(link.locator, backend: backend) }
                catch { throw ActionPortError.invalidResponse }
                guard ActionValidation.nonempty(link.displayRef, max: 1_000),
                      ActionValidation.nonempty(link.category, max: 80),
                      ActionValidation.nonempty(link.relationshipType, max: 80) else {
                    throw ActionPortError.invalidResponse
                }
                if let restricted = context.allowedWorkKeys, restricted[backend]?.contains(link.locator.workKey) != true { continue }
                if let category, link.category.compare(category, options: .caseInsensitive) != .orderedSame { continue }
                guard seen.insert(link).inserted else { continue }
                if results.count < limit { results.append(link) } else { truncated = true }
            }
            result = completed(["sources": try .encoded(results), "truncated": .bool(truncated)])
        case "catalog.listAuthors":
            guard let provider = state as? any ActionCatalogAuthorsPort else {
                throw ActionEngineFailure(.notSupported, "catalog_authors_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "limit", default: 25, range: 1...100)
            let query = request.arguments["query"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
            let original = try await provider.catalogAuthors(backend: backend, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard original.count <= 100_000 else { throw ActionPortError.invalidResponse }
            let locale = Locale(identifier: "en_US_POSIX")
            var ids = Set<String>()
            var authors: [ActionCatalogAuthor] = []
            var truncated = false
            for (index, author) in original.enumerated() {
                if index.isMultiple(of: 256) { try await recheck(snapshot, deadline: deadline) }
                guard ActionValidation.nonempty(author.id, max: 512), ActionValidation.nonempty(author.name, max: 512),
                      ids.insert(author.id).inserted else { throw ActionPortError.invalidResponse }
                if let query, author.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                                                locale: locale) == nil { continue }
                if authors.count < limit { authors.append(author) } else { truncated = true }
            }
            result = completed(["authors": try .encoded(authors), "truncated": .bool(truncated)])
        case "reader.getNavigationStructures":
            guard let rawWork = request.arguments["workRef"] else { throw ActionContractError.invalid("workRef") }
            let work = try rawWork.decoded(as: ActionWorkRef.self)
            try ActionPolicy.work(work.workKey, backend: backend, context: context)
            guard let provider = state as? any ActionNavigationStructurePort else {
                throw ActionEngineFailure(.notSupported, "navigation_structures_unavailable")
            }
            let structures = try await provider.navigationStructures(for: work, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard structures.count <= 128,
                  Set(structures.map(\.id)).count == structures.count,
                  structures.allSatisfy({ ActionValidation.nonempty($0.id, max: 512)
                      && ActionValidation.nonempty($0.title, max: 512) }) else { throw ActionPortError.invalidResponse }
            result = completed(["workRef": try .encoded(work), "structures": try .encoded(structures)])
        case "reader.navigationItems":
            guard let rawWork = request.arguments["workRef"] else { throw ActionContractError.invalid("workRef") }
            let work = try rawWork.decoded(as: ActionWorkRef.self)
            try ActionPolicy.work(work.workKey, backend: backend, context: context)
            guard let provider = state as? any ActionNavigationItemsPort else {
                throw ActionEngineFailure(.notSupported, "navigation_items_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "limit", default: 25, range: 1...100)
            let structureID = request.arguments["structureID"]?.string
            let items = try await provider.navigationItems(for: work, structureID: structureID,
                                                           maximumEntries: limit + 1, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard items.count <= limit + 1, Set(items.map(\.locator)).count == items.count else {
                throw ActionPortError.invalidResponse
            }
            for item in items {
                do { try ActionValidation.text(item.locator, backend: backend) }
                catch { throw ActionPortError.invalidResponse }
                guard item.locator.workKey.utf8.elementsEqual(work.workKey.utf8),
                      ActionValidation.nonempty(item.title, max: 512) else { throw ActionPortError.invalidResponse }
            }
            result = completed(["workRef": try .encoded(work), "items": try .encoded(Array(items.prefix(limit))),
                                "truncated": .bool(items.count > limit)])
        case "reader.listVersions":
            guard let rawWork = request.arguments["workRef"] else { throw ActionContractError.invalid("workRef") }
            let work = try rawWork.decoded(as: ActionWorkRef.self)
            try ActionPolicy.work(work.workKey, backend: backend, context: context)
            guard let provider = state as? any ActionVersionListPort else {
                throw ActionEngineFailure(.notSupported, "version_provider_unavailable")
            }
            let versions = try await provider.versions(for: work, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard versions.count <= 500, versions.allSatisfy({ version in
                ActionValidation.nonempty(version.title, max: 512)
                    && ActionValidation.nonempty(version.language, max: 64)
                    && (version.actualLanguage?.utf8.count ?? 0) <= 64
                    && (version.sourceURL?.utf8.count ?? 0) <= 2_048
                    && (version.license?.utf8.count ?? 0) <= 512
                    && (version.notes?.utf8.count ?? 0) <= 16_384
            }) else { throw ActionPortError.invalidResponse }
            result = completed(["workRef": try .encoded(work), "versions": try .encoded(versions)])
        case "reader.getTOC":
            guard let rawWork = request.arguments["workRef"] else { throw ActionContractError.invalid("workRef") }
            let work = try rawWork.decoded(as: ActionWorkRef.self)
            try ActionPolicy.work(work.workKey, backend: backend, context: context)
            guard let toc = state as? any ActionTableOfContentsPort else {
                throw ActionEngineFailure(.notSupported, "table_of_contents_unavailable")
            }
            let limit = try ActionValidation.integer(request.arguments, key: "limit", default: 20, range: 1...100)
            let entries = try await toc.tableOfContents(for: work, maximumEntries: limit + 1, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard entries.count <= limit + 1 else { throw ActionPortError.invalidResponse }
            for entry in entries {
                do { try ActionValidation.text(entry.locator, backend: backend) }
                catch { throw ActionPortError.invalidResponse }
                guard entry.locator.workKey == work.workKey, ActionValidation.nonempty(entry.title, max: 512) else {
                    throw ActionPortError.invalidResponse
                }
            }
            result = completed(["workRef": try .encoded(work), "entries": try .encoded(Array(entries.prefix(limit))),
                                "truncated": .bool(entries.count > limit)])
        case "search.query":
            guard let query = searchQuery else { throw ActionPortError.invalidResponse }
            let page = try await search.search(query, invocation: invocation)
            try validate(page, query: query, context: context)
            result = completed(try ActionJSON.encoded(page).object ?? [:])
        case "search.countOccurrences":
            guard let query = occurrenceQuery, let counter = search as? any ActionOccurrenceCountPort else {
                throw ActionEngineFailure(.notSupported, "exact_count_unavailable")
            }
            // Validate every source-owned work/revision before asking for a
            // corpus count. A plausible book identifier is not source evidence.
            for ref in query.scopeWorkRefs {
                let resolution = try await resolver.resolveWork(.init(backend: backend, query: nil, workRef: ref, limit: 1),
                                                                invocation: invocation)
                guard case .unique(let resolved) = resolution, resolved == ref else { throw ActionPortError.notFound }
                try await recheck(snapshot, deadline: deadline)
            }
            let count = try await counter.countOccurrences(query, invocation: invocation)
            try count.validate(query: query, invocation: invocation)
            result = completed([
                "count": .unsigned(count.count),
                "countUnit": .string("matching_occurrences"),
                "precision": .string("exact"),
                "matchingDocuments": .unsigned(count.matchingDocuments),
                "normalizedToken": .string(count.normalizedToken),
                "query": try .encoded(query),
                "searchQuery": try .encoded(query.permissionQuery),
                "evidence": try .encoded(count.evidence)
            ])
        case "notes.prepareDraft":
            guard let rawLocator = request.arguments["locator"] else { throw ActionContractError.invalid("locator") }
            let locator = try rawLocator.decoded(as: ActionTextRef.self)
            try ActionPolicy.work(locator.workKey, backend: backend, context: context)
            guard request.requestedPresentation != .headless, let scene = ActionPolicy.foregroundScene(context),
                  let noteUI = ui as? any ActionNoteDraftUICommandSink else {
                throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
            guard await noteUI.canPrepareNoteDraft(in: scene) else {
                throw ActionEngineFailure(.unavailable, "exact_note_selection_unavailable")
            }
            let exact = ActionReaderDestination(sectionLocator: locator)
            guard try await resolver.validateDestination(exact, invocation: invocation) == exact else {
                throw ActionPortError.invalidResponse
            }
            let draft = ActionNoteDraftRequest(locator: locator, selectedText: request.arguments["selectedText"]?.string,
                proposedText: request.arguments["proposedText"]?.string)
            try await recheck(snapshot, deadline: deadline)
            try await noteUI.prepareNoteDraft(draft, context: context, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            let authorization: ActionNavigationPreparation?
            if let navigationAuthority {
                guard let backendAuthority = state as? any ActionSynchronousBackendStatePort else {
                    throw ActionNavigationError(.unavailable, "synchronous_navigation_authority_unavailable")
                }
                authorization = try await ActionNavigationPreparation(authority: navigationAuthority, backendAuthority: backendAuthority,
                    invocation: invocation, sceneID: scene, context: context, destination: nil, clock: clock, noteDraft: draft)
            } else { authorization = nil }
            let command = ActionPrepareNoteDraftCommand(draft: draft, sceneID: scene, invocation: invocation,
                navigationAuthorization: authorization)
            switch try await noteUI.presentNoteDraft(command) {
            case .acknowledged(let receipt):
                guard receipt.requestId == request.requestId, receipt.snapshot == snapshot, receipt.sceneID == scene,
                      receipt.draft == draft, receipt.isUnsaved else {
                    throw ActionNativeUIFailure(status: .failed,
                        failure: .init(code: "native_effect_uncertain", message: "", retryable: false))
                }
                navigationCompletion = authorization; noteCompletion = (noteUI, receipt)
                result = ActionResult(request: request, status: .completed,
                    data: ["locator": try .encoded(locator), "saved": .bool(false)],
                    backend: backend, backendGeneration: snapshot.generation, effects: ["note_draft_opened"])
            case .queued(let handle):
                guard handle.range(of: "^[A-Za-z0-9_-]{8,128}$", options: .regularExpression) != nil else { throw ActionPortError.invalidResponse }
                result = ActionResult(request: request, status: .uiQueued, data: ["handle": .string(handle)],
                    backend: backend, backendGeneration: snapshot.generation, effects: ["note_draft_queued"])
            case .requiresForeground: throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
        case "search.openResults":
            guard let query = openResultsQuery else { throw ActionPortError.invalidResponse }
            if let reason = ActionSearchResultsQuery.unsupportedReason(query.search) {
                throw ActionEngineFailure(.notSupported, reason)
            }
            guard request.requestedPresentation != .headless, let scene = ActionPolicy.foregroundScene(context),
                  let searchUI = ui as? any ActionSearchResultsUICommandSink else {
                throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
            guard await searchUI.canOpenSearchResults(in: scene) else {
                throw ActionEngineFailure(.unavailable, "native_search_results_unavailable")
            }
            // Scope identities are resolved by the original canonical catalog,
            // never fabricated from a displayed label or an arbitrary integer.
            for ref in query.search.scopeWorkRefs {
                let resolution = try await resolver.resolveWork(.init(backend: backend, query: nil, workRef: ref, limit: 1), invocation: invocation)
                guard case .unique(let resolved) = resolution, resolved == ref else { throw ActionPortError.notFound }
                try await recheck(snapshot, deadline: deadline)
            }
            try await searchUI.prepareSearchResults(query, context: context, invocation: invocation)
            try await recheck(snapshot, deadline: deadline)
            guard let navigationAuthority, let backendAuthority = state as? any ActionSynchronousBackendStatePort else {
                throw ActionNavigationError(.unavailable, "synchronous_navigation_authority_unavailable")
            }
            let authorization = try await ActionNavigationPreparation(authority: navigationAuthority,
                backendAuthority: backendAuthority, invocation: invocation, sceneID: scene,
                context: context, destination: nil, clock: clock, searchQuery: query)
            let command = ActionOpenSearchResultsCommand(query: query, sceneID: scene, invocation: invocation,
                navigationAuthorization: authorization)
            switch try await searchUI.openSearchResults(command) {
            case .acknowledged(let receipt):
                guard receipt.requestId == request.requestId, receipt.snapshot == snapshot, receipt.sceneID == scene,
                      receipt.query == query, receipt.submissionRevision > 0 else {
                    throw ActionNativeUIFailure(status: .failed,
                        failure: .init(code: "native_effect_uncertain", message: "", retryable: false))
                }
                navigationCompletion = authorization
                searchCompletion = (searchUI, command, receipt)
                result = ActionResult(request: request, status: .completed, backend: backend,
                    backendGeneration: snapshot.generation, effects: ["search_results_opened"])
            case .queued(let handle):
                guard handle.range(of: "^[A-Za-z0-9_-]{8,128}$", options: .regularExpression) != nil else { throw ActionPortError.invalidResponse }
                result = ActionResult(request: request, status: .uiQueued, data: ["handle": .string(handle)],
                    backend: backend, backendGeneration: snapshot.generation, effects: ["search_command_queued"])
            case .requiresForeground:
                throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
        case "reader.open", "reader.openCommentary":
            let destination: ActionReaderDestination
            if request.action == "reader.openCommentary" {
                guard let commentary = resolver as? any ActionCommentaryResolverPort,
                      let rawBase = request.arguments["baseLocator"] else { throw ActionPortError.notSupported }
                let base = try rawBase.decoded(as: ActionTextRef.self)
                let selected = try request.arguments["workRef"]?.decoded(as: ActionWorkRef.self)
                try ActionPolicy.work(base.workKey, backend: backend, context: context)
                if let selected { try ActionPolicy.work(selected.workKey, backend: backend, context: context) }
                let resolved = try await commentary.resolveCommentary(.init(baseLocator: base, workRef: selected,
                    commentaryQuery: request.arguments["commentaryQuery"]?.string), invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
                switch resolved {
                case .unique(let value):
                    do {
                        try ActionValidation.text(value.sectionLocator, backend: backend)
                        if let focus = value.focusLocator {
                            try ActionValidation.text(focus, backend: backend)
                            guard focus.workKey == value.sectionLocator.workKey else { throw ActionPortError.invalidResponse }
                        }
                    } catch { throw ActionPortError.invalidResponse }
                    guard value.presentationMode == .sameTab,
                          selected == nil || selected?.workKey == value.sectionLocator.workKey else { throw ActionPortError.invalidResponse }
                    // A commentary is another source. Preserve the base reader
                    // through the existing native new-tab reservation.
                    destination = ActionReaderDestination(sectionLocator: value.sectionLocator,
                        focusLocator: value.focusLocator, presentationMode: .newTab)
                case .ambiguous(let candidates):
                    return try ambiguity(candidates, limit: 25, request: request, context: context, snapshot: snapshot)
                case .notFound: throw ActionPortError.notFound
                }
            } else { destination = try ActionValidation.destination(request.arguments) }
            try ActionPolicy.work(destination.sectionLocator.workKey, backend: backend, context: context)
            guard request.requestedPresentation != .headless, let scene = ActionPolicy.foregroundScene(context),
                  let ui else { throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable") }
            let validated = try await resolver.validateDestination(destination, invocation: invocation)
            guard validated == destination else { throw ActionPortError.invalidResponse }
            try await recheck(snapshot, deadline: deadline)
            if request.action == "reader.openCommentary" {
                guard let preparedUI = ui as? any ActionCommentaryUICommandSink else { throw ActionPortError.notSupported }
                try await preparedUI.prepareCommentaryReader(validated, context: context, invocation: invocation)
                try await recheck(snapshot, deadline: deadline)
            }
            let authorization: ActionNavigationPreparation?
            if let navigationAuthority {
                guard let backendAuthority = state as? any ActionSynchronousBackendStatePort else {
                    throw ActionNavigationError(.unavailable, "synchronous_navigation_authority_unavailable")
                }
                authorization = try await ActionNavigationPreparation(authority: navigationAuthority, backendAuthority: backendAuthority, invocation: invocation, sceneID: scene,
                    context: context, destination: validated, clock: clock)
            } else { authorization = nil }
            let command = ActionOpenReaderCommand(destination: validated, sceneID: scene, invocation: invocation, navigationAuthorization: authorization)
            let acknowledgement = try await ui.open(command)
            try await recheck(snapshot, deadline: deadline)
            switch acknowledgement {
            case .acknowledged(let receipt):
                guard receipt.requestId == request.requestId, receipt.snapshot == snapshot, receipt.sceneID == scene,
                      receipt.destination == validated else { throw ActionPortError.invalidResponse }
                navigationCompletion = authorization
                // An additive continuation describes only the exact source
                // target acknowledged by the original native reader. It is
                // metadata, never a substitute for the next action's grant.
                let continuation: ActionObject? = request.action == "reader.openCommentary"
                    ? ["destination": try .encoded(receipt.destination),
                       "locator": try .encoded(receipt.destination.focusLocator ?? receipt.destination.sectionLocator)] : nil
                result = ActionResult(request: request, status: .completed, data: continuation,
                    backend: backend, backendGeneration: snapshot.generation, effects: ["reader_opened"])
            case .queued(let handle):
                guard handle.range(of: "^[A-Za-z0-9_-]{8,128}$", options: .regularExpression) != nil else { throw ActionPortError.invalidResponse }
                result = ActionResult(request: request, status: .uiQueued, data: ["handle": .string(handle)], backend: backend, backendGeneration: snapshot.generation, effects: ["reader_command_queued"])
            case .requiresForeground: throw ActionEngineFailure(.requiresForeground, "app_scene_unavailable")
            }
        default: throw ActionEngineFailure(.notSupported, "action_not_implemented")
        }
        do {
            try await recheck(snapshot, deadline: deadline)
            // Final live native evidence follows every retained authority read.
            if let noteCompletion {
                try await Self.validateNoteDraftCompletion(authorization: navigationCompletion,
                    port: noteCompletion.0, receipt: noteCompletion.1, invocation: invocation)
            } else if let searchCompletion, let navigationCompletion {
                try await Self.validateSearchCompletion(searchCompletion, authorization: navigationCompletion)
            } else if let navigationCompletion { try await navigationCompletion.validateCompletion() }
        } catch {
            if noteCompletion != nil || searchCompletion != nil {
                let status = (error as? ActionEngineFailure)?.status ?? (error as? ActionNavigationError)?.status
                    ?? ((error as? ActionPortError) == .staleState ? .staleState : (error is CancellationError ? .cancelled : .failed))
                throw ActionNativeUIFailure(status: status,
                    failure: .init(code: "native_effect_uncertain", message: "", retryable: false))
            }
            throw error
        }
        return result
    }

    @MainActor private static func validateNoteDraftCompletion(authorization: ActionNavigationPreparation?,
        port: any ActionNoteDraftUICommandSink, receipt: ActionNoteDraftReceipt, invocation: ActionPortInvocation) throws {
        // The backend facet may synchronously revoke or change a native source.
        // Observe the original editor AFTER that final Core authority read.
        try authorization?.validateCompletion()
        try port.validateNoteDraftCompletion(receipt, invocation: invocation)
    }

    @MainActor private static func validateSearchCompletion(
        _ completion: ((any ActionSearchResultsUICommandSink), ActionOpenSearchResultsCommand, ActionSearchResultsReceipt),
        authorization: ActionNavigationPreparation) throws {
        try authorization.validateCompletion()
        try completion.0.validateSearchResultsCompletion(completion.1, receipt: completion.2)
    }

    private func recheck(_ snapshot: ActionBackendSnapshot, deadline: UInt64) async throws {
        try checkDeadline(deadline)
        let current = try await state.snapshot()
        try checkDeadline(deadline)
        guard current == snapshot else { throw ActionEngineFailure(.staleState, "backend_generation_changed") }
    }
    private func checkDeadline(_ deadline: UInt64) throws {
        try Task.checkCancellation()
        guard clock.now() < deadline else { throw ActionEngineFailure(.cancelled, "deadline_exceeded") }
    }

    private func ambiguity(_ candidates: [ActionCandidate], limit: Int, request: ActionRequest,
                           context: ActionExecutionContext, snapshot: ActionBackendSnapshot) throws -> ActionResult {
        guard !candidates.isEmpty, candidates.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let capped = Array(candidates.prefix(min(25, limit)))
        var safeCandidates: [ActionCandidate] = []
        for candidate in capped {
            guard ActionValidation.nonempty(candidate.title, max: 512), (candidate.reason?.unicodeScalars.count ?? 0) <= 500 else { throw ActionPortError.invalidResponse }
            try ActionValidation.bounded(.object(candidate.ref))
            let work: String
            switch candidate.kind {
            case .work, .commentary:
                guard let schema = registry.descriptor(for: "catalog.resolveWork")?.argumentsSchema.object?["properties"]?.object?["workRef"] else { throw ActionPortError.invalidResponse }
                do { try ActionSchemaValidator.validate(.object(candidate.ref), schema: schema) } catch { throw ActionPortError.invalidResponse }
                let ref = try ActionJSON.object(candidate.ref).decoded(as: ActionWorkRef.self)
                try ActionValidation.work(ref, backend: snapshot.backend); work = ref.workKey
            case .section, .segment:
                guard let schema = registry.descriptor(for: "reader.getSection")?.argumentsSchema.object?["properties"]?.object?["sectionLocator"] else { throw ActionPortError.invalidResponse }
                do { try ActionSchemaValidator.validate(.object(candidate.ref), schema: schema) } catch { throw ActionPortError.invalidResponse }
                let ref = try ActionJSON.object(candidate.ref).decoded(as: ActionTextRef.self)
                try ActionValidation.text(ref, backend: snapshot.backend); work = ref.workKey
            }
            try ActionPolicy.work(work, backend: snapshot.backend, context: context)
            // Explanations are optional. Do not relay opaque provider debug text
            // (paths, SQL or private notes) as a user-facing reason.
            safeCandidates.append(ActionCandidate(ref: candidate.ref, title: candidate.title, kind: candidate.kind, confidenceBand: candidate.confidenceBand))
        }
        return ActionResult(request: request, status: .needsDisambiguation, candidates: safeCandidates, backend: snapshot.backend, backendGeneration: snapshot.generation)
    }
    private func validate(_ section: ActionSourceTextSection, requested: ActionTextRef,
                          limit: Int, byteLimit: Int) throws {
        // A focused window can omit preceding source segments even when its
        // remaining suffix is shorter than the requested maximum.
        guard !section.segments.isEmpty, section.segments.count <= limit,
              ActionValidation.nonempty(section.displayRef, max: 1_000) else {
            throw ActionPortError.invalidResponse
        }
        var textBytes = 0
        var seen = Set<ActionTextRef>()
        for segment in section.segments {
            guard seen.insert(segment.locator).inserted else { throw ActionPortError.invalidResponse }
            textBytes += segment.sourceText.utf8.count
            guard textBytes <= byteLimit else { throw ActionEngineFailure(.failed, "result_budget_exceeded") }
        }
        for ref in [section.sectionLocator] + section.segments.map(\.locator) {
            do { try ActionValidation.text(ref, backend: requested.backend) }
            catch { throw ActionPortError.invalidResponse }
            guard ref.workKey == requested.workKey,
                  requested.catalogRevision == nil || ref.catalogRevision == requested.catalogRevision,
                  requested.dataRevision == nil || ref.dataRevision == requested.dataRevision else {
                throw ActionPortError.invalidResponse
            }
        }
    }

    private func validate(_ page: ActionSearchPage, query: ActionSearchQuery, context: ActionExecutionContext) throws {
        guard page.hits.count <= query.limit, Set(page.hits.map(\.id)).count == page.hits.count,
              page.total == nil || page.total! >= 0, page.precision != .exact || page.total != nil else { throw ActionPortError.invalidResponse }
        if let next = page.nextOffset { guard next > query.offset, next <= 100_000 else { throw ActionPortError.invalidResponse } }
        if page.precision == .exact, page.totalSemantics == .matchingSegments, let total = page.total {
            guard total >= query.offset + page.hits.count || page.hits.isEmpty else { throw ActionPortError.invalidResponse }
        }
        let scope = Set(query.scopeWorkRefs.map(\.workKey))
        for hit in page.hits {
            do { try ActionValidation.text(hit.locator, backend: query.backend) } catch { throw ActionPortError.invalidResponse }
            try ActionPolicy.work(hit.locator.workKey, backend: query.backend, context: context)
            guard ActionValidation.nonempty(hit.id, max: 512), hit.title.unicodeScalars.count <= 512, hit.snippet.unicodeScalars.count <= 2000,
                  scope.isEmpty || scope.contains(hit.locator.workKey) else { throw ActionPortError.invalidResponse }
        }
    }

    /// Discovery is policy- and availability-filtered, never the raw29 catalog.
    private func noteDraftAvailable(context: ActionExecutionContext) async -> Bool {
        guard let scene = ActionPolicy.foregroundScene(context), let noteUI = ui as? any ActionNoteDraftUICommandSink else { return false }
        return await noteUI.canPrepareNoteDraft(in: scene)
    }

    private func searchResultsAvailable(context: ActionExecutionContext) async -> Bool {
        guard let scene = ActionPolicy.foregroundScene(context), let searchUI = ui as? any ActionSearchResultsUICommandSink else { return false }
        return await searchUI.canOpenSearchResults(in: scene)
    }

    private func commentaryNavigationAvailable() async -> Bool {
        guard ui is any ActionCommentaryUICommandSink,
              let commentary = resolver as? any ActionCommentaryResolverPort else { return false }
        return await commentary.canResolveCommentary()
    }

    private func validOfflineIDs(_ values: [String]) -> Bool {
        values.count <= 100_000 && Set(values).count == values.count
            && values.allSatisfy { ActionValidation.nonempty($0, max: 512) }
    }

    public func advertisedActions(for backend: ActionBackendID, context: ActionExecutionContext) async -> [ActionDescriptor] {
        let request = ActionRequest(action: "system.listBackends", arguments: ["includeReadiness": .bool(true)], expectedBackend: backend)
        let result = await execute(request, context: context)
        guard result.status == .completed, let reports = result.data?["backends"]?.array,
              let report = reports.first(where: { $0.object?["id"] == .string(backend.rawValue) })?.object,
              let operations = report["operations"]?.object else { return [] }
        return registry.descriptors.filter { descriptor in
            guard ActionRegistry.implemented.contains(descriptor.id), operations[descriptor.id]?.object?["availableNow"] == .bool(true) else { return false }
            guard (try? ActionPolicy.authorize(descriptor, context: context, backend: backend)) != nil else { return false }
            return !["reader.open", "reader.openCommentary", "notes.prepareDraft", "search.openResults"].contains(descriptor.id) || (ActionPolicy.foregroundScene(context) != nil && ui != nil)
        }
    }

    /// Host opt-in for a cold, installed search source. The normal advertisement
    /// and system report retain their original availableNow semantics. This
    /// projection uses one canonical metadata request and may add only the fixed
    /// read action after a separate positive, source-bound observation.
    public func advertisedActionsWithExistingSearchPreparation(for backend: ActionBackendID,
                                                               context: ActionExecutionContext) async -> [ActionDescriptor] {
        let request = ActionRequest(action: "system.listBackends", arguments: ["includeReadiness": .bool(true)], expectedBackend: backend)
        let result = await execute(request, context: context)
        guard result.status == .completed, let reports = result.data?["backends"]?.array,
              let report = reports.first(where: { $0.object?["id"] == .string(backend.rawValue) })?.object,
              let operations = report["operations"]?.object else { return [] }
        let available = registry.descriptors.filter { descriptor in
            guard ActionRegistry.implemented.contains(descriptor.id), operations[descriptor.id]?.object?["availableNow"] == .bool(true) else { return false }
            guard (try? ActionPolicy.authorize(descriptor, context: context, backend: backend)) != nil else { return false }
            return !["reader.open", "reader.openCommentary", "notes.prepareDraft", "search.openResults"].contains(descriptor.id) || (ActionPolicy.foregroundScene(context) != nil && ui != nil)
        }
        guard !available.contains(where: { $0.id == "search.query" }), backend == .otzaria,
              let descriptor = registry.descriptors.first(where: { $0.id == "search.query" }),
              ActionRegistry.implemented.contains(descriptor.id),
              operations[descriptor.id]?.object?["registered"] == .bool(true),
              operations[descriptor.id]?.object?["supported"] == .bool(true),
              (try? ActionPolicy.authorize(descriptor, context: context, backend: backend)) != nil,
              let observationPort = search as? any ActionSearchPreparationObservationPort,
              observationPort.hasSearchExecutionPreparation,
              let snapshot = ledger[RequestKey(subject: context.subjectID, id: request.requestId)]?.snapshot,
              snapshot.backend == backend, result.backendGeneration == snapshot.generation,
              workers < maxWorkers else { return available }
        let (sum, overflow) = clock.now().addingReportingOverflow(5_000_000_000)
        let deadline = overflow ? UInt64.max : sum
        let invocation = ActionPortInvocation(requestId: request.requestId, snapshot: snapshot,
            deadlineUptimeNanoseconds: deadline)
        do {
            try await recheck(snapshot, deadline: deadline)
            guard workers < maxWorkers else { return [] }
            workers += 1
            let observation = try await ActionDeadline.run(until: deadline, clock: clock, operation: {
                try await observationPort.observeExistingSearchPreparation(invocation: invocation)
            }, onWorkerFinished: { [weak self] in await self?.workerFinished() })
            try await recheck(snapshot, deadline: deadline)
            guard observation == .eligible(invocation: invocation) else { return available }
            return available + [descriptor]
        } catch {
            // A failed/stale/cancelled observation cannot retain an earlier
            // projection across its await, let alone advertise the cold action.
            return []
        }
    }

    private func equivalent(_ lhs: ActionRequest, _ rhs: ActionRequest) throws -> Bool {
        if lhs == rhs { return true }
        // Already-validated signed/unsigned storage for the same JSON integer
        // must not turn a typed-to-wire retry into a different logical request.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(lhs) == encoder.encode(rhs)
    }

    private func checkedResult(_ result: ActionResult, request: ActionRequest, context: ActionExecutionContext) -> ActionResult {
        do {
            let data = try ActionWireCodec.encodeResult(result)
            guard data.count <= context.maxResultBytes else { throw ActionEngineFailure(.failed, "result_budget_exceeded") }
            return result
        } catch { return failure(request, error: error) }
    }
    private func safeError(_ code: String) -> ActionFailure {
        ActionFailure(code: code, message: "Action could not complete (\(code)).", retryable: ["backend_unavailable", "device_offline", "app_scene_unavailable", "backend_generation_changed", "executor_busy", "request_in_progress"].contains(code))
    }
    private func failure(_ request: ActionRequest, error: any Error) -> ActionResult {
        let status: ActionStatus, code: String
        var nativeFailure: ActionFailure?
        if let e = error as? ActionEngineFailure { status = e.status; code = e.code }
        else if let e = error as? ActionOccurrenceFailure {
            switch e {
            case .unsupportedQuery: status = .notSupported; code = "occurrence_query_unavailable"
            case .incompleteCoverage: status = .unavailable; code = "occurrence_coverage_unavailable"
            case .budgetExceeded: status = .unavailable; code = "occurrence_budget_exceeded"
            case .cancelled: status = .cancelled; code = "cancelled"
            case .deadlineExceeded: status = .cancelled; code = "deadline_exceeded"
            case .staleIndex: status = .staleState; code = "backend_generation_changed"
            }
        }
        else if error is CancellationError { status = .cancelled; code = "cancelled" }
        else if error is ActionContractError || error is DecodingError { status = .failed; code = "invalid_arguments" }
        else if let e = error as? ActionNavigationError { status = e.status; code = e.code }
        else if let e = error as? ActionNativeUIFailure { status = e.status; code = e.failure.code; nativeFailure = e.failure }
        else if let e = error as? ActionPortError {
            switch e {
            case .unavailable: status = .unavailable; code = "backend_unavailable"
            case .notSupported: status = .notSupported; code = "capability_unavailable"
            case .notFound: status = .failed; code = "not_found"
            case .staleState: status = .staleState; code = "backend_generation_changed"
            case .invalidResponse: status = .failed; code = "invalid_backend_response"
            }
        } else { status = .failed; code = "provider_failed" }
        // Never echo malformed action names or arbitrary provider descriptions.
        let safe = request.action.unicodeScalars.count <= 80 && request.action.range(of: "^[a-z][a-zA-Z0-9]*(\\.[a-zA-Z0-9]+)+$", options: .regularExpression) != nil
            ? request : ActionRequest(requestId: request.requestId, action: "system.invalid")
        return ActionResult(request: safe, status: status, error: nativeFailure ?? safeError(code), backend: request.expectedBackend)
    }
}
