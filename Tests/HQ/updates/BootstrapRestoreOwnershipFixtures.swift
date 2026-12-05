import Foundation

// Explicit boundaries for the original adapter's concurrency contract.
// No installer, SQLite, release network, engine or UI acceptance is claimed.
enum OwnershipFixtureError: Error, Sendable { case recovery, activation, preparedBoundary, unexpectedBoundary(String) }

final class OwnershipFixture: @unchecked Sendable {
    static let shared = OwnershipFixture()
    let recoveryEntered = AsyncStream<Void>.makeStream()
    let recoveryRelease = DispatchSemaphore(value: 0)
    let preparationEntered = AsyncStream<Void>.makeStream()
    let preparationRelease = AsyncStream<Void>.makeStream()
    private let lock = NSLock()
    private var recorded: [String] = []
    private var recovered = 0
    private var rootStorage = URL(fileURLWithPath: "/invalid-unconfigured-ownership-fixture")
    private var holdsRecovery = false
    private var failsRecovery = false
    private var holdsPreparation = false

    var root: URL { lock.withLock { rootStorage } }
    func configure(root: URL, holdRecovery: Bool = false, failRecovery: Bool = false,
                   holdPreparation: Bool = false) {
        lock.withLock {
            rootStorage = root
            holdsRecovery = holdRecovery
            failsRecovery = failRecovery
            holdsPreparation = holdPreparation
        }
    }
    func record(_ event: String) { lock.withLock { recorded.append(event) } }
    func events() -> [String] { lock.withLock { recorded } }
    func count(_ event: String) -> Int { events().filter { $0 == event }.count }

    func recover() throws {
        let state = lock.withLock { () -> (Bool, Bool) in
            recovered += 1
            recorded.append("corpus.recover")
            return (holdsRecovery && recovered == 1, failsRecovery)
        }
        if state.0 {
            recoveryEntered.continuation.yield(())
            guard recoveryRelease.wait(timeout: .now() + 10) == .success else {
                throw OwnershipFixtureError.unexpectedBoundary("test recovery release timed out")
            }
        }
        if state.1 { throw OwnershipFixtureError.recovery }
    }

    func prepare() async throws -> Never {
        record("service.prepare")
        let held = lock.withLock { holdsPreparation }
        if held {
            preparationEntered.continuation.yield(())
            var iterator = preparationRelease.stream.makeAsyncIterator()
            guard await iterator.next() != nil else { throw OwnershipFixtureError.preparedBoundary }
        }
        throw OwnershipFixtureError.preparedBoundary
    }
}

struct OtzariaLibraryRelease: Sendable { let compressedSize: Int64 = 1 }
struct OtzariaPreparedDatabaseInstallation: Sendable {
    let release: OtzariaLibraryRelease
    let stagingURL: URL
    let extractionElapsedSeconds: TimeInterval
    let validationElapsedSeconds: TimeInterval
    let databaseFileSize: Int64
}
struct OtzariaManagedDatabaseInstallResult: Sendable {
    let release: OtzariaLibraryRelease
    let finalURL: URL
    let resumeFromBytes: Int64
    let downloadedBytes: Int64
    let actualSHA256: String?
    let downloadElapsedSeconds: TimeInterval
    let verificationElapsedSeconds: TimeInterval
    let extractionElapsedSeconds: TimeInterval
    let validationElapsedSeconds: TimeInterval
    let databaseFileSize: Int64
}
enum OtzariaDatabaseBootstrapError: Error {
    case atomicInstallFailed(String), cancelled
}
enum ITorahSharedContainerError: Error { case invalidDataset(String) }
enum OtzariaDataProfileRegistry { static let productionID = "production" }
enum OtzariaCorpusInstallationMode: Sendable { case databaseOnly, databaseAndZayit }
struct OtzariaDatabaseBootstrapProgress: Sendable {
    enum Stage: Sendable { case installing, ready }
    let stage: Stage
    let fraction: Double
    let detail: String
}
struct OtzariaDatabaseStorage: Sendable {
    let profileID = "production"
    let otzariaRoot: URL
    let finalDatabaseURL: URL
    let pendingInstallationManifestURL: URL
    let previousDatabaseURL: URL
    init() throws {
        otzariaRoot = OwnershipFixture.shared.root
        finalDatabaseURL = otzariaRoot.appendingPathComponent("seforim.db")
        pendingInstallationManifestURL = otzariaRoot.appendingPathComponent("seforim-installation.json.installing")
        previousDatabaseURL = otzariaRoot.appendingPathComponent("seforim.db.previous")
    }
}
struct OtzariaDatabaseInstaller: Sendable {
    func recoverInterruptedInstallation(storage: OtzariaDatabaseStorage) throws {
        OwnershipFixture.shared.record("database.recover")
    }
    func completePromotion(storage: OtzariaDatabaseStorage) throws {
        OwnershipFixture.shared.record("database.complete")
    }
    func rollbackPromotion(storage: OtzariaDatabaseStorage) throws {
        OwnershipFixture.shared.record("database.rollback")
    }
}
final class OtzariaDatabaseAccessController: Sendable {
    static let shared = OtzariaDatabaseAccessController()
    enum Source: Sendable { case managedInternal }
    struct SelectionObservation: Equatable, Sendable {
        let source: Source?
        let url: URL?
    }
    func selectionObservation() -> SelectionObservation {
        .init(source: .managedInternal, url: OwnershipFixture.shared.root.appendingPathComponent("seforim.db"))
    }
}
@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    var isEnabled = false
    var restoreResult = false
    var activationFails = false
    func activateManagedDatabase(at: URL) throws {
        OwnershipFixture.shared.record("bridge.activate")
        if activationFails { throw OwnershipFixtureError.activation }
        isEnabled = true
    }
    func resetConnection() {
        OwnershipFixture.shared.record("bridge.reset")
        isEnabled = false
    }
    func restoreDatabaseIfPossible() throws -> Bool {
        OwnershipFixture.shared.record("bridge.restore")
        isEnabled = restoreResult
        return restoreResult
    }
    func installDatabase(from: URL) throws {
        OwnershipFixture.shared.record("bridge.external-import")
    }
}
@MainActor final class OtzariaTantivySearchRepository {
    static let shared = OtzariaTantivySearchRepository()
    func closeAllEngines() { OwnershipFixture.shared.record("search.close") }
}
actor OtzariaDatabaseBootstrapService {
    static let shared = OtzariaDatabaseBootstrapService()
    typealias ProgressHandler = @Sendable (OtzariaDatabaseBootstrapProgress) -> Void
    struct Preparation: Sendable {
        let prepared: OtzariaPreparedDatabaseInstallation
        let storage: OtzariaDatabaseStorage
        let resumeFromBytes: Int64
        let actualSHA256: String?
        let downloadElapsedSeconds: TimeInterval
        let verificationElapsedSeconds: TimeInterval
    }
    func prepareManagedDatabase(expectedRelease: OtzariaLibraryRelease?, progress: @escaping ProgressHandler) async throws -> Preparation {
        try await OwnershipFixture.shared.prepare()
    }
    func promote(_ prepared: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage,
                 progress: @escaping ProgressHandler) async throws -> URL {
        throw OwnershipFixtureError.unexpectedBoundary("promote")
    }
    func finishSuccessfulInstall(storage: OtzariaDatabaseStorage) async throws {
        throw OwnershipFixtureError.unexpectedBoundary("finish installation")
    }
    func rollbackFailedActivation(storage: OtzariaDatabaseStorage) async throws {
        throw OwnershipFixtureError.unexpectedBoundary("rollback installation")
    }
    func discardPrepared(_ prepared: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage) async {
        OwnershipFixture.shared.record("service.discard")
    }
    func finishSuccessfulCorpusInstall(storage: OtzariaDatabaseStorage) async {
        OwnershipFixture.shared.record("service.finish-corpus")
    }
}
struct ZayitPreparedCorpusIndex: Sendable { let stagingURL: URL }
struct OtzariaPreparedCorpusGeneration: Sendable {
    let previous: OtzariaCorpusGenerationInstaller.PreviousGeneration
    let index: ZayitPreparedCorpusIndex
}
enum OtzariaCorpusGenerationInstaller {
    struct PreviousGeneration: Sendable {}
    static var lexicalURL: URL { OwnershipFixture.shared.root.appendingPathComponent("lexical.db") }
    static func recover(storage: OtzariaDatabaseStorage) throws { try OwnershipFixture.shared.recover() }
    static func capturePrevious(storage: OtzariaDatabaseStorage) throws -> PreviousGeneration {
        throw OwnershipFixtureError.unexpectedBoundary("capture grouped corpus")
    }
    static func publish(database: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage,
                        index: ZayitPreparedCorpusIndex, previous: PreviousGeneration,
                        selection: OtzariaDatabaseAccessController.SelectionObservation) throws -> URL {
        throw OwnershipFixtureError.unexpectedBoundary("publish grouped corpus")
    }
}
@MainActor final class OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    var validatedDatabaseURL: URL? { nil }
}
actor ZayitSearchArtifactService {
    enum Progress: Sendable { case downloading(Int64, Int64), installing(Int64, Int64), idle }
    static let shared = ZayitSearchArtifactService()
    func prepareForCorpus(database: OtzariaPreparedDatabaseInstallation, lexicalDatabaseURL: URL,
                          progress: @escaping @Sendable (Progress) -> Void) async throws -> ZayitPreparedCorpusIndex {
        throw OwnershipFixtureError.unexpectedBoundary("prepare grouped corpus")
    }
}
