import Foundation

@main @MainActor enum GlobalSearchStartLifetimeControls {
    enum Scenario {
        case currentGlobal(BackendID)
        case currentResume
        case currentPause
        case cancelBeforeEntry
        case cancelPaused
        case cancelRunning
        case cancelResume
        case cancelPause
        case stopOnlyPaused
        case switchPaused
        case switchRunning
        case clearRunning
        case replacePaused
    }
    static var cases: [[String: Any]] = []
    static func run(_ name: String, _ scenario: Scenario) async {
        var backend: BackendID = .sefaria
        var point: ControlledPrecheckEngine.Point?
        var enginePaused = false
        var engineRunning = false
        var direct = false
        var expectedQueries: [String] = []
        var expectedStops = 0
        var expectedPaused = false
        var expectedGenerationUnchangedAfterRetirement = true
        switch scenario {
        case .currentGlobal(let value):
            backend = value; expectedQueries = ["current"]; expectedStops = 1
            expectedGenerationUnchangedAfterRetirement = false
        case .currentResume:
            enginePaused = true; direct = true
            expectedGenerationUnchangedAfterRetirement = false
        case .currentPause:
            engineRunning = true; direct = true; expectedPaused = true
            expectedGenerationUnchangedAfterRetirement = false
        case .cancelBeforeEntry:
            expectedStops = 2
        case .cancelPaused:
            point = .currentlyPaused; expectedStops = 2
        case .cancelRunning:
            point = .isRunning; expectedStops = 2
        case .cancelResume:
            point = .resume; enginePaused = true; direct = true; expectedStops = 1
        case .cancelPause:
            point = .pause; engineRunning = true; direct = true; expectedStops = 1
        case .stopOnlyPaused:
            point = .currentlyPaused; direct = true; expectedStops = 1
        case .switchPaused:
            point = .currentlyPaused; expectedStops = 4
        case .switchRunning:
            backend = .sefariaEmbedded; point = .isRunning; expectedStops = 4
        case .clearRunning:
            point = .isRunning; expectedStops = 3
        case .replacePaused:
            point = .currentlyPaused; expectedQueries = ["replacement"]; expectedStops = 2
            expectedGenerationUnchangedAfterRetirement = false
        }
        let coordinator = BackendCoordinator.shared
        let providers = coordinator.reset(backend)
        let engine = ControlledPrecheckEngine(hold: point, paused: enginePaused, running: engineRunning)
        let model = SearchViewModel(engine: engine)
        let session = UnifiedSearchSessionController(model: model)
        let navigation = FixtureNavigationOwner(session)
        model.query = "current"
        session.query = "current"
        let outer: Task<Void, Never>
        if direct {
            outer = Task { await model.startSearch() }
        } else {
            session.runSearch()
            guard let task = session.sefariaSearchTask else {
                preconditionFailure("Original runSearch did not schedule its Sefaria task")
            }
            outer = task
        }

        var retirementGeneration: UInt64?
        var capturedReplacementCommit: OriginalSearchPageLedger.Commit?
        var observerDelivered = false
        switch scenario {
        case .currentGlobal, .currentResume, .currentPause:
            break
        case .cancelBeforeEntry:
            // Same MainActor turn: the original queued Task cannot have entered.
            session.cancelSearch()
            retirementGeneration = model.backendSearchGeneration
        default:
            await engine.awaitHeld()
            switch scenario {
            case .cancelPaused, .cancelRunning:
                session.cancelSearch()
            case .cancelResume, .cancelPause:
                outer.cancel()
                model.stopSearch()
            case .stopOnlyPaused:
                // stopSearch is a real public owner entry point. No synthetic
                // parent cancellation is added to conceal its epoch behavior.
                model.stopSearch()
            case .switchPaused, .switchRunning:
                let target: BackendID = backend == .sefaria ? .sefariaEmbedded : .sefaria
                await coordinator.publishFixtureBackend(target, navigation: navigation)
                observerDelivered = true
            case .clearRunning:
                session.clearResults()
            case .replacePaused:
                session.query = "replacement"
                session.runSearch()
                guard let replacement = session.sefariaSearchTask else {
                    preconditionFailure("Original replacement search was not scheduled")
                }
                await replacement.value
                capturedReplacementCommit = model.originalPageLedger.snapshot.lastCommitted
            default:
                preconditionFailure("Unexpected scenario")
            }
            retirementGeneration = model.backendSearchGeneration
            await engine.releaseHeld()
        }
        await outer.value
        await engine.awaitStops(expectedStops)
        let engineState = await engine.snapshot()
        let legacy = await providers[.sefaria]!.snapshot()
        let embedded = await providers[.sefariaEmbedded]!.snapshot()
        let calls = legacy + embedded
        let snapshot = model.originalPageLedger.snapshot
        let queries = calls.map(\.request.query)
        var failures: [String] = []
        func check(_ value: Bool, _ message: String) {
            if !value { failures.append(message) }
        }
        check(queries == expectedQueries, "provider dispatch differs from the current owner")
        check(!engineState.pendingHold, "owned precheck continuation is still suspended")
        check(!model.isSearching, "terminated operation left model searching")
        check(model.isPaused == expectedPaused, "retired operation changed pause state")
        check(!model.isLoadingMoreBackendResults, "unexpected continuation state")
        check(model.searchWork.withLock { $0 == nil }, "completed searchWork is still retained")
        check(calls.allSatisfy { !$0.wasCancelled }, "provider entered with cancellation already set")
        if expectedGenerationUnchangedAfterRetirement, let retired = retirementGeneration {
            check(model.backendSearchGeneration == retired, "retired starter created a new backend generation")
        }
        if expectedQueries.isEmpty {
            check(model.results.isEmpty, "retired or control-only operation committed results")
            check(snapshot.active == nil && snapshot.lastCommitted == nil, "retired starter created a page commitment")
        } else {
            check(model.results.map(\.id) == expectedQueries, "current owner's result was not preserved")
            check(snapshot.lastCommitted != nil, "current search did not record its original page commitment")
        }
        switch scenario {
        case .currentResume:
            check(engineState.calls["resume"] == 1 && engineState.calls["isRunning"] == nil,
                  "original resume control flow changed")
        case .currentPause:
            check(engineState.calls["pause"] == 1, "original pause control flow changed")
        case .switchPaused, .switchRunning:
            check(observerDelivered && model.query.isEmpty && session.query.isEmpty,
                  "original backend caller/observer reset did not complete")
        case .replacePaused:
            check(capturedReplacementCommit != nil && snapshot.lastCommitted == capturedReplacementCommit,
                  "retired request replaced the newer original ledger commitment")
        default: break
        }
        let encodedCalls = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(calls))
        let encodedEngine = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(engineState))
        cases.append([
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
            "failures": failures, "providerCalls": encodedCalls, "engine": encodedEngine,
            "expectedQueries": expectedQueries, "results": model.results.map(\.id),
            "isSearching": model.isSearching, "isPaused": model.isPaused,
            "generationAfter": model.backendSearchGeneration,
            "generationAtRetirement": retirementGeneration.map { String($0) } ?? "not-retired",
            "ledgerCommitted": snapshot.lastCommitted != nil,
            "originalBackendObserverDelivered": observerDelivered
        ])
    }
    static func main() async {
        await run("current_legacy_success", .currentGlobal(.sefaria))
        await run("current_embedded_success", .currentGlobal(.sefariaEmbedded))
        await run("current_paused_resume", .currentResume)
        await run("current_running_pause", .currentPause)
        await run("global_cancel_before_queued_entry", .cancelBeforeEntry)
        await run("global_cancel_at_paused_precheck", .cancelPaused)
        await run("global_cancel_at_running_precheck", .cancelRunning)
        await run("cancel_during_resume_await", .cancelResume)
        await run("cancel_during_pause_await", .cancelPause)
        await run("stop_without_parent_cancel_at_paused_precheck", .stopOnlyPaused)
        await run("legacy_to_embedded_original_caller_at_paused_precheck", .switchPaused)
        await run("embedded_to_legacy_original_caller_at_running_precheck", .switchRunning)
        await run("global_clear_at_running_precheck", .clearRunning)
        await run("replacement_completed_before_retired_precheck_returns", .replacePaused)
        precondition(cases.count == 14)
        let failed = cases.filter { ($0["status"] as? String) == "FAIL" }.count
        let report: [String: Any] = [
            "PASS": cases.count - failed, "FAIL": failed, "SKIP": 0, "NOT_RUN": 0,
            "scope": "Original search lifecycle methods with held actor-precheck and recording provider boundaries",
            "engineAppUIOrDatabaseAcceptance": false, "cases": cases
        ]
        let data = try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        FileHandle.standardOutput.write(data + Data([10]))
    }
}
