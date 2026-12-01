import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Uses an existing validator hook only to observe the retained index candidate
/// after database migration/cleanup has run and before index publication.
private final class IndexRecoveryObservation: @unchecked Sendable {
    private let lock = NSLock()
    private let candidate: URL
    private let pending: URL
    private let pendingBytes: Data
    private let expected: [String: Data]
    private let database: URL
    private let databaseBytes: Data
    private var value: [String: Bool] = ["observed_after_database_cleanup": false]

    init(candidate: URL, pending: URL, pendingBytes: Data, expected: [String: Data],
         database: URL, databaseBytes: Data) {
        self.candidate = candidate; self.pending = pending; self.pendingBytes = pendingBytes
        self.expected = expected; self.database = database; self.databaseBytes = databaseBytes
    }
    private func snapshot(_ url: URL) throws -> [String: Data] {
        var output: [String: Data] = [:]
        func visit(_ current: URL, _ relative: String) throws {
            let fm = FileManager.default
            let type = try fm.attributesOfItem(atPath: current.path)[.type] as? FileAttributeType
            if type == .typeDirectory {
                output[relative + "/"] = Data()
                for child in try fm.contentsOfDirectory(at: current, includingPropertiesForKeys: nil) {
                    try visit(child, relative + "/" + child.lastPathComponent)
                }
            } else { output[relative] = try Data(contentsOf: current) }
        }
        try visit(url, "")
        return output
    }
    func observe(_ url: URL) -> Bool {
        guard url.standardizedFileURL == candidate.standardizedFileURL else { return true }
        let details: [String: Bool] = [
            "observed_after_database_cleanup": true,
            "index_candidate_exact": (try? snapshot(candidate)) == expected,
            "index_pending_record_exact": (try? Data(contentsOf: pending)) == pendingBytes,
            "database_unchanged": (try? Data(contentsOf: database)) == databaseBytes
        ]
        lock.lock(); value = details; lock.unlock()
        return true
    }
    var details: [String: Bool] {
        lock.lock(); defer { lock.unlock() }; return value
    }
}

@main
@MainActor
enum MigrationRecoveryBoundaryControls {
    typealias Fixture = MigrationPublicationControls
    static let fm = FileManager.default
    enum Scenario: String {
        case published = "database-already-published"
        case absent = "database-legacy-metadata-absent"
        case crossIndex = "cross-index-database-cleanup"
        case malformed = "record-malformed"
        case version = "record-version"
        case kind = "record-kind"
        case profile = "record-profile"
        case unsafeName = "record-unsafe-name"
        case payloadConflict = "record-payload-conflict"
        case metadataConflict = "record-metadata-conflict"
        case incompletePrior = "published-incomplete-prior"
        var assetKind: Fixture.Kind { self == .crossIndex ? .otzaria : .database }
        var needsRepair: Bool {
            self != .published && self != .absent && self != .crossIndex
        }
    }
    static func encode(_ snapshot: [String: Data]) -> [String: String] {
        snapshot.mapValues { $0.base64EncodedString() }
    }
    static func decode(_ value: Any?) throws -> [String: Data] {
        guard let value = value as? [String: String] else { throw Fixture.Failure(message: "Missing snapshot") }
        var output: [String: Data] = [:]
        for (key, encoded) in value {
            guard let data = Data(base64Encoded: encoded) else { throw Fixture.Failure(message: "Invalid witness") }
            output[key] = data
        }
        return output
    }
    static func witnesses(_ root: URL) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("WITNESSES.json"))) as! [String: Any]
    }
    static func pending(_ asset: Fixture.Asset) -> URL {
        asset.payload.appendingPathExtension("migration-pending.json")
    }
    static func prepare(_ scenario: Scenario, root: URL) throws {
        try Fixture.require(geteuid() != 0 && !fm.fileExists(atPath: root.path), "Requires a new ordinary-user fixture")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let legacy = root.appendingPathComponent("legacy", isDirectory: true)
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let incoming = Fixture.asset(scenario.assetKind, at: legacy)
        let current = Fixture.asset(scenario.assetKind, at: shared)
        try Fixture.makePayload(scenario.assetKind, at: incoming.payload, incoming: true)
        try Fixture.makePayload(scenario.assetKind, at: current.payload, incoming: false)
        if scenario != .absent { try Fixture.makeMetadata(scenario.assetKind, asset: incoming) }
        try Data("{previous-rejected-identity".utf8).write(to: current.metadata)
        try Fixture.require(Fixture.valid(scenario.assetKind, incoming), "Incoming candidate must validate")
        try Fixture.require(!Fixture.valid(scenario.assetKind, current), "Previous fixture must need migration")
        if scenario == .crossIndex {
            let db = Fixture.asset(.database, at: shared)
            try Fixture.makePayload(.database, at: db.payload, incoming: true)
            try Fixture.makeMetadata(.database, asset: db)
        }
        let settings = Data("Preserve unrelated notes and settings".utf8)
        try settings.write(to: shared.appendingPathComponent("notes-bookmarks-settings"))
        let unrelated = shared.appendingPathComponent("Otzaria/unrelated.migrating.keep")
        try Data("Unrelated file must survive narrow cleanup".utf8).write(to: unrelated)
        try Data("Never follow record traversal".utf8).write(to: root.appendingPathComponent("outside-sentinel"))
        var value: [String: Any] = [
            "scenario": scenario.rawValue,
            "incoming": encode(try Fixture.snapshot(incoming.payload)),
            "previous": encode(try Fixture.snapshot(current.payload)),
            "legacy": encode(try Fixture.snapshot(legacy)),
            "settings": settings.base64EncodedString(),
            "unrelated": try Data(contentsOf: unrelated).base64EncodedString(),
            "outside": try Data(contentsOf: root.appendingPathComponent("outside-sentinel")).base64EncodedString(),
            "previousMetadata": try Data(contentsOf: current.metadata).base64EncodedString()
        ]
        if let data = try? Data(contentsOf: incoming.metadata) { value["incomingMetadata"] = data.base64EncodedString() }
        if scenario == .crossIndex {
            let db = Fixture.asset(.database, at: shared)
            value["database"] = try Data(contentsOf: db.payload).base64EncodedString()
            value["databaseMetadata"] = try Data(contentsOf: db.metadata).base64EncodedString()
        }
        try Fixture.object(value, at: root.appendingPathComponent("WITNESSES.json"))
        try Fixture.emit(["status": "PREPARED_REAL_FILES", "scenario": scenario.rawValue, "effective_uid": Int(geteuid())])
    }
    static func publish(_ root: URL) throws {
        try Fixture.require(getenv("OTZ_INTERRUPT_DESTINATION") != nil && getenv("OTZ_INTERRUPT_PHASE") != nil,
                            "Missing private checkpoint environment")
        ITorahSharedContainer.sharedRootOverride = root.appendingPathComponent("shared", isDirectory: true)
        ITorahSharedContainer.migrateLegacyDataIfNeeded(
            profileID: "production", customLegacyRoots: [root.appendingPathComponent("legacy", isDirectory: true)]
        )
        throw Fixture.Failure(message: "Publisher returned without the owned parent checkpoint")
    }
    static func finalState(_ scenario: Scenario, root: URL, expected: [String: Any]) throws -> [String: Bool] {
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let current = Fixture.asset(scenario.assetKind, at: shared)
        let incoming = try decode(expected["incoming"])
        let legacy = try decode(expected["legacy"])
        let expectedMetadata = (expected["incomingMetadata"] as? String).flatMap({ Data(base64Encoded: $0) })
        let metadataMatches = expectedMetadata.map { (try? Data(contentsOf: current.metadata)) == $0 }
            ?? !fm.fileExists(atPath: current.metadata.path)
        let source = root.appendingPathComponent("retained-unavailable-legacy", isDirectory: true)
        return [
            "incoming_payload_exact": Fixture.same(current.payload, incoming),
            "incoming_metadata_exact_or_absent": metadataMatches,
            "original_validator_accepts": Fixture.valid(scenario.assetKind, current),
            "legacy_originals_retained": Fixture.same(source, legacy),
            "settings_retained": (try? Data(contentsOf: shared.appendingPathComponent("notes-bookmarks-settings")))
                == (expected["settings"] as? String).flatMap({ Data(base64Encoded: $0) }),
            "unrelated_staging_name_retained": (try? Data(contentsOf: shared.appendingPathComponent("Otzaria/unrelated.migrating.keep")))
                == (expected["unrelated"] as? String).flatMap({ Data(base64Encoded: $0) }),
            "outside_sentinel_retained": (try? Data(contentsOf: root.appendingPathComponent("outside-sentinel")))
                == (expected["outside"] as? String).flatMap({ Data(base64Encoded: $0) })
        ]
    }
    static func recovery(_ scenario: Scenario, root: URL) throws -> Int32 {
        try Fixture.require(getenv("LD_PRELOAD") == nil, "Recovery must not use checkpoint interposition")
        let expected = try witnesses(root)
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let legacy = root.appendingPathComponent("legacy", isDirectory: true)
        try Fixture.require(!fm.fileExists(atPath: legacy.path), "Configured legacy source must be unavailable")
        let current = Fixture.asset(scenario.assetKind, at: shared)
        let before = try Fixture.snapshot(shared)
        let outsideBefore = try Data(contentsOf: root.appendingPathComponent("outside-sentinel"))
        var observation: IndexRecoveryObservation?
        if scenario == .crossIndex {
            let record = try JSONSerialization.jsonObject(with: Data(contentsOf: pending(current))) as! [String: Any]
            let stage = current.payload.deletingLastPathComponent().appendingPathComponent(record["stagedPayloadName"] as! String)
            let database = Fixture.asset(.database, at: shared)
            let watcher = IndexRecoveryObservation(candidate: stage, pending: pending(current),
                pendingBytes: try Data(contentsOf: pending(current)), expected: try decode(expected["incoming"]),
                database: database.payload, databaseBytes: Data(base64Encoded: expected["database"] as! String)!)
            observation = watcher
            ITorahSharedContainer.searchIndexValidator = { url, _ in watcher.observe(url) }
        }
        ITorahSharedContainer.sharedRootOverride = shared
        defer {
            ITorahSharedContainer.sharedRootOverride = nil
            ITorahSharedContainer.searchIndexValidator = nil
        }
        var passed = 0; var failed = 0
        func report(_ name: String, _ details: [String: Bool]) throws {
            let success = details.values.allSatisfy { $0 }
            if success { passed += 1 } else { failed += 1 }
            try Fixture.emit(["case": name, "status": success ? "PASS" : "FAIL", "details": details,
                              "pid": Int(getpid()), "effective_uid": Int(geteuid())])
        }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: [legacy])
        if scenario.needsRepair {
            try report(scenario.rawValue + "_preserves_unresolved_state", [
                "all_shared_bytes_unchanged": Fixture.same(shared, before),
                "outside_sentinel_unchanged": (try? Data(contentsOf: root.appendingPathComponent("outside-sentinel"))) == outsideBefore,
                "record_retained": fm.fileExists(atPath: pending(current).path)
            ])
            try Data("ready".utf8).write(to: root.appendingPathComponent("READY-FOR-REPAIR"))
            let repaired = root.appendingPathComponent("REPAIRED")
            let deadline = Date().addingTimeInterval(10)
            while !fm.fileExists(atPath: repaired.path) && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            try Fixture.require(fm.fileExists(atPath: repaired.path), "Owned fault was not repaired within bound")
            ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: [legacy])
            var details = try finalState(scenario, root: root, expected: expected)
            details["pending_record_retired"] = !fm.fileExists(atPath: pending(current).path)
            try report(scenario.rawValue + "_retries_after_exact_repair", details)
        } else {
            if scenario == .crossIndex {
                try report("cross_index_survives_database_cleanup", observation!.details)
            } else {
                try report(scenario.rawValue + "_recovers_exact_pair", try finalState(scenario, root: root, expected: expected))
            }
            var details = try finalState(scenario, root: root, expected: expected)
            details["pending_record_retired"] = !fm.fileExists(atPath: pending(current).path)
            let names = try fm.contentsOfDirectory(atPath: current.payload.deletingLastPathComponent().path)
            details["owned_backups_retired"] = !names.contains {
                $0.hasPrefix(current.payload.lastPathComponent + ".migration-backup.")
                    || $0.hasPrefix(current.metadata.lastPathComponent + ".migration-backup.")
            }
            try report(scenario.rawValue + "_cleans_only_completed_transaction", details)
        }
        try Fixture.emit(["passed": passed, "failed": failed, "skipped": 0, "scenario": scenario.rawValue,
                          "native_ui": false, "native_index_engine": false, "power_loss": false,
                          "preload_in_recovery": false])
        return failed == 0 ? 0 : 1
    }
    static func main() {
        do {
            try Fixture.require(CommandLine.arguments.count == 4, "Expected mode, scenario and private fixture root")
            guard let scenario = Scenario(rawValue: CommandLine.arguments[2]) else {
                throw Fixture.Failure(message: "Unknown scenario")
            }
            let root = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
            switch CommandLine.arguments[1] {
            case "prepare": try prepare(scenario, root: root)
            case "publish": try publish(root)
            case "recover": exit(try recovery(scenario, root: root))
            default: throw Fixture.Failure(message: "Unknown mode")
            }
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED_BOUNDARY_HARNESS", "error": String(describing: error)])
            exit(2)
        }
    }
}
