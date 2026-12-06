import Combine
import Foundation

@MainActor
private final class InstallObservation {
    var records: [[String: String]] = []
    var assertions = 0
    var progressTasksDrained = 0
    func record(_ name: String, _ controller: ZayitSearchDataController) {
        records.append(["at": name, "state": String(describing: controller.state),
                        "revision": String(controller.revision)])
    }
    func require(_ condition: Bool, _ message: String) throws {
        assertions += 1
        guard condition else { throw RefreshFixtureError(description: message) }
    }
    func expect(_ expected: ZayitSearchPackageState, _ actual: ZayitSearchPackageState,
                _ label: String) throws {
        try require(actual == expected, "\(label): expected \(expected), actual \(actual)")
    }
}

@main
struct ZayitInstallPublicationControls {
    @MainActor
    static func main() async {
        let name = CommandLine.arguments[1]
        let observation = InstallObservation()
        do {
            try await run(name, observation)
            let pending = await ZayitSearchArtifactService.shared.pendingCount()
            try observation.require(pending == 0, "\(pending) unconsumed continuations")
            let calls = await ZayitSearchArtifactService.shared.recordedCalls()
            emit(["case": name, "status": "PASS", "observations": observation.records,
                  "assertions": observation.assertions,
                  "progressTasksDrained": observation.progressTasksDrained,
                  "calls": calls.map { ["id": String($0.id), "kind": $0.kind.rawValue,
                                        "database": $0.database?.path ?? "nil"] },
                  "pendingContinuations": pending])
            exit(0)
        } catch {
            let calls = await ZayitSearchArtifactService.shared.recordedCalls()
            emit(["case": name, "status": "FAIL", "error": String(describing: error),
                  "observations": observation.records, "assertions": observation.assertions,
                  "progressTasksDrained": observation.progressTasksDrained,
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
    private static func acceptStatus(_ controller: ZayitSearchDataController,
                                     _ state: ZayitSearchPackageState,
                                     _ observation: InstallObservation) async throws {
        let expectedDatabase = ZayitSearchExistingDatabaseProvider.currentURL
        let refresh = Task { await controller.refresh() }
        let request = try await nextRequest(.status)
        try await ZayitSearchArtifactService.shared.reply(request, state)
        await refresh.value
        try observation.require(request.database == expectedDatabase,
                                "Current refresh used a retired database")
        try observation.expect(state, controller.state, "Current source accepted status")
        observation.record("current source status accepted", controller)
    }

    @MainActor
    private static func finishSuccess(_ installation: Task<Void, Never>,
                                      _ request: ZayitSearchArtifactService.Request,
                                      _ controller: ZayitSearchDataController,
                                      _ state: ZayitSearchPackageState,
                                      _ observation: InstallObservation) async throws {
        let expectedDatabase = ZayitSearchExistingDatabaseProvider.currentURL
        try await ZayitSearchArtifactService.shared.completeInstall(request)
        let validation = try await nextRequest(.status)
        try await ZayitSearchArtifactService.shared.reply(validation, state)
        await installation.value
        observation.record("original successful mutation and refresh completed", controller)
        try observation.require(validation.database == expectedDatabase,
                                "Successful mutation did not refresh current database")
        try observation.require(controller.revision == 1,
                                "Successful original mutation must advance revision once")
        try observation.expect(state, controller.state, "Original post-install refresh")
    }

    @MainActor
    private static func run(_ name: String, _ observation: InstallObservation) async throws {
        let service = ZayitSearchArtifactService.shared
        let controller = ZayitSearchDataController()
        let databaseA = URL(fileURLWithPath: "/fixture/database-A.db")
        let databaseB = URL(fileURLWithPath: "/fixture/database-B.db")
        let currentReady = ZayitSearchPackageState.ready(fixtureManifest("CURRENT"))
        let progress = name == "current_installing"
            ? ZayitSearchPackageState.installing(completed: 4, total: 9)
            : ZayitSearchPackageState.downloading(completed: 3, total: 9)

        if name == "missing_database_preflight" || name == "missing_lexical_preflight" {
            if name == "missing_database_preflight" {
                OtzariaDatabaseAccessController.shared.select(nil)
            } else {
                OtzariaMagicDictionaryManager.shared.validatedDatabaseURL = nil
            }
            await controller.install()
            observation.record("original missing-input preflight", controller)
            try observation.expect(.incompatible("Seforim DB or shared lexical.db is unavailable"),
                                   controller.state, "Preflight error unchanged")
            try observation.require(controller.revision == 0, "Preflight is not a mutation")
            try observation.require(await service.recordedCalls().isEmpty,
                                    "Preflight called installation service")
            return
        }

        let installation = Task { await controller.install() }
        let request = try await nextRequest(.install)
        try observation.require(request.database == databaseA,
                                "Original installation did not retain initial database")

        if name == "current_downloading" || name == "current_installing" {
            try await emitAndDrainProgress(request, progress)
            observation.progressTasksDrained += 1
            let observed = controller.state
            observation.record("native current progress task completed", controller)
            try await finishSuccess(installation, request, controller, currentReady, observation)
            try observation.expect(progress, observed, "Current progress remains visible")
        } else if ["current_unavailable_error", "current_response_error",
                   "current_generic_error", "current_cancelled_error",
                   "current_operation_in_progress_error"].contains(name) {
            let error: any Error
            let expected: ZayitSearchPackageState
            switch name {
            case "current_unavailable_error":
                error = ZayitSearchDistributionError.unavailable
                expected = .incompatible("אין עדיין חבילה תואמת לגרסת מסד זו")
            case "current_response_error":
                error = ZayitSearchDistributionError.invalidResponse(503)
                expected = .failed(error.localizedDescription)
            case "current_cancelled_error":
                error = ZayitSearchDistributionError.cancelled
                expected = .failed(error.localizedDescription)
            case "current_operation_in_progress_error":
                error = ZayitSearchDistributionError.operationInProgress
                expected = .failed(error.localizedDescription)
            default:
                error = InstallFixtureFailure()
                expected = .failed(error.localizedDescription)
            }
            try await service.failInstall(request, error)
            await installation.value
            observation.record("current source installation error completed", controller)
            try observation.expect(expected, controller.state, "Original current error mapping")
            try observation.require(controller.revision == 0, "Failed installation is not a mutation")
            try observation.require(await service.recordedCalls().count == 1,
                                    "Failed installation performed an additional service operation")
        } else if ["selected_database_progress", "same_url_selection_progress",
                   "selection_round_trip_progress", "shared_selection_revision_progress",
                   "profile_id_progress", "profile_version_progress"].contains(name) {
            switch name {
            case "selected_database_progress":
                OtzariaDatabaseAccessController.shared.select(databaseB)
            case "same_url_selection_progress":
                OtzariaDatabaseAccessController.shared.select(databaseA)
            case "selection_round_trip_progress":
                OtzariaDatabaseAccessController.shared.select(databaseB)
                OtzariaDatabaseAccessController.shared.select(databaseA)
            case "shared_selection_revision_progress":
                OtzariaDatabaseAccessController.shared.republishSharedRevision()
            case "profile_id_progress":
                OtzariaDataProfileRegistry.activeIdentity = ("fixture-profile", 1)
            default:
                OtzariaDataProfileRegistry.activeIdentity = ("production", 2)
            }
            try await acceptStatus(controller, currentReady, observation)
            try await emitAndDrainProgress(request, progress)
            observation.progressTasksDrained += 1
            let afterProgress = controller.state
            observation.record("retired source progress task completed", controller)
            // Complete the genuine controller's success path before asserting:
            // old-source UI authority must not suppress a real mutation revision.
            try await finishSuccess(installation, request, controller, currentReady, observation)
            try observation.expect(currentReady, afterProgress,
                                   "Retired progress overwrote accepted current-source state")
            try observation.require(await service.recordedCalls().count == 3,
                                    "Unexpected service calls around successful stale-source installation")
        } else if ["selected_database_typed_error", "profile_generic_error",
                   "missing_database_error"].contains(name) {
            let expected: ZayitSearchPackageState
            if name == "profile_generic_error" {
                OtzariaDataProfileRegistry.activeIdentity = ("fixture-profile", 2)
                expected = currentReady
                try await acceptStatus(controller, expected, observation)
            } else if name == "missing_database_error" {
                OtzariaDatabaseAccessController.shared.select(nil)
                expected = .incompatible("Seforim DB is not installed")
                await controller.refresh()
                try observation.expect(expected, controller.state, "Current source removal state")
                observation.record("selected database removed", controller)
            } else {
                OtzariaDatabaseAccessController.shared.select(databaseB)
                expected = currentReady
                try await acceptStatus(controller, expected, observation)
            }
            if name == "profile_generic_error" {
                try await service.failInstall(request, InstallFixtureFailure())
            } else {
                try await service.failInstall(request, ZayitSearchDistributionError.unavailable)
            }
            await installation.value
            observation.record("retired source installation error completed", controller)
            try observation.expect(expected, controller.state,
                                   "Retired installation error overwrote current-source state")
            try observation.require(controller.revision == 0, "Retired failure is not a mutation")
        } else if name == "successful_old_source_revalidates_current" {
            OtzariaDatabaseAccessController.shared.select(databaseB)
            try await acceptStatus(controller, currentReady, observation)
            try await finishSuccess(installation, request, controller, currentReady, observation)
            let calls = await service.recordedCalls()
            try observation.require(calls.map(\.database) == [databaseA, databaseB, databaseB],
                                    "Original installation source or current revalidation changed")
        } else {
            throw RefreshFixtureError(description: "Unknown case \(name)")
        }
    }
}
