
// Appended byte-for-byte to the complete product file only in the compiler input
// so the original private publication boundary is callable without a product hook.
import Darwin

private struct CleanupFailure: Error, CustomStringConvertible {
    let description: String
    init(_ value: String) { description = value }
}
private func cleanupRequire(_ value: @autoclosure () -> Bool, _ reason: String) throws {
    guard value() else { throw CleanupFailure(reason) }
}

@main struct ArtifactCleanupControls {
    static func main() {
        let name = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true).standardizedFileURL
        var failed: String?
        var facts: [String: Any] = [:]
        do {
            try cleanupRequire(root.path.contains("/cases/") && !root.path.contains(".."), "Unowned fixture root")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            CleanupFixture.shared.configure(root: root)
            try run(name, root: root, facts: &facts)
        } catch { failed = String(describing: error) }
        // Restore only exact immutable marker files created by this case, even
        // when publication moved the old directory or an assertion failed.
        var flagResults: [[String: Any]] = []
        for folder in ["managed-library", "managed-library.previous"] {
            let path = root.appendingPathComponent(folder).appendingPathComponent("immutable.marker").path
            if FileManager.default.fileExists(atPath: path) {
                let result = chflags(path, 0)
                var metadata = stat()
                let inspected = lstat(path, &metadata)
                flagResults.append(["path": path, "chflagsExit": result, "lstatExit": inspected,
                                    "remainingFlags": metadata.st_flags])
                if result != 0 || inspected != 0 || metadata.st_flags & UInt32(UF_IMMUTABLE) != 0 {
                    failed = (failed.map { $0 + "; " } ?? "") + "Owned fixture flag restoration failed"
                }
            }
        }
        let result: [String: Any] = [
            "case": name, "status": failed == nil ? "PASS" : "FAIL",
            "error": failed as Any? ?? NSNull(), "facts": facts,
            "flagRestoration": flagResults, "events": CleanupFixture.shared.events()
        ]
        let encoded = try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: encoded, as: UTF8.self))
        if failed != nil { exit(1) }
    }

    private static func run(_ name: String, root: URL, facts: inout [String: Any]) throws {
        let fm = FileManager.default
        let databasePath = root.appendingPathComponent("not-opened.db").path
        let current = OtzariaSearchIndexManager.shared.indexURL(for: databasePath)
        let previous = OtzariaSearchIndexManager.shared.previousIndexURL(for: databasePath)
        let staging = current.appendingPathExtension("installing")
        let installer = OtzariaSearchArtifactInstaller()
        func write(_ directory: URL, generation: String, immutable: Bool = false) throws {
            try fm.createDirectory(at: directory, withIntermediateDirectories: false)
            try Data(generation.utf8).write(to: directory.appendingPathComponent("generation"))
            try Data("old ordinary segment".utf8).write(to: directory.appendingPathComponent("segment"))
            if immutable {
                let marker = directory.appendingPathComponent("immutable.marker")
                try Data("owned cleanup fault only".utf8).write(to: marker)
                try cleanupRequire(chflags(marker.path, UInt32(UF_IMMUTABLE)) == 0,
                                   "Could not set UF_IMMUTABLE on owned fixture")
            }
        }
        func generation(_ directory: URL) -> String? {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent("generation")) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        func members(_ directory: URL) -> [String] {
            (try? fm.contentsOfDirectory(atPath: directory.path).sorted()) ?? []
        }
        func promote() throws {
            try installer.promote(stagingURL: staging, databasePath: databasePath,
                                  finalURL: current, previousURL: previous)
        }
        func observe() {
            facts["currentGeneration"] = generation(current) as Any? ?? NSNull()
            facts["currentMembers"] = members(current)
            facts["previousGeneration"] = generation(previous) as Any? ?? NSNull()
            facts["previousMembers"] = members(previous)
            facts["stagingMembers"] = members(staging)
        }
        defer { observe() }
        switch name {
        case "successful_replace":
            try write(current, generation: "OLD")
            try write(staging, generation: "NEW")
            try promote()
            try cleanupRequire(generation(current) == "NEW" && !fm.fileExists(atPath: previous.path),
                               "Ordinary replacement or cleanup failed")
        case "successful_initial":
            try write(staging, generation: "NEW")
            try promote()
            try cleanupRequire(generation(current) == "NEW" && !fm.fileExists(atPath: previous.path),
                               "Initial publication failed")
        case "activation_open_failure_retains_old", "activation_count_failure_retains_old":
            try write(current, generation: "OLD")
            try write(staging, generation: "NEW")
            CleanupFixture.shared.configure(root: root, failure: name.contains("_open_") ? "open" : "count")
            var failed = false
            do { try promote() } catch OtzariaSearchArtifactError.activationFailed { failed = true }
            try cleanupRequire(failed && generation(current) == "OLD"
                               && !fm.fileExists(atPath: previous.path),
                               "Original activation failure did not restore the complete previous index")
        case "initial_activation_failure_removes_invalid_final":
            try write(staging, generation: "NEW")
            CleanupFixture.shared.configure(root: root, failure: "count")
            var failed = false
            do { try promote() } catch OtzariaSearchArtifactError.activationFailed { failed = true }
            try cleanupRequire(failed && !fm.fileExists(atPath: current.path)
                               && !fm.fileExists(atPath: previous.path),
                               "Initial activation failure retained an invalid publication")
        case "missing_staging_retains_old":
            try write(current, generation: "OLD")
            var failed = false
            do { try promote() } catch OtzariaSearchArtifactError.activationFailed { failed = true }
            try cleanupRequire(failed && generation(current) == "OLD"
                               && !fm.fileExists(atPath: previous.path), "Move failure consumed the fallback")
        case "cancel_before_commit_retains_old":
            try write(current, generation: "OLD")
            try write(staging, generation: "NEW")
            var failed = false
            do {
                try installer.promote(stagingURL: staging, databasePath: databasePath,
                                      finalURL: current, previousURL: previous,
                                      validateContext: { throw CancellationError() })
            } catch is CancellationError { failed = true }
            try cleanupRequire(failed && generation(current) == "OLD" && generation(staging) == "NEW"
                               && CleanupFixture.shared.events().isEmpty,
                               "Cancellation changed files or crossed the publication boundary")
        case "cleanup_failure_retains_new", "cleanup_failure_recovery_retains_new":
            try write(current, generation: "OLD", immutable: true)
            try write(staging, generation: "NEW")
            var publicationError: String?
            do { try promote() } catch { publicationError = String(describing: error) }
            facts["publicationError"] = publicationError as Any? ?? NSNull()
            facts["afterPublicationCurrent"] = members(current)
            facts["afterPublicationPrevious"] = members(previous)
            if name == "cleanup_failure_recovery_retains_new" {
                try installer.recover(databasePath: databasePath, storage: .init(
                    indexRootURL: root, downloadsRootURL: root.appendingPathComponent("unused-downloads")))
            }
            try cleanupRequire(CleanupFixture.shared.events().contains("engine.count")
                               && CleanupFixture.shared.events().contains("engine.close"),
                               "Fault did not reach the original successful activation boundary")
            try cleanupRequire(publicationError == nil, "Post-activation cleanup was misclassified as activation failure")
            try cleanupRequire(generation(current) == "NEW", "Verified new index was discarded after cleanup failure")
            try cleanupRequire(fm.fileExists(atPath: previous.appendingPathComponent("immutable.marker").path),
                               "Failed cleanup remainder was not retained for a later original cleanup")
            try cleanupRequire(CleanupFixture.shared.events().contains("engine.close"),
                               "The successful validation boundary was not closed")
        case "previous_cleanup_blocked_next_update_retains_new",
             "previous_cleanup_unblocked_next_update_succeeds":
            // An already committed final plus a deliberately partial cleanup
            // remainder is the exact post-commit recovery/next-update state.
            try write(current, generation: "NEW")
            try write(previous, generation: "OLDER", immutable: true)
            try fm.removeItem(at: previous.appendingPathComponent("generation"))
            try write(staging, generation: "NEXT")
            if name.contains("_unblocked_") {
                try cleanupRequire(chflags(previous.appendingPathComponent("immutable.marker").path, 0) == 0,
                                   "Could not release owned fixture fault")
                try promote()
                try cleanupRequire(generation(current) == "NEXT" && !fm.fileExists(atPath: previous.path),
                                   "Next original update could not retire the cleanup remainder")
            } else {
                var failed = false
                do { try promote() } catch { failed = true; facts["publicationError"] = String(describing: error) }
                try cleanupRequire(CleanupFixture.shared.events().contains("repository.invalidate")
                                   && !CleanupFixture.shared.events().contains("engine.count"),
                                   "Failure did not reach original previous-cleanup boundary")
                try cleanupRequire(failed && generation(current) == "NEW" && generation(staging) == "NEXT",
                                   "Blocked previous cleanup damaged the current or prepared index")
                try installer.recover(databasePath: databasePath, storage: .init(
                    indexRootURL: root, downloadsRootURL: root.appendingPathComponent("unused-downloads")))
                try cleanupRequire(generation(current) == "NEW", "Recovery replaced a valid current index with partial previous")
            }
        default: throw CleanupFailure("Unknown control: " + name)
        }
    }
}
