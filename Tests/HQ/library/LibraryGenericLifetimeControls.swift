import Foundation

@main @MainActor enum LibraryGenericLifetimeControls {
    enum Scenario: Equatable {
        case currentLegacy, currentEmbedded, cachedLegacy, cancelledWaiter
        case legacyToEmbedded, embeddedToLegacy, legacyToNative
        case legacyGeneration, embeddedGeneration, legacyABA
        case switchBeforeCheck, resetAtReturn, successorBeforeReturn, reloadBeforeReturn
        case providerFailure
    }
    static var rows: [[String: Any]] = []
    static func witness(_ generation: UInt64) -> BackendCoordinator.ResourceWitness {
        .init(databaseGeneration: generation, searchRevision: 1, profileID: "owned-generic-fixture",
              databasePath: "/owned-fixture/no-database", searchFingerprint: nil)
    }
    static func start(_ manager: LibraryDataManager, executor: ManualTaskExecutor,
                      reload: Bool = false) -> (Task<Void, Never>, CompletionReceipt) {
        let receipt = CompletionReceipt()
        let task = Task.detached(executorPreference: executor) {
            await FixtureExecutorContext.$current.withValue(executor) {
                if reload { await manager.reloadAllData() }
                else { await manager.loadData() }
                receipt.finish()
            }
        }
        return (task, receipt)
    }
    static func drain(_ executor: ManualTaskExecutor, _ receipt: CompletionReceipt) async {
        while !receipt.completed {
            precondition(executor.facts().executed < 32, "Unexpected executor path")
            await executor.runNext()
        }
        precondition(executor.facts().queued == 0, "Owned job was not drained")
    }
    static func holdOriginalReturn(_ executor: ManualTaskExecutor, beforeCheck: Bool = false) async {
        // Exact original async boundaries, with no product instrumentation:
        // 1 request context; 2 return/create owner; 3 owner->adapter;
        // 4 adapter return->context validation; 5 validation return->publication.
        for _ in 0..<(beforeCheck ? 3 : 4) { await executor.runNext() }
        await executor.awaitQueuedJob()
    }
    static func samePublishedState(_ a: LibraryDataManager.FixtureSnapshot,
                                   _ b: LibraryDataManager.FixtureSnapshot) -> Bool {
        a.books == b.books && a.filenames == b.filenames
            && a.rootIDs == b.rootIDs && a.categoryIDs == b.categoryIDs
            && a.loaded == b.loaded && a.backend == b.backend
            && a.backendGeneration == b.backendGeneration && a.archivesBuilt == b.archivesBuilt
    }
    static func json<T: Encodable>(_ value: T) -> Any {
        try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    static func run(_ name: String, _ scenario: Scenario) async {
        let coordinator = BackendCoordinator.shared
        let initial: BackendID = [.currentEmbedded, .embeddedToLegacy, .embeddedGeneration].contains(scenario)
            ? .sefariaEmbedded : .sefaria
        coordinator.publishFixtureBackend(initial)
        coordinator.observeResourceWitness(witness(1), for: initial)
        let original = FixtureCatalog.make("generic-A")
        let replacement = FixtureCatalog.make("generic-B")
        var plans: [Result<FixtureCatalog, FixtureFailure>] = [.success(original)]
        if scenario == .successorBeforeReturn || scenario == .reloadBeforeReturn { plans.append(.success(replacement)) }
        if scenario == .providerFailure { plans = [.failure(.fetch)] }
        MaktabahBackendAdapter.reset(plans)
        let manager = LibraryDataManager.ownedFixture()
        let executor = ManualTaskExecutor()
        let (caller, completion) = start(manager, executor: executor)
        var beforeRetirement: LibraryDataManager.FixtureSnapshot?
        var afterRetirement: LibraryDataManager.FixtureSnapshot?
        var successor: LibraryDataManager.FixtureSnapshot?
        var initialFacts: ManualTaskExecutor.Facts?
        var failures: [String] = []
        var checks = 0
        func check(_ value: Bool, _ message: String) {
            checks += 1; if !value { failures.append(message) }
        }
        switch scenario {
        case .currentLegacy, .currentEmbedded, .cachedLegacy, .providerFailure: break
        default:
            await holdOriginalReturn(executor, beforeCheck: scenario == .switchBeforeCheck)
            initialFacts = executor.facts()
            check(MaktabahBackendAdapter.calls == 1, "Expected the original adapter return before the held job")
            check(!completion.completed, "Original owner already finished before the held return")
            beforeRetirement = manager.fixtureSnapshot()
            switch scenario {
            case .cancelledWaiter:
                caller.cancel()
            case .legacyToEmbedded:
                coordinator.publishFixtureBackend(.sefariaEmbedded)
            case .embeddedToLegacy:
                coordinator.publishFixtureBackend(.sefaria)
            case .legacyToNative:
                coordinator.publishFixtureBackend(.otzaria)
            case .legacyGeneration, .embeddedGeneration:
                coordinator.observeResourceWitness(witness(2), for: initial)
            case .legacyABA:
                coordinator.publishFixtureBackend(.sefariaEmbedded)
                coordinator.publishFixtureBackend(.sefaria)
            case .switchBeforeCheck:
                coordinator.publishFixtureBackend(.sefariaEmbedded)
            case .resetAtReturn:
                manager.resetState()
            case .successorBeforeReturn, .reloadBeforeReturn:
                if scenario == .successorBeforeReturn {
                    coordinator.publishFixtureBackend(.sefariaEmbedded)
                    manager.resetState()
                }
                let currentExecutor = ManualTaskExecutor()
                let (current, currentReceipt) = start(manager, executor: currentExecutor, reload: true)
                await drain(currentExecutor, currentReceipt)
                await current.value
                successor = manager.fixtureSnapshot()
                check(successor?.books == ["101": "generic-B"], "Successor did not publish its own catalog")
                check(successor?.backendGeneration == coordinator.generation, "Successor source identity is incorrect")
            default: preconditionFailure("Unexpected held-return scenario")
            }
            afterRetirement = manager.fixtureSnapshot()
        }
        await drain(executor, completion)
        await caller.value
        let final = manager.fixtureSnapshot()
        if scenario == .cachedLegacy {
            let cachedExecutor = ManualTaskExecutor()
            let (cached, cachedReceipt) = start(manager, executor: cachedExecutor)
            await drain(cachedExecutor, cachedReceipt); await cached.value
            check(manager.fixtureSnapshot() == final, "Cached same-source load changed the accepted state")
        }
        switch scenario {
        case .currentLegacy, .currentEmbedded, .cachedLegacy, .cancelledWaiter:
            check(final.books == ["101": "generic-A"], "Current shared load lost its catalog")
            check(final.rootIDs == [1101] && final.categoryIDs == [1101], "Current hierarchy changed")
            check(final.loaded && final.archivesBuilt, "Current generic load is not ready")
            check(final.backend == initial.rawValue && final.backendGeneration == coordinator.generation,
                  "Current catalog source identity changed")
        case .legacyToEmbedded, .embeddedToLegacy, .legacyToNative,
             .legacyGeneration, .embeddedGeneration, .legacyABA:
            // The same oracle applies to both sources. A publication already
            // committed before retirement is allowed; a NEW one afterward is not.
            check(samePublishedState(final, afterRetirement!), "Retired generic owner published after its context check returned")
            check(afterRetirement!.loadGeneration == final.loadGeneration, "Retired owner changed the catalog epoch")
        case .switchBeforeCheck, .resetAtReturn, .providerFailure:
            check(final.books.isEmpty && final.rootIDs.isEmpty && final.categoryIDs.isEmpty,
                  "Refused generic load published a catalog")
            check(!final.loaded && final.backend == nil && final.backendGeneration == nil,
                  "Refused generic load marked data as loaded")
        case .successorBeforeReturn, .reloadBeforeReturn:
            check(samePublishedState(final, successor!), "Retired completion replaced the successor")
            check(final.loadGeneration == successor!.loadGeneration, "Old completion changed successor epoch")
        }
        check(!final.loading, "Completed original loadingTask was not released")
        let expectedCalls = scenario == .successorBeforeReturn || scenario == .reloadBeforeReturn ? 2 : 1
        check(MaktabahBackendAdapter.calls == expectedCalls, "Unexpected adapter call or duplicate load")
        check(executor.facts().queued == 0 && completion.completed, "Owned executor jobs were not completely drained")
        var row: [String: Any] = [
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL", "failures": failures,
            "assertions": checks, "final": json(final),
            "coordinatorBackend": coordinator.activeBackendID.rawValue,
            "coordinatorGeneration": coordinator.generation, "adapterCalls": MaktabahBackendAdapter.calls,
            "executor": json(executor.facts())
        ]
        if let value = beforeRetirement { row["beforeRetirement"] = json(value) }
        if let value = afterRetirement { row["afterRetirement"] = json(value) }
        if let value = initialFacts { row["heldReturnExecutor"] = json(value) }
        if let value = successor { row["acceptedSuccessor"] = json(value) }
        rows.append(row)
        FileHandle.standardError.write(Data(("Completed " + name + "\n").utf8))
    }
    static func main() async {
        await run("current_legacy_catalog", .currentLegacy)
        await run("current_embedded_catalog", .currentEmbedded)
        await run("current_generic_cache_reused", .cachedLegacy)
        await run("cancelled_waiter_preserves_shared_generic_owner", .cancelledWaiter)
        await run("legacy_to_embedded_after_context_check", .legacyToEmbedded)
        await run("embedded_to_legacy_after_context_check", .embeddedToLegacy)
        await run("legacy_to_native_after_context_check", .legacyToNative)
        await run("legacy_resource_generation_after_context_check", .legacyGeneration)
        await run("embedded_resource_generation_after_context_check", .embeddedGeneration)
        await run("legacy_aba_after_context_check", .legacyABA)
        await run("backend_switch_before_context_check_is_refused", .switchBeforeCheck)
        await run("reset_after_context_check_does_not_repopulate", .resetAtReturn)
        await run("new_backend_catalog_survives_old_completion", .successorBeforeReturn)
        await run("same_source_reload_survives_old_completion", .reloadBeforeReturn)
        await run("generic_provider_error_releases_loading_owner", .providerFailure)
        precondition(rows.count == 15)
        let failed = rows.filter { ($0["status"] as? String) == "FAIL" }.count
        let result: [String: Any] = [
            "PASS": rows.count - failed, "FAIL": failed, "NOT_RUN": 0, "SKIP": 0,
            "assertions": rows.compactMap { $0["assertions"] as? Int }.reduce(0, +),
            "cases": rows, "SQLProviderOrAppAcceptance": false,
            "scope": "Original LibraryDataManager generic publication with real Swift executor scheduling and explicit catalog acquisition doubles"
        ]
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) + Data([10]))
    }
}
