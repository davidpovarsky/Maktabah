import Foundation

// Configuration-only boundary used by the unchanged original model DTO.
enum OtzariaDataProfileRegistry { static let productionID = "production" }
@_silgen_name("zayit_observer_now") private func clockNS() -> UInt64
@_silgen_name("zayit_observer_phase") private func nativePhase() -> Int32
@_silgen_name("zayit_observer_creates") private func nativeCreates() -> UInt32
@_silgen_name("zayit_observer_destroys") private func nativeDestroys() -> UInt32
@_silgen_name("zayit_observer_begin") private func nativeBegin() -> UInt64
@_silgen_name("zayit_observer_end") private func nativeEnd() -> UInt64
@_silgen_name("zayit_observer_reset") private func resetObservation()
@_silgen_name("zayit_observer_current_thread") private func currentThreadID() -> UInt64
@_silgen_name("zayit_observer_native_thread") private func nativeThreadID() -> UInt64

private actor StartGate {
    private var opened = false
    private var continuation: CheckedContinuation<Void, Never>?
    func wait() async {
        if opened { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func open() {
        opened = true
        continuation?.resume()
        continuation = nil
    }
}

@main
struct ZayitNativeCancellationAcceptance {
    @MainActor
    static func main() async throws {
        MainActor.preconditionIsolated()
        let paths = try JSONDecoder().decode(ZayitSearchDataPaths.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let repository = ZayitSearchRepository()
        var checks: [[String: Any]] = []
        func check(_ name: String, _ passed: Bool) {
            checks.append(["name": name, "passed": passed])
        }
        func attempt(_ gate: StartGate? = nil) -> Task<String, Never> {
            Task {
                if let gate { await gate.wait() }
                do {
                    try await repository.configure(paths: paths)
                    return "configured"
                } catch is CancellationError {
                    return "cancelled"
                } catch {
                    return "error: \(error)"
                }
            }
        }

        resetObservation()
        let preGate = StartGate()
        let precancelled = attempt(preGate)
        precancelled.cancel()
        await preGate.open()
        check("pre-cancelled original actor returns cancellation", await precancelled.value == "cancelled")
        check("pre-cancellation never enters original native factory", nativeCreates() == 0)
        check("pre-cancellation leaves repository unconfigured", !(await repository.configured))

        let during = attempt()
        let waitStart = clockNS()
        while nativePhase() == 0 && clockNS() - waitStart < 20_000_000_000 {
            try await Task.sleep(for: .milliseconds(1))
        }
        let observedInsideNativeCall = nativePhase() == 1
        let controllerThreadDuringCall = currentThreadID()
        let observedNativeThread = nativeThreadID()
        let cancellationBefore = clockNS()
        during.cancel()
        let cancellationAfter = clockNS()
        let duringOutcome = await during.value
        let nativeStarted = nativeBegin()
        let nativeFinished = nativeEnd()
        check("MainActor advances while original native factory is running", observedInsideNativeCall)
        check("native work and active MainActor controller use distinct threads",
            observedInsideNativeCall && controllerThreadDuringCall != observedNativeThread)
        check("cancellation occurs inside the observed original native call",
            nativeStarted <= cancellationBefore && cancellationAfter <= nativeFinished)
        check("original actor discards cancelled configuration", duringOutcome == "cancelled")
        check("cancelled native handle is destroyed", nativeCreates() == 1 && nativeDestroys() == 1)
        check("cancelled configuration is not published", !(await repository.configured))

        try await repository.configure(paths: paths)
        let warmNativeDuration = nativeEnd() - nativeBegin()
        let page = try await repository.search(query: "בראשית", near: 0, offset: 0,
            limit: 50, filters: .init())
        check("next uncancelled original configuration succeeds", await repository.configured)
        check("original native search still retrieves both real source rows", page.totalHits == 2 && page.hits.count == 2)
        let replacementGate = StartGate()
        let replacement = attempt(replacementGate)
        replacement.cancel()
        await replacementGate.open()
        check("pre-cancelled replacement reports cancellation", await replacement.value == "cancelled")
        check("pre-cancelled replacement preserves usable original handle",
            await repository.configured && nativeCreates() == 2 && nativeDestroys() == 1)
        await repository.reset()
        check("all created original handles are closed", nativeCreates() == 2 && nativeDestroys() == 2)

        let passed = checks.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = [
            "status": passed == checks.count ? "PASS" : "FAIL",
            "passed": passed, "failed": checks.count - passed, "checks": checks,
            "nativeStartNS": nativeStarted, "nativeEndNS": nativeFinished,
            "cancelBeforeNS": cancellationBefore, "cancelAfterNS": cancellationAfter,
            "firstNativeDurationNS": nativeFinished - nativeStarted,
            "warmNativeDurationNS": warmNativeDuration,
            "nativeCreates": nativeCreates(), "nativeDestroys": nativeDestroys(),
            "controllerThreadDuringCall": controllerThreadDuringCall, "nativeThread": observedNativeThread,
            "observationBoundary": "Linker wrappers forward every original native call unchanged; timestamps and counts only.",
            "scope": "Whole original Swift actor/bridge/DTO plus actual corrected Rust native library. Isolated sparse-padded two-real-row source; no production database or Apple UI."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
        try data.write(to: output)
        print(String(decoding: data, as: UTF8.self))
        if passed != checks.count { throw NSError(domain: "ZayitNativeCancellationAcceptance", code: 1) }
    }
}
