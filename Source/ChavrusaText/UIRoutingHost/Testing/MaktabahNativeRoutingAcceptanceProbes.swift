#if os(iOS) && DEBUG
import AppIntents
import ChavrusaUIRoutingHost
import CryptoKit
import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import OtzariaActionCore
import OtzariaUIRouting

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
                    guard actionAcceptanceOwns(scene) else {
                        throw UIRouteError(.staleState, "count_acceptance_scene_changed")
                    }
                    let ref = try ActionAppIdentityBridge.actionRef(locator)
                    let source = try actionAcceptanceSource(in: scene)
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
                    try actionAcceptanceIssue(context, in: scene)
                    defer { actionAcceptanceFinish(context, in: scene) }
                    let submission = search.submissionRevision
                    let originalRows = search.results.map(\.stableID)
                    func requireSameOriginalSource() throws {
                        try Task.checkCancellation()
                        guard actionAcceptanceContextIsCurrent(context, in: scene),
                              actionAcceptanceOwns(scene),
                              manager.currentMode == .viewer,
                              MaktabahNativeInspectorBinding.currentReader(in: manager) === reader,
                              try actionAcceptanceSource(in: scene) == source,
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
                            guard self.actionAcceptanceOwns(scene) else { throw ActionPortError.staleState }
                            let ref = try ActionAppIdentityBridge.actionRef(locator)
                            let source = try self.actionAcceptanceSource(in: scene)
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
                                guard actionAcceptanceOwns(scene), scene.mounted, scene.foreground,
                                      manager.activeTabId == tabID else { throw ActionPortError.staleState }
                                let tabs = manager.openTabs.filter { $0.id == tabID }
                                guard tabs.count == 1, tabs[0].viewModel === reader,
                                      reader.contentLoadCoordinator.currentRequestToken() == loaded.requestToken,
                                      reader.currentDestination == loaded.requested,
                                      reader.backendSection?.locator == loaded.loaded.sectionLocator,
                                      reader.selectedSegmentLocator == locator,
                                      case .loaded = reader.state else { throw ActionPortError.staleState }
                                let observed = try actionAcceptanceSource(in: scene)
                                guard observed.matchesReadAuthority(source) else { throw ActionPortError.staleState }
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
                                      let service = self.actionAcceptanceReaderService() else {
                                    throw ActionPortError.invalidResponse
                                }
                                let windows = try self.actionAcceptanceReaderWindows(in: scene, backend: ref.backend)
                                guard windows.count == 1, let window = windows.first else { throw ActionPortError.staleState }
                                let baseWork = try NativeReaderIntentService.Work(reference:
                                    .init(backend: ref.backend, workKey: ref.workKey, catalogRevision: ref.catalogRevision), title: "")
                                let location = try NativeReaderIntentService.Location(reference: ref, title: "")
                                let targetWork = ActionWorkRef(backend: ref.backend, workKey: target)
                                let commentary = try NativeReaderIntentService.Work(reference: targetWork, title: "")
                                var observed: ActionSemanticJourneyResult?
                                var duplicateObservation = false
                                self.setActionAcceptanceReaderObserver { request, result, receipts in
                                    guard request.locator == ref, request.windowIdentifier == window.id,
                                          let draft = request.commentaryDraft, draft.workRef == targetWork,
                                          draft.proposedText.utf8.elementsEqual(proposal.utf8) else { return }
                                    if observed != nil { duplicateObservation = true; return }
                                    observed = result; intentReceipts = receipts
                                }
                                defer { self.setActionAcceptanceReaderObserver(nil) }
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
    func recordPublicSearchContinuationEvidence(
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
