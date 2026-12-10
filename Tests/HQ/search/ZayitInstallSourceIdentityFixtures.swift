import Foundation

// Async resolver/staging, lock acquisition and publication are explicit ports.
// The original performInstall, promote and file identity struct are unmodified
// projections. Test files are real; no network, actual index, app or atomic
// publication acceptance is claimed.
enum ITorahSharedContainerError: Error { case invalidDataset(String) }
enum ZayitSearchDistributionError: Error { case incompatible(String), cancelled }
enum OtzariaDataProfileRegistry {
    static let productionID = "production"
    static var activeProfileID: String { StageWorld.profile }
}
struct StageSelection: Equatable, Sendable {
    var url: URL?
    var revision = 1
}
final class OtzariaDatabaseAccessController: @unchecked Sendable {
    static let shared = OtzariaDatabaseAccessController()
    nonisolated(unsafe) var selection = StageSelection()
    func selectionObservation() -> StageSelection { selection }
}
enum StageWorld {
    nonisolated(unsafe) static var root = URL(fileURLWithPath: "")
    nonisolated(unsafe) static var profile = "production"
    nonisolated(unsafe) static var cancelled = false
    nonisolated(unsafe) static var manifest: ZayitSearchArtifactManifest?
    nonisolated(unsafe) static var afterResolve: (() throws -> Void)?
    nonisolated(unsafe) static var afterStage: (() throws -> Void)?
    nonisolated(unsafe) static var beforeLock: (() throws -> Void)?
    nonisolated(unsafe) static var resolveCalls = 0
    nonisolated(unsafe) static var stageCalls = 0
    nonisolated(unsafe) static var publishCalls = 0
    nonisolated(unsafe) static var readyCalls = 0
}
enum ITorahStorageLock {
    struct AcquisitionError: Error {}
    static func withLock<T>(name: String, _ body: () throws -> T) throws -> T {
        try StageWorld.beforeLock?()
        return try body()
    }
}
enum ITorahSharedContainer {
    static func publishZayitInstallationUnderLock(
        _ staged: URL, to: URL, manifestData: Data, destinationMetadata: URL,
        profileID: String, validateInstallation: (URL, Data) throws -> Void
    ) throws {
        try validateInstallation(staged, manifestData)
        StageWorld.publishCalls += 1
    }
}
struct ZayitSearchArtifactStorage: Sendable {
    let profileID: String
    let root: URL
    init() throws { profileID = StageWorld.profile; root = StageWorld.root }
    var installingIndex: URL { root.appendingPathComponent("index.installing") }
    var finalIndex: URL { root.appendingPathComponent("index.final") }
    var installedManifest: URL { root.appendingPathComponent("installed.json") }
    var downloads: URL { root.appendingPathComponent("downloads") }
    func recoverInterruptedPublication() throws {}
    func validatePublication(_ url: URL, manifestData: Data) throws {}
}
struct ZayitResolvedArtifact {
    let releaseTag: String
    let manifest: ZayitSearchArtifactManifest
    let partURLs: [String: URL]
}
enum ZayitSearchPackageState { case ready(ZayitSearchArtifactManifest) }
actor ZayitSearchArtifactService {
    typealias Progress = @Sendable (ZayitSearchPackageState) -> Void
    func execute(database: URL, lexical: URL) async throws {
        try await performInstall(databaseURL: database, lexicalDatabaseURL: lexical) { _ in
            StageWorld.readyCalls += 1
        }
    }
    func checkCancellation() throws {
        if StageWorld.cancelled || Task.isCancelled { throw ZayitSearchDistributionError.cancelled }
    }
    func resolveArtifact(matching: URL) async throws -> ZayitResolvedArtifact {
        StageWorld.resolveCalls += 1
        await Task.yield()
        try StageWorld.afterResolve?()
        return .init(releaseTag: "fixture", manifest: StageWorld.manifest!, partURLs: [:])
    }
    func validateLexicalDatabase(_ manifest: ZayitSearchArtifactManifest, url: URL) throws {
        guard try Data(contentsOf: url) == Data("lex\n".utf8) else { throw ZayitSearchDistributionError.incompatible("fixture lexical content") }
    }
    func stage(_ artifact: ZayitResolvedArtifact, storage: ZayitSearchArtifactStorage,
               stagingURL: URL, progress: @escaping Progress) async throws {
        StageWorld.stageCalls += 1
        try FileManager.default.createDirectory(at: stagingURL, withIntermediateDirectories: true)
        try Data("staged".utf8).write(to: stagingURL.appendingPathComponent("fixture-part"))
        await Task.yield()
        try StageWorld.afterStage?()
    }
    // PRODUCTION_PERFORM
    // PRODUCTION_PROMOTE
}
@main struct ZayitInstallSourceIdentityFixtures {
    static func main() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let report = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var checks: [[String: Any]] = []
        struct Input { let database: URL; let lexical: URL }
        func replace(_ url: URL) throws {
            let replacement = url.appendingPathExtension("replacement")
            try Data(contentsOf: url).write(to: replacement)
            try FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: replacement, to: url)
        }
        func run(_ name: String, allowed: Bool, configure: (Input) throws -> Void = { _ in }) async throws {
            let directory = output.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let input = Input(database: directory.appendingPathComponent("seforim.db"),
                              lexical: directory.appendingPathComponent("lexical.db"))
            try Data("abc\n".utf8).write(to: input.database)
            try Data("lex\n".utf8).write(to: input.lexical)
            StageWorld.root = directory
            StageWorld.profile = "production"
            StageWorld.cancelled = false
            StageWorld.afterResolve = nil
            StageWorld.afterStage = nil
            StageWorld.beforeLock = nil
            StageWorld.resolveCalls = 0
            StageWorld.stageCalls = 0
            StageWorld.publishCalls = 0
            StageWorld.readyCalls = 0
            OtzariaDatabaseAccessController.shared.selection = .init(url: input.database)
            StageWorld.manifest = .init(
                manifestSchemaVersion: 1, artifactIdentity: "fixture", component: "zayitIndex",
                version: "fixture", requiredDatabase: .init(releaseTag: "fixture",
                    compressedAssetSHA256: "fixture", canonicalSHA256: "fixture", bytes: 4),
                engine: .init(indexSchemaVersion: 2, builderVersion: "fixture",
                    builderCommit: "fixture", upstreamCommit: "fixture", tantivyVersion: "fixture"),
                counts: .init(books: 1, lines: 1, documents: 1, splitLines: 0),
                stableBookIdentity: .init(field: "book.filePath", fallback: "book:<id>"),
                sharedLexicalDatabase: .init(version: "fixture", sha256: "fixture", bytes: 4),
                extractedBytes: 0, packagedBytes: 0, parts: [])
            try configure(input)
            var success = false
            var errorText: String?
            do {
                try await ZayitSearchArtifactService().execute(database: input.database, lexical: input.lexical)
                success = true
            } catch { errorText = String(describing: error) }
            let stagingPresent = FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("index.installing").path)
            let pass = success == allowed
                && StageWorld.publishCalls == (allowed ? 1 : 0)
                && StageWorld.readyCalls == (allowed ? 1 : 0)
                && (allowed || !stagingPresent)
            var row: [String: Any] = [
                "name": name, "status": pass ? "PASS" : "FAIL",
                "expected_publish": allowed, "actual_success": success,
                "publish_calls": StageWorld.publishCalls, "ready_calls": StageWorld.readyCalls,
                "resolve_calls": StageWorld.resolveCalls, "stage_calls": StageWorld.stageCalls,
                "staging_present": stagingPresent
            ]
            if let errorText { row["error"] = errorText }
            checks.append(row)
            print("\(pass ? "PASS" : "FAIL") \(name)")
        }
        try await run("unchanged_source_publishes", allowed: true)
        try await run("foreign_initial_selection_rejected", allowed: false) { input in
            OtzariaDatabaseAccessController.shared.selection.url = input.database.appendingPathExtension("foreign")
        }
        try await run("missing_initial_selection_rejected", allowed: false) { _ in
            OtzariaDatabaseAccessController.shared.selection.url = nil
        }
        try await run("selection_changed_during_resolve", allowed: false) { _ in
            StageWorld.afterResolve = { OtzariaDatabaseAccessController.shared.selection.revision += 1 }
        }
        try await run("database_replaced_during_resolve", allowed: false) { input in
            StageWorld.afterResolve = { try replace(input.database) }
        }
        try await run("lexical_replaced_during_resolve", allowed: false) { input in
            StageWorld.afterResolve = { try replace(input.lexical) }
        }
        try await run("profile_changed_during_resolve", allowed: false) { _ in
            StageWorld.afterResolve = { StageWorld.profile = "miniTest10" }
        }
        try await run("selection_changed_during_stage", allowed: false) { _ in
            StageWorld.afterStage = { OtzariaDatabaseAccessController.shared.selection.revision += 1 }
        }
        try await run("database_replaced_during_stage", allowed: false) { input in
            StageWorld.afterStage = { try replace(input.database) }
        }
        try await run("lexical_replaced_during_stage", allowed: false) { input in
            StageWorld.afterStage = { try replace(input.lexical) }
        }
        try await run("profile_changed_during_stage", allowed: false) { _ in
            StageWorld.afterStage = { StageWorld.profile = "miniTest10" }
        }
        try await run("cancellation_after_stage", allowed: false) { _ in
            StageWorld.afterStage = { StageWorld.cancelled = true }
        }
        try await run("selection_changed_at_publication_lock", allowed: false) { _ in
            StageWorld.beforeLock = { OtzariaDatabaseAccessController.shared.selection.revision += 1 }
        }
        try await run("database_replaced_at_publication_lock", allowed: false) { input in
            StageWorld.beforeLock = { try replace(input.database) }
        }
        try await run("lexical_replaced_at_publication_lock", allowed: false) { input in
            StageWorld.beforeLock = { try replace(input.lexical) }
        }
        let failures = checks.filter { $0["status"] as? String == "FAIL" }.count
        let result: [String: Any] = [
            "schema_version": 1, "suite": "zayit-install-source-identity",
            "scope": "Original async performInstall and promote compiled unchanged in actor with exact original file identity. Explicit resolver/staging/lock/publication ports; real file replacement. No original network, download, atomic publication, index or app runtime.",
            "passed": checks.count - failures, "failed": failures, "total": checks.count, "checks": checks
        ]
        try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: report)
        if failures > 0 { exit(1) }
    }
}
