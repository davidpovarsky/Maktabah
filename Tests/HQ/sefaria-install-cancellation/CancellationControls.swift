import Foundation
import CryptoKit

struct FileIdentity: Codable, Equatable {
    let sha256: String
    let inode: UInt64
    let bytes: Int
}

func identities(_ root: URL) throws -> [String: FileIdentity] {
    guard let walker = FileManager.default.enumerator(at: root,
        includingPropertiesForKeys: [.isRegularFileKey]) else { return [:] }
    var result: [String: FileIdentity] = [:]
    for case let url as URL in walker {
        if !(try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile ?? false) { continue }
        let relative = String(url.path.dropFirst(root.path.count + 1))
        // A manifest cache and owned temporary staging are not committed library data.
        if relative == "packages.json" || relative.hasPrefix("staging/") { continue }
        let data = try Data(contentsOf: url)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        result[relative] = FileIdentity(sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
            inode: (attributes[.systemFileNumber] as! NSNumber).uint64Value, bytes: data.count)
    }
    return result
}

func seed(_ paths: SefariaOfflinePaths, fixtures: URL) throws {
    let files = FileManager.default
    let package = paths.packages.appendingPathComponent(SefariaOfflinePaths.safeComponent("FixturePackage"))
    for dir in [package, paths.standaloneWorks, paths.expandedBooks, paths.staging] {
        try files.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    let old = fixtures.appendingPathComponent("old-ExistingWork.zip")
    try files.copyItem(at: old, to: package.appendingPathComponent("ExistingWork.zip"))
    try files.copyItem(at: old, to: paths.standaloneArchive(for: "ExistingWork"))
    try Data("keep expanded bytes".utf8).write(to: paths.expandedBooks.appendingPathComponent("retained.txt"))
    try Data("pre-cancel must not start cleanup".utf8).write(to: paths.staging.appendingPathComponent("retained.txt"))
    var state = SefariaInstalledState()
    state.packages["FixturePackage"] = .init(id: "FixturePackage", installedAt: Date(timeIntervalSince1970: 1),
        schemaVersion: "7", bundlePaths: ["/old-bundle.zip"], titleUpdates: ["ExistingWork": "old"],
        excludedTitles: ["ExcludedWork"])
    state.standaloneWorks["ExistingWork"] = .init(title: "ExistingWork", installedAt: Date(timeIntervalSince1970: 1),
        lastUpdated: "old", archiveFilename: paths.standaloneArchive(for: "ExistingWork").lastPathComponent)
    try JSONEncoder().encode(state).write(to: paths.state, options: .atomic)
}

func invoke(_ kind: String, _ manager: SefariaPackageManager, _ progress: HQProgress) async throws {
    switch kind {
    case "package": try await manager.install(packageIDs: ["FixturePackage"], progress: progress.record)
    case "work": try await manager.install(workKeys: ["NewWork"], progress: progress.record)
    case "update": try await manager.update(progress: progress.record)
    default: throw HQFailure.invalidArguments
    }
}

func outcome(_ result: Result<Void, Error>) -> String {
    switch result {
    case .success: return "success"
    case .failure(let error):
        if error is CancellationError { return "CancellationError" }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return "URLError.cancelled" }
        return "error: \(error)"
    }
}

func isCancellation(_ value: String) -> Bool {
    value == "CancellationError" || value == "URLError.cancelled"
}

@main struct CancellationControls {
    static func main() async {
        var checks: [[String: String]] = []
        func check(_ condition: Bool, _ name: String) {
            checks.append(["name": name, "status": condition ? "PASS" : "FAIL"])
        }
        var report: [String: Any] = ["status": "ERROR", "full_app_ui": "NOT_RUN",
            "production_endpoint": "NOT_RUN", "app_group_migration": "NOT_RUN"]
        do {
            guard CommandLine.arguments.count == 5,
                  let port = Int(CommandLine.arguments[4]) else { throw HQFailure.invalidArguments }
            let name = CommandLine.arguments[1]
            let scenario = name.split(separator: "-").first.map(String.init)!
            let kind = name.split(separator: "-").last.map(String.init)!
            let root = URL(fileURLWithPath: CommandLine.arguments[2])
            let fixtures = URL(fileURLWithPath: CommandLine.arguments[3])
            let paths = SefariaOfflinePaths(root: root)
            try seed(paths, fixtures: fixtures)
            let before = try identities(root)
            try JSONEncoder().encode(before).write(to: HQEvents.url("BEFORE.json"))
            let baseURL = URL(string: "http://127.0.0.1:\(port)")!
            let config = SefariaNetworkConfiguration(apiBaseURL: baseURL, readonlyBaseURL: baseURL, requestTimeout: 5)
            let sessionConfig = URLSessionConfiguration.ephemeral
            sessionConfig.urlCache = nil
            sessionConfig.timeoutIntervalForRequest = 5
            let session = URLSession(configuration: sessionConfig)
            defer { session.invalidateAndCancel() }
            let client = SefariaHTTPClient(session: session)
            let updates = SefariaUpdateManager(configuration: config, client: client, paths: paths)
            let manager = SefariaPackageManager(configuration: config, client: client, paths: paths, updates: updates)
            let progress = HQProgress()
            let task = Task.detached {
                if scenario == "precancel" { withUnsafeCurrentTask { $0?.cancel() } }
                try await invoke(kind, manager, progress)
            }
            var childCancelledBeforeRelease: Bool? = nil
            if scenario == "waiting" || scenario == "successor" {
                try await HQEvents.wait("first-request-held")
                task.cancel()
                HQEvents.mark("caller-cancelled")
                HQEvents.mark("release-first-request")
            } else if scenario == "snapshot" {
                try await HQEvents.wait("snapshot-request-held")
                let hold = Task.detached { await updates.hqHoldActor() }
                try await HQEvents.wait("update-actor-held")
                HQEvents.mark("release-snapshot-response")
                try await HQEvents.wait("client-decoded")
                let cancel = Task.detached { await manager.cancelInstall() }
                let deadline = Date().addingTimeInterval(5)
                while await manager.hqActiveInstall()?.isCancelled != true && Date() < deadline {
                    try await Task.sleep(for: .milliseconds(1))
                }
                childCancelledBeforeRelease = await manager.hqActiveInstall()?.isCancelled
                HQEvents.mark("child-cancel-observed")
                HQEvents.mark("release-update-actor")
                await hold.value
                await cancel.value
                check(childCancelledBeforeRelease == true, "actual child was cancelled before snapshot actor resumed")
                check(!HQEvents.present("update-actor-timeout"), "controlled actor suspension ended without timeout")
            } else if scenario == "latecancel" {
                try await HQEvents.wait("first-request-held")
                if let child = await manager.hqActiveInstall() { progress.capture(child) }
                else { check(false, "original active task observed") }
                HQEvents.mark("release-first-request")
            }
            let firstOutcome = outcome(await task.result)
            report["first_outcome"] = firstOutcome
            report["child_cancelled_before_snapshot_resume"] = childCancelledBeforeRelease
            let afterFirst = try identities(root)
            try JSONEncoder().encode(afterFirst).write(to: HQEvents.url("AFTER-FIRST.json"))
            check(await manager.hqActiveInstall() == nil, "original owner slot released only after awaited child finished")
            if ["precancel", "waiting", "snapshot", "successor"].contains(scenario) {
                check(isCancellation(firstOutcome), "cancelled invocation returns a cancellation outcome")
                check(before == afterFirst, "all previously committed bytes and physical file identities preserved")
                check(!progress.phases.contains("finished"), "cancelled invocation does not publish finished progress")
                check(!FileManager.default.fileExists(atPath: paths.standaloneArchive(for: "NewWork").path),
                    "cancelled invocation does not publish a new standalone archive")
                if scenario == "precancel" {
                    check(progress.phases.isEmpty, "pre-cancelled invocation never starts original child work")
                    check(FileManager.default.fileExists(atPath: paths.staging.appendingPathComponent("retained.txt").path),
                        "pre-cancelled invocation does not perform staging cleanup")
                }
            }
            if scenario == "successor" {
                let successorProgress = HQProgress()
                let successor = Task.detached { try await invoke("work", manager, successorProgress) }
                try await HQEvents.wait("successor-request-held")
                let ownedChild = await manager.hqActiveInstall()
                do {
                    try await manager.install(workKeys: ["ForeignAttempt"], progress: { _ in })
                    check(false, "concurrent replacement rejected while successor owns slot")
                } catch LibraryBackendError.invalidResponse(let reason) {
                    check(reason == "an install is already running", "concurrent replacement rejected while successor owns slot")
                } catch { check(false, "concurrent replacement rejected with original guard") }
                check(ownedChild != nil && ownedChild?.isCancelled == false,
                    "completed old owner and rejected replacement do not cancel successor")
                HQEvents.mark("release-successor-request")
                let successorOutcome = outcome(await successor.result)
                report["successor_outcome"] = successorOutcome
                check(successorOutcome == "success", "new owner completes after cancelled owner closes")
                check(successorProgress.phases.last == "finished", "successor publishes its own completion")
            }
            if ["normal", "latecancel", "successor"].contains(scenario) {
                if scenario != "successor" { check(firstOutcome == "success", "accepted original operation completes") }
                let state = try JSONDecoder().decode(SefariaInstalledState.self, from: Data(contentsOf: paths.state))
                let target: URL
                if kind == "package" {
                    target = paths.packages.appendingPathComponent(SefariaOfflinePaths.safeComponent("FixturePackage"))
                        .appendingPathComponent("NewWork.zip")
                    check(state.packages["FixturePackage"]?.titleUpdates?["NewWork"] == "new", "package state matches committed archive")
                } else {
                    let title = kind == "update" ? "ExistingWork" : "NewWork"
                    target = paths.standaloneArchive(for: title)
                    check(state.standaloneWorks[title]?.lastUpdated == "new", "standalone state matches committed archive")
                }
                let expectedTitle = kind == "update" ? "ExistingWork" : "NewWork"
                check(try Data(contentsOf: target) == Data(contentsOf: fixtures.appendingPathComponent("new-\(expectedTitle).zip")),
                    "committed archive equals the original downloaded ZIP bytes")
                try SefariaArchiveValidator.validateBookArchive(target, expectedTitle: expectedTitle)
                check(true, "committed archive passes original title validator")
                if kind != "update" {
                    check(try Data(contentsOf: paths.standaloneArchive(for: "ExistingWork")) ==
                        Data(contentsOf: fixtures.appendingPathComponent("old-ExistingWork.zip")), "unselected saved book bytes preserved")
                } else {
                    let packageArchive = paths.packages.appendingPathComponent(SefariaOfflinePaths.safeComponent("FixturePackage"))
                        .appendingPathComponent("ExistingWork.zip")
                    check(try Data(contentsOf: packageArchive) == Data(contentsOf: target), "original update covers both actual destinations")
                }
                if scenario == "latecancel" {
                    check(HQEvents.present("late-child-cancelled"), "actual child cancelled only after complete publication")
                    check(progress.phases.last == "finished", "late cancellation preserves committed archive and state")
                }
            }
            report["name"] = name
            report["phases"] = progress.phases
            report["status"] = checks.allSatisfy { $0["status"] == "PASS" } ? "PASS" : "FAIL"
        } catch {
            report["error"] = String(describing: error)
        }
        report["checks"] = checks
        let data = try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
        try! data.write(to: HQEvents.url("RESULT.json"), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        if report["status"] as? String != "PASS" { exit(1) }
    }
}
