import Foundation
import Combine

@main @MainActor enum OtzariaIndexOperationControls {
    enum Scenario: String, CaseIterable {
        case rebuildSuccess, rebuildFailure, rebuildCancel
        case rebuildSourceChangedSuccess, rebuildSourceChangedFailure, rebuildSourceABA, rebuildSourceInvalidated
        case buttonSuccess, buttonFailure, buttonCancel
        case buttonSourceChangedSuccess, buttonSourceChangedFailure, buttonSourceABA, buttonSourceInvalidated
        case replaceBuildWithInstall, replaceInstallWithBuild, replaceAwaitedInstallWithBuild
        case buildTerminalPreservesSearch, cancelIndexPreservesSearch, installTerminalPreservesSearch

        var managed: Bool {
            switch self {
            case .buttonSuccess, .buttonFailure, .buttonCancel, .buttonSourceChangedSuccess,
                 .buttonSourceChangedFailure, .buttonSourceABA, .buttonSourceInvalidated,
                 .replaceInstallWithBuild, .replaceAwaitedInstallWithBuild, .installTerminalPreservesSearch:
                return true
            default: return false
            }
        }
        var failure: Bool {
            [.rebuildFailure, .rebuildSourceChangedFailure, .buttonFailure,
             .buttonSourceChangedFailure].contains(self)
        }
        var changed: Bool {
            [.rebuildSourceChangedSuccess, .rebuildSourceChangedFailure,
             .buttonSourceChangedSuccess, .buttonSourceChangedFailure].contains(self)
        }
        var aba: Bool { [.rebuildSourceABA, .buttonSourceABA].contains(self) }
        var invalidated: Bool { [.rebuildSourceInvalidated, .buttonSourceInvalidated].contains(self) }
        var cancelled: Bool { [.rebuildCancel, .buttonCancel].contains(self) }
        var replacement: Bool {
            [.replaceBuildWithInstall, .replaceInstallWithBuild,
             .replaceAwaitedInstallWithBuild].contains(self)
        }
        var searchHandoff: Bool {
            [.buildTerminalPreservesSearch, .cancelIndexPreservesSearch,
             .installTerminalPreservesSearch].contains(self)
        }
    }

    @MainActor final class StatusWaiter {
        var continuation: CheckedContinuation<Void, Never>?
        var subscription: AnyCancellable?
        func finish() {
            let value = continuation
            continuation = nil
            subscription?.cancel()
            subscription = nil
            value?.resume()
        }
    }

    static let installer = OtzariaSearchArtifactService.shared
    static let indexer = OtzariaSearchIndexingService.shared
    static let repository = OtzariaTantivySearchRepository.shared
    static var rows: [[String: Any]] = []

    static func emitAndWait(_ model: OtzariaTextSearchViewModel,
                            expected: OtzariaSearchIndexStatus,
                            emit: @escaping @MainActor () async -> Void) async {
        precondition(model.status != expected)
        let waiter = StatusWaiter()
        await withCheckedContinuation { (value: CheckedContinuation<Void, Never>) in
            waiter.continuation = value
            waiter.subscription = model.$status.sink { status in
                if status == expected { waiter.finish() }
            }
            Task { await emit() }
        }
        precondition(model.status == expected)
    }

    static func entered(managed: Bool) async {
        if managed { await installer.fixtureEntered() }
        else { await indexer.fixtureEntered() }
    }
    static func release(managed: Bool) async {
        if managed { await installer.fixtureRelease() }
        else { await indexer.fixtureRelease() }
    }

    static func run(_ scenario: Scenario, root: URL) async {
        let directory = root.appendingPathComponent(scenario.rawValue, isDirectory: true)
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let sourceA = directory.appendingPathComponent("source-A.fingerprint")
        let sourceB = directory.appendingPathComponent("source-B.fingerprint")
        try! Data("INDEX-OWNER-BOUNDARY-A-NOT-SQLITE".utf8).write(to: sourceA)
        try! Data("INDEX-OWNER-BOUNDARY-B-NOT-SQLITE".utf8).write(to: sourceB)
        let fingerprint = try! OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: sourceA.path)
        let access = OtzariaDatabaseAccessController.shared
        access.fixtureSelect(sourceA, source: scenario.managed ? .managedInternal : .externalBookmark)
        let originalSelection = access.selectionObservation()
        repository.fixtureReset()
        let needsInstall = scenario.managed || scenario.replacement
        let needsIndex = !scenario.managed || scenario.replacement
        await installer.fixturePrepare(needsInstall ? [
            .init(hold: true, outcome: scenario.failure
                ? .failure(.downloadFailed("owned-install-boundary-error")) : .success(42))
        ] : [])
        await indexer.fixturePrepare(needsIndex ? [.init(failure: scenario.failure)] : [])
        let model = OtzariaTextSearchViewModel()
        model.status = .notBuilt
        model.indexStatusDetail = "old-detail"
        var failures: [String] = []
        var assertions = 0
        func check(_ value: Bool, _ message: String) {
            assertions += 1
            if !value { failures.append(message) }
        }

        var awaitedOwner: Task<Bool, Never>?
        let oldCompletion: Task<Void, Never>
        if scenario == .replaceAwaitedInstallWithBuild {
            let owner = Task { await model.installManagedArtifactAndWait() }
            awaitedOwner = owner
            oldCompletion = Task { _ = await owner.value }
        } else {
            model.rebuildIndex()
            guard let value = model.fixtureIndexCompletion() else {
                preconditionFailure("Original index entry did not retain its task")
            }
            oldCompletion = value
        }
        await entered(managed: scenario.managed)
        check(model.isIndexing, "Entered index owner did not retain its busy flag")
        check(model.isInstallingArtifact == scenario.managed, "Entered owner kind differs")

        if scenario.replacement {
            let newManaged = !scenario.managed
            access.fixtureSelect(sourceB, source: newManaged ? .managedInternal : .externalBookmark)
            model.rebuildIndex()
            guard let newCompletion = model.fixtureIndexCompletion() else {
                preconditionFailure("Replacement original task was not captured")
            }
            await entered(managed: newManaged)
            let pending = model.fixtureSnapshot()
            check(pending.isIndexing && pending.isInstalling == newManaged,
                  "Replacement flags retained the superseded operation kind")
            await release(managed: scenario.managed)
            await oldCompletion.value
            let afterOld = model.fixtureSnapshot()
            check(afterOld.isIndexing && afterOld.isInstalling == newManaged,
                  "Superseded terminal cleared the current owner's flags")
            check(afterOld.status == pending.status && afterOld.error == pending.error
                    && afterOld.detail == pending.detail && afterOld.generation == pending.generation,
                  "Superseded terminal replaced the current owner's presentation")
            check(model.fixtureIndexCompletion() != nil,
                  "Superseded terminal cleared the current owner's task slot")
            if let owner = awaitedOwner {
                check(await owner.value == false, "Retired awaited owner claimed current readiness")
            }
            model.cancelIndexing()
            await release(managed: newManaged)
            await newCompletion.value
            let cancelled: Bool
            if newManaged { cancelled = await installer.fixtureFacts().cancellationObserved }
            else { cancelled = await indexer.fixtureFacts().cancellationObserved }
            check(cancelled, "Cancel button lost the replacement owner's exact task")
        } else if scenario.searchHandoff {
            let latch = FixtureSearchLatch()
            let search = Task { await latch.wait() }
            await latch.entered()
            model.fixtureSearchHandoff(search)
            let pending = model.fixtureSnapshot()
            if scenario == .cancelIndexPreservesSearch { model.cancelIndexing() }
            await release(managed: scenario.managed)
            await oldCompletion.value
            check(model.fixtureHasSearchTask(), "Index terminal cleared a later search task")
            check(!search.isCancelled, "Index cancellation cancelled a later search task")
            check(model.status == pending.status && model.errorMessage == pending.error,
                  "Index terminal published after the search generation advanced")
            if scenario == .cancelIndexPreservesSearch {
                check(await indexer.fixtureFacts().cancellationObserved,
                      "Index cancellation did not reach its actual owned task")
            }
            await latch.release()
            await search.value
        } else {
            if scenario == .rebuildSuccess {
                await emitAndWait(model,
                    expected: .building(processedBooks: 1, totalBooks: 3, processedLines: 12)) {
                    await indexer.fixtureEmit(.init(processedBooks: 1, totalBooks: 3, processedLines: 12))
                }
                await emitAndWait(model, expected: .finalizing) {
                    await indexer.fixtureEmit(.init(processedBooks: 3, totalBooks: 3, processedLines: 40))
                }
                check(model.isIndexing, "Current progress released its owner")
            } else if scenario == .buttonSuccess {
                await emitAndWait(model,
                    expected: .downloadingPackage(completedBytes: 10, totalBytes: 20)) {
                    await installer.fixtureEmit(.init(stage: .downloading, completedBytes: 10, totalBytes: 20))
                }
                await emitAndWait(model,
                    expected: .installingPackage(completedBytes: 20, totalBytes: 20)) {
                    await installer.fixtureEmit(.init(stage: .installing, completedBytes: 20, totalBytes: 20))
                }
                check(model.isInstallingArtifact, "Current install progress released its owner")
            }
            if scenario.changed || scenario.aba {
                access.fixtureSelect(sourceB, source: scenario.managed ? .externalBookmark : .managedInternal)
                if scenario.aba {
                    access.fixtureSelect(sourceA, source: scenario.managed ? .managedInternal : .externalBookmark)
                }
            } else if scenario.invalidated {
                model.invalidateSourceReadiness()
            } else if scenario.cancelled {
                model.cancelIndexing()
            }
            await release(managed: scenario.managed)
            await oldCompletion.value
            if scenario.changed || scenario.aba {
                check(access.selectionObservation() != originalSelection, "Source revision did not change")
                check(model.status == .unavailable && !model.isReady,
                      "Old source completion published readiness or failure")
                check(model.errorMessage == nil && model.indexStatusDetail == nil,
                      "Old source presentation leaked into the current selection")
            } else if scenario.invalidated {
                check(model.status == .unavailable && !model.isReady,
                      "Invalidated status generation was overwritten by old completion")
            } else if scenario.failure {
                if case .failed = model.status { check(true, "Original failure") }
                else { check(false, "Current failure lost its failure status") }
                check(model.errorMessage != nil, "Current failure lost its error")
            } else if scenario.cancelled {
                if scenario.managed {
                    if case .failed = model.status { check(true, "Original install cancellation") }
                    else { check(false, "Current install cancellation lost its error status") }
                    check(await installer.fixtureFacts().cancellationObserved,
                          "Cancel did not reach the original installer owner")
                } else {
                    check(model.status == .paused(processedBooks: 2, totalBooks: 5),
                          "Current build cancellation lost checkpoint presentation")
                    check(await indexer.fixtureFacts().cancellationObserved,
                          "Cancel did not reach the original build owner")
                }
            } else {
                check(model.status == .ready(documentCount: scenario.managed ? 42 : 73),
                      "Current completed owner did not become ready")
                check(model.errorMessage == nil && model.indexStatusDetail == "owned-build-info-boundary",
                      "Current completed owner lost build detail")
            }
        }

        let final = model.fixtureSnapshot()
        let installFacts = await installer.fixtureFacts()
        let indexFacts = await indexer.fixtureFacts()
        check(!final.isIndexing && !final.isInstalling, "Terminal owner left busy flags stuck")
        check(!installFacts.ownerActive && !installFacts.held, "Original installer boundary remained owned")
        check(!indexFacts.active && !indexFacts.held, "Index boundary remained owned")
        check(try! OtzariaSearchIndexManager.shared.currentFingerprint(databasePath: sourceA.path) == fingerprint,
              "Original fingerprint input was changed")
        rows.append([
            "case": scenario.rawValue, "status": failures.isEmpty ? "PASS" : "FAIL",
            "assertions": assertions, "failures": failures, "final": final.json,
            "installerCalls": installFacts.calls, "indexCalls": indexFacts.calls,
            "installerCancellationObserved": installFacts.cancellationObserved,
            "indexCancellationObserved": indexFacts.cancellationObserved,
            "providerIndexerOrAppAcceptance": false
        ])
        FileHandle.standardError.write(Data(("Completed " + scenario.rawValue + "\n").utf8))
    }

    static func main() async {
        precondition(CommandLine.arguments.count == 2)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        precondition(FileManager.default.fileExists(atPath: root.path))
        for scenario in Scenario.allCases { await run(scenario, root: root) }
        precondition(rows.count == 20)
        let failures = rows.filter { $0["status"] as? String == "FAIL" }.count
        let result: [String: Any] = [
            "PASS": rows.count - failures, "FAIL": failures, "SKIP": 0, "NOT_RUN": 0,
            "assertions": rows.compactMap { $0["assertions"] as? Int }.reduce(0, +),
            "cases": rows, "providerIndexerOrAppAcceptance": false,
            "scope": "Verbatim VM index ownership and original artifact service owner; deterministic held-operation/task terminal barriers; declared physical indexer, transport, fingerprint and native presentation boundaries"
        ]
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) + Data([10]))
    }
}
