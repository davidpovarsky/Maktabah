import Foundation
import SQLite3
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Existing validator hook injects real staged-file disappearance only after
/// the complete production validator has checked SQLite/index metadata.
private final class StagedLoss: @unchecked Sendable {
    private let lock = NSLock()
    private var removed = false
    var triggered: Bool {
        lock.lock()
        defer { lock.unlock() }
        return removed
    }
    func validate(_ url: URL) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if !removed && url.lastPathComponent.contains(".migrating.") {
            try FileManager.default.removeItem(at: url)
            removed = true
        }
        return true
    }
}

@main
@MainActor
enum MigrationPublicationControls {
    struct Failure: Error { let message: String }
    struct Asset { let payload: URL; let metadata: URL }
    enum Kind: String { case database, otzaria, zayit, lexical }
    static let fm = FileManager.default
    static let profile = "production"

    static func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !value() { throw Failure(message: message) }
    }
    static func emit(_ value: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([10]))
    }
    static func object(_ value: [String: Any], at url: URL) throws {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]).write(to: url)
    }
    static func asset(_ kind: Kind, at root: URL) -> Asset {
        switch kind {
        case .database:
            let dir = OtzariaProfileStorage.applicationSupportRoot(base: root, component: .database, profileID: profile)
            return Asset(payload: dir.appendingPathComponent("seforim.db"),
                         metadata: dir.appendingPathComponent("seforim-installation.json"))
        case .otzaria:
            let dir = OtzariaProfileStorage.applicationSupportRoot(base: root, component: .otzariaSearch, profileID: profile)
            return Asset(payload: dir, metadata: dir.appendingPathComponent("otzaria_prebuilt_installation.json"))
        case .zayit:
            let dir = OtzariaProfileStorage.applicationSupportRoot(base: root, component: .zayitSearch, profileID: profile)
            return Asset(payload: dir.appendingPathComponent("zayit-search-index", isDirectory: true),
                         metadata: dir.appendingPathComponent("zayit-installation.json"))
        case .lexical:
            let dir = root.appendingPathComponent("Otzaria/SearchResources", isDirectory: true)
            return Asset(payload: dir.appendingPathComponent("lexical.db"),
                         metadata: dir.appendingPathComponent("lexical.db.release.json"))
        }
    }
    static func makePayload(_ kind: Kind, at url: URL, incoming: Bool) throws {
        let label = incoming ? "Incoming original legacy source" : "Previous shared source"
        if kind == .database || kind == .lexical {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var handle: OpaquePointer?
            try require(sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
                        "Cannot create owned SQLite fixture")
            guard let handle else { throw Failure(message: "Missing SQLite handle") }
            defer { sqlite3_close(handle) }
            let sql = """
            CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT);
            CREATE TABLE line(id INTEGER PRIMARY KEY, text TEXT);
            CREATE TABLE category(id INTEGER PRIMARY KEY);
            INSERT INTO book VALUES(1, '\(label)');
            INSERT INTO line VALUES(1, '\(label)');
            """
            try require(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK, "SQLite fixture creation failed")
        } else {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try object(["segments": [], "schema": []], at: url.appendingPathComponent("meta.json"))
            if kind == .zayit {
                try object(["schema_version": 2], at: url.appendingPathComponent("zayit-index-metadata.json"))
            }
            try Data(label.utf8).write(to: url.appendingPathComponent("fixture.store"))
        }
    }
    static func makeMetadata(_ kind: Kind, asset: Asset) throws {
        if kind == .database || kind == .lexical {
            let bytes = (try fm.attributesOfItem(atPath: asset.payload.path)[.size] as! NSNumber).int64Value
            if kind == .database {
                try object(["profileID": profile, "databaseFileSize": bytes], at: asset.metadata)
            } else {
                try object(["size": bytes], at: asset.metadata)
            }
        } else {
            try object(["profileID": profile], at: asset.metadata)
        }
    }
    static func valid(_ kind: Kind, _ asset: Asset) -> Bool {
        switch kind {
        case .database: return ITorahSharedContainer.isDatabaseValid(at: asset.payload, profileID: profile)
        case .otzaria: return ITorahSharedContainer.isOtzariaSearchValid(at: asset.payload, profileID: profile)
        case .zayit: return ITorahSharedContainer.isZayitSearchValid(at: asset.payload, profileID: profile)
        case .lexical: return ITorahSharedContainer.isLexicalDatabaseValid(at: asset.payload)
        }
    }
    static func snapshot(_ url: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        func visit(_ current: URL, _ path: String) throws {
            let type = try fm.attributesOfItem(atPath: current.path)[.type] as? FileAttributeType
            if type == .typeDirectory {
                result[path + "/"] = Data()
                for child in try fm.contentsOfDirectory(at: current, includingPropertiesForKeys: nil) {
                    try visit(child, path + "/" + child.lastPathComponent)
                }
            } else {
                result[path] = try Data(contentsOf: current)
            }
        }
        try visit(url, "")
        return result
    }
    static func same(_ path: URL, _ expected: [String: Data]) -> Bool {
        (try? snapshot(path)) == expected
    }
    static func run(_ scenario: String, root: URL) throws -> Int32 {
        try require(geteuid() != 0, "Filesystem-denial controls require an ordinary non-root user")
        guard let kind = Kind(rawValue: String(scenario.split(separator: "-")[0])) else {
            throw Failure(message: "Unknown scenario")
        }
        let obstruction = scenario.hasSuffix("metadata-obstruction")
        try require(!fm.fileExists(atPath: root.path), "Fixture root already exists")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let legacyRoot = root.appendingPathComponent("legacy", isDirectory: true)
        let sharedRoot = root.appendingPathComponent("shared", isDirectory: true)
        try fm.createDirectory(at: sharedRoot, withIntermediateDirectories: true)
        ITorahSharedContainer.sharedRootOverride = sharedRoot
        defer {
            ITorahSharedContainer.sharedRootOverride = nil
            ITorahSharedContainer.databaseValidator = nil
            ITorahSharedContainer.searchIndexValidator = nil
            ITorahSharedContainer.zayitIndexValidator = nil
            ITorahSharedContainer.lexicalValidator = nil
        }
        let incoming = asset(kind, at: legacyRoot)
        let current = asset(kind, at: sharedRoot)
        try makePayload(kind, at: incoming.payload, incoming: true)
        try makePayload(kind, at: current.payload, incoming: false)
        try makeMetadata(kind, asset: incoming)
        let previousInvalidMetadata = Data("{previous-invalid-identity".utf8)
        let protectedChild = current.metadata.appendingPathComponent("owned-protected", isDirectory: true)
        var provenRemovalError: [String: Any] = [:]
        if obstruction {
            try fm.createDirectory(at: protectedChild, withIntermediateDirectories: true)
            try Data("Retained prior metadata obstacle".utf8)
                .write(to: protectedChild.appendingPathComponent("sentinel"))
            try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: protectedChild.path)
            do {
                try fm.removeItem(at: current.metadata)
                throw Failure(message: "Fixture remove unexpectedly succeeded")
            } catch let error as NSError {
                try require(fm.fileExists(atPath: protectedChild.appendingPathComponent("sentinel").path),
                            "Denial fixture was removed; ordinary-user precondition failed")
                provenRemovalError = ["domain": error.domain, "code": error.code]
            }
            let probe = current.payload.deletingLastPathComponent().appendingPathComponent("owned-rename-probe")
            let movedProbe = probe.appendingPathExtension("moved")
            try Data("Parent permits replacement".utf8).write(to: probe)
            try fm.moveItem(at: probe, to: movedProbe)
            try fm.removeItem(at: movedProbe)
        } else {
            try previousInvalidMetadata.write(to: current.metadata)
        }
        try require(valid(kind, incoming), "Incoming real payload/metadata must validate")
        try require(!valid(kind, current), "Previous invalid identity must require migration")
        let incomingPayload = try snapshot(incoming.payload)
        let incomingMetadata = try snapshot(incoming.metadata)
        let previousPayload = try snapshot(current.payload)
        let previousMetadata = try snapshot(current.metadata)
        try require(previousPayload != incomingPayload, "Payload bytes must differ")
        // These snapshots retain exact fixture witnesses even when the baseline loses a destination.
        try object(["previousPayload": previousPayload.mapValues { $0.base64EncodedString() },
                    "previousMetadata": previousMetadata.mapValues { $0.base64EncodedString() },
                    "incomingPayload": incomingPayload.mapValues { $0.base64EncodedString() },
                    "incomingMetadata": incomingMetadata.mapValues { $0.base64EncodedString() }],
                   at: root.appendingPathComponent("ORIGINAL-PAIR-WITNESSES.json"))
        let settings = sharedRoot.appendingPathComponent("notes-bookmarks-settings")
        let settingsBytes = Data("Unrelated user state remains byte-identical".utf8)
        try settingsBytes.write(to: settings)
        let fault = StagedLoss()
        if !obstruction {
            switch kind {
            case .database: ITorahSharedContainer.databaseValidator = { url, _ in try fault.validate(url) }
            case .otzaria: ITorahSharedContainer.searchIndexValidator = { url, _ in try fault.validate(url) }
            case .zayit: ITorahSharedContainer.zayitIndexValidator = { url, _ in try fault.validate(url) }
            case .lexical: ITorahSharedContainer.lexicalValidator = { url in try fault.validate(url) }
            }
        }
        var passed = 0
        var failed = 0
        func check(_ suffix: String, _ details: [String: Bool]) throws {
            let ok = details.values.allSatisfy { $0 }
            if ok { passed += 1 } else { failed += 1 }
            try emit(["case": scenario + "." + suffix, "status": ok ? "PASS" : "FAIL",
                      "details": details, "effective_uid": Int(geteuid())])
        }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: profile, customLegacyRoots: [legacyRoot])
        try check("real_filesystem_fault_proven", ["fault_observed": obstruction ? !provenRemovalError.isEmpty : fault.triggered])
        try emit(["scenario": scenario, "phase": "first_attempt", "removal_error": provenRemovalError,
                  "staged_payload_disappearance_observed": fault.triggered,
                  "destination_valid": valid(kind, current)])
        try check("failure_preserves_previous_pair_and_sources", [
            "previous_payload": same(current.payload, previousPayload),
            "previous_metadata": same(current.metadata, previousMetadata),
            "legacy_payload": same(incoming.payload, incomingPayload),
            "legacy_metadata": same(incoming.metadata, incomingMetadata),
            "unrelated_state": (try? Data(contentsOf: settings)) == settingsBytes
        ])
        if obstruction {
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: protectedChild.path)
            try fm.removeItem(at: current.metadata)
            // Remove the filesystem impediment while leaving a rejected identity
            // so the retry must migrate the original matching pair.
            try previousInvalidMetadata.write(to: current.metadata)
        }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: profile, customLegacyRoots: [legacyRoot])
        let leftovers = (try fm.subpathsOfDirectory(atPath: sharedRoot.path)).filter {
            $0.contains(".migrating.") || $0.contains(".migration-backup.")
        }
        try check("same_process_retry_recovers_pair_and_sources", [
            "incoming_payload": same(current.payload, incomingPayload),
            "incoming_metadata": same(current.metadata, incomingMetadata),
            "destination_valid": valid(kind, current),
            "legacy_payload": same(incoming.payload, incomingPayload),
            "legacy_metadata": same(incoming.metadata, incomingMetadata),
            "unrelated_state": (try? Data(contentsOf: settings)) == settingsBytes,
            "no_staging_or_rollback_leftovers": leftovers.isEmpty
        ])
        try emit(["scenario": scenario, "passed": passed, "failed": failed, "skipped": 0,
                  "scope": "whole-original-storage-real-filesystem-exception-and-retry",
                  "fixtures_retained": root.path, "sqlite_version": String(cString: sqlite3_libversion()),
                  "ui_acceptance": false, "index_engine_acceptance": false,
                  "darwin_crossprocess_locking_executed": false, "process_crash_executed": false])
        return failed == 0 ? 0 : 1
    }
    static func main() {
        do {
            try require(CommandLine.arguments.count == 3, "Expected scenario and new fixture directory")
            exit(try run(CommandLine.arguments[1], root: URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)))
        } catch {
            try? emit(["status": "FIXTURE_ERROR_NOT_ACCEPTED", "error": String(describing: error)])
            exit(2)
        }
    }
}
