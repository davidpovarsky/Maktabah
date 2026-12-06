import Foundation

@main @MainActor enum LibraryOfflineAvailabilityLifetimeControls {
    enum Scenario: Equatable {
        case currentEmbedded, currentLegacy, unsupported
        case directOverlapEmbedded, directOverlapLegacy, directThenScheduled, scheduledThenDirect
        case scheduledCleanup, cancelledDirect, changedBackend, changedGeneration, backendABA
        case resetNewBackend, resetABA, emptyRefresh, currentScheduled, scheduledOverlap
    }
    static var rows: [[String: Any]] = []
    static func witness(_ generation: UInt64) -> BackendCoordinator.ResourceWitness {
        .init(databaseGeneration: generation, searchRevision: 1, profileID: "owned-offline-fixture",
              databasePath: "/owned-fixture/no-database", searchFingerprint: nil)
    }
    static func json<T: Encodable>(_ value: T) -> Any {
        try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    static func run(_ name: String, _ scenario: Scenario) async {
        typealias Plan = ControlledOfflineProvider.Plan
        let initial: BackendID = [.currentLegacy, .directOverlapLegacy].contains(scenario) ? .sefaria :
            scenario == .unsupported ? .otzaria : .sefariaEmbedded
        let other: BackendID = initial == .sefaria ? .sefariaEmbedded : .sefaria
        var plans = [Plan(["A"])]
        var otherPlans: [Plan] = []
        var expectedKeys = ["A"]
        var expectedBackend: BackendID? = initial
        var expectedSupports = true
        var expectedEvents = 1
        switch scenario {
        case .currentEmbedded, .currentLegacy, .currentScheduled: break
        case .unsupported:
            plans = []; expectedKeys = []; expectedSupports = false
        case .directOverlapEmbedded, .directOverlapLegacy, .directThenScheduled,
             .scheduledThenDirect, .scheduledOverlap:
            plans = [Plan(["A"], hold: true), Plan(["B"])]; expectedKeys = ["B"]
        case .scheduledCleanup:
            plans = [Plan(["A"], hold: true), Plan(["B"], hold: true), Plan(["C"])]
            expectedKeys = ["C"]
        case .cancelledDirect, .changedBackend, .changedGeneration, .backendABA:
            plans = [Plan(["A"], hold: true)]
            expectedKeys = []; expectedBackend = nil; expectedSupports = false; expectedEvents = 0
        case .resetNewBackend:
            plans = [Plan(["A"], hold: true)]; otherPlans = [Plan(["B"])]
            expectedKeys = ["B"]; expectedBackend = other
        case .resetABA:
            plans = [Plan(["A"], hold: true), Plan(["C"])]; otherPlans = [Plan(["B"])]
            expectedKeys = ["C"]; expectedEvents = 2
        case .emptyRefresh:
            plans = [Plan(["A"]), Plan([])]; expectedKeys = []; expectedEvents = 2
        }
        let provider = ControlledOfflineProvider(plans)
        let otherProvider = ControlledOfflineProvider(otherPlans)
        let coordinator = BackendCoordinator.shared
        coordinator.providers = initial == .otzaria ? [:] : [initial: provider, other: otherProvider]
        coordinator.publishFixtureBackend(initial)
        coordinator.observeResourceWitness(witness(1), for: initial)
        let controller = LibraryOfflineAvailabilityController.ownedFixture()
        let recorder = NotificationRecorder()
        let observer = NotificationCenter.default.addObserver(
            forName: .libraryOfflineAvailabilityDidChange, object: nil, queue: nil
        ) { recorder.append($0) }
        defer { NotificationCenter.default.removeObserver(observer) }
        var failures: [String] = []
        var assertions = 0
        var acceptedNewer: LibraryOfflineAvailabilityController.FixtureSnapshot?
        var ownerRetainedAfterOldCompletion: Bool?
        var middleTaskCancelled: Bool?
        func check(_ value: Bool, _ message: String) {
            assertions += 1; if !value { failures.append(message) }
        }
        switch scenario {
        case .currentEmbedded, .currentLegacy, .unsupported:
            await controller.refresh()
        case .currentScheduled:
            controller.scheduleRefresh()
            let task = controller.fixtureScheduledTask()!
            await task.value
        case .emptyRefresh:
            await controller.refresh()
            check(controller.installedWorkKeys == ["A"], "Initial valid snapshot was not published")
            await controller.refresh()
        case .scheduledCleanup:
            controller.scheduleRefresh()
            let first = controller.fixtureScheduledTask()!
            await provider.awaitEntered(0)
            controller.scheduleRefresh()
            let middle = controller.fixtureScheduledTask()!
            await provider.awaitEntered(1)
            await provider.release(0); await first.value
            ownerRetainedAfterOldCompletion = controller.fixtureScheduledTask() != nil
            check(ownerRetainedAfterOldCompletion == true, "Retired scheduled cleanup cleared the successor handle")
            controller.scheduleRefresh()
            let newest = controller.fixtureScheduledTask()!
            middleTaskCancelled = middle.isCancelled
            check(middleTaskCancelled == true, "Next refresh could not cancel the live successor")
            await newest.value
            acceptedNewer = controller.fixtureSnapshot()
            await provider.release(1); await middle.value
        case .scheduledThenDirect, .scheduledOverlap:
            controller.scheduleRefresh()
            let first = controller.fixtureScheduledTask()!
            await provider.awaitEntered(0)
            if scenario == .scheduledThenDirect {
                await controller.refresh()
            } else {
                controller.scheduleRefresh()
                let newest = controller.fixtureScheduledTask()!
                await newest.value
            }
            acceptedNewer = controller.fixtureSnapshot()
            check(first.isCancelled, "Original scheduled predecessor was not cancelled")
            await provider.release(0); await first.value
        default:
            let first = Task { await controller.refresh() }
            await provider.awaitEntered(0)
            switch scenario {
            case .directOverlapEmbedded, .directOverlapLegacy:
                await controller.refresh()
                acceptedNewer = controller.fixtureSnapshot()
            case .directThenScheduled:
                controller.scheduleRefresh()
                let newest = controller.fixtureScheduledTask()!
                await newest.value
                acceptedNewer = controller.fixtureSnapshot()
            case .cancelledDirect:
                first.cancel()
            case .changedBackend:
                coordinator.publishFixtureBackend(other)
            case .changedGeneration:
                coordinator.observeResourceWitness(witness(2), for: initial)
            case .backendABA:
                coordinator.publishFixtureBackend(other)
                coordinator.publishFixtureBackend(initial)
            case .resetNewBackend, .resetABA:
                coordinator.publishFixtureBackend(other)
                controller.resetForBackendChange()
                let firstReset = controller.fixtureScheduledTask()!
                await firstReset.value
                if scenario == .resetABA {
                    coordinator.publishFixtureBackend(initial)
                    controller.resetForBackendChange()
                    let secondReset = controller.fixtureScheduledTask()!
                    await secondReset.value
                }
                acceptedNewer = controller.fixtureSnapshot()
            default: preconditionFailure("Unexpected direct-await scenario")
            }
            await provider.release(0); await first.value
        }
        let state = controller.fixtureSnapshot()
        let facts = await provider.facts()
        let otherFacts = await otherProvider.facts()
        let events = recorder.events()
        check(state.keys == expectedKeys, "Retired request replaced current installed keys")
        check(state.backend == expectedBackend?.rawValue, "Snapshot backend identity differs from valid publication")
        check(state.supports == expectedSupports, "Snapshot offline-management capability changed")
        check(state.installedA == expectedKeys.contains("A"), "Original isInstalled(A) returned stale data")
        check(state.installedB == expectedKeys.contains("B"), "Original isInstalled(B) lost current data")
        check(state.installedC == expectedKeys.contains("C"), "Original isInstalled(C) lost current data")
        check(events.count == expectedEvents, "Retired request published a duplicate/stale availability notification")
        check(controller.fixtureScheduledTask() == nil, "Terminal scheduled owner was not released")
        check(facts.calls == plans.count && otherFacts.calls == otherPlans.count, "Unexpected provider call or missing current refresh")
        check(facts.held == 0 && otherFacts.held == 0, "A fixture provider return remains held")
        if let newer = acceptedNewer {
            check(state == newer, "Accepted current snapshot did not survive a retired completion")
        }
        var row: [String: Any] = [
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL", "failures": failures,
            "assertions": assertions, "state": json(state), "expectedKeys": expectedKeys,
            "expectedBackend": expectedBackend?.rawValue ?? "nil", "expectedEvents": expectedEvents,
            "events": events, "provider": json(facts), "otherProvider": json(otherFacts),
            "coordinatorBackend": coordinator.activeBackendID.rawValue, "coordinatorGeneration": coordinator.generation
        ]
        if let newer = acceptedNewer { row["acceptedNewer"] = json(newer) }
        if let flag = ownerRetainedAfterOldCompletion { row["ownerRetainedAfterOldCompletion"] = flag }
        if let flag = middleTaskCancelled { row["middleTaskCancelled"] = flag }
        rows.append(row)
        FileHandle.standardError.write(Data(("Completed " + name + "\n").utf8))
    }
    static func main() async {
        await run("current_embedded_installed_snapshot", .currentEmbedded)
        await run("current_legacy_installed_snapshot", .currentLegacy)
        await run("unsupported_native_provider_remains_explicit", .unsupported)
        await run("newer_direct_embedded_refresh_survives_old_reply", .directOverlapEmbedded)
        await run("newer_direct_legacy_refresh_survives_old_reply", .directOverlapLegacy)
        await run("scheduled_refresh_survives_unowned_direct_reply", .directThenScheduled)
        await run("direct_refresh_cancels_scheduled_predecessor", .scheduledThenDirect)
        await run("retired_cleanup_preserves_live_successor_and_next_cancellation", .scheduledCleanup)
        await run("cancelled_direct_request_does_not_publish", .cancelledDirect)
        await run("different_backend_reply_is_refused", .changedBackend)
        await run("same_backend_new_resource_generation_refuses_old_reply", .changedGeneration)
        await run("backend_aba_refuses_old_generation_reply", .backendABA)
        await run("backend_reset_keeps_new_backend_snapshot", .resetNewBackend)
        await run("backend_reset_aba_keeps_latest_snapshot", .resetABA)
        await run("valid_empty_refresh_clears_previous_keys", .emptyRefresh)
        await run("current_scheduled_refresh_releases_owner", .currentScheduled)
        await run("newer_scheduled_refresh_survives_cancelled_predecessor", .scheduledOverlap)
        precondition(rows.count == 17)
        let failures = rows.filter { ($0["status"] as? String) == "FAIL" }.count
        let result: [String: Any] = [
            "PASS": rows.count - failures, "FAIL": failures, "SKIP": 0, "NOT_RUN": 0,
            "assertions": rows.compactMap { $0["assertions"] as? Int }.reduce(0, +),
            "cases": rows, "ProviderDatabaseUIOrAppAcceptance": false,
            "scope": "Whole original offline availability controller, NSLock snapshot and NotificationCenter with controlled original-protocol await returns"
        ]
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) + Data([10]))
    }
}
