import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Observe the original required validator without changing its result.
private final class ConstructedStateValidatorObservation: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    func observe() -> Bool {
        lock.lock(); calls += 1; lock.unlock()
        return true
    }
    var count: Int {
        lock.lock(); defer { lock.unlock() }; return calls
    }
}

@main
@MainActor
enum MigrationRecoveryConstructedControls {
    typealias Fixture = MigrationPublicationControls
    typealias Boundary = MigrationRecoveryBoundaryControls
    static let fm = FileManager.default
    enum Scenario: String {
        case retirement = "directory-retirement"
        case sameRoot = "same-root-only"
        case mixedRoots = "same-root-mixed"
        var original: Boundary.Scenario { self == .retirement ? .crossIndex : .published }
    }
    static func prepare(_ scenario: Scenario, root: URL) throws {
        try Boundary.prepare(scenario.original, root: root)
        let current = Fixture.asset(scenario.original.assetKind, at: root.appendingPathComponent("shared"))
        try fm.copyItem(at: current.payload, to: root.appendingPathComponent("retained-prepublication-previous"))
    }
    static func recover(_ scenario: Scenario, root: URL) throws -> Int32 {
        try Fixture.require(geteuid() != 0 && getenv("LD_PRELOAD") == nil,
                            "Recovery requires ordinary user and no instrumentation")
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let legacy = root.appendingPathComponent("legacy", isDirectory: true)
        let current = Fixture.asset(scenario.original.assetKind, at: shared)
        try Fixture.require(!fm.fileExists(atPath: legacy.path), "Legacy source must be unavailable")
        try Fixture.require(fm.fileExists(atPath: Boundary.pending(current).path), "Missing explicit constructed pending record")
        let expected = try Boundary.witnesses(root)
        let watcher = ConstructedStateValidatorObservation()
        ITorahSharedContainer.sharedRootOverride = shared
        defer {
            ITorahSharedContainer.sharedRootOverride = nil
            ITorahSharedContainer.databaseValidator = nil
            ITorahSharedContainer.searchIndexValidator = nil
        }
        if scenario == .retirement {
            ITorahSharedContainer.searchIndexValidator = { _, _ in watcher.observe() }
        } else {
            ITorahSharedContainer.databaseValidator = { _, _ in watcher.observe() }
        }
        let roots: [URL]
        switch scenario {
        case .retirement: roots = [legacy]
        case .sameRoot: roots = [shared]
        case .mixedRoots: roots = [shared, legacy]
        }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: roots)
        let recoveryValidatorCount = watcher.count
        ITorahSharedContainer.databaseValidator = nil
        ITorahSharedContainer.searchIndexValidator = nil
        var details = try Boundary.finalState(scenario.original, root: root, expected: expected)
        details["pending_record_retired"] = !fm.fileExists(atPath: Boundary.pending(current).path)
        details["original_recovery_validator_called_once"] = recoveryValidatorCount == 1
        let siblings = try fm.contentsOfDirectory(at: current.payload.deletingLastPathComponent(),
                                                 includingPropertiesForKeys: nil)
        details["owned_backup_retired"] = !siblings.contains {
            $0.lastPathComponent.hasPrefix(current.payload.lastPathComponent + ".migration-backup.")
        }
        details["previous_payload_bytes_retained_for_custody"] = Fixture.same(
            root.appendingPathComponent("retained-prepublication-previous"), try Boundary.decode(expected["previous"]))
        let success = details.values.allSatisfy { $0 }
        try Fixture.emit([
            "case": scenario.rawValue + "_constructed_state_recovers",
            "status": success ? "PASS" : "FAIL", "details": details,
            "pid": Int(getpid()), "effective_uid": Int(geteuid()),
            "recovery_validator_count": recoveryValidatorCount,
            "custom_legacy_roots": roots.map(\.path), "destination_root": shared.path
        ])
        try Fixture.emit([
            "passed": success ? 1 : 0, "failed": success ? 0 : 1, "skipped": 0,
            "constructed_state": true, "actual_process_interruption": false,
            "preload_or_interposition": false, "native_ui": false, "darwin_execution": false,
            "power_loss_execution": false,
            "scope": "Full production source and public recovery entrypoint; explicit test-authored pending record"
        ])
        return success ? 0 : 1
    }
    static func main() {
        do {
            try Fixture.require(CommandLine.arguments.count == 4, "Expected mode, scenario, root")
            guard let scenario = Scenario(rawValue: CommandLine.arguments[2]) else {
                throw Fixture.Failure(message: "Unknown constructed scenario")
            }
            let root = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
            switch CommandLine.arguments[1] {
            case "prepare": try prepare(scenario, root: root)
            case "recover": exit(try recover(scenario, root: root))
            default: throw Fixture.Failure(message: "Unknown constructed-state mode")
            }
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED", "error": String(describing: error),
                               "pid": Int(getpid()), "effective_uid": Int(geteuid())])
            exit(2)
        }
    }
}
