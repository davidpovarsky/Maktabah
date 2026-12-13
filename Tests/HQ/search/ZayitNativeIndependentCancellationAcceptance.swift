import Foundation
import Dispatch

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

private struct IndependentObservation: Sendable {
    let controllerInside: Bool
    let controllerThread: UInt64
    let nativeThread: UInt64
    let cancelBefore: UInt64
    let cancelAfter: UInt64
    let mainActorInside: Bool
    let mainActorThread: UInt64
    let mainActorTime: UInt64
}

@main
struct ZayitNativeIndependentCancellationAcceptance {
    @MainActor
    static func main() async throws {
        MainActor.preconditionIsolated()
        let paths = try JSONDecoder().decode(ZayitSearchDataPaths.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let repository = ZayitSearchRepository()
        resetObservation()
        let during = Task { @MainActor in
            do {
                try await repository.configure(paths: paths)
                return "configured"
            } catch is CancellationError {
                return "cancelled"
            } catch {
                return "error: \(error)"
            }
        }
        // A dedicated dispatch queue observes the actual unchanged native call.
        // It does not depend on a Swift cooperative-pool sleep continuation.
        let observed = await withCheckedContinuation {
            (continuation: CheckedContinuation<IndependentObservation, Never>) in
            DispatchQueue(label: "zayit.acceptance.independent-controller").async {
                let waitStart = clockNS()
                while nativePhase() == 0 && clockNS() - waitStart < 20_000_000_000 {
                    Thread.sleep(forTimeInterval: 0.001)
                }
                let inside = nativePhase() == 1
                let controllerThread = currentThreadID()
                let nativeThread = nativeThreadID()
                let before = clockNS()
                during.cancel()
                let after = clockNS()
                // Exercise the actual MainActor queue separately from the
                // cooperative-pool polling controller used in the retained
                // one-CPU failure. No native result or timing is substituted.
                DispatchQueue.main.async {
                    MainActor.preconditionIsolated()
                    continuation.resume(returning: .init(
                        controllerInside: inside, controllerThread: controllerThread,
                        nativeThread: nativeThread, cancelBefore: before, cancelAfter: after,
                        mainActorInside: nativePhase() == 1,
                        mainActorThread: currentThreadID(), mainActorTime: clockNS()))
                }
            }
        }
        let outcome = await during.value
        let nativeStarted = nativeBegin()
        let nativeFinished = nativeEnd()
        var checks: [[String: Any]] = []
        func check(_ name: String, _ passed: Bool) {
            checks.append(["name": name, "passed": passed])
        }
        check("independent dispatch controller observes active original native factory", observed.controllerInside)
        check("independent controller and native factory use distinct threads",
            observed.controllerThread != observed.nativeThread)
        check("cancellation occurs inside actual original native call",
            nativeStarted <= observed.cancelBefore && observed.cancelAfter <= nativeFinished)
        check("actual MainActor dispatch queue advances within native call",
            observed.mainActorInside && nativeStarted <= observed.mainActorTime && observed.mainActorTime <= nativeFinished)
        check("actual MainActor queue and native factory use distinct threads",
            observed.mainActorThread != observed.nativeThread)
        check("original actor discards cancelled configuration", outcome == "cancelled")
        check("cancelled original native handle is destroyed", nativeCreates() == 1 && nativeDestroys() == 1)
        check("cancelled configuration is never published", !(await repository.configured))
        try await repository.configure(paths: paths)
        let warmDuration = nativeEnd() - nativeBegin()
        let page = try await repository.search(query: "בראשית", near: 0, offset: 0,
            limit: 50, filters: .init())
        check("verified source reopens and returns both original real rows",
            await repository.configured && page.totalHits == 2 && page.hits.count == 2)
        await repository.reset()
        check("all actual native handles are closed", nativeCreates() == 2 && nativeDestroys() == 2)
        let passed = checks.filter { ($0["passed"] as? Bool) == true }.count
        let result: [String: Any] = [
            "status": passed == checks.count ? "PASS" : "FAIL",
            "passed": passed, "failed": checks.count - passed, "checks": checks,
            "nativeStartNS": nativeStarted, "nativeEndNS": nativeFinished,
            "cancelBeforeNS": observed.cancelBefore, "cancelAfterNS": observed.cancelAfter,
            "mainActorTimeNS": observed.mainActorTime,
            "controllerThread": observed.controllerThread,
            "mainActorThread": observed.mainActorThread, "nativeThread": observed.nativeThread,
            "firstNativeDurationNS": nativeFinished - nativeStarted,
            "warmNativeDurationNS": warmDuration,
            "nativeCreates": nativeCreates(), "nativeDestroys": nativeDestroys(),
            "cancellationBoundary": "The original native SHA call is synchronous and is not interrupted. Cancellation is delivered during it; the original actor checks cancellation after return, closes the created handle and publishes no configuration.",
            "observationBoundary": "Whole original Swift actor/bridge/DTO. Linker wrappers only observe and forward original C calls. Separate dispatch controller and MainActor queue witness run with one CPU affinity.",
            "scope": "Isolated sparse-padded two-real-row source and actual native library. Linux executor and cleanup proof only; no production database, Apple runtime, UI latency SLA or cooperative-pool responsiveness claim."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
        try data.write(to: output)
        print(String(decoding: data, as: UTF8.self))
        if passed != checks.count {
            throw NSError(domain: "ZayitNativeIndependentCancellationAcceptance", code: 1)
        }
    }
}
