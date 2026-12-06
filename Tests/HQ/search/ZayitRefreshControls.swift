import Combine
import Foundation

@MainActor
private final class Observation {
    var records: [[String: String]] = []
    func record(_ name: String, _ controller: ZayitSearchDataController) {
        records.append(["at": name, "state": String(describing: controller.state),
                        "revision": String(controller.revision)])
    }
    func expect(_ expected: ZayitSearchPackageState, _ controller: ZayitSearchDataController,
                _ label: String) throws {
        record(label, controller)
        guard controller.state == expected else {
            throw RefreshFixtureError(description:
                "\(label): expected \(expected), actual \(controller.state)")
        }
    }
}

@main
struct ZayitRefreshControls {
    @MainActor
    static func main() async {
        let name = CommandLine.arguments[1]
        let observation = Observation()
        do {
            try await run(name, observation)
            let pending = await ZayitSearchArtifactService.shared.pendingCount()
            guard pending == 0 else {
                throw RefreshFixtureError(description: "\(pending) unconsumed continuations")
            }
            let calls = await ZayitSearchArtifactService.shared.recordedCalls()
            emit(["case": name, "status": "PASS", "observations": observation.records,
                  "calls": calls.map { ["id": String($0.id), "kind": $0.kind.rawValue,
                                        "database": $0.database?.path ?? "nil"] },
                  "pendingContinuations": pending])
            exit(0)
        } catch {
            let calls = await ZayitSearchArtifactService.shared.recordedCalls()
            emit(["case": name, "status": "FAIL", "error": String(describing: error),
                  "observations": observation.records,
                  "calls": calls.map { ["id": String($0.id), "kind": $0.kind.rawValue,
                                        "database": $0.database?.path ?? "nil"] },
                  "pendingContinuations": await ZayitSearchArtifactService.shared.pendingCount()])
            exit(1)
        }
    }

    static func emit(_ result: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }

    @MainActor
    private static func run(_ name: String, _ observation: Observation) async throws {
        let service = ZayitSearchArtifactService.shared
        let controller = ZayitSearchDataController()
        let oldReady = ZayitSearchPackageState.ready(fixtureManifest("OLD"))
        let newReady = ZayitSearchPackageState.ready(fixtureManifest("NEW"))
        let available = ZayitSearchPackageState.available(downloadBytes: 7, installedBytes: 11)
        let databaseA = URL(fileURLWithPath: "/fixture/database-A.db")
        let databaseB = URL(fileURLWithPath: "/fixture/database-B.db")

        if name == "status_success" {
            let task = Task { await controller.refresh() }
            let request = try await nextRequest(.status)
            guard request.database == databaseA else { throw RefreshFixtureError(description: "Wrong database") }
            try await service.reply(request, newReady)
            await task.value
            try observation.expect(newReady, controller, "installed ready")
        } else if name == "discovery_success" {
            let task = Task { await controller.refresh(discover: true) }
            let status = try await nextRequest(.status)
            try await service.reply(status, .notInstalled)
            let discovery = try await nextRequest(.discover)
            try observation.expect(.discovering, controller, "discovery began")
            try await service.reply(discovery, available)
            await task.value
            try observation.expect(available, controller, "compatible package")
        } else if ["offline_ready_fallback", "unavailable_error", "generic_error"].contains(name) {
            let task = Task { await controller.refresh(discover: true) }
            let status = try await nextRequest(.status)
            try await service.reply(status, oldReady)
            let discovery = try await nextRequest(.discover)
            let failure: ZayitSearchDistributionError =
                name == "generic_error" ? .invalidResponse(503) : .unavailable
            try await service.reject(discovery, failure)
            let fallback = try await nextRequest(.status)
            guard fallback.database == databaseA else { throw RefreshFixtureError(description: "Fallback changed database") }
            try await service.reply(fallback, name == "offline_ready_fallback" ? newReady : .notInstalled)
            await task.value
            if name == "offline_ready_fallback" {
                try observation.expect(newReady, controller, "revalidated offline readiness")
            } else if name == "unavailable_error" {
                try observation.expect(.incompatible("אין עדיין חבילה תואמת לגרסת מסד זו"),
                                       controller, "unavailable remains incompatible")
            } else {
                try observation.expect(.failed(failure.localizedDescription),
                                       controller, "genuine discovery failure")
            }
        } else if name == "newer_status_wins" {
            let old = Task { await controller.refresh() }
            let first = try await nextRequest(.status)
            let new = Task { await controller.refresh() }
            let second = try await nextRequest(.status)
            try await service.reply(second, newReady)
            await new.value
            observation.record("new status completed", controller)
            try await service.reply(first, oldReady)
            await old.value
            try observation.expect(newReady, controller, "older status retired")
        } else if name == "newer_discovery_wins" || name == "superseded_error_skips_fallback" {
            let old = Task { await controller.refresh(discover: true) }
            let first = try await nextRequest(.status)
            try await service.reply(first, .notInstalled)
            let discovery = try await nextRequest(.discover)
            let new = Task { await controller.refresh() }
            let second = try await nextRequest(.status)
            try await service.reply(second, newReady)
            await new.value
            observation.record("new status completed", controller)
            if name == "newer_discovery_wins" {
                try await service.reply(discovery, available)
            } else {
                await service.useAutomaticStatus(oldReady)
                try await service.reject(discovery, .unavailable)
            }
            await old.value
            try observation.expect(newReady, controller, "older discovery retired")
            if name == "superseded_error_skips_fallback" {
                guard await service.recordedCalls().count == 3 else {
                    throw RefreshFixtureError(description: "Retired error re-queried old database")
                }
            }
        } else if ["selected_database_changes", "profile_changes",
                   "shared_selection_revision_changes"].contains(name) {
            let task = Task { await controller.refresh() }
            let request = try await nextRequest(.status)
            switch name {
            case "selected_database_changes":
                OtzariaDatabaseAccessController.shared.select(databaseB)
            case "profile_changes":
                OtzariaDataProfileRegistry.activeIdentity = ("fixture-other-profile", 2)
            default:
                OtzariaDatabaseAccessController.shared.republishSharedRevision()
            }
            try await service.reply(request, oldReady)
            await task.value
            try observation.expect(.notInstalled, controller, "retired source cannot publish readiness")
        } else if name == "same_url_new_selection" || name == "selection_round_trip" {
            let task = Task { await controller.refresh(discover: true) }
            let status = try await nextRequest(.status)
            try await service.reply(status, .notInstalled)
            let discovery = try await nextRequest(.discover)
            if name == "selection_round_trip" {
                OtzariaDatabaseAccessController.shared.select(databaseB)
            }
            OtzariaDatabaseAccessController.shared.select(databaseA)
            try await service.reply(discovery, oldReady)
            await task.value
            try observation.expect(.discovering, controller, "same path does not revive old selection")
        } else if name == "cancelled_status" || name == "fresh_request_after_cancel" {
            let task = Task { await controller.refresh() }
            let request = try await nextRequest(.status)
            task.cancel()
            try await service.reply(request, oldReady)
            await task.value
            try observation.expect(.notInstalled, controller, "cancelled status retired")
            if name == "fresh_request_after_cancel" {
                let fresh = Task { await controller.refresh() }
                let next = try await nextRequest(.status)
                try await service.reply(next, newReady)
                await fresh.value
                try observation.expect(newReady, controller, "new independent request remains usable")
            }
        } else if name == "cancelled_discovery_error" {
            let task = Task { await controller.refresh(discover: true) }
            let status = try await nextRequest(.status)
            try await service.reply(status, .notInstalled)
            let discovery = try await nextRequest(.discover)
            task.cancel()
            await service.useAutomaticStatus(oldReady)
            try await service.reject(discovery, .cancelled)
            await task.value
            try observation.expect(.discovering, controller, "cancelled discovery cannot revive readiness")
            guard await service.recordedCalls().count == 2 else {
                throw RefreshFixtureError(description: "Cancelled discovery re-queried old database")
            }
        } else if name == "completed_removal_retires_refresh" {
            let task = Task { await controller.refresh(discover: true) }
            let status = try await nextRequest(.status)
            try await service.reply(status, .notInstalled)
            let discovery = try await nextRequest(.discover)
            let revisions = AsyncStream<UInt64>.makeStream()
            let subscription = controller.$revision.sink { value in
                if value > 0 { revisions.continuation.yield(value) }
            }
            defer { subscription.cancel(); revisions.continuation.finish() }
            controller.remove()
            _ = try await nextRequest(.remove)
            let revision = try await nextValue(revisions.stream, label: "original mutation publication")
            guard revision == 1 else { throw RefreshFixtureError(description: "Wrong mutation revision") }
            try observation.expect(.notInstalled, controller, "original remove completed")
            try await service.reply(discovery, oldReady)
            await task.value
            try observation.expect(.notInstalled, controller, "refresh predating removal is retired")
        } else if name == "missing_database_retires_refresh" {
            let task = Task { await controller.refresh() }
            let status = try await nextRequest(.status)
            OtzariaDatabaseAccessController.shared.select(nil)
            await controller.refresh()
            try await service.reply(status, oldReady)
            await task.value
            try observation.expect(.incompatible("Seforim DB is not installed"),
                                   controller, "missing source remains authoritative")
        } else {
            throw RefreshFixtureError(description: "Unknown case \(name)")
        }
    }
}
