import AppIntentsTesting
import Foundation
import XCTest

/// Real OS dispatch/UI against a disposable HTTPS SSE peer through the original
/// installed Hanlin SDK. The fixture validates transport, not model quality.
final class SystemIntegrationHanlinAcceptanceTests: SystemIntegrationRuntimeBase {
    @MainActor
    func testBackgroundHanlinCompletesThroughOriginalSDKWhileAppRemainsTerminated() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        let connection = try await saveOriginalHanlinConnection(fixture)
        let passage = try await originalPassage(input, resolvingEntityQueries: true)
        _ = try await hanlinControl(fixture, ["event": "before-run"])
        let answer = try await askOriginalHanlin(fixture, passage: passage, connection: connection)
        XCTAssertTrue(answer.utf8.elementsEqual(fixture.answer.utf8))
        let observed = try await waitForHanlinPeer(fixture, requestCount: 1, active: 0)
        XCTAssertEqual(observed.requests[0].status, "FINISH_SENT")
        XCTAssertEqual(observed.requests[0].sourceSHA256, input.source.sourceSHA256)
        XCTAssertTrue(["TLSv1.2", "TLSv1.3"].contains(observed.requests[0].tlsVersion))
        _ = try await hanlinControl(fixture, ["event": "after-run"])
        captureSystemState("actual-cold-hanlin-completed-answer")
    }

    @MainActor
    func testBackgroundHanlinRejectsIncompleteLimitedAndExpiredResponsesWithoutPartialAnswer() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        let connection = try await saveOriginalHanlinConnection(fixture)
        let passage = try await originalPassage(input)
        for (index, scenario) in ["eof", "length", "oversize"].enumerated() {
            _ = try await hanlinControl(fixture, ["scenario": scenario])
            try await requireHanlinFailure(fixture, passage: passage, connection: connection, reason: scenario)
            let observed = try await waitForHanlinPeer(fixture, requestCount: index + 1, active: 0)
            XCTAssertEqual(observed.requests.last?.scenario, scenario)
            // Reusing the actual connection after observed peer settlement also
            // exercises admission retirement; busy is not credited as refusal
            // unless the next exact request really reached the original peer.
        }
        _ = try await hanlinControl(fixture, ["scenario": "stall"])
        _ = try await hanlinControl(fixture, ["event": "before-deadline-expiration"])
        let started = ContinuousClock.now
        // Let the product's central 25-second deadline fire naturally. This
        // path never sends native Stop, Task.cancel(), or a transport cancel.
        try await requireHanlinFailure(fixture, passage: passage, connection: connection, reason: "deadline")
        let elapsed = started.duration(to: ContinuousClock.now)
        XCTAssertGreaterThanOrEqual(elapsed, .seconds(24),
            "An early unrelated refusal cannot qualify automatic expiration")
        XCTAssertLessThanOrEqual(elapsed, .seconds(35),
            "The caller must return within the product deadline plus bounded OS dispatch time")
        let parts = elapsed.components
        let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        _ = try await hanlinControl(fixture, ["event": "after-deadline-expiration",
            "callerElapsedSeconds": String(seconds)])
        let expired = try await waitForHanlinPeer(fixture, requestCount: 4, active: 0)
        XCTAssertEqual(expired.requests.last?.scenario, "stall")
        XCTAssertEqual(expired.requests.last?.status, "CLIENT_DISCONNECTED",
            "Automatic expiration must cancel the actual original transport, not wait for server EOF")
        captureSystemState("actual-incomplete-limited-and-expired-hanlin-requests-refused")
    }

    @MainActor
    func testBackgroundHanlinUnavailableAndDisabledConnectionsMakeNoModelRequest() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        let definition = definitions.entities["MaktabahHanlinConnectionEntity"]
        let unavailable = try await runWithTerminatedApp(named: "unsaved original connection query") {
            try await definition.entities(matching: fixture.modelID)
        }
        XCTAssertTrue(unavailable.isEmpty, "A never-saved model must not acquire background permission")
        _ = try await hanlinControl(fixture, ["event": "after-unavailable-invocation"])
        let connection = try await saveOriginalHanlinConnection(fixture)
        let passage = try await originalPassage(input)
        _ = try await hanlinControl(fixture, ["event": "before-disable"])
        try disableOriginalHanlinConnection()
        // Reuse the entity actually returned while enabled. No fabricated scope,
        // direct store writer or Keychain mutation manufactures this refusal.
        try await requireHanlinFailure(fixture, passage: passage, connection: connection, reason: "disabled")
        let after = try await runWithTerminatedApp(named: "disabled original connection query") {
            try await definition.entities(matching: fixture.modelID)
        }
        XCTAssertTrue(after.isEmpty)
        _ = try await hanlinControl(fixture, ["event": "after-disabled-invocation"])
        let peer = try await hanlinControl(fixture)
        XCTAssertEqual(peer.modelAttemptCount, 0)
        XCTAssertTrue(peer.requests.isEmpty)
        captureSystemState("actual-unavailable-and-revoked-background-connection")
    }

    @MainActor
    func testNativeHanlinActionAboveSafariUsesSelectedOriginalTextAndStopsTransport() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        _ = try await saveOriginalHanlinConnection(fixture)
        _ = try await openForeignHost(input)
        try openShareSurface(.action)
        _ = try openOriginalSource(input)
        try element("system-share-source-actions").tap()
        try element("system-share-ask-passage").tap()
        _ = try element("system-hanlin-compact")
        try element("system-hanlin-connection").tap()
        let choices = safari.buttons.matching(NSPredicate(format: "label CONTAINS %@", fixture.modelID))
        try waitUntil("Actual saved connection in original compact picker") {
            choices.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(choices.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        replaceText(try element("system-hanlin-question"), with: fixture.question)
        try await runWithTerminatedApp(named: "original compact answer above Safari") {
            try self.element("system-hanlin-send").tap()
            let response = try self.element("system-hanlin-response", timeout: 35)
            try self.assertRenderedHanlinAnswer(response, expected: fixture.answer)
            _ = try await self.waitForHanlinPeer(fixture, requestCount: 1, active: 0)
        }
        _ = try await hanlinControl(fixture, ["scenario": "stall"])
        replaceText(try element("system-hanlin-question"), with: fixture.question)
        try await runWithTerminatedApp(named: "native compact Stop above Safari") {
            try self.element("system-hanlin-send").tap()
            _ = try await self.waitForHanlinPeer(fixture, requestCount: 2, active: 1)
            XCTAssertFalse(self.safari.descendants(matching: .any)["system-hanlin-response"].exists,
                "An unfinished response must not be shown as complete")
            _ = try await self.hanlinControl(fixture, ["event": "before-native-cancel"])
            try self.element("system-hanlin-stop").tap()
            let observed = try await self.waitForHanlinPeer(fixture, requestCount: 2, active: 0)
            XCTAssertEqual(observed.requests.last?.status, "CLIENT_DISCONNECTED")
            _ = try await self.hanlinControl(fixture, ["event": "after-native-cancel"])
            XCTAssertFalse(self.safari.descendants(matching: .any)["system-hanlin-response"].exists)
        }
        captureSystemState("original-compact-hanlin-before-return-to-safari")
        try element("system-hanlin-close").tap()
        _ = try element("system-share-reader")
        requireHostTerminated("compact completion and native cancellation")
    }

    @MainActor
    func testNativeHanlinSnippetToggleRendersRetainedAnswerWithoutAnotherRequest() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        let connection = try await saveOriginalHanlinConnection(fixture)
        let passage = try await originalPassage(input)
        try await runWithTerminatedApp(named: "native Shortcuts snippet presentation and re-evaluation") {
            try self.createNativeHanlinShortcut(input, fixture: fixture, passage: passage, connection: connection)
            try self.nativeShortcutButton("shortcutsRun").tap()
            let (host, text) = try self.nativeHanlinSnippetText(timeout: 40)
            XCTAssertEqual((text.value as? String) ?? text.label, fixture.answer)
            _ = try await self.waitForHanlinPeer(fixture, requestCount: 1, active: 0)
            _ = try await self.hanlinControl(fixture, ["event": "before-snippet-toggle"])
            try self.element("system-hanlin-snippet-toggle", in: host).tap()
            try self.waitUntil("Native snippet displays the retained original passage") {
                let item = host.descendants(matching: .any)["system-hanlin-snippet-text"]
                return item.exists && ((item.value as? String) ?? item.label) == input.source.text
            }
            try self.element("system-hanlin-snippet-toggle", in: host).tap()
            try self.waitUntil("Native snippet restores the retained completed answer") {
                let item = host.descendants(matching: .any)["system-hanlin-snippet-text"]
                return item.exists && ((item.value as? String) ?? item.label) == fixture.answer
            }
            _ = try await self.hanlinControl(fixture, ["event": "after-snippet-toggle"])
            let observed = try await self.hanlinControl(fixture)
            XCTAssertEqual(observed.modelAttemptCount, 1)
            self.captureNativeShortcuts("actual-interactive-snippet-no-second-model-request")
        }
    }

    @MainActor
    func testNativeHanlinUserCancelStopsOriginalTransportWithoutOpeningApp() async throws {
        let (input, fixture) = try prepareHanlinRuntime()
        let connection = try await saveOriginalHanlinConnection(fixture)
        let passage = try await originalPassage(input)
        _ = try await hanlinControl(fixture, ["scenario": "stall"])
        try await runWithTerminatedApp(named: "native Shortcuts user cancellation") {
            try self.createNativeHanlinShortcut(input, fixture: fixture, passage: passage, connection: connection)
            try self.nativeShortcutButton("shortcutsRun").tap()
            _ = try await self.waitForHanlinPeer(fixture, requestCount: 1, active: 1)
            _ = try await self.hanlinControl(fixture, ["event": "before-native-cancel"])
            // A real user-visible OS Stop, never Task.cancel() as a substitute.
            try self.nativeShortcutButton("shortcutsStop").tap()
            let observed = try await self.waitForHanlinPeer(fixture, requestCount: 1, active: 0)
            XCTAssertEqual(observed.requests[0].status, "CLIENT_DISCONNECTED")
            _ = try await self.hanlinControl(fixture, ["event": "after-native-cancel"])
            for host in [self.shortcuts, self.springboard] {
                XCTAssertFalse(host.descendants(matching: .any)["system-hanlin-snippet-text"].exists,
                    "A cancelled run must not present a completed-answer snippet")
            }
            self.captureNativeShortcuts("actual-os-user-cancel-peer-disconnect")
        }
    }
}
