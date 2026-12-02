import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Three additional adapter controls; reuse the original small filesystem
/// fixtures and the whole production journal. No original scenario is rerun.
/// Constructed pending states are not an actual process crash or real corpus.
@main
@MainActor
enum ZayitPublicationControls {
    typealias Fixture = MigrationPublicationControls
    static let fm = FileManager.default
    static let previousMetadata = Data("{\n  \"profileID\":\"production\", \"future\":{\"previous\":[1,2]}\n}\n".utf8)
    static let incomingMetadata = Data("{\n  \"profileID\":\"production\", \"future\":{\"incoming\":[3,4]}\n}\n".utf8)

    struct State {
        let shared: URL
        let current: Fixture.Asset
        let installing: URL
        let previous: [String: Data]
        let incoming: [String: Data]
    }

    struct Pending {
        let record: URL
        let staged: URL
        let retainedMetadata: URL
        let payloadBackup: URL
        let metadataBackup: URL
    }

    static func prepare(_ root: URL) throws -> State {
        try Fixture.require(!fm.fileExists(atPath: root.path), "Fixture root must be new")
        let shared = root.appendingPathComponent("shared", isDirectory: true)
        let current = Fixture.asset(.zayit, at: shared)
        let installing = current.payload.appendingPathExtension("installing")
        try Fixture.makePayload(.zayit, at: current.payload, incoming: false)
        try previousMetadata.write(to: current.metadata)
        try Fixture.makePayload(.zayit, at: installing, incoming: true)
        return State(shared: shared, current: current, installing: installing,
                     previous: try Fixture.snapshot(current.payload), incoming: try Fixture.snapshot(installing))
    }

    /// This test-authored record uses actual local filesystem identities. It is
    /// explicitly not evidence that a product process was interrupted.
    static func constructPending(_ state: State, metadataPublished: Bool) throws -> Pending {
        func identity(_ url: URL) throws -> [String: Any] {
            let a = try fm.attributesOfItem(atPath: url.path)
            guard let type = a[.type] as? FileAttributeType,
                  let device = a[.systemNumber] as? NSNumber,
                  let inode = a[.systemFileNumber] as? NSNumber,
                  let size = a[.size] as? NSNumber else {
                throw Fixture.Failure(message: "Missing actual filesystem identity")
            }
            return ["device": device.uint64Value, "inode": inode.uint64Value,
                    "type": type.rawValue, "size": size.uint64Value]
        }
        let suffix = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
        let transaction = UUID().uuidString
        let staged = state.current.payload.appendingPathExtension("migrating.\(suffix)")
        let retained = state.current.metadata.appendingPathExtension("migrating.\(suffix)")
        let payloadBackup = state.current.payload.appendingPathExtension("migration-backup.\(transaction)")
        let metadataBackup = state.current.metadata.appendingPathExtension("migration-backup.\(transaction)")
        let record = state.current.payload.appendingPathExtension("migration-pending.json")
        try fm.moveItem(at: state.installing, to: staged)
        try incomingMetadata.write(to: retained)
        try Fixture.object([
            "version": 1, "kind": "zayitInstallation", "profileID": Fixture.profile,
            "transactionID": transaction,
            "destinationPayloadName": state.current.payload.lastPathComponent,
            "destinationMetadataName": state.current.metadata.lastPathComponent,
            "stagedPayloadName": staged.lastPathComponent,
            "stagedMetadataName": retained.lastPathComponent,
            "payloadBackupName": payloadBackup.lastPathComponent,
            "metadataBackupName": metadataBackup.lastPathComponent,
            "incomingPayload": try identity(staged), "incomingMetadata": try identity(retained),
            "previousPayload": try identity(state.current.payload),
            "previousMetadata": try identity(state.current.metadata)
        ], at: record)
        if metadataPublished {
            try fm.moveItem(at: state.current.payload, to: payloadBackup)
            try fm.moveItem(at: state.current.metadata, to: metadataBackup)
            try incomingMetadata.write(to: state.current.metadata, options: .atomic)
        }
        return Pending(record: record, staged: staged, retainedMetadata: retained,
                       payloadBackup: payloadBackup, metadataBackup: metadataBackup)
    }

    /// A fixture-only validator proves callback/error routing. The production
    /// caller supplies its unchanged full Zayit package validator instead.
    static func validator(expectedMetadata: Data, expectedStore: Data) -> (URL, Data) throws -> Void {
        { candidate, metadata in
            guard metadata == expectedMetadata,
                  try Data(contentsOf: candidate.appendingPathComponent("fixture.store")) == expectedStore else {
                throw NSError(domain: "ZayitPublicationFixture.Validation", code: 41)
            }
        }
    }

    static func publishExactPair(root: URL) throws {
        let state = try prepare(root)
        ITorahSharedContainer.sharedRootOverride = state.shared
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        let validate = validator(expectedMetadata: incomingMetadata,
                                 expectedStore: try Data(contentsOf: state.installing.appendingPathComponent("fixture.store")))
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(Fixture.profile)") {
            try ITorahSharedContainer.publishZayitInstallationUnderLock(
                state.installing, to: state.current.payload, manifestData: incomingMetadata,
                destinationMetadata: state.current.metadata, profileID: Fixture.profile,
                validateInstallation: validate
            )
        }
        try Fixture.require(Fixture.same(state.current.payload, state.incoming), "Installer bridge lost incoming payload")
        try Fixture.require(Data(contentsOf: state.current.metadata) == incomingMetadata,
                            "Installer bridge reconstructed or lost exact sidecar bytes")
        let children = try fm.contentsOfDirectory(at: state.current.payload.deletingLastPathComponent(),
                                                 includingPropertiesForKeys: nil)
        try Fixture.require(!children.contains(where: { $0.lastPathComponent.contains(".migration")
                            || $0.lastPathComponent.contains(".migrating.")
                            || $0.lastPathComponent.hasSuffix(".installing") }), "Completed installer journal did not retire")
    }

    static func installerAuthoritySurvivesLegacyRecovery(root: URL) throws {
        let state = try prepare(root)
        let pending = try constructPending(state, metadataPublished: false)
        let recordBytes = try Data(contentsOf: pending.record)
        ITorahSharedContainer.sharedRootOverride = state.shared
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: Fixture.profile, customLegacyRoots: [state.shared])
        try Fixture.require(Fixture.same(state.current.payload, state.previous)
                            && Fixture.same(pending.staged, state.incoming), "Legacy migration consumed installer authority")
        try Fixture.require(Data(contentsOf: pending.record) == recordBytes
                            && Data(contentsOf: state.current.metadata) == previousMetadata,
                            "Legacy migration changed the installer record or old manifest")
        let validate = validator(expectedMetadata: incomingMetadata,
                                 expectedStore: try Data(contentsOf: pending.staged.appendingPathComponent("fixture.store")))
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(Fixture.profile)") {
            try ITorahSharedContainer.recoverZayitPublicationUnderLock(
                profileID: Fixture.profile, destinationPayload: state.current.payload,
                destinationMetadata: state.current.metadata, validateInstallation: validate
            )
        }
        try Fixture.require(Fixture.same(state.current.payload, state.incoming)
                            && Data(contentsOf: state.current.metadata) == incomingMetadata,
                            "Explicit installer recovery did not restore the matching incoming pair")
        try Fixture.require(!fm.fileExists(atPath: pending.record.path), "Recovered installer record did not retire")
    }

    static func invalidIncomingRestoresExactPreviousPair(root: URL) throws {
        let state = try prepare(root)
        let pending = try constructPending(state, metadataPublished: true)
        ITorahSharedContainer.sharedRootOverride = state.shared
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        var observed: NSError?
        do {
            try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(Fixture.profile)") {
                try ITorahSharedContainer.recoverZayitPublicationUnderLock(
                    profileID: Fixture.profile, destinationPayload: state.current.payload,
                    destinationMetadata: state.current.metadata,
                    validateInstallation: { _, _ in
                        throw NSError(domain: "ZayitPublicationFixture.OriginalValidator", code: 71)
                    }
                )
            }
        } catch { observed = error as NSError }
        try Fixture.require(observed?.domain == "ZayitPublicationFixture.OriginalValidator" && observed?.code == 71,
                            "Original installer validation error was swallowed")
        try Fixture.require(Fixture.same(state.current.payload, state.previous)
                            && Data(contentsOf: state.current.metadata) == previousMetadata,
                            "Interrupted installer failed to restore BOTH original payload and manifest bytes")
        try Fixture.require(Fixture.same(pending.staged, state.incoming)
                            && Data(contentsOf: pending.retainedMetadata) == incomingMetadata
                            && fm.fileExists(atPath: pending.record.path),
                            "Rejected candidate or its authoritative record was discarded")
    }

    static func main() {
        do {
            let arguments = CommandLine.arguments
            try Fixture.require((arguments.count == 2 || (arguments.count == 4 && arguments[2] == "--case"))
                                && geteuid() != 0,
                                "Expected a new fixture root, optional --case selector, and an ordinary user")
            let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            try Fixture.require(!fm.fileExists(atPath: root.path), "Refuse an existing fixture root")
            let availableCases: [(String, (URL) throws -> Void)] = [
                ("installer_bridge_publishes_exact_pair", { try publishExactPair(root: $0) }),
                ("installer_record_requires_original_installer_authority", { try installerAuthoritySurvivesLegacyRecovery(root: $0) }),
                ("interrupted_installer_restores_exact_previous_pair", { try invalidIncomingRestoresExactPreviousPair(root: $0) })
            ]
            let cases = arguments.count == 4 ? availableCases.filter { $0.0 == arguments[3] } : availableCases
            try Fixture.require(!cases.isEmpty, "Unknown new-case selector")
            var failed = 0
            for (name, run) in cases {
                do {
                    try run(root.appendingPathComponent(name, isDirectory: true))
                    try Fixture.emit(["case": name, "status": "PASS"])
                } catch {
                    failed += 1
                    try Fixture.emit(["case": name, "status": "FAIL", "error": String(describing: error)])
                }
            }
            try Fixture.emit(["passed": cases.count - failed, "failed": failed, "skipped": 0,
                              "constructed_states": true, "actual_process_crash": false,
                              "cross_process_contention": false, "power_loss": false,
                              "real_corpus": false, "native_index_engine": false,
                              "two_reader_update": false, "signed_device": false,
                              "fixture_root": root.path])
            exit(failed == 0 ? 0 : 1)
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED", "error": String(describing: error)])
            exit(2)
        }
    }
}
