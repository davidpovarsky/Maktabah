import Foundation

// Only the file publication transaction is under test. The original complete
// installer is compiled unchanged; engine validation/extraction and process
// coordination are explicit boundaries, not native-engine or lock acceptance.
enum CleanupBoundaryError: Error { case unexpectedPreparation, activation }
final class CleanupFixture: @unchecked Sendable {
    static let shared = CleanupFixture()
    private let lock = NSLock()
    private var configuredRoot = URL(fileURLWithPath: "/invalid-unconfigured-cleanup-fixture")
    private var failure = ""
    private var recorded: [String] = []
    func configure(root: URL, failure: String = "") {
        lock.withLock { configuredRoot = root; self.failure = failure }
    }
    var root: URL { lock.withLock { configuredRoot } }
    var failureMode: String { lock.withLock { failure } }
    func record(_ event: String) { lock.withLock { recorded.append(event) } }
    func events() -> [String] { lock.withLock { recorded } }
}

enum OtzariaDataProfileRegistry { static let activeProfileID = "production" }
enum OtzariaDataComponent { case otzariaSearch }
enum OtzariaProfileStorage {
    static func downloadsRoot(base: URL, component: OtzariaDataComponent) -> URL {
        base.appendingPathComponent("unused-cleanup-boundary")
    }
}
enum ITorahStorageLock {
    enum AcquisitionError: Error { case refused }
    static func withLock<T>(name: String, _ body: () throws -> T) rethrows -> T {
        CleanupFixture.shared.record("lock.enter:" + name)
        defer { CleanupFixture.shared.record("lock.leave:" + name) }
        return try body()
    }
}
enum OtzariaIndexFileLogger {
    static func log(_ value: String) { CleanupFixture.shared.record("log:" + value) }
    static func logError(_ value: String, error: Error) {
        CleanupFixture.shared.record("error:" + value + ":" + error.localizedDescription)
    }
}
enum OtzariaStorageErrorNormalizer {
    static func failure(for error: Error) -> String? { nil }
}
struct OtzariaSearchArtifactManifest: Codable, Sendable {
    struct Part: Codable, Sendable {
        let assetName: String
        let destinationPath: String
        let destinationOffset: Int64
        let uncompressedBytes: Int64
    }
    struct LexicalArtifact: Codable, Sendable {
        let parts: [Part]
        let extractedBytes: Int64
        let documentCount: UInt64
    }
    let artifactIdentity: String
    let lexicalArtifact: LexicalArtifact
}
struct OtzariaResolvedSearchArtifact: Sendable { let manifest: OtzariaSearchArtifactManifest }
enum OtzariaSearchArtifactError: Error {
    case missingPart(String), invalidPartPath(String), extractionFailed(String)
    case validationFailed(String), cancelled, activationFailed(String), incompatible(String)
}
struct OtzariaZstdStreamExtractor: Sendable {
    func extractPart(archiveURL: URL, outputURL: URL, expectedOffset: Int64,
                     expectedOutputBytes: Int64,
                     progress: (Int64, Int64) -> Void) throws {
        throw CleanupBoundaryError.unexpectedPreparation
    }
}
enum OtzariaSearchArtifactPolicy {
    static func validateSafeRelativePath(_ value: String) -> Bool {
        !value.isEmpty && !value.hasPrefix("/") && !value.split(separator: "/").contains("..")
    }
    static func artifactProducerIdentity(manifest: OtzariaSearchArtifactManifest, database: Int,
                                         requiredResourceNames: Set<String>) throws -> Int {
        throw CleanupBoundaryError.unexpectedPreparation
    }
}
final class OtzariaSearchIndexManager: Sendable {
    static let shared = OtzariaSearchIndexManager()
    var indexRootURL: URL { CleanupFixture.shared.root }
    func indexURL(for databasePath: String) -> URL { indexRootURL.appendingPathComponent("managed-library", isDirectory: true) }
    func previousIndexURL(for databasePath: String) -> URL { indexURL(for: databasePath).appendingPathExtension("previous") }
    func currentFingerprint(databasePath: String) throws -> Int {
        throw CleanupBoundaryError.unexpectedPreparation
    }
    func writeIdentity(_ value: Int, indexURL: URL) throws {
        throw CleanupBoundaryError.unexpectedPreparation
    }
}
final class OtzariaTantivySearchRepository: Sendable {
    static let shared = OtzariaTantivySearchRepository()
    func invalidate(databasePath: String) { CleanupFixture.shared.record("repository.invalidate") }
}
final class OtzariaSearchEngineBridge {
    struct BuildInfo { let resourceHashes: [String: String] }
    struct Compatibility { let compatible: Bool; let reason: String?; let status: String }
    static func buildInfo() throws -> BuildInfo { throw CleanupBoundaryError.unexpectedPreparation }
    static func checkCompatibility(indexURL: URL) throws -> Compatibility {
        throw CleanupBoundaryError.unexpectedPreparation
    }
    init(indexURL: URL) throws {
        CleanupFixture.shared.record("engine.open:" + indexURL.lastPathComponent)
        if CleanupFixture.shared.failureMode == "open" { throw CleanupBoundaryError.activation }
    }
    func documentCount() throws -> UInt64 {
        CleanupFixture.shared.record("engine.count")
        if CleanupFixture.shared.failureMode == "count" { throw CleanupBoundaryError.activation }
        return 7
    }
    func close() { CleanupFixture.shared.record("engine.close") }
}
