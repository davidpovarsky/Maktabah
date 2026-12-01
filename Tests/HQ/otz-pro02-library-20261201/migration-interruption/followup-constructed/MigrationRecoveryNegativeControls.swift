import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

private final class NegativeValidatorObservation: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    func observe() -> Bool {
        lock.lock(); calls += 1; lock.unlock(); return true
    }
    var count: Int { lock.lock(); defer { lock.unlock() }; return calls }
}

@main
@MainActor
enum MigrationRecoveryNegativeControls {
    typealias Fixture = MigrationPublicationControls
    typealias Boundary = MigrationRecoveryBoundaryControls
    static let fm = FileManager.default
    enum Scenario: String {
        case unknownBackup = "directory-unknown-backup"
        case invalidCanonical = "directory-invalid-canonical"
        case noJournal = "same-root-no-journal"
        var original: Boundary.Scenario { self == .noJournal ? .published : .crossIndex }
    }
    static func prepare(_ scenario: Scenario, root: URL) throws {
        try Boundary.prepare(scenario.original, root: root)
        let current = Fixture.asset(scenario.original.assetKind, at: root.appendingPathComponent("shared"))
        try fm.copyItem(at: current.payload, to: root.appendingPathComponent("retained-prepublication-previous"))
    }
    static func recover(_ scenario: Scenario, root: URL) throws -> Int32 {
        try Fixture.require(geteuid() != 0 && getenv("LD_PRELOAD") == nil, "Ordinary user without instrumentation required")
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let legacy = root.appendingPathComponent("legacy", isDirectory: true)
        let current = Fixture.asset(scenario.original.assetKind, at: shared)
        let expected = try Boundary.witnesses(root)
        try Fixture.require(!fm.fileExists(atPath: legacy.path), "Original source must be unavailable")
        let before = try Fixture.snapshot(shared)
        let pendingBefore = try? Data(contentsOf: Boundary.pending(current))
        try Fixture.require((pendingBefore == nil) == (scenario == .noJournal), "Unexpected negative phase record")
        let watcher = NegativeValidatorObservation()
        ITorahSharedContainer.sharedRootOverride = shared
        ITorahSharedContainer.databaseValidator = { _, _ in watcher.observe() }
        ITorahSharedContainer.searchIndexValidator = { _, _ in watcher.observe() }
        defer {
            ITorahSharedContainer.sharedRootOverride = nil
            ITorahSharedContainer.databaseValidator = nil
            ITorahSharedContainer.searchIndexValidator = nil
        }
        let roots = scenario == .noJournal ? [shared] : [legacy]
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: roots)
        let count = watcher.count
        ITorahSharedContainer.databaseValidator = nil
        ITorahSharedContainer.searchIndexValidator = nil
        var details: [String: Bool] = [
            "all_shared_bytes_and_directory_members_retained": Fixture.same(shared, before),
            "pending_record_exact_or_remains_absent": (try? Data(contentsOf: Boundary.pending(current))) == pendingBefore,
            "legacy_originals_retained": Fixture.same(root.appendingPathComponent("retained-unavailable-legacy"),
                                                     try Boundary.decode(expected["legacy"])),
            "previous_payload_bytes_retained": Fixture.same(root.appendingPathComponent("retained-prepublication-previous"),
                                                           try Boundary.decode(expected["previous"])),
            "no_successful_validator_hook": count == 0
        ]
        switch scenario {
        case .unknownBackup:
            details["original_validator_still_accepts_incoming"] = Fixture.valid(.otzaria, current)
        case .invalidCanonical:
            details["original_validator_rejects_corrupted_candidate"] = !Fixture.valid(.otzaria, current)
        case .noJournal:
            let siblings = try fm.contentsOfDirectory(at: current.payload.deletingLastPathComponent(),
                                                     includingPropertiesForKeys: nil)
            details["owned_staging_marker_not_cleaned"] = siblings.contains {
                $0.lastPathComponent.hasPrefix("seforim.db.migrating.")
            }
        }
        let success = details.values.allSatisfy { $0 }
        try Fixture.emit([
            "case": scenario.rawValue + "_constructed_negative_preserves_state",
            "status": success ? "PASS" : "FAIL", "details": details,
            "pid": Int(getpid()), "effective_uid": Int(geteuid()),
            "successful_validator_hook_count": count,
            "custom_legacy_roots": roots.map(\.path)
        ])
        try Fixture.emit([
            "passed": success ? 1 : 0, "failed": success ? 0 : 1, "skipped": 0,
            "constructed_state": true, "actual_process_interruption": false,
            "preload_or_interposition": false, "native_ui": false, "darwin_execution": false,
            "scope": "Complete source; strict unknown-object, invalid-candidate, and no-journal boundaries"
        ])
        return success ? 0 : 1
    }
    static func main() {
        do {
            try Fixture.require(CommandLine.arguments.count == 4, "Expected mode, scenario, root")
            guard let scenario = Scenario(rawValue: CommandLine.arguments[2]) else {
                throw Fixture.Failure(message: "Unknown constructed negative")
            }
            let root = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
            switch CommandLine.arguments[1] {
            case "prepare": try prepare(scenario, root: root)
            case "recover": exit(try recover(scenario, root: root))
            default: throw Fixture.Failure(message: "Unknown negative control mode")
            }
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED", "error": String(describing: error),
                               "pid": Int(getpid()), "effective_uid": Int(geteuid())])
            exit(2)
        }
    }
}
