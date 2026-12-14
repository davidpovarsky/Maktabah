import Foundation
import Combine

@main @MainActor enum OtzariaManagedInstallOwnerControls {
    enum Scenario: Equatable {
        case alreadyReady, noSource, success, failure, preCancelled, cancelled
        case busySuccess, busyFailure, busyCancellation, secondViewBusy, retryAfterFailure
        case sourceChangedSuccess, sourceChangedFailure, sourceCleared, sourceABA, sourceRepublished
        case currentProgress
    }
    @MainActor final class StatusWaiter {
        var continuation: CheckedContinuation<Void, Never>?
        var subscription: AnyCancellable?
        func finish() {
            let pending = continuation
            continuation = nil
            subscription?.cancel()
            subscription = nil
            pending?.resume()
        }
    }
    static var rows: [[String: Any]] = []
    static let service = OtzariaSearchArtifactService.shared
    static let repository = OtzariaTantivySearchRepository.shared
    static let error = OtzariaSearchArtifactError.downloadFailed("owned-fixture-download-error")

    static func json<T: Encodable>(_ value: T) -> Any {
        try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }
    static func emitAndWait(_ model: OtzariaTextSearchViewModel,
                            _ progress: OtzariaSearchArtifactProgress,
                            expected: OtzariaSearchIndexStatus) async {
        precondition(model.status != expected)
        let waiter = StatusWaiter()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            waiter.continuation = continuation
            waiter.subscription = model.$status.sink { value in
                if value == expected { waiter.finish() }
            }
            Task { await service.fixtureEmit(progress) }
        }
        precondition(model.status == expected)
    }

    static func run(_ name: String, _ scenario: Scenario, root: URL) async {
        typealias Plan = OtzariaSearchArtifactService.Plan
        let directory = root.appendingPathComponent(name, isDirectory: true)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let sourceA = directory.appendingPathComponent("source-A.fingerprint")
        let sourceB = directory.appendingPathComponent("source-B.fingerprint")
        try! Data("OWNED-FINGERPRINT-INPUT-A-NOT-SQLITE".utf8).write(to: sourceA)
        try! Data("OWNED-FINGERPRINT-INPUT-B-NOT-SQLITE".utf8).write(to: sourceB)
        let fingerprintA = try! OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: sourceA.path)
        let access = OtzariaDatabaseAccessController.shared
        access.fixtureSelect(sourceA)
        let originalSelection = access.selectionObservation()
        repository.fixtureReset()
        let model = OtzariaTextSearchViewModel()
        model.status = .notBuilt
        model.indexStatusDetail = "prior-detail"
        let held: Bool
        switch scenario {
        case .cancelled, .busySuccess, .busyFailure, .busyCancellation, .secondViewBusy,
             .sourceChangedSuccess, .sourceChangedFailure, .sourceCleared, .sourceABA,
             .sourceRepublished, .currentProgress: held = true
        default: held = false
        }
        var plans: [Plan] = [Plan(hold: held)]
        var expectedCalls = 1
        var expectedResult = true
        var expectedInvalidations = [sourceA.path]
        switch scenario {
        case .alreadyReady:
            model.status = .ready(documentCount: 19); plans = []
            expectedCalls = 0; expectedInvalidations = []
        case .noSource:
            access.fixtureSelect(nil); plans = []
            expectedCalls = 0; expectedResult = false; expectedInvalidations = []
        case .failure:
            plans = [Plan(outcome: .failure(error))]
            expectedResult = false; expectedInvalidations = []
        case .preCancelled:
            plans = []; expectedCalls = 0; expectedResult = false; expectedInvalidations = []
        case .cancelled, .busyCancellation:
            expectedResult = false; expectedInvalidations = []
        case .busyFailure:
            plans = [Plan(hold: true, outcome: .failure(error))]
            expectedResult = false; expectedInvalidations = []
        case .retryAfterFailure:
            plans = [Plan(outcome: .failure(error)), Plan()]
            expectedCalls = 2
        case .sourceChangedFailure:
            plans = [Plan(hold: true, outcome: .failure(error))]
            expectedResult = false; expectedInvalidations = []
        case .sourceChangedSuccess, .sourceCleared, .sourceABA, .sourceRepublished:
            expectedResult = false
        default: break
        }
        await service.fixturePrepare(plans)
        var failures: [String] = []
        var assertions = 0
        var duringOwner: OtzariaTextSearchViewModel.Snapshot?
        var afterSecond: OtzariaTextSearchViewModel.Snapshot?
        var secondResult: Bool?
        var ownerFactsDuringSecond: OtzariaSearchArtifactService.Facts?
        func check(_ value: Bool, _ message: String) {
            assertions += 1; if !value { failures.append(message) }
        }

        let result: Bool
        switch scenario {
        case .alreadyReady, .noSource, .success, .failure:
            result = await model.installManagedArtifactAndWait()
        case .preCancelled:
            let task = Task { await model.installManagedArtifactAndWait() }
            task.cancel() // Same MainActor turn: the new task has not entered its body.
            result = await task.value
        case .retryAfterFailure:
            let failed = await model.installManagedArtifactAndWait()
            check(!failed && !model.isInstallingArtifact && !model.isIndexing,
                  "Failed owner did not release its local phase")
            result = await model.installManagedArtifactAndWait()
        default:
            let task = Task { await model.installManagedArtifactAndWait() }
            await service.fixtureEntered()
            duringOwner = model.fixtureSnapshot()
            check(model.isInstallingArtifact && model.isIndexing, "Original owner flags were not acquired")
            let facts = await service.fixtureFacts()
            check(facts.ownerActive && facts.held && facts.calls == 1, "Original service did not retain one held owner")

            switch scenario {
            case .busySuccess, .busyFailure, .busyCancellation:
                secondResult = await model.installManagedArtifactAndWait()
                afterSecond = model.fixtureSnapshot()
                ownerFactsDuringSecond = await service.fixtureFacts()
                check(secondResult == false, "Concurrent caller claimed installation success")
                check(afterSecond == duringOwner, "Rejected concurrent caller replaced the live owner's flags/status/error/generation")
                check(model.isInstallingArtifact && model.isIndexing, "Rejected caller released another installation's flags")
                check(ownerFactsDuringSecond?.ownerActive == true && ownerFactsDuringSecond?.calls == 1,
                      "Single-owner service authority was changed by the rejected caller")
                if scenario == .busyCancellation { task.cancel() }
            case .secondViewBusy:
                let secondModel = OtzariaTextSearchViewModel()
                secondModel.status = .notBuilt
                secondResult = await secondModel.installManagedArtifactAndWait()
                check(secondResult == false, "A second view bypassed the original service owner")
                check(!secondModel.isInstallingArtifact && !secondModel.isIndexing,
                      "Rejected second view retained busy flags")
                check(secondModel.errorMessage == OtzariaSearchArtifactError.operationInProgress.localizedDescription,
                      "Original operationInProgress error was lost across separate views")
                check(model.fixtureSnapshot() == duringOwner, "Separate view rejection modified the first view")
                ownerFactsDuringSecond = await service.fixtureFacts()
                check(ownerFactsDuringSecond?.ownerActive == true && ownerFactsDuringSecond?.calls == 1,
                      "Original shared service owner was released by another view")
            case .cancelled:
                task.cancel()
            case .sourceChangedSuccess, .sourceChangedFailure:
                access.fixtureSelect(sourceB, source: .externalBookmark)
            case .sourceCleared:
                access.fixtureSelect(nil)
            case .sourceABA:
                access.fixtureSelect(sourceB, source: .externalBookmark)
                access.fixtureSelect(sourceA)
            case .sourceRepublished:
                access.fixtureSelect(sourceA)
            case .currentProgress:
                await emitAndWait(model, .init(stage: .downloading, completedBytes: 10, totalBytes: 100),
                                  expected: .downloadingPackage(completedBytes: 10, totalBytes: 100))
                check(model.isInstallingArtifact && model.isIndexing, "Download progress released the owner")
                await emitAndWait(model, .init(stage: .verifying, completedBytes: 30, totalBytes: 100),
                                  expected: .downloadingPackage(completedBytes: 30, totalBytes: 100))
                await emitAndWait(model, .init(stage: .extracting, completedBytes: 60, totalBytes: 100),
                                  expected: .installingPackage(completedBytes: 60, totalBytes: 100))
                await emitAndWait(model, .init(stage: .installing, completedBytes: 90, totalBytes: 100),
                                  expected: .installingPackage(completedBytes: 90, totalBytes: 100))
                check(model.isInstallingArtifact && model.isIndexing, "Installation progress released the owner")
            default: preconditionFailure("Unexpected held scenario")
            }
            await service.fixtureRelease()
            result = await task.value
        }

        let final = model.fixtureSnapshot()
        let facts = await service.fixtureFacts()
        let selection = access.selectionObservation()
        let invalidations = repository.fixturePaths()
        check(result == expectedResult, "Boolean result was accepted for a retired or failed installation")
        check(!final.isInstalling && !final.isIndexing, "Terminal original owner did not release local flags")
        check(!facts.ownerActive && !facts.held, "Original service owner/continuation was left active")
        check(facts.calls == expectedCalls, "Unexpected physical-operation boundary dispatch count")
        check(invalidations == expectedInvalidations, "Committed-source invalidation was discarded or invented")
        check(try! OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: sourceA.path) == fingerprintA,
              "A fingerprint-only fixture file was mutated")
        switch scenario {
        case .sourceChangedSuccess, .sourceChangedFailure, .sourceCleared, .sourceABA, .sourceRepublished:
            check(selection != originalSelection, "The intended original selection revision did not change")
            check(final.status == .unavailable && !model.isReady,
                  "Retired installation published readiness/progress/error for another selected source")
            check(final.error == nil && final.detail == nil, "Old installation details leaked into the new source")
        case .noSource:
            check(final.status == .unavailable, "Missing source did not remain unavailable")
        case .failure, .busyFailure, .preCancelled, .cancelled, .busyCancellation:
            if case .failed = final.status { check(true, "Original failure status") }
            else { check(false, "Original failure/cancellation status was changed") }
            check(final.error != nil, "Original failure/cancellation detail was lost")
        case .alreadyReady:
            check(final.status == .ready(documentCount: 19), "Existing ready snapshot changed")
        default:
            check(final.status == .ready(documentCount: 42), "Current successful install did not become ready")
            check(final.error == nil && final.detail == "owned-build-info-boundary",
                  "Current success presentation changed")
        }
        if scenario == .cancelled || scenario == .busyCancellation {
            check(facts.cancellationObserved, "Original cancellation handler did not cancel its owned Task")
        }

        var row: [String: Any] = [
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
            "assertions": assertions, "failures": failures, "result": result,
            "expectedResult": expectedResult, "final": final.json,
            "service": json(facts), "invalidations": invalidations,
            "sourceSelectionChanged": selection != originalSelection,
            "providerInstallerEngineOrAppAcceptance": false
        ]
        if let value = duringOwner { row["duringOwner"] = value.json }
        if let value = afterSecond { row["afterSecond"] = value.json }
        if let value = secondResult { row["secondResult"] = value }
        if let value = ownerFactsDuringSecond { row["ownerFactsDuringSecond"] = json(value) }
        rows.append(row)
        FileHandle.standardError.write(Data(("Completed " + name + "\n").utf8))
    }

    static func main() async {
        precondition(CommandLine.arguments.count == 2)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        precondition(FileManager.default.fileExists(atPath: root.path))
        let matrix: [(String, Scenario)] = [
            ("already_ready_no_service", .alreadyReady),
            ("missing_database_no_service", .noSource),
            ("current_success", .success),
            ("current_failure", .failure),
            ("cancelled_before_service_entry", .preCancelled),
            ("cancelled_while_original_service_owner_is_held", .cancelled),
            ("second_call_preserves_pending_success_owner", .busySuccess),
            ("second_call_preserves_pending_failure_owner", .busyFailure),
            ("second_call_preserves_pending_cancel_owner", .busyCancellation),
            ("separate_view_preserves_original_shared_service_rejection", .secondViewBusy),
            ("retry_after_failure_acquires_new_owner", .retryAfterFailure),
            ("source_changed_after_await_success_not_current_readiness", .sourceChangedSuccess),
            ("source_changed_after_await_error_not_current_failure", .sourceChangedFailure),
            ("source_cleared_after_await", .sourceCleared),
            ("source_aba_revision_retires_old_completion", .sourceABA),
            ("same_path_republication_retires_old_completion", .sourceRepublished),
            ("original_current_progress_stages_and_success", .currentProgress),
        ]
        for (name, scenario) in matrix { await run(name, scenario, root: root) }
        precondition(rows.count == 17)
        let failed = rows.filter { $0["status"] as? String == "FAIL" }.count
        let result: [String: Any] = [
            "PASS": rows.count - failed, "FAIL": failed, "SKIP": 0, "NOT_RUN": 0,
            "assertions": rows.compactMap { $0["assertions"] as? Int }.reduce(0, +),
            "cases": rows, "providerInstallerEngineOrAppAcceptance": false,
            "scope": "Original managed-install entrypoint and original service single-owner/cancellation wrapper; physical operation, persistence and native engine are declared boundaries"
        ]
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) + Data([10]))
    }
}
