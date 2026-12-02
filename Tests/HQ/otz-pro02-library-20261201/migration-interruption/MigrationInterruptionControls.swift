import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Test-only Foundation delegate. Stops only its own standalone child after
/// metadata is published and immediately before the final payload move.
private final class StopBeforePayloadMove: NSObject, FileManagerDelegate, @unchecked Sendable {
    private let destination: URL
    private let metadata: URL
    private let expectedMetadata: Data
    private let checkpoint: URL
    private let lock = NSLock()
    private var stopped = false

    init(destination: URL, metadata: URL, expectedMetadata: Data, checkpoint: URL) {
        self.destination = destination
        self.metadata = metadata
        self.expectedMetadata = expectedMetadata
        self.checkpoint = checkpoint
    }

    private func admitMove(source: URL, destination proposed: URL) -> Bool {
        guard source.lastPathComponent.hasPrefix("seforim.db.migrating."),
              proposed.standardizedFileURL == destination.standardizedFileURL else { return true }
        lock.lock()
        if stopped { lock.unlock(); return false }
        stopped = true
        lock.unlock()
        do {
            let fm = FileManager.default
            let value: [String: Any] = [
                "schema": "otz-pro02.owned-child-publication-checkpoint/1",
                "pid": Int(getpid()),
                "effective_uid": Int(geteuid()),
                "boundary": "before-final-payload-move-after-metadata-publication",
                "source": source.path,
                "destination": proposed.path,
                "source_exists": fm.fileExists(atPath: source.path),
                "destination_exists": fm.fileExists(atPath: proposed.path),
                "metadata_matches_incoming": (try? Data(contentsOf: metadata)) == expectedMetadata,
                "backups": try fm.contentsOfDirectory(atPath: proposed.deletingLastPathComponent().path)
                    .filter { $0.contains(".migration-backup.") }.sorted()
            ]
            let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
            try data.write(to: checkpoint, options: [.atomic])
            // The parent must prove this exact child is stopped, then kill only it.
            _ = kill(getpid(), SIGSTOP)
        } catch {
            FileHandle.standardError.write(Data(("checkpoint error: \(error)\n").utf8))
        }
        // A resumed child must not continue a publication admitted only for the kill test.
        return false
    }

    func fileManager(_ fileManager: FileManager, shouldMoveItemAt srcURL: URL, to dstURL: URL) -> Bool {
        admitMove(source: srcURL, destination: dstURL)
    }
    func fileManager(_ fileManager: FileManager, shouldMoveItemAtPath srcPath: String, toPath dstPath: String) -> Bool {
        admitMove(source: URL(fileURLWithPath: srcPath), destination: URL(fileURLWithPath: dstPath))
    }
    // Linux Foundation declares these requirements without Objective-C defaults.
    // Preserve ordinary admission/error behavior for every operation except the
    // one exact move checkpoint above.
    func fileManager(_ fileManager: FileManager, shouldCopyItemAtPath srcPath: String, toPath dstPath: String) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldLinkItemAtPath srcPath: String, toPath dstPath: String) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldRemoveItemAtPath path: String) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldCopyItemAt srcURL: URL, to dstURL: URL) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldLinkItemAt srcURL: URL, to dstURL: URL) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldRemoveItemAt URL: URL) -> Bool { true }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, copyingItemAtPath srcPath: String, toPath dstPath: String) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, movingItemAtPath srcPath: String, toPath dstPath: String) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, linkingItemAtPath srcPath: String, toPath dstPath: String) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, removingItemAtPath path: String) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, copyingItemAt srcURL: URL, to dstURL: URL) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, movingItemAt srcURL: URL, to dstURL: URL) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, linkingItemAt srcURL: URL, to dstURL: URL) -> Bool { false }
    func fileManager(_ fileManager: FileManager, shouldProceedAfterError error: Error, removingItemAt URL: URL) -> Bool { false }

}

@main
@MainActor
enum MigrationInterruptionControls {
    typealias Fixture = MigrationPublicationControls
    static let fm = FileManager.default

    static func witnesses(_ root: URL) throws -> [String: Data] {
        let raw = try JSONSerialization.jsonObject(
            with: Data(contentsOf: root.appendingPathComponent("PAIR-WITNESSES.json"))
        ) as! [String: String]
        var result: [String: Data] = [:]
        for (key, value) in raw {
            guard let decoded = Data(base64Encoded: value) else {
                throw Fixture.Failure(message: "Invalid fixture witness")
            }
            result[key] = decoded
        }
        return result
    }

    static func prepare(_ root: URL) throws {
        try Fixture.require(geteuid() != 0, "Requires ordinary user")
        try Fixture.require(!fm.fileExists(atPath: root.path), "Fixture root must be new")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let incoming = Fixture.asset(.database, at: root.appendingPathComponent("legacy", isDirectory: true))
        let current = Fixture.asset(.database, at: root.appendingPathComponent("shared", isDirectory: true))
        try Fixture.makePayload(.database, at: incoming.payload, incoming: true)
        try Fixture.makePayload(.database, at: current.payload, incoming: false)
        try Fixture.makeMetadata(.database, asset: incoming)
        try Data("{previous-rejected-identity".utf8).write(to: current.metadata)
        let incomingPayload = try Data(contentsOf: incoming.payload)
        let previousPayload = try Data(contentsOf: current.payload)
        try Fixture.require(incomingPayload.count == previousPayload.count && incomingPayload != previousPayload,
                            "Require same-sized distinct real SQLite payloads")
        try Fixture.require(Fixture.valid(.database, incoming), "Incoming fixture invalid")
        try Fixture.require(!Fixture.valid(.database, current), "Prior identity must require migration")
        let settings = Data("Retain notes, bookmarks and settings across process termination".utf8)
        try settings.write(to: root.appendingPathComponent("shared/notes-bookmarks-settings"))
        let values: [String: Data] = [
            "incomingPayload": incomingPayload,
            "incomingMetadata": try Data(contentsOf: incoming.metadata),
            "previousPayload": previousPayload,
            "previousMetadata": try Data(contentsOf: current.metadata),
            "settings": settings
        ]
        try Fixture.object(values.mapValues { $0.base64EncodedString() },
                           at: root.appendingPathComponent("PAIR-WITNESSES.json"))
        try Fixture.emit(["status": "PASS_PREPARED_REAL_EQUAL_SIZE_DISTINCT_SQLITE",
                          "database_bytes": incomingPayload.count, "effective_uid": Int(geteuid())])
    }

    static func publishAndStop(_ root: URL) throws {
        let expected = try witnesses(root)
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let current = Fixture.asset(.database, at: shared)
        let delegate = StopBeforePayloadMove(
            destination: current.payload, metadata: current.metadata,
            expectedMetadata: expected["incomingMetadata"]!,
            checkpoint: root.appendingPathComponent("PUBLISH-CHECKPOINT.json")
        )
        ITorahSharedContainer.sharedRootOverride = shared
        fm.delegate = delegate
        withExtendedLifetime(delegate) {
            ITorahSharedContainer.migrateLegacyDataIfNeeded(
                profileID: "production", customLegacyRoots: [root.appendingPathComponent("legacy", isDirectory: true)]
            )
        }
        fm.delegate = nil
        throw Fixture.Failure(message: "Publication returned without the parent proving a stopped/killed checkpoint")
    }


    static func publishWithPreload(_ root: URL) throws {
        try Fixture.require(geteuid() != 0 && getenv("OTZ_INTERRUPT_DESTINATION") != nil
                            && getenv("OTZ_INTERRUPT_CHECKPOINT") != nil,
                            "Requires the bounded owned-child checkpoint environment")
        ITorahSharedContainer.sharedRootOverride = root.appendingPathComponent("shared", isDirectory: true)
        ITorahSharedContainer.migrateLegacyDataIfNeeded(
            profileID: "production", customLegacyRoots: [root.appendingPathComponent("legacy", isDirectory: true)]
        )
        throw Fixture.Failure(message: "Publication returned without a proven libc move checkpoint")
    }

    static func state(_ root: URL, expected: [String: Data]) -> [String: Bool] {
        let current = Fixture.asset(.database, at: root.appendingPathComponent("shared", isDirectory: true))
        let legacy = Fixture.asset(.database, at: root.appendingPathComponent("legacy", isDirectory: true))
        let retained = Fixture.asset(.database, at: root.appendingPathComponent("retained-unavailable-legacy", isDirectory: true))
        let observedLegacy = fm.fileExists(atPath: legacy.payload.path) ? legacy : retained
        return [
            "incoming_payload": (try? Data(contentsOf: current.payload)) == expected["incomingPayload"],
            "incoming_metadata": (try? Data(contentsOf: current.metadata)) == expected["incomingMetadata"],
            "destination_valid": Fixture.valid(.database, current),
            "legacy_payload_retained": (try? Data(contentsOf: observedLegacy.payload)) == expected["incomingPayload"],
            "legacy_metadata_retained": (try? Data(contentsOf: observedLegacy.metadata)) == expected["incomingMetadata"],
            "unrelated_state": (try? Data(contentsOf: root.appendingPathComponent("shared/notes-bookmarks-settings"))) == expected["settings"]
        ]
    }

    static func recoverAndRetry(_ root: URL) throws -> Int32 {
        let expected = try witnesses(root)
        let legacyRoot = root.appendingPathComponent("legacy", isDirectory: true)
        try Fixture.require(!fm.fileExists(atPath: legacyRoot.path), "Configured legacy root must be unavailable")
        ITorahSharedContainer.sharedRootOverride = root.appendingPathComponent("shared", isDirectory: true)
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        var passed = 0
        var failed = 0
        func report(_ name: String, _ details: [String: Bool]) throws {
            let success = details.values.allSatisfy { $0 }
            if success { passed += 1 } else { failed += 1 }
            try Fixture.emit(["case": name, "status": success ? "PASS" : "FAIL", "details": details,
                              "recovery_pid": Int(getpid()), "effective_uid": Int(geteuid())])
        }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: [legacyRoot])
        let first = state(root, expected: expected)
        try report("fresh_process_recovers_validated_pair_without_legacy_root", first)
        try Fixture.object(first, at: root.appendingPathComponent("RECOVERY-PHASE1.json"))
        try Data("ready".utf8).write(to: root.appendingPathComponent("READY-FOR-LEGACY-RETURN"))
        let gate = root.appendingPathComponent("LEGACY-RETURNED")
        let deadline = Date().addingTimeInterval(10)
        while !fm.fileExists(atPath: gate.path) && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        try Fixture.require(fm.fileExists(atPath: gate.path) && fm.fileExists(atPath: legacyRoot.path),
                            "Parent did not restore the owned legacy root within bound")
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: [legacyRoot])
        try report("same_recovery_process_retries_after_legacy_root_returns", state(root, expected: expected))
        try Fixture.emit(["passed": passed, "failed": failed, "skipped": 0,
                          "scope": "actual-27fa-owned-process-termination-and-fresh-recovery",
                          "native_ui": false, "power_loss_executed": false,
                          "interprocess_installer_race_executed": false])
        return failed == 0 ? 0 : 1
    }

    static func main() {
        do {
            try Fixture.require(CommandLine.arguments.count == 3, "Expected mode and private fixture root")
            let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
            switch CommandLine.arguments[1] {
            case "prepare": try prepare(root)
            case "publish": try publishAndStop(root)
            case "publish-preload": try publishWithPreload(root)
            case "recover": exit(try recoverAndRetry(root))
            default: throw Fixture.Failure(message: "Unknown mode")
            }
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED_HARNESS_OR_CHECKPOINT_FAILURE", "error": String(describing: error)])
            exit(2)
        }
    }
}
