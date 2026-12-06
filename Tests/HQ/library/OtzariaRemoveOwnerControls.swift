import Foundation
import Combine
import Dispatch

@main @MainActor enum OtzariaRemoveOwnerControls {
    enum Scenario: Equatable {
        case idle, noSource, lockFailure
        case sameSuccess, sameFailure, sameCancel
        case crossSuccess, crossFailure, crossCancel
    }
    static let service = OtzariaSearchArtifactService.shared
    static let repository = OtzariaTantivySearchRepository.shared
    static let manager = OtzariaSearchIndexManager.shared
    static var rows: [[String: Any]] = []
    static var additionalRows: [[String: Any]] = []

    // Invocation seam only: Swift's sync-to-async function conversion lets the
    // unchanged baseline method and the candidate async method use this same
    // boundary. All nine cases and all 132 original assertions stay unchanged.
    static func remove(_ model: OtzariaTextSearchViewModel) async {
#if REMOVAL_OWNER_CANDIDATE
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        await model.removeManagedIndex(selection: selection)
#else
        let action: @MainActor () async -> Void = model.removeManagedIndex
        await action()
#endif
    }

    static func json<T: Encodable>(_ value: T) -> Any {
        try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }

    static func files(_ seeded: [(URL, Data)]) -> [[String: Any]] {
        seeded.map { url, expected in
            let actual = try? Data(contentsOf: url)
            return ["path": url.path,
                    "exists": FileManager.default.fileExists(atPath: url.path),
                    "unchanged": actual == expected,
                    "actualBase64": actual.map { $0.base64EncodedString() as Any } ?? NSNull(),
                    "expectedBase64": expected.base64EncodedString()]
        }
    }

    static func run(_ name: String, _ scenario: Scenario, root: URL) async {
        let fm = FileManager.default
        let directory = root.appendingPathComponent(name, isDirectory: true)
        try! fm.createDirectory(at: directory, withIntermediateDirectories: false)
        precondition(ITorahSharedContainer.sharedRootOverride == nil)
        ITorahSharedContainer.sharedRootOverride = directory
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        precondition(ITorahSharedContainer.sharedRootURL == directory)

        let path = directory.appendingPathComponent("source-A.fingerprint")
        try! Data("OWNED-FINGERPRINT-NOT-SQLITE".utf8).write(to: path)
        let fingerprint = try! manager.currentFingerprint(databasePath: path.path)
        OtzariaDatabaseAccessController.shared.fixtureSelect(path)
        let profile = OtzariaDataProfileRegistry.activeProfileID
        precondition(profile == OtzariaDataProfileRegistry.productionID)
        let destinations = [manager.indexURL(for: path.path),
                            manager.buildingIndexURL(for: path.path),
                            manager.previousIndexURL(for: path.path)]
        var seeded: [(URL, Data)] = []
        for (index, url) in destinations.enumerated() {
            precondition(url.path.hasPrefix(directory.path + "/"))
            try! fm.createDirectory(at: url, withIntermediateDirectories: true)
            let file = url.appendingPathComponent("owned-marker.bin")
            let bytes = Data(("PRIVATE-NON-ENGINE-INDEX-MARKER-" + String(index)).utf8)
            try! bytes.write(to: file)
            seeded.append((file, bytes))
        }
        let sentinel = manager.sentinelURL(for: path.path)
        let sentinelBytes = Data("PRIVATE-BUILD-SENTINEL".utf8)
        try! sentinelBytes.write(to: sentinel)
        seeded.append((sentinel, sentinelBytes))
        let lockDirectory = ITorahSharedContainer.otzariaRootURL.appendingPathComponent(".locks", isDirectory: true)
        let lockURL = lockDirectory.appendingPathComponent("otzaria-search-mutation-\(profile).lock")
        precondition(lockURL.path.hasPrefix(directory.path + "/"))
        if scenario == .lockFailure {
            precondition(!fm.fileExists(atPath: lockDirectory.path))
            try! Data("OWNED-LOCK-DIRECTORY-BLOCKER".utf8).write(to: lockDirectory)
        }
        repository.fixtureReset()
        let model = OtzariaTextSearchViewModel()
        model.status = .notBuilt
        model.indexStatusDetail = "prior-detail"
        let other = OtzariaTextSearchViewModel()
        other.status = .ready(documentCount: 7)
        other.indexStatusDetail = "separate-view-prior-detail"
        let held = scenario != .idle && scenario != .noSource && scenario != .lockFailure
        let cross = scenario == .crossSuccess || scenario == .crossFailure || scenario == .crossCancel
        let failing = scenario == .sameFailure || scenario == .crossFailure
        let cancelling = scenario == .sameCancel || scenario == .crossCancel
        let failure = OtzariaSearchArtifactError.downloadFailed("owned-install-boundary-error")
        await service.fixturePrepare(held ? [.init(hold: true, outcome: failing ? .failure(failure) : .success(42))] : [])
        var failures: [String] = []
        var assertions = 0
        func check(_ value: Bool, _ message: String) {
            assertions += 1
            if !value { failures.append(message) }
        }
        check(files(seeded).allSatisfy { $0["unchanged"] as? Bool == true },
              "Original private final/building/previous/sentinel seed was not intact")
        var observation: [String: Any] = [:]
        if !held {
            if scenario == .noSource { OtzariaDatabaseAccessController.shared.fixtureSelect(nil) }
            await remove(model)
            let after = files(seeded)
            let facts = await service.fixtureFacts()
            let invalidations = repository.fixturePaths()
            check(!facts.ownerActive && facts.calls == 0, "Idle removal invented an installer owner")
            check(!model.isIndexing && !model.isInstallingArtifact, "Idle removal leaked owner flags")
            if scenario == .idle {
                check(after.allSatisfy { $0["exists"] as? Bool == false },
                      "Original clearIndex did not remove all final/building/previous/sentinel files")
                check(model.status == .notBuilt, "Successful original removal did not report notBuilt")
                check(invalidations == [path.path, path.path, path.path], "Original invalidation sequence changed")
                check(fm.fileExists(atPath: lockURL.path), "Original Darwin lock file was not used under the private root")
            } else {
                check(after.allSatisfy { $0["unchanged"] as? Bool == true },
                      "Refused idle removal changed protected fixture files")
                if scenario == .noSource {
                    check(invalidations.isEmpty, "Missing source invalidated another repository")
                    check(model.status == .notBuilt, "Missing source changed existing status")
                    check(!fm.fileExists(atPath: lockURL.path), "Missing source entered the filesystem lock")
                } else {
                    if case .failed = model.status { check(true, "Original acquisition error reported") }
                    else { check(false, "Original real lock acquisition error was lost") }
                    check(invalidations == [path.path, path.path], "Original failure-path invalidation/defer changed")
                    check((try? Data(contentsOf: lockDirectory)) == Data("OWNED-LOCK-DIRECTORY-BLOCKER".utf8),
                          "The owned lock-error sentinel was changed")
                }
            }
            observation = ["afterRemove": model.fixtureSnapshot().json, "filesAfterRemove": after,
                           "serviceAfterRemove": json(facts), "invalidationsAfterRemove": invalidations]
        } else {
            let owner = Task { await model.installManagedArtifactAndWait() }
            await service.fixtureEntered()
            let before = model.fixtureSnapshot()
            let initialOwner = await service.fixtureFacts()
            check(initialOwner.ownerActive && initialOwner.held && initialOwner.calls == 1,
                  "Original artifact service did not retain one pending owner")
            check(before.isInstalling && before.isIndexing, "Original owning model was not busy")
            let remover = cross ? other : model
            let removerBefore = remover.fixtureSnapshot()
            await remove(remover)
            let after = files(seeded)
            let ownerAfter = await service.fixtureFacts()
            let invalidationsDuringOwner = repository.fixturePaths()
            check(ownerAfter.ownerActive && ownerAfter.held && ownerAfter.calls == 1,
                  "Synchronous remove changed the still-held original service owner")
            check(after.allSatisfy { $0["unchanged"] as? Bool == true },
                  "Removal deleted a live installation owner's final/building/previous/sentinel files")
            check(invalidationsDuringOwner.isEmpty,
                  "Removal invalidated the shared repository while the original installation owner was live")
            check(model.fixtureSnapshot() == before,
                  "Removal retired or replaced the still-live owning model's status/generation")
            observation = ["ownerBeforeRemove": before.json, "removerBefore": removerBefore.json,
                           "ownerAfterRemove": model.fixtureSnapshot().json,
                           "removerAfter": remover.fixtureSnapshot().json,
                           "filesAfterRemove": after, "serviceAfterRemove": json(ownerAfter),
                           "invalidationsAfterRemove": invalidationsDuringOwner,
                           "differentViewModels": cross]
            if cancelling { owner.cancel() }
            await service.fixtureRelease()
            let completed = await owner.value
            let terminal = model.fixtureSnapshot()
            let closedOwner = await service.fixtureFacts()
            check(!closedOwner.ownerActive && !closedOwner.held,
                  "Original service owner did not close after its controlled operation")
            check(!terminal.isIndexing && !terminal.isInstalling, "Original owner did not release its local flags")
            check(completed == (!failing && !cancelling), "Busy removal disturbed the original owner result")
            if failing || cancelling {
                if case .failed = terminal.status { check(true, "Original terminal error remains visible") }
                else { check(false, "Busy removal suppressed the original owner's terminal error") }
            } else {
                check(terminal.status == .ready(documentCount: 42), "Busy removal suppressed the original owner completion")
            }
            if cancelling { check(closedOwner.cancellationObserved, "Original cancellation handler did not reach its owned Task") }
            observation["ownerResult"] = completed
            observation["ownerTerminal"] = terminal.json
            observation["serviceTerminal"] = json(closedOwner)

            // Once the service owner has actually ended, the same original
            // removal operation must be admissible. This is not a new install.
            let beforeIdleRemove = repository.fixturePaths().count
            await remove(model)
            check(files(seeded).allSatisfy { $0["exists"] as? Bool == false },
                  "Removal remained blocked after the original owner finished")
            check(model.status == .notBuilt && !model.isIndexing && !model.isInstallingArtifact,
                  "Final idle removal did not retain the original terminal behavior")
            check(repository.fixturePaths().count == beforeIdleRemove + 3,
                  "Final idle removal changed the original invalidation sequence")
            observation["filesAfterTerminalRemoval"] = files(seeded)
        }

        check(try! manager.currentFingerprint(databasePath: path.path) == fingerprint,
              "An index removal changed the separate fingerprint-only source file")
        check(ITorahSharedContainer.sharedRootURL == directory,
              "An original storage call escaped the private shared-root override")
        if scenario != .lockFailure && scenario != .noSource {
            let available = try! ITorahStorageLock.tryWithLock(name: "otzaria-search-mutation-\(profile)") { true }
            check(available == true, "Original NSLock/flock scope was not released")
        }
        rows.append(["case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
                     "assertions": assertions, "failures": failures, "observation": observation,
                     "realPrivateFileManagerAndOriginalNSLockFlock": true,
                     "installerEngineDatabaseUIOrAppAcceptance": false])
        FileHandle.standardError.write(Data(("Completed " + name + "\n").utf8))
    }

#if REMOVAL_OWNER_CANDIDATE
    final class HeldRemovalProbe: @unchecked Sendable {
        let entered: AsyncStream<Void>
        let entry: AsyncStream<Void>.Continuation
        let release = DispatchSemaphore(value: 0)

        init() {
            let pair = AsyncStream<Void>.makeStream()
            entered = pair.stream
            entry = pair.continuation
        }
        nonisolated func waitForEntry() async -> Bool {
            var iterator = entered.makeAsyncIterator()
            return await iterator.next() != nil
        }
        nonisolated func signalEntry() {
            entry.yield(())
            entry.finish()
        }
    }

    static func verifyClickSelection(root: URL) async {
        let name = "click_selection_retired_before_async_entry_preserves_both_sources"
        let fm = FileManager.default
        let directory = root.appendingPathComponent(name, isDirectory: true)
        try! fm.createDirectory(at: directory, withIntermediateDirectories: false)
        precondition(ITorahSharedContainer.sharedRootOverride == nil)
        ITorahSharedContainer.sharedRootOverride = directory
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        let a = directory.appendingPathComponent("source-A.fingerprint")
        let b = directory.appendingPathComponent("source-B.fingerprint")
        try! Data("PRIVATE-CLICK-SOURCE-A-NOT-SQLITE".utf8).write(to: a)
        try! Data("PRIVATE-CLICK-SOURCE-B-NOT-SQLITE".utf8).write(to: b)
        let fingerprints = [try! manager.currentFingerprint(databasePath: a.path),
                            try! manager.currentFingerprint(databasePath: b.path)]
        func seed(_ path: URL) -> [(URL, Data)] {
            var owned: [(URL, Data)] = []
            for (index, url) in [manager.indexURL(for: path.path),
                                 manager.buildingIndexURL(for: path.path),
                                 manager.previousIndexURL(for: path.path)].enumerated() {
                precondition(url.path.hasPrefix(directory.path + "/"))
                try! fm.createDirectory(at: url, withIntermediateDirectories: true)
                let file = url.appendingPathComponent("owned-marker.bin")
                let data = Data((path.lastPathComponent + "-PRIVATE-CLICK-MARKER-" + String(index)).utf8)
                try! data.write(to: file); owned.append((file, data))
            }
            let sentinel = manager.sentinelURL(for: path.path)
            let data = Data((path.lastPathComponent + "-PRIVATE-CLICK-SENTINEL").utf8)
            try! data.write(to: sentinel); owned.append((sentinel, data))
            return owned
        }
        OtzariaDatabaseAccessController.shared.fixtureSelect(a, source: .managedInternal)
        let aFiles = seed(a)
        let clickSelection = OtzariaDatabaseAccessController.shared.selectionObservation()
        // This is the real callback's new boundary: its already captured token
        // is delivered only after a different source becomes current.
        OtzariaDatabaseAccessController.shared.fixtureSelect(b, source: .externalBookmark)
        let bFiles = seed(b)
        let currentSelection = OtzariaDatabaseAccessController.shared.selectionObservation()
        precondition(clickSelection != currentSelection)
        await service.fixturePrepare([])
        repository.fixtureReset()
        let model = OtzariaTextSearchViewModel()
        model.status = .ready(documentCount: 7)
        model.indexStatusDetail = "current-source-B"
        let before = model.fixtureSnapshot()
        await model.removeManagedIndex(selection: clickSelection)
        var assertions = 0
        var failures: [String] = []
        func check(_ value: Bool, _ message: String) {
            assertions += 1
            if !value { failures.append(message) }
        }
        check(files(aFiles + bFiles).allSatisfy { $0["unchanged"] as? Bool == true },
              "A retired click token removed files from the old or new source")
        check(model.fixtureSnapshot() == before, "A retired click changed current status or generation")
        check(repository.fixturePaths().isEmpty, "A retired click invalidated the current repository")
        let facts = await service.fixtureFacts()
        check(!facts.ownerActive && facts.calls == 0, "A retired click entered the install owner")
        let removing = await service.fixtureRemovalOwnershipActive()
        check(!removing, "A retired click acquired removal ownership")
        check(OtzariaDatabaseAccessController.shared.selectionObservation() == currentSelection,
              "A refused click replaced the current selection")
        check(try! manager.currentFingerprint(databasePath: a.path) == fingerprints[0],
              "The old source fingerprint file changed")
        check(try! manager.currentFingerprint(databasePath: b.path) == fingerprints[1],
              "The current source fingerprint file changed")
        let locks = ITorahSharedContainer.otzariaRootURL.appendingPathComponent(".locks", isDirectory: true)
        check(!fm.fileExists(atPath: locks.path), "A retired click entered the original filesystem lock")
        additionalRows.append(["case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
                               "assertions": assertions, "failures": failures,
                               "files": files(aFiles + bFiles),
                               "scope": "Actual original selection token and new async entry boundary; UI/bookmark admission not executed"])
    }

    static func verifyRemovalReservation(root: URL) async {
        let name = "held_removal_excludes_install_recovery_and_second_remove"
        let fm = FileManager.default
        let directory = root.appendingPathComponent(name, isDirectory: true)
        try! fm.createDirectory(at: directory, withIntermediateDirectories: false)
        precondition(ITorahSharedContainer.sharedRootOverride == nil)
        ITorahSharedContainer.sharedRootOverride = directory
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        let path = directory.appendingPathComponent("source.fingerprint")
        try! Data("PRIVATE-REMOVAL-RESERVATION-NOT-SQLITE".utf8).write(to: path)
        let fingerprint = try! manager.currentFingerprint(databasePath: path.path)
        OtzariaDatabaseAccessController.shared.fixtureSelect(path)
        let profile = OtzariaDataProfileRegistry.activeProfileID
        var seeded: [(URL, Data)] = []
        for (index, url) in [manager.indexURL(for: path.path),
                             manager.buildingIndexURL(for: path.path),
                             manager.previousIndexURL(for: path.path)].enumerated() {
            precondition(url.path.hasPrefix(directory.path + "/"))
            try! fm.createDirectory(at: url, withIntermediateDirectories: true)
            let file = url.appendingPathComponent("owned-marker.bin")
            let data = Data(("PRIVATE-RESERVATION-MARKER-" + String(index)).utf8)
            try! data.write(to: file); seeded.append((file, data))
        }
        let sentinel = manager.sentinelURL(for: path.path)
        let sentinelBytes = Data("PRIVATE-RESERVATION-SENTINEL".utf8)
        try! sentinelBytes.write(to: sentinel); seeded.append((sentinel, sentinelBytes))
        await service.fixturePrepare([])
        repository.fixtureReset()
        let probe = HeldRemovalProbe()
        let protectedFiles = seeded
        let originalService = service
        let contender = Task.detached {
            var observations: [String: String] = [:]
            guard await probe.waitForEntry() else {
                probe.release.signal()
                return ["fixture": "Original MainActor validation was not entered"]
            }
            defer { probe.release.signal() }
            FileHandle.standardError.write(Data("Additional contender entered original actor reservation\n".utf8))
            observations["removalOwnerActive"] = String(await originalService.fixtureRemovalOwnershipActive())
            do {
                _ = try await originalService.install(databasePath: path.path, progress: { _ in })
                observations["install"] = "unexpected success"
            } catch OtzariaSearchArtifactError.operationInProgress {
                observations["install"] = "operationInProgress"
            } catch { observations["install"] = String(reflecting: error) }
            do {
                try await originalService.recoverInterruptedInstallation(databasePath: path.path, profileID: profile)
                observations["recovery"] = "unexpected success"
            } catch OtzariaSearchArtifactError.operationInProgress {
                observations["recovery"] = "operationInProgress"
            } catch { observations["recovery"] = String(reflecting: error) }
            do {
                try await originalService.removeManagedIndex(databasePath: path.path, validateContext: {})
                observations["secondRemoval"] = "unexpected success"
            } catch OtzariaSearchArtifactError.operationInProgress {
                observations["secondRemoval"] = "operationInProgress"
            } catch { observations["secondRemoval"] = String(reflecting: error) }
            observations["removalOwnerStillActive"] = String(await originalService.fixtureRemovalOwnershipActive())
            FileHandle.standardError.write(Data("Additional contender completed original install/recovery/removal rejection\n".utf8))
            return observations
        }
        var failures: [String] = []
        var assertions = 0
        func check(_ value: Bool, _ message: String) {
            assertions += 1
            if !value { failures.append(message) }
        }
        do {
            try await service.removeManagedIndex(databasePath: path.path) {
                MainActor.preconditionIsolated()
                precondition(protectedFiles.allSatisfy { (try? Data(contentsOf: $0.0)) == $0.1 })
                probe.signalEntry()
                precondition(probe.release.wait(timeout: .now() + 10) == .success,
                             "Held-removal exclusion controls did not terminate")
            }
        } catch { failures.append("First original removal unexpectedly failed: " + String(reflecting: error)) }
        let observations = await contender.value
        check(observations["fixture"] == nil, "The declared validation seam failed")
        check(observations["removalOwnerActive"] == "true", "Removal did not own the actor across its MainActor hop")
        check(observations["install"] == "operationInProgress", "Install entered while removal owned the actor")
        check(observations["recovery"] == "operationInProgress", "Recovery entered while removal owned the actor")
        check(observations["secondRemoval"] == "operationInProgress", "A second removal entered the live reservation")
        check(observations["removalOwnerStillActive"] == "true", "A rejected contender released the first removal owner")
        let stillRemoving = await service.fixtureRemovalOwnershipActive()
        check(!stillRemoving, "Completed original removal retained its reservation")
        let facts = await service.fixtureFacts()
        check(!facts.ownerActive && facts.calls == 0, "Exclusion reached the physical install boundary")
        check(files(seeded).allSatisfy { $0["exists"] as? Bool == false },
              "The admitted original clearIndex did not delete its private targets")
        check(repository.fixturePaths() == [path.path, path.path], "Original service removal invalidation order changed")
        check(try! manager.currentFingerprint(databasePath: path.path) == fingerprint,
              "The unrelated private source changed")
        let available = try! ITorahStorageLock.tryWithLock(name: "otzaria-search-mutation-\(profile)") { true }
        check(available == true, "Original file/process lock was not released")
        additionalRows.append(["case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
                               "assertions": assertions, "failures": failures,
                               "observations": observations,
                               "scope": "New actor reservation only; no physical install/recovery/engine acceptance"])
    }
#endif

    static func main() async {
        precondition(CommandLine.arguments.count == 2)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        precondition(FileManager.default.fileExists(atPath: root.path))
        let matrix: [(String, Scenario)] = [
            ("idle_original_remove_all_index_paths", .idle),
            ("missing_source_does_not_remove", .noSource),
            ("original_lock_acquisition_error_retains_index_files", .lockFailure),
            ("same_view_remove_during_pending_success", .sameSuccess),
            ("same_view_remove_during_pending_failure", .sameFailure),
            ("same_view_remove_during_pending_cancellation", .sameCancel),
            ("different_view_remove_during_pending_success", .crossSuccess),
            ("different_view_remove_during_pending_failure", .crossFailure),
            ("different_view_remove_during_pending_cancellation", .crossCancel),
        ]
        for (name, scenario) in matrix { await run(name, scenario, root: root) }
        precondition(rows.count == 9 && ITorahSharedContainer.sharedRootOverride == nil)
#if REMOVAL_OWNER_CANDIDATE
        await verifyRemovalReservation(root: root)
        await verifyClickSelection(root: root)
#endif
        precondition(ITorahSharedContainer.sharedRootOverride == nil)
        let failed = rows.filter { $0["status"] as? String == "FAIL" }.count
        let result: [String: Any] = [
            "PASS": rows.count - failed, "FAIL": failed, "SKIP": 0, "NOT_RUN": 0,
            "assertions": rows.compactMap { $0["assertions"] as? Int }.reduce(0, +),
            "cases": rows,
            "additional": ["PASS": additionalRows.filter { $0["status"] as? String == "PASS" }.count,
                           "FAIL": additionalRows.filter { $0["status"] as? String == "FAIL" }.count,
                           "cases": additionalRows],
            "realPrivateFileManagerAndOriginalNSLockFlock": true,
            "installerEngineDatabaseUIOrAppAcceptance": false,
            "scope": "Original VM removal, clearIndex, original service owner and actual private FileManager/NSLock/flock; physical install/provider/engine/bookmark admission are declared boundaries"
        ]
        FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) + Data([10]))
    }
}
