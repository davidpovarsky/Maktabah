import Foundation

/// Runs the unchanged original fixture against the real d5 ABI.
@main
struct OtzariaBridgeCancellationNativeTests {
    static func cancelledSearch(_ engine: OtzariaSearchEngineBridge,
                                _ request: OtzariaSearchRequest) async -> Bool {
        await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try engine.search(request)
                return false
            } catch is CancellationError { return true }
            catch { return false }
        }.value
    }

    static func main() async throws {
        guard CommandLine.arguments.count == 2 else {
            fatalError("usage: otzaria-cancellation-native report.json")
        }
        let fixture = try OccurrenceFixture()
        let request = OtzariaSearchRequest(query: "משה", mode: .exact, limit: 50)
        let build = try OtzariaSearchEngineBridge.buildInfo()
        try requireOccurrence(build.upstreamCommit == "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
                              && !build.semanticEnabled, "Exact original lexical d5 engine required")
        var runner = OccurrenceTestRunner()
        await runner.run("original_pre_cancelled_task", category: "cancellation") {
            let cancelled = await cancelledSearch(fixture.engine, request)
            try requireOccurrence(cancelled, "Already-cancelled original search must throw CancellationError")
        }
        await runner.run("live_task_after_cancelled_search", category: "isolation") {
            let page = try await Task { try fixture.engine.search(request) }.value
            try requireOccurrence(page.totalCount == 1 && page.results.count == 1,
                                  "Cancellation must not poison the shared original engine")
        }
        await runner.run("pre_cancelled_search_does_not_wait_for_busy_engine", category: "cancellation") {
            let barrier = OccurrenceQueueBarrier()
            fixture.engine.occurrenceTestEnqueue { barrier.block() }
            defer { barrier.release() }
            let entered = await occurrenceWait(barrier.entered, deadline: .now() + .seconds(2))
            try requireOccurrence(entered, "Original engine queue barrier did not enter")
            let completed = DispatchSemaphore(value: 0)
            let task = Task {
                defer { completed.signal() }
                withUnsafeCurrentTask { $0?.cancel() }
                do {
                    _ = try fixture.engine.search(request)
                    return false
                } catch is CancellationError { return true }
                catch { return false }
            }
            let returnedBeforeRelease = await occurrenceWait(completed, deadline: .now() + .seconds(2))
            barrier.release()
            let cancelled = await task.value
            let exited = await occurrenceWait(barrier.exited, deadline: .now() + .seconds(2))
            try barrier.assertDidNotTimeOut()
            try requireOccurrence(exited && returnedBeforeRelease && cancelled,
                                  "Pre-cancelled search entered or waited behind the busy native queue")
        }
        await runner.run("original_write_contract_not_reclassified_as_cancelled", category: "mutation-boundary") {
            let committed = await Task {
                withUnsafeCurrentTask { $0?.cancel() }
                do {
                    try fixture.add(id: 2, text: "אברהם", author: "b")
                    try fixture.engine.commit()
                    return true
                } catch { return false }
            }.value
            let count = try fixture.engine.documentCount()
            try requireOccurrence(committed && count == 2, "Original mutation completion contract changed")
        }
        await runner.run("non_task_synchronous_caller", category: "caller-boundary") {
            let observed: (Bool, Bool) = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let hasNoTask = withUnsafeCurrentTask { $0 == nil }
                    let valid: Bool
                    do {
                        let page = try fixture.engine.search(request)
                        valid = page.totalCount == 1 && page.results.count == 1
                    } catch { valid = false }
                    continuation.resume(returning: (hasNoTask, valid))
                }
            }
            try requireOccurrence(observed.0 && observed.1, "Non-task synchronous search failed")
        }
        fixture.engine.close()
        await runner.run("closed_engine_keeps_original_error", category: "lifecycle") {
            do {
                _ = try fixture.engine.search(request)
                throw OccurrenceTestFailure(description: "Closed engine returned a page")
            } catch OtzariaSearchError.engineNotAvailable { return }
        }
        await runner.run("pre_cancelled_closed_engine_rejected_before_native", category: "cancellation") {
            let cancelled = await cancelledSearch(fixture.engine, request)
            try requireOccurrence(cancelled, "Cancelled search entered a closed engine")
        }
        let passed = runner.records.filter(\.passed).count
        let report: [String: Any] = [
            "status": passed == runner.records.count ? "ORIGINAL_NATIVE_CANCELLATION_REGRESSION_PASS" : "ORIGINAL_NATIVE_CANCELLATION_REGRESSION_FAIL",
            "passed": passed, "total": runner.records.count,
            "records": try JSONSerialization.jsonObject(with: JSONEncoder().encode(runner.records)),
            "engine": try JSONSerialization.jsonObject(with: JSONEncoder().encode(build)),
            "fixture": fixture.directory.path,
            "fixtureImplementation": "unchanged original OccurrenceSwiftFixtures.swift",
            "testQueueHook": "unchanged original OTZARIA_OCCURRENCE_TESTING scheduling hook only",
            "nativeEngineSubstituted": false,
            "scope": "Cooperative Swift search boundaries; Rust execution is not interrupted. In-flight timing is not inferred from these deterministic pre-cancellation controls.",
            "fullV40": false, "appQualification": false
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Original native cancellation regression: \(passed)/\(runner.records.count)")
        if passed != runner.records.count { exit(1) }
    }
}
