import Foundation

@_silgen_name("zayit_fixture_arm_gate")
private func armGate(_ operation: Int32)
@_silgen_name("zayit_fixture_gate_entered")
private func gateEntered() -> Int32
@_silgen_name("zayit_fixture_release_gate")
private func releaseGate()
@_silgen_name("zayit_fixture_counter")
private func count(_ index: Int32) -> Int32

@main
struct ZayitRepositoryStateAcceptance {
    static let valid = ZayitSearchDataPaths(
        seforimDb: "/fixture/seforim.db", lexicalDb: "/fixture/lexical.db", indexDir: "/fixture/index")
    static let invalid = ZayitSearchDataPaths(
        seforimDb: "/fixture/seforim.db", lexicalDb: "/fixture/lexical.db",
        indexDir: "/fixture/deliberately-missing")

    static func search(_ repository: ZayitSearchRepository) async throws -> ZayitSearchPage {
        try await repository.search(query: "בראשית", near: 0, offset: 0, limit: 50, filters: .init())
    }

    static func waitForGate() async -> Bool {
        for _ in 0..<2_000 {
            if gateEntered() == 1 { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return false
    }

    static func cancelled(_ task: Task<Void, Error>) async -> Bool {
        do { try await task.value; return false }
        catch is CancellationError { return true }
        catch { return false }
    }

    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { fatalError("usage: test report.json") }
        let repository = ZayitSearchRepository()
        var checks: [String: Bool] = [:]

        try await repository.configure(paths: valid)
        let initialConfigured = await repository.configured
        checks["opens_and_exposes_configured"] = initialConfigured && count(3) == 1
        let first = try await search(repository)
        checks["search_decodes_original_models"] =
            first.hits.map(\.lineId) == [101] && first.hits.first?.stableBookKey == "fixture-book"
            && first.totalHits == 1 && first.isLastPage

        do {
            try await repository.configure(paths: invalid)
            checks["failed_replacement_throws_engine_error"] = false
        } catch ZayitSearchEngineBridge.BridgeError.engine(let message) {
            checks["failed_replacement_throws_engine_error"] = message == "fixture: missing index"
        } catch { checks["failed_replacement_throws_engine_error"] = false }
        let failedConfigured = await repository.configured
        checks["failed_replacement_clears_state"] = !failedConfigured && count(3) == 0
        let searchesBeforeFailure = count(1)
        do {
            _ = try await search(repository)
            checks["failed_replacement_prevents_native_search"] = false
        } catch ZayitSearchEngineBridge.BridgeError.notOpen {
            checks["failed_replacement_prevents_native_search"] = count(1) == searchesBeforeFailure
        } catch { checks["failed_replacement_prevents_native_search"] = false }

        try await repository.configure(paths: valid)
        let recovered = try await search(repository)
        let recoveredConfigured = await repository.configured
        checks["recovers_after_failed_replacement"] =
            recoveredConfigured && recovered.hits.map(\.lineId) == [101] && count(3) == 1

        let searchesBeforeCancellation = count(1)
        let preSearch = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await search(repository)
        }
        let preSearchCancelled = await cancelled(preSearch)
        checks["precancelled_search_does_not_enter_native"] =
            preSearchCancelled && count(1) == searchesBeforeCancellation

        let createsBeforeCancellation = count(0), destroysBeforeCancellation = count(2)
        let preConfigure = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            try await repository.configure(paths: invalid)
        }
        let preConfigureCancelled = await cancelled(preConfigure)
        let preserved = try? await search(repository)
        let preConfigureState = await repository.configured
        checks["precancelled_configure_preserves_live_engine"] =
            preConfigureCancelled && count(0) == createsBeforeCancellation
            && count(2) == destroysBeforeCancellation && count(3) == 1
            && preConfigureState && preserved?.hits.map(\.lineId) == [101]

        // A condition-variable gate makes cancellation during the synchronous ABI call deterministic.
        // Recover first so the same harness can run against the faulty baseline.
        try await repository.configure(paths: valid)
        armGate(1)
        let duringOpen = Task.detached { try await repository.configure(paths: valid) }
        let enteredOpen = await waitForGate()
        duringOpen.cancel()
        releaseGate()
        let openCancelled = await cancelled(duringOpen)
        let afterOpenState = await repository.configured
        checks["cancellation_during_open_discards_new_handle"] =
            enteredOpen && openCancelled && !afterOpenState && count(3) == 0

        try await repository.configure(paths: valid)
        armGate(2)
        let duringSearch = Task.detached { _ = try await search(repository) }
        let enteredSearch = await waitForGate()
        duringSearch.cancel()
        releaseGate()
        let searchCancelled = await cancelled(duringSearch)
        checks["cancellation_during_search_discards_page"] = enteredSearch && searchCancelled
        let afterSearchState = await repository.configured
        let afterSearch = try await search(repository)
        checks["cancelled_search_keeps_live_engine"] =
            afterSearchState && count(3) == 1 && afterSearch.hits.map(\.lineId) == [101]

        try await repository.validateReadOnly(paths: valid)
        let afterValidation = await repository.configured
        checks["readonly_validate_closes_handle"] = !afterValidation && count(3) == 0
        let readOnly = try await repository.searchReadOnly(
            paths: valid, query: "בראשית", near: 0, offset: 0, limit: 50, filters: .init())
        let afterReadOnly = await repository.configured
        checks["readonly_search_decodes_then_closes"] =
            readOnly.hits.map(\.lineId) == [101] && !afterReadOnly && count(3) == 0

        var readOnlyFailed = false
        do {
            _ = try await repository.searchReadOnly(
                paths: invalid, query: "בראשית", near: 0, offset: 0, limit: 50, filters: .init())
        } catch ZayitSearchEngineBridge.BridgeError.engine {
            readOnlyFailed = true
        } catch {}
        let afterReadOnlyFailure = await repository.configured
        checks["readonly_failure_clears_state"] = readOnlyFailed && !afterReadOnlyFailure && count(3) == 0

        try await repository.configure(paths: valid)
        let beforeReset = count(2)
        await repository.reset()
        await repository.reset()
        let finalConfigured = await repository.configured
        checks["repeated_reset_is_safe"] =
            !finalConfigured && count(2) == beforeReset + 1 && count(3) == 0 && count(4) == 0
        // Native error envelopes carry the Rust diagnostic through the C ABI.
        for name in ["absent-index", "old-index", "broken-index", "wrong-source", "changed-source", "empty-query"] {
            let key = "distinguishes_" + name
            checks[key] = false
            do {
                let paths = ZayitSearchDataPaths(seforimDb: valid.seforimDb, lexicalDb: valid.lexicalDb,
                                                indexDir: "/fixture/" + name)
                _ = try await repository.searchReadOnly(paths: paths, query: name, near: 0,
                                                         offset: 0, limit: 50, filters: .init())
            } catch let error as ZayitSearchEngineBridge.BridgeError {
                switch (name, error) {
                case ("absent-index", .missingIndex), ("old-index", .incompatibleIndex),
                     ("broken-index", .unreadableIndex), ("wrong-source", .databaseMismatch),
                     ("changed-source", .databaseChanged), ("empty-query", .emptyQuery):
                    checks[key] = true
                default: break
                }
            }
        }
        let empty = try await repository.searchReadOnly(paths: valid, query: "no-match", near: 0,
                                                         offset: 0, limit: 50, filters: .init())
        checks["real_zero_is_a_successful_page"] = empty.hits.isEmpty && empty.totalHits == 0 && empty.isLastPage

        checks["all_responses_freed_without_gate_timeout"] =
            count(5) > 0 && count(5) == count(6) && count(7) == 0

        let passed = checks.values.filter { $0 }.count
        let report: [String: Any] = [
            "scope": "Original Swift repository, bridge and models with a test-only C ABI fixture",
            "notValidated": ["Rust/Tantivy execution", "real corpus", "v40", "full application"],
            "cancellationScope": "cooperative before and after synchronous native calls",
            "checks": checks, "passed": passed, "failed": checks.count - passed,
            "counters": ["creates": count(0), "searches": count(1), "destroys": count(2),
                         "liveHandles": count(3), "duplicateDestroys": count(4),
                         "responsesAllocated": count(5), "responsesFreed": count(6), "gateTimeouts": count(7)]
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        for name in checks.keys.sorted() { print("\(checks[name]! ? "PASS" : "FAIL") \(name)") }
        print("Zayit repository state: \(passed)/\(checks.count) passed")
        if passed != checks.count { exit(1) }
    }
}
