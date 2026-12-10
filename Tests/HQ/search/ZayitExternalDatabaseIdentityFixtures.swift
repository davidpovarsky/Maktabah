import Foundation

// Explicit test ports: active profile/selection, managed installation lookup,
// corpus admission, and SHA-256 transport. File bytes and inode/mtime observations
// are real. The production validation method and file identity struct are compiled
// byte-for-byte. This is not an app, engine, or CryptoKit execution.
enum FixtureFailure: Error { case injected }
enum ITorahSharedContainerError: Error { case invalidDataset(String) }
enum ZayitSearchDistributionError: Error { case incompatible(String), cancelled }
enum FixtureWorld {
    nonisolated(unsafe) static var root = URL(fileURLWithPath: "")
    nonisolated(unsafe) static var profile = "production"
    nonisolated(unsafe) static var failStorage = false
    nonisolated(unsafe) static var digestCalls = 0
    nonisolated(unsafe) static var failDigest = false
    nonisolated(unsafe) static var afterDigest: (() throws -> Void)?
}
enum OtzariaDataProfileRegistry {
    static let productionID = "production"
    static var activeProfileID: String { FixtureWorld.profile }
}
enum OtzariaDataProfileCompatibility {
    static func matchesActiveProfile(profileID: String?, profileVersion: Int?) -> Bool {
        (profileID ?? "production") == FixtureWorld.profile && (profileVersion ?? 1) == 1
    }
}
enum ITorahSharedContainer {
    static func validateCorpusReadAdmission(profileID: String, databaseURL: URL) throws {}
}
struct FixtureSelection: Equatable, Sendable {
    enum Source: Sendable { case managedInternal, externalBookmark }
    var source: Source? = .externalBookmark
    var url: URL?
    var generation = 1
}
final class OtzariaDatabaseAccessController: @unchecked Sendable {
    static let shared = OtzariaDatabaseAccessController()
    nonisolated(unsafe) var selection = FixtureSelection()
    func selectionObservation() -> FixtureSelection { selection }
}
struct OtzariaDatabaseStorage {
    init() throws { if FixtureWorld.failStorage { throw FixtureFailure.injected } }
    var finalDatabaseURL: URL { FixtureWorld.root.appendingPathComponent("managed/seforim.db") }
    var installationManifestURL: URL { finalDatabaseURL.deletingLastPathComponent().appendingPathComponent("seforim-installation.json") }
}
struct OtzariaDatabaseInstallationManifest: Codable {
    let databaseFileSize: Int64
    let releaseTag: String
    let profileID: String?
    let profileVersion: Int?
    let digest: String?
    var effectiveProfileID: String { profileID ?? "production" }
    var effectiveProfileVersion: Int { profileVersion ?? 1 }
}
func realSHA256(_ url: URL) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sha256sum")
    process.arguments = [url.path]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = Pipe()
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0,
          let output = String(data: data, encoding: .utf8),
          let hash = output.split(separator: " ").first, hash.count == 64 else {
        throw FixtureFailure.injected
    }
    return String(hash)
}
final class ZayitSearchArtifactService {
    var cancelled = false
    func digest(_ url: URL) throws -> String {
        FixtureWorld.digestCalls += 1
        if cancelled { throw ZayitSearchDistributionError.cancelled }
        if FixtureWorld.failDigest { throw FixtureFailure.injected }
        let result = try realSHA256(url)
        try FixtureWorld.afterDigest?()
        return result
    }
    func checkCancellation() throws {
        if cancelled { throw ZayitSearchDistributionError.cancelled }
    }
    // PRODUCTION_METHOD
}

@main struct ZayitExternalDatabaseIdentityFixtures {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let report = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var checks: [[String: Any]] = []
        struct Input {
            let url: URL
            var expectedHash: String
            var expectedBytes: Int64 = 4
            let service: ZayitSearchArtifactService
        }
        func run(_ name: String, allowed: Bool, managed: Bool = false,
                 configure: (inout Input) throws -> Void = { _ in }) throws {
            let directory = output.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let database = directory.appendingPathComponent("seforim.db")
            try Data("abc\n".utf8).write(to: database)
            FixtureWorld.root = directory
            FixtureWorld.profile = "production"
            FixtureWorld.failStorage = false
            FixtureWorld.digestCalls = 0
            FixtureWorld.failDigest = false
            FixtureWorld.afterDigest = nil
            OtzariaDatabaseAccessController.shared.selection = .init(
                source: managed ? .managedInternal : .externalBookmark, url: database)
            var input = Input(url: database, expectedHash: try realSHA256(database),
                              service: ZayitSearchArtifactService())
            try configure(&input)
            let manifest = ZayitSearchArtifactManifest(
                manifestSchemaVersion: 1, artifactIdentity: "fixture-only", component: "zayitIndex",
                version: "fixture-release",
                requiredDatabase: .init(releaseTag: "fixture-release",
                    compressedAssetSHA256: "fixture-compressed",
                    canonicalSHA256: input.expectedHash, bytes: input.expectedBytes),
                engine: .init(indexSchemaVersion: 2, builderVersion: "fixture",
                    builderCommit: "fixture", upstreamCommit: "fixture", tantivyVersion: "fixture"),
                counts: .init(books: 1, lines: 1, documents: 1, splitLines: 0),
                stableBookIdentity: .init(field: "book.filePath", fallback: "book:<id>"),
                sharedLexicalDatabase: .init(version: "fixture", sha256: "fixture", bytes: 0),
                extractedBytes: 0, packagedBytes: 0, parts: [])
            var accepted = false
            var errorText: String?
            do { try input.service.validateCompatibility(manifest, databaseURL: database); accepted = true }
            catch { errorText = String(describing: error) }
            let pass = accepted == allowed && (!managed || FixtureWorld.digestCalls == 0)
            var row: [String: Any] = [
                "name": name, "status": pass ? "PASS" : "FAIL",
                "expected_allowed": allowed, "actual_allowed": accepted,
                "digest_calls": FixtureWorld.digestCalls
            ]
            if let errorText { row["error"] = errorText }
            checks.append(row)
            print("\(pass ? "PASS" : "FAIL") \(name)")
        }
        try run("external_exact_digest", allowed: true)
        try run("external_initial_foreign_selection", allowed: false) { input in
            OtzariaDatabaseAccessController.shared.selection.url = input.url.deletingLastPathComponent().appendingPathComponent("other.db")
        }
        try run("external_initial_missing_selection", allowed: false) { _ in
            OtzariaDatabaseAccessController.shared.selection.url = nil
        }
        try run("external_initial_unselected_source", allowed: false) { _ in
            OtzariaDatabaseAccessController.shared.selection.source = nil
        }
        try run("external_wrong_same_byte_count", allowed: false) { input in
            try Data("xyz\n".utf8).write(to: input.url)
        }
        try run("external_uppercase_digest", allowed: true) { input in
            input.expectedHash = input.expectedHash.uppercased()
        }
        try run("external_wrong_byte_count", allowed: false) { input in input.expectedBytes = 5 }
        try run("external_storage_unavailable_exact", allowed: true) { _ in FixtureWorld.failStorage = true }
        try run("external_storage_unavailable_wrong", allowed: false) { input in
            FixtureWorld.failStorage = true
            try Data("xyz\n".utf8).write(to: input.url)
        }
        try run("external_selection_rotated_during_digest", allowed: false) { _ in
            FixtureWorld.afterDigest = { OtzariaDatabaseAccessController.shared.selection.generation += 1 }
        }
        try run("external_profile_rotated_during_digest", allowed: false) { _ in
            FixtureWorld.afterDigest = { FixtureWorld.profile = "miniTest10" }
        }
        try run("external_same_path_replaced_during_digest", allowed: false) { input in
            let url = input.url
            FixtureWorld.afterDigest = {
                let replacement = url.deletingLastPathComponent().appendingPathComponent("replacement.db")
                try Data("abc\n".utf8).write(to: replacement)
                try FileManager.default.removeItem(at: url)
                try FileManager.default.moveItem(at: replacement, to: url)
            }
        }
        try run("external_digest_cancelled", allowed: false) { input in input.service.cancelled = true }
        try run("external_digest_read_error", allowed: false) { _ in FixtureWorld.failDigest = true }
        try run("managed_missing_manifest_rejected", allowed: false, managed: true)
        func writeManaged(_ input: Input, release: String) throws {
            let record = OtzariaDatabaseInstallationManifest(
                databaseFileSize: 4, releaseTag: release, profileID: "production", profileVersion: 1,
                digest: "sha256:fixture-compressed")
            try JSONEncoder().encode(record).write(to: input.url.deletingLastPathComponent().appendingPathComponent("seforim-installation.json"))
        }
        try run("managed_valid_manifest_preserved", allowed: true, managed: true) { input in
            try writeManaged(input, release: "fixture-release")
        }
        try run("managed_wrong_release_rejected", allowed: false, managed: true) { input in
            try writeManaged(input, release: "different-release")
        }
        let failures = checks.filter { $0["status"] as? String == "FAIL" }.count
        let result: [String: Any] = [
            "schema_version": 1, "suite": "zayit-external-database-identity",
            "scope": "Compiled original validation method and original file-identity struct; explicit selection/profile/installation/hash transport ports. Real file bytes and SHA-256. No app, engine, CryptoKit, UI or physical-device acceptance.",
            "passed": checks.count - failures, "failed": failures, "total": checks.count, "checks": checks
        ]
        try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: report)
        if failures > 0 { exit(1) }
    }
}
