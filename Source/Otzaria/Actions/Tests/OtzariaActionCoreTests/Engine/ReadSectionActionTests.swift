import XCTest
@testable import OtzariaActionCore

private actor SectionState: ActionBackendStatePort, ActionSourceTextPort {
    enum Response { case original, foreignWork, overBudget, stale }
    private let response: Response
    private var generation: UInt64 = 1
    private(set) var reads = 0

    init(_ response: Response = .original) { self.response = response }

    func snapshot() -> ActionBackendSnapshot { .init(backend: .otzaria, generation: generation) }

    func report(for backend: ActionBackendID) -> ActionBackendReport {
        .init(id: backend, operations: ["reader.getSection": .init(registered: true, supported: true, availableNow: true)])
    }

    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }

    func section(at locator: ActionTextRef, maximumSegments: Int,
                 invocation: ActionPortInvocation) -> ActionSourceTextSection {
        reads += 1
        if response == .stale { generation += 1 }
        let section = ActionTextRef(backend: locator.backend, workKey: locator.workKey, position: .legacyLine(40))
        let segment = ActionTextRef(backend: locator.backend,
                                    workKey: response == .foreignWork ? "book:2" : locator.workKey,
                                    position: .legacyLine(42))
        let text = response == .overBudget ? String(repeating: "א", count: 1_000) : "בראשית"
        return .init(sectionLocator: section, displayRef: "בראשית א",
                     segments: [.init(locator: segment, sourceText: text)], truncated: maximumSegments == 1)
    }
}

private actor ContributionProbe {
    private(set) var calls = 0
    private(set) var released = false
    private var entered = false
    private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    func record() { calls += 1 }
    func pause() async {
        calls += 1; entered = true
        enteredWaiters.forEach { $0.resume() }; enteredWaiters.removeAll()
        await withCheckedContinuation { releaseWaiter = $0 }
    }
    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiters.append($0) }
    }
    func release() { released = true; releaseWaiter?.resume(); releaseWaiter = nil }
}

extension ReadSectionActionTests {
    private func contributionRequest() throws -> ActionRequest {
        .init(action: "reader.getSection", arguments: ["sectionLocator": try .encoded(locator), "maxSegments": .integer(1)],
              expectedBackend: .otzaria, expectedGeneration: 1, requestedPresentation: .headless, deadlineMs: 5_000)
    }

    func testNativeContributionUsesOriginalWorkPolicyAndActionBudget() async throws {
        let state = SectionState(), core = try executor(state), probe = ContributionProbe()
        let denied = try await core.executeSourceTextContribution(try contributionRequest(), context: context(works: ["book:2"])) { input in
            await probe.record()
            return .init(references: [input.sectionLocator], payloadJSON: Data("{\"native\":true}".utf8))
        }
        XCTAssertEqual(denied.error?.code, "permission_denied")
        let deniedCalls = await probe.calls
        XCTAssertEqual(deniedCalls, 0)
        let limited = ActionExecutionContext(subjectID: "contribution-budget", origin: .internalAI,
            allowedBackends: [.otzaria], contentRights: [.otzaria], scopes: [.discovery, .contentRead],
            allowedWorkKeys: [.otzaria: ["book:1"]], maxActions: 1)
        let admitted = try await core.executeSourceTextContribution(try contributionRequest(), context: limited) { input in
            await probe.record()
            XCTAssertEqual(input.request.requestId, input.portInvocation.requestId)
            XCTAssertEqual(input.maximumSegments, 1)
            return .init(references: [input.sectionLocator], payloadJSON: Data("{\"native\":true}".utf8))
        }
        XCTAssertEqual(admitted.status, .completed)
        XCTAssertEqual(admitted.data?[ActionSourceTextContribution.resultField]?.object?["native"], .bool(true))
        let exhausted = await core.execute(try contributionRequest(), context: limited)
        XCTAssertEqual(exhausted.error?.code, "action_budget_exceeded")
        let originalReads = await state.reads, nativeReads = await probe.calls
        XCTAssertEqual(originalReads, 0)
        XCTAssertEqual(nativeReads, 1)
    }

    func testNativeContributionCannotLeakToNestedRequestOrOrdinaryReplay() async throws {
        let state = SectionState(), core = try executor(state), probe = ContributionProbe()
        let request = try contributionRequest(), context = context()
        let nested = try contributionRequest()
        let result = try await core.executeSourceTextContribution(request, context: context) { input in
            await probe.record()
            let ordinary = await core.execute(nested, context: context)
            XCTAssertEqual(ordinary.status, .completed)
            XCTAssertNil(ordinary.data?[ActionSourceTextContribution.resultField])
            return .init(references: [input.sectionLocator], payloadJSON: Data("{\"native\":true}".utf8))
        }
        XCTAssertEqual(result.status, .completed)
        let ordinaryReplay = await core.execute(request, context: context)
        XCTAssertEqual(ordinaryReplay.error?.code, "request_replay_conflict")
        let replacedCallback = try await core.executeSourceTextContribution(request, context: context) { input in
            await probe.record()
            return .init(references: [input.sectionLocator], payloadJSON: Data("{\"replacement\":true}".utf8))
        }
        XCTAssertEqual(replacedCallback.error?.code, "request_replay_conflict")
        let originalReads = await state.reads, nativeReads = await probe.calls
        XCTAssertEqual(originalReads, 1)
        XCTAssertEqual(nativeReads, 1)
    }

    func testNativeContributionRejectsForeignReferencesAndOversizePayload() async throws {
        let core = try executor(SectionState())
        let foreign = try await core.executeSourceTextContribution(try contributionRequest(), context: context()) { _ in
            .init(references: [.init(backend: .otzaria, workKey: "book:2", position: .legacyLine(42))],
                  payloadJSON: Data("{\"private\":\"must not escape\"}".utf8))
        }
        XCTAssertEqual(foreign.error?.code, "invalid_backend_response")
        XCTAssertNil(foreign.data)
        let oversized = try await core.executeSourceTextContribution(try contributionRequest(), context: context(byteLimit: 1_024)) { input in
            .init(references: [input.sectionLocator], payloadJSON: try JSONEncoder().encode(["text": String(repeating: "א", count: 1_000)]))
        }
        XCTAssertNotEqual(oversized.status, .completed)
        XCTAssertNil(oversized.data)
    }

    func testNativeWorkerHandoffWaitsAfterCancellationReturned() async throws {
        let core = try executor(SectionState()), gate = ContributionProbe()
        let request = try contributionRequest(), context = context()
        let execution = Task {
            try await core.executeSourceTextContribution(request, context: context) { input in
                await gate.pause() // Actual original Core worker ignores cancellation until released.
                return .init(references: [input.sectionLocator], payloadJSON: Data("{\"late\":true}".utf8))
            }
        }
        await gate.waitUntilEntered()
        execution.cancel()
        let cancelled = try await execution.value
        XCTAssertEqual(cancelled.status, .cancelled)
        let premature = expectation(description: "Handoff must not finish while the original worker is held")
        premature.isInverted = true
        let handoff = Task {
            try await core.waitForOriginalWorker(request, context: context)
            if !(await gate.released) { premature.fulfill() }
        }
        await fulfillment(of: [premature], timeout: 0.05)
        await gate.release()
        try await handoff.value
        let calls = await gate.calls
        XCTAssertEqual(calls, 1)
    }
    func testAppIntentContributionRetiresOnlyAfterOriginalWorkerJoins() async throws {
        func nativeContext(correlation: UUID = UUID(), works: Set<String> = ["book:1"]) -> ActionExecutionContext {
            .init(subjectID: "app-intent-contribution-lifetime", correlationID: correlation, origin: .appIntent,
                  allowedBackends: [.otzaria], contentRights: [.otzaria], scopes: [.discovery, .contentRead],
                  allowedWorkKeys: [.otzaria: works], foregroundSceneID: nil, pairedDeviceAvailable: true, maxActions: 1)
        }

        let state = SectionState(), other = MockPorts(), gate = ContributionProbe()
        // Two ledger slots expose the one-action budget independently of ledger exhaustion.
        let core = try ActionExecutor(state: state, resolver: other, search: other, ledgerCapacity: 2)
        let original = nativeContext(), heldRequest = try contributionRequest()
        let execution = Task {
            try await core.executeSourceTextContribution(heldRequest, context: original) { input in
                await gate.pause() // The original Core worker stays alive despite cancellation.
                return .init(references: [input.sectionLocator], payloadJSON: Data("{\"late\":true}".utf8))
            }
        }
        await gate.waitUntilEntered()
        execution.cancel()
        let cancelled = try await execution.value
        XCTAssertEqual(cancelled.status, .cancelled)
        XCTAssertNil(cancelled.data)

        // A returned cancellation is not the native worker's completion.
        await core.finishNativeInvocation(original)
        let replay = await core.execute(heldRequest, context: original)
        XCTAssertEqual(replay.error?.code, "request_replay_conflict",
                       "The held contribution must retain its original ledger identity")
        let foreign = nativeContext(correlation: original.correlationID, works: ["book:2"])
        let foreignReplay = await core.execute(heldRequest, context: foreign)
        XCTAssertEqual(foreignReplay.error?.code, "request_replay_conflict")
        let stillCharged = await core.execute(try contributionRequest(), context: original)
        XCTAssertEqual(stillCharged.error?.code, "action_budget_exceeded",
                       "The cancelled but live worker must still own its native action budget")
        let readsBeforeRelease = await state.reads
        XCTAssertEqual(readsBeforeRelease, 0)

        let premature = expectation(description: "Native retirement must not finish the held worker's join")
        premature.isInverted = true
        let joinStarted = expectation(description: "Original worker join is requested")
        let handoff = Task {
            joinStarted.fulfill()
            try await core.waitForOriginalWorker(heldRequest, context: original)
            if !(await gate.released) { premature.fulfill() }
        }
        await fulfillment(of: [joinStarted], timeout: 1)
        await fulfillment(of: [premature], timeout: 0.05)
        await gate.release()
        try await handoff.value

        // Reusing the exact correlation demonstrates budget retirement, not a new quota.
        let sameBudgetRequest = try contributionRequest()
        let reusedBudget = await core.execute(sameBudgetRequest, context: original)
        XCTAssertEqual(reusedBudget.status, .completed)
        XCTAssertNil(reusedBudget.data?[ActionSourceTextContribution.resultField])
        try await core.waitForOriginalWorker(sameBudgetRequest, context: original)

        // Keep that entry alive and use the second slot. A leaked held entry would fill the ledger.
        let nextContext = nativeContext(), nextRequest = try contributionRequest()
        let reusedCapacity = await core.execute(nextRequest, context: nextContext)
        XCTAssertEqual(reusedCapacity.status, .completed)
        XCTAssertNil(reusedCapacity.data?[ActionSourceTextContribution.resultField])
        try await core.waitForOriginalWorker(nextRequest, context: nextContext)

        // A foreign work grant cannot retire the newly admitted original correlation.
        await core.finishNativeInvocation(foreign)
        let foreignRetirement = await core.execute(try contributionRequest(), context: nativeContext())
        XCTAssertEqual(foreignRetirement.error?.code, "request_ledger_full")
        let calls = await gate.calls, reads = await state.reads
        XCTAssertEqual(calls, 1, "No replay or reused native invocation may inherit the contribution callback")
        XCTAssertEqual(reads, 2, "Only the two fresh admitted ordinary source requests may read the port")
        await core.finishNativeInvocation(original)
        await core.finishNativeInvocation(nextContext)
    }

}

final class ReadSectionActionTests: XCTestCase, @unchecked Sendable {
    private let locator = ActionTextRef(backend: .otzaria, workKey: "book:1", position: .legacyLine(42))

    private func request() throws -> ActionRequest {
        .init(action: "reader.getSection", arguments: ["sectionLocator": try .encoded(locator), "maxSegments": .integer(1)])
    }

    private func context(works: Set<String> = ["book:1"], byteLimit: Int = 65_536) -> ActionExecutionContext {
        .init(subjectID: "section-fixture", origin: .internalAI, allowedBackends: [.otzaria], contentRights: [.otzaria],
              scopes: [.discovery, .contentRead], allowedWorkKeys: [.otzaria: works], maxResultBytes: byteLimit)
    }

    private func executor(_ state: any ActionBackendStatePort) throws -> ActionExecutor {
        let other = MockPorts()
        return try .init(state: state, resolver: other, search: other)
    }

    func testPreservesSourceTextAndNativeLocators() async throws {
        let core = try executor(SectionState())
        let result = await core.execute(try request(), context: context())
        XCTAssertEqual(result.status, .completed)
        let section = try ActionJSON.object(XCTUnwrap(result.data)).decoded(as: ActionSourceTextSection.self)
        XCTAssertEqual(section.sectionLocator.position, .legacyLine(40))
        XCTAssertEqual(section.segments, [.init(locator: locator, sourceText: "בראשית")])
        XCTAssertTrue(section.truncated)
    }

    func testRejectsWrongWorkBeforeReadingAndForeignSegmentAfterReading() async throws {
        let state = SectionState(), core = try executor(state)
        let blocked = await core.execute(try request(), context: context(works: ["book:2"]))
        XCTAssertEqual(blocked.error?.code, "permission_denied")
        let reads = await state.reads
        XCTAssertEqual(reads, 0)
        let foreign = await (try executor(SectionState(.foreignWork))).execute(try request(), context: context())
        XCTAssertEqual(foreign.error?.code, "invalid_backend_response")
        XCTAssertNil(foreign.data)
    }

    func testDoesNotReturnPartialBytesFromOversizeOrStaleRead() async throws {
        let oversized = await (try executor(SectionState(.overBudget))).execute(try request(), context: context(byteLimit: 1_024))
        XCTAssertEqual(oversized.error?.code, "result_budget_exceeded")
        XCTAssertNil(oversized.data)
        let stale = await (try executor(SectionState(.stale))).execute(try request(), context: context())
        XCTAssertEqual(stale.status, .staleState)
        XCTAssertNil(stale.data)
    }

    func testUnavailableReaderIsNeverAdvertised() async throws {
        let actions = await (try executor(MockPorts())).advertisedActions(for: .otzaria, context: context())
        XCTAssertFalse(actions.contains { $0.id == "reader.getSection" })
    }
}
