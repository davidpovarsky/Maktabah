import Foundation
import OtzariaActionCore
import XCTest
@testable import OtzariaUIRouting

@MainActor
final class GuidedNavigationTests: XCTestCase {
    func testAutomaticRequiresAVisibleMatchingNativeReceiptAndNavigatesBackFresh() async throws {
        let host = Host()
        let run = try host.run()
        run.start(.automatic)
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(run.stepIndex, 0)
        run.next()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(run.stepIndex, 1)
        run.back()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.calls, [Host.library, Host.history, Host.library])
        XCTAssertEqual(Set(host.requests).count, 3)
    }

    func testManualIgnoresCoachingControlsAndUnrelatedReceiptThenResumesFresh() async throws {
        let host = Host()
        let run = try host.run()
        run.start(.manual)
        run.next()
        XCTAssertEqual(run.phase, .awaitingUser)
        XCTAssertEqual(run.stepIndex, 0)
        run.observeManualNavigation(host.acknowledge(.init(destination: Host.history)))
        XCTAssertEqual(run.phase, .awaitingUser)
        run.observeManualNavigation(host.acknowledge(.init(destination: Host.library)))
        XCTAssertEqual(run.phase, .coaching)
        await run.explore()
        XCTAssertEqual(run.phase, .exploring)
        run.resume(.automatic)
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.calls, [Host.library])
    }

    func testManualButtonUsesTheRealPortAndAChangedSceneDropsCoaching() async throws {
        let host = Host()
        let run = try host.run()
        run.start(.manual)
        run.performManualNavigation()
        await settle(run)
        XCTAssertEqual(host.calls, [Host.library])
        XCTAssertEqual(run.phase, .coaching)
        _ = host.acknowledge(.init(destination: Host.history))
        run.revalidateCoaching()
        XCTAssertEqual(run.phase, .blocked(.staleState))
    }

    func testReturnedReceiptCannotSubstituteForCurrentSceneObservation() async throws {
        let host = Host()
        host.publishVisibleRoute = false
        let run = try host.run()
        run.start(.automatic)
        await settle(run)
        XCTAssertEqual(run.phase, .blocked(.staleState))
        run.next()
        XCTAssertEqual(run.stepIndex, 0)
    }

    func testRetiredRequestStillNeedsTheOriginalVisiblePresentation() async throws {
        let host = Host()
        host.publishVisibleRoute = false
        host.publishPassivePresentation = true
        let run = try host.run(verifyVisible: { host.passivePresentation == $0.route })
        run.start(.manual)
        run.performManualNavigation()
        await settle(run)
        XCTAssertNil(host.observation.visibleRoute)
        XCTAssertEqual(run.phase, .coaching)

        host.passivePresentation = nil
        run.next()
        XCTAssertEqual(run.phase, .blocked(.staleState))
        XCTAssertEqual(run.stepIndex, 0)
    }

    func testStopJoinsChildAndLateReceiptCannotAdvanceAReplacementRun() async throws {
        let host = Host()
        host.suspend = true
        let run = try host.run()
        run.start(.automatic)
        while host.pending == nil { await Task.yield() }
        let stop = Task { await run.stop() }
        while run.phase != .stopped { await Task.yield() }
        run.start(.manual)
        XCTAssertEqual(run.phase, .stopped)
        try XCTUnwrap(host.pending).resume()
        host.pending = nil
        await stop.value
        XCTAssertEqual(run.phase, .stopped)
        run.start(.manual)
        XCTAssertEqual(run.phase, .awaitingUser)
    }

    func testCompletedJourneyCanSelectAnotherDefinitionWithoutReusingReceipts() async throws {
        let host = Host()
        let run = try host.run()
        run.start(.automatic)
        await settle(run)
        run.next()
        await settle(run)
        run.next()
        XCTAssertEqual(run.phase, .completed)
        let oldRequests = host.requests
        let replacement = try UIGuideDefinition(steps: [
            .init(destination: .init(destination: Host.history), english: "Return", hebrew: "חזרה")
        ])
        run.start(.manual, definition: replacement)
        XCTAssertEqual(run.phase, .awaitingUser)
        XCTAssertEqual(run.stepCount, 1)
        XCTAssertTrue(run.isLastStep)
        XCTAssertEqual(host.requests, oldRequests, "Choosing a practice scenario must not navigate")
        run.next()
        XCTAssertEqual(run.phase, .awaitingUser)
        run.performManualNavigation()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.requests.count, oldRequests.count + 1)
        run.next()
        XCTAssertEqual(run.phase, .completed)
        run.replay()
        XCTAssertEqual(run.phase, .awaitingUser)
        XCTAssertEqual(run.step.destination.destination, Host.history)
    }

    func testActiveAndDrainingChildrenCannotBeReboundToAnotherScenario() async throws {
        let host = Host()
        host.suspend = true
        let run = try host.run()
        let replacement = try UIGuideDefinition(steps: [
            .init(destination: .init(destination: Host.history), english: "Return", hebrew: "חזרה")
        ])
        run.start(.automatic)
        while host.pending == nil { await Task.yield() }
        run.start(.manual, definition: replacement)
        XCTAssertEqual(run.step.destination.destination, Host.library)
        XCTAssertEqual(run.phase, .navigating)
        let stop = Task { await run.stop() }
        while run.phase != .stopped { await Task.yield() }
        run.start(.manual, definition: replacement)
        XCTAssertEqual(run.step.destination.destination, Host.library)
        try XCTUnwrap(host.pending).resume()
        host.pending = nil
        await stop.value
        run.start(.manual, definition: replacement)
        XCTAssertEqual(run.step.destination.destination, Host.history)
        XCTAssertEqual(run.phase, .awaitingUser)
        XCTAssertEqual(host.calls, [Host.library])
    }

    func testManualPracticeStartsItsNavigationDeadlineAtTheUserTap() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.manual)
        clock.advance(to: clock.now() + 60_000_000_000)
        let tappedAt = clock.now()
        run.performManualNavigation()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.calls, [Host.library])
        XCTAssertEqual(host.deadlines.last, tappedAt + 15_000_000_000)
    }

    func testReadingCoachingDoesNotConsumeTheNavigationBudget() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.automatic)
        await settle(run)
        clock.advance(to: clock.now() + 240_000_000_000)
        run.next()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.calls, [Host.library, Host.history])
    }

    func testExploringDoesNotConsumeTheNavigationBudgetAndResumesFresh() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.automatic)
        await settle(run)
        let firstRequest = try XCTUnwrap(host.requests.first)
        await run.explore()
        clock.advance(to: clock.now() + 240_000_000_000)
        run.resume()
        await settle(run)
        XCTAssertEqual(run.phase, .coaching)
        XCTAssertEqual(host.calls, [Host.library, Host.library])
        XCTAssertNotEqual(host.requests.last, firstRequest)
    }

    func testPausedPracticeDoesNotExtendAnExternallyCapturedReceiptWindow() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.manual)
        let receipt = host.acknowledge(.init(destination: Host.library))
        clock.advance(to: clock.now() + 16_000_000_000)
        run.observeManualNavigation(receipt)
        XCTAssertEqual(run.phase, .blocked(.cancelled))
        XCTAssertTrue(host.calls.isEmpty)
    }

    func testFreshPracticeStillRejectsAnOverdueNativeReceipt() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        host.suspend = true
        let run = try host.run(clock: clock)
        run.start(.manual)
        clock.advance(to: clock.now() + 60_000_000_000)
        run.performManualNavigation()
        let pending = try await pendingNavigation(host)
        clock.advance(to: try XCTUnwrap(host.deadlines.last))
        host.pending = nil
        pending.resume()
        await settle(run)
        XCTAssertEqual(run.phase, .blocked(.cancelled))
    }

    func testActualNavigationTimeIsCumulativeAcrossHumanPauses() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        host.suspend = true
        let run = try host.run(clock: clock)
        run.start(.automatic)
        for _ in 0..<12 {
            let pending = try await pendingNavigation(host)
            XCTAssertEqual(host.deadlines.last, clock.now() + 15_000_000_000)
            clock.advance(to: clock.now() + 14_000_000_000)
            host.pending = nil
            pending.resume()
            await settle(run)
            XCTAssertEqual(run.phase, .coaching)
            await run.explore()
            clock.advance(to: clock.now() + 240_000_000_000)
            run.resume()
        }
        // Twelve real fourteen-second actions leave twelve of the 180 seconds.
        let pending = try await pendingNavigation(host)
        let deadline = try XCTUnwrap(host.deadlines.last)
        XCTAssertEqual(deadline, clock.now() + 12_000_000_000)
        clock.advance(to: deadline)
        host.pending = nil
        pending.resume()
        await settle(run)
        XCTAssertEqual(run.phase, .blocked(.cancelled))
        XCTAssertEqual(host.calls.count, 13)
    }

    func testCancellationSpendsNavigationTimeUntilTheChildActuallyJoins() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        host.suspend = true
        let run = try host.run(clock: clock)
        run.start(.automatic)
        let pending = try await pendingNavigation(host)
        let explore = Task { await run.explore() }
        for _ in 0..<1000 {
            if run.phase == .exploring { break }
            await Task.yield()
        }
        XCTAssertEqual(run.phase, .exploring)
        clock.advance(to: clock.now() + 180_000_000_000)
        run.resume()
        XCTAssertEqual(host.calls.count, 1, "A cancelling child must join before another action")
        host.pending = nil
        pending.resume()
        await explore.value
        run.resume()
        XCTAssertEqual(run.phase, .blocked(.cancelled))
        XCTAssertEqual(host.calls.count, 1)
    }

    func testHumanPausesDoNotResetTheOperationLimit() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.automatic)
        for _ in 0..<24 {
            await settle(run)
            guard run.phase == .coaching else { return XCTFail("Expected an admitted action") }
            await run.explore()
            clock.advance(to: clock.now() + 240_000_000_000)
            run.resume()
        }
        XCTAssertEqual(run.phase, .blocked(.cancelled))
        XCTAssertEqual(host.calls.count, 24)
    }

    func testPausedPracticeRevalidatesTheSceneBeforeIssuingAFreshAction() async throws {
        let clock = DiscoveryClock()
        let host = Host()
        let run = try host.run(clock: clock)
        run.start(.manual)
        clock.advance(to: clock.now() + 60_000_000_000)
        host.observation = .init(sceneID: host.scene, revision: 2,
                                 backendSnapshot: .init(backend: .otzaria, generation: 6))
        run.performManualNavigation()
        XCTAssertEqual(run.phase, .blocked(.staleState))
        XCTAssertTrue(host.calls.isEmpty)
    }

    func testDefinitionBoundsAndLocalization() throws {
        let library = UIGuideDefinition.Step(destination: .init(destination: Host.library), english: "Library", hebrew: "ספרייה")
        XCTAssertEqual(library.coachingText(language: "he"), "ספרייה")
        XCTAssertEqual(library.coachingText(language: "en"), "Library")
        XCTAssertThrowsError(try UIGuideDefinition(steps: Array(repeating: library, count: 13)))
        XCTAssertThrowsError(try UIGuideDefinition(json: Data(#"{"version":2,"steps":[]}"#.utf8)))
    }

    private func pendingNavigation(_ host: Host) async throws -> CheckedContinuation<Void, Never> {
        for _ in 0..<1000 {
            if let pending = host.pending { return pending }
            await Task.yield()
        }
        return try XCTUnwrap(host.pending, "The original navigation port did not start")
    }

    private func settle(_ run: UIGuideRun) async {
        for _ in 0..<1000 {
            if run.phase != .navigating { return }
            await Task.yield()
        }
        XCTFail("The navigation did not settle")
    }

    @MainActor private final class Host {
        static let library = UIDestinationID(rawValue: "native.library")!
        static let history = UIDestinationID(rawValue: "native.history")!
        let scene = UIStableID(rawValue: "scene.guide")!
        let backend = ActionBackendSnapshot(backend: .otzaria, generation: 5)
        var calls = [UIDestinationID]()
        var requests = [UUID]()
        var deadlines = [UInt64]()
        var publishVisibleRoute = true
        var publishPassivePresentation = false
        var passivePresentation: RouteSpec?
        var suspend = false
        var pending: CheckedContinuation<Void, Never>?
        var observation: UISceneSnapshot

        init() { observation = .init(sceneID: scene, revision: 1, backendSnapshot: backend) }

        func run(clock: any ActionClock = SystemActionClock(),
                 verifyVisible: (@MainActor (UISceneReceipt) -> Bool)? = nil) throws -> UIGuideRun {
            let definition = try UIGuideDefinition(steps: [
                .init(destination: .init(destination: Self.library), english: "Library", hebrew: "ספרייה"),
                .init(destination: .init(destination: Self.history), english: "History", hebrew: "היסטוריה")
            ])
            return .init(definition: definition, sceneID: scene, clock: clock, observe: { self.observation },
                         verifyVisible: verifyVisible) { intent, _, deadline in
                self.calls.append(intent.destination)
                self.deadlines.append(deadline)
                if self.suspend { await withCheckedContinuation { self.pending = $0 } }
                return .acknowledged(self.acknowledge(intent))
            }
        }

        func acknowledge(_ intent: PublicNavigationSpecV2) -> UISceneReceipt {
            let request = UUID(), revision = observation.revision
            requests.append(request)
            let route = RouteSpec(requestId: request, destination: intent.destination, backend: backend.backend,
                                  presentation: .init(kind: intent.presentation.nativeKind))
            if publishVisibleRoute {
                observation = .init(sceneID: scene, revision: revision + 1, backendSnapshot: backend, visibleRoute: route)
            } else if publishPassivePresentation {
                // The transaction has already ended and the scene revision advanced.
                observation = .init(sceneID: scene, revision: revision + 2, backendSnapshot: backend)
                passivePresentation = route
            }
            return .init(requestId: request, route: route, backendSnapshot: backend, sceneID: scene,
                         basedOnSceneRevision: revision, appliedSceneRevision: revision + 1)
        }
    }
}
