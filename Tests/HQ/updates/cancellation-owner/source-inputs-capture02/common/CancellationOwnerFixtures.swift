import Foundation
import SwiftUI
import OSLog

// Explicit storage/network/engine boundaries for whole original UI owners and
// the unchanged original bootstrap adapter. No DB, SQL, FFI or UI acceptance.
enum CancellationFixtureError: Error, Sendable {
    case plannedFailure, unexpected(String), timedOut(String)
}

final class CancellationGate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen: Bool
    private var waiters: [CheckedContinuation<Void, Never>] = []
    init(open: Bool = false) { isOpen = open }
    func wait() async {
        await withCheckedContinuation { continuation in
            let resume = lock.withLock {
                if isOpen { return true }
                waiters.append(continuation)
                return false
            }
            if resume { continuation.resume() }
        }
    }
    func open() {
        let pending = lock.withLock {
            isOpen = true
            let value = waiters
            waiters.removeAll()
            return value
        }
        pending.forEach { $0.resume() }
    }
}

struct CancellationPlan: Sendable {
    let hold: Bool
    let fail: Bool
    static let held = Self(hold: true, fail: false)
    static let success = Self(hold: false, fail: false)
    static let failure = Self(hold: false, fail: true)
}

final class CancellationPreparation: @unchecked Sendable {
    let index: Int
    let plan: CancellationPlan
    let gate: CancellationGate
    let progress: OtzariaDatabaseBootstrapService.ProgressHandler
    init(index: Int, plan: CancellationPlan, progress: @escaping OtzariaDatabaseBootstrapService.ProgressHandler) {
        self.index = index
        self.plan = plan
        gate = CancellationGate(open: !plan.hold)
        self.progress = progress
    }
}

final class CancellationProbe: @unchecked Sendable {
    static let shared = CancellationProbe()
    private let lock = NSLock()
    private var configuredRoot = URL(fileURLWithPath: "/invalid-cancellation-fixture")
    private var selectedURL: URL?
    private var plans: [CancellationPlan] = []
    private var preparations: [CancellationPreparation] = []
    private var recorded: [String] = []
    private var heldPromotion = false
    private var heldIndex = false
    private var heldGroup = false
    let promotionGate = CancellationGate()
    let indexGate = CancellationGate()
    let groupGate = DispatchSemaphore(value: 0)

    var root: URL { lock.withLock { configuredRoot } }
    var selectionURL: URL { lock.withLock { selectedURL ?? configuredRoot.appendingPathComponent("seforim.db") } }
    var holdPromotion: Bool { lock.withLock { heldPromotion } }
    var holdIndex: Bool { lock.withLock { heldIndex } }
    var holdGroup: Bool { lock.withLock { heldGroup } }
    var preparationCount: Int { lock.withLock { preparations.count } }

    func configure(root: URL, plans: [CancellationPlan], holdPromotion: Bool = false,
                   holdIndex: Bool = false, holdGroup: Bool = false) throws {
        lock.withLock {
            configuredRoot = root
            self.plans = plans
            heldPromotion = holdPromotion
            heldIndex = holdIndex
            heldGroup = holdGroup
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        try Data(repeating: 0x35, count: 16).write(to: root.appendingPathComponent("seforim.db"))
        try writeManifest(release: Self.oldRelease)
        try Data([1, 2, 3]).write(to: root.appendingPathComponent("lexical.db"))
    }

    func selectDifferentURL() { lock.withLock { selectedURL = configuredRoot.appendingPathComponent("other.db") } }
    func record(_ event: String) { lock.withLock { recorded.append(event) } }
    func events() -> [String] { lock.withLock { recorded } }
    func count(_ event: String) -> Int { events().filter { $0 == event }.count }
    func nextPreparation(progress: @escaping OtzariaDatabaseBootstrapService.ProgressHandler) throws -> CancellationPreparation {
        try lock.withLock {
            let index = preparations.count
            guard plans.indices.contains(index) else { throw CancellationFixtureError.unexpected("unplanned preparation") }
            let call = CancellationPreparation(index: index, plan: plans[index], progress: progress)
            preparations.append(call)
            recorded.append("prepare.enter.\(index)")
            return call
        }
    }
    func preparation(_ index: Int) -> CancellationPreparation? {
        lock.withLock { preparations.indices.contains(index) ? preparations[index] : nil }
    }
    func emit(_ index: Int, fraction: Double, detail: String) throws {
        guard let call = preparation(index) else { throw CancellationFixtureError.unexpected("no captured progress \(index)") }
        call.progress(.init(stage: .downloading(resumedFrom: 0), fraction: fraction, detail: detail))
    }
    func releasePreparation(_ index: Int) { preparation(index)?.gate.open() }
    func releaseAll() {
        let calls = lock.withLock { preparations }
        calls.forEach { $0.gate.open() }
        promotionGate.open()
        indexGate.open()
        groupGate.signal()
    }
    func writeManifest(release: OtzariaLibraryRelease) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let manifest = OtzariaDatabaseInstallationManifest(release: release, databaseFileSize: 16)
        try encoder.encode(manifest).write(to: root.appendingPathComponent("seforim-installation.json"))
    }
    func commitFixtureSnapshot(_ release: OtzariaLibraryRelease) throws {
        try Data(repeating: 0x40, count: 16).write(to: root.appendingPathComponent("seforim.db"))
        try writeManifest(release: release)
    }
    static let oldRelease = makeRelease(id: 35, version: 35)
    static let newRelease = makeRelease(id: 40, version: 40)
    private static func makeRelease(id: Int64, version: Int) -> OtzariaLibraryRelease {
        let tag = "v\(version)-20261206000000"
        return .init(id: id, tag: tag, asset: .init(
            id: id + 1000, name: "seforim-schema7.db.zst",
            downloadURL: URL(string: "https://github.com/Otzaria/SeforimLibrary/releases/download/\(tag)/seforim-schema7.db.zst")!,
            compressedSize: 16, digest: "sha256:" + String(repeating: version == 40 ? "a" : "b", count: 64),
            updatedAt: nil))
    }
}

enum OtzariaDataProfileRegistry {
    struct Identity: Sendable { let id: String; let version: Int }
    static let productionID = "production"
    static let activeProfileID = productionID
    static let activeIdentity = Identity(id: productionID, version: 1)
}
enum OtzariaCorpusInstallationMode: Sendable { case databaseOnly, databaseAndZayit }
enum ITorahSharedContainerError: Error { case invalidDataset(String) }
enum OtzariaSearchError: Error { case insufficientStorage(required: UInt64, available: UInt64), other }

struct OtzariaDatabaseStorage: Sendable {
    let profileID = "production"
    let appSupportRoot: URL
    let otzariaRoot: URL
    let downloadsRoot: URL
    let finalDatabaseURL: URL
    let installationManifestURL: URL
    let pendingInstallationManifestURL: URL
    let previousDatabaseURL: URL
    init() throws {
        let root = CancellationProbe.shared.root
        appSupportRoot = root; otzariaRoot = root; downloadsRoot = root
        finalDatabaseURL = root.appendingPathComponent("seforim.db")
        installationManifestURL = root.appendingPathComponent("seforim-installation.json")
        pendingInstallationManifestURL = root.appendingPathComponent("seforim-installation.json.installing")
        previousDatabaseURL = root.appendingPathComponent("seforim.db.previous")
    }
    func availableCapacity(at: URL) -> Int64 { 100_000_000_000 }
}

final class OtzariaDatabaseAccessController: Sendable {
    static let shared = OtzariaDatabaseAccessController()
    enum Source: Sendable { case managedInternal }
    struct SelectionObservation: Equatable, Sendable { let source: Source?; let url: URL? }
    func selectionObservation() -> SelectionObservation {
        .init(source: .managedInternal, url: CancellationProbe.shared.selectionURL)
    }
}

struct OtzariaLibraryReleaseClient: Sendable {
    func fetchLatestRelease() async throws -> OtzariaLibraryRelease {
        CancellationProbe.shared.record("release.lookup")
        return CancellationProbe.newRelease
    }
}

struct OtzariaDatabaseInstaller: Sendable {
    func recoverInterruptedInstallation(storage: OtzariaDatabaseStorage) throws { CancellationProbe.shared.record("database.recover") }
    func completePromotion(storage: OtzariaDatabaseStorage) throws { CancellationProbe.shared.record("database.complete") }
    func rollbackPromotion(storage: OtzariaDatabaseStorage) throws { CancellationProbe.shared.record("database.rollback") }
}

@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    var isEnabled = true
    var databaseURL: URL? { CancellationProbe.shared.root.appendingPathComponent("seforim.db") }
    var databasePath: String? { databaseURL?.path }
    func resetConnection() { CancellationProbe.shared.record("bridge.reset"); isEnabled = false }
    func activateManagedDatabase(at: URL) throws { CancellationProbe.shared.record("bridge.activate"); isEnabled = true }
    func restoreDatabaseIfPossible() throws -> Bool { CancellationProbe.shared.record("bridge.restore"); isEnabled = true; return true }
    func installDatabase(from: URL) throws { throw CancellationFixtureError.unexpected("external import") }
}

@MainActor final class OtzariaTantivySearchRepository {
    static let shared = OtzariaTantivySearchRepository()
    func closeAllEngines() { CancellationProbe.shared.record("search.close") }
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
    func prepareManagedDatabase(expectedRelease: OtzariaLibraryRelease?,
                                progress: @escaping ProgressHandler) async throws -> Preparation {
        try Task.checkCancellation()
        let probe = CancellationProbe.shared
        let call = try probe.nextPreparation(progress: progress)
        defer { probe.record("prepare.exit.\(call.index)") }
        progress(.init(stage: .connecting, fraction: 0.01, detail: "preparation-\(call.index)"))
        try await withTaskCancellationHandler {
            await call.gate.wait()
            try Task.checkCancellation()
            if call.plan.fail { throw CancellationFixtureError.plannedFailure }
        } onCancel: {
            probe.record("prepare.cancel.\(call.index)")
        }
        let storage = try OtzariaDatabaseStorage()
        let staged = probe.root.appendingPathComponent("staged-\(call.index).db")
        try Data(repeating: 0x40, count: 16).write(to: staged)
        return .init(prepared: .init(release: expectedRelease ?? CancellationProbe.newRelease,
                                    stagingURL: staged, databaseFileSize: 16,
                                    extractionElapsedSeconds: 0, validationElapsedSeconds: 0),
                     storage: storage, resumeFromBytes: 0, actualSHA256: String(repeating: "a", count: 64),
                     downloadElapsedSeconds: 0, verificationElapsedSeconds: 0)
    }
    func promote(_ prepared: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage,
                 progress: @escaping ProgressHandler) async throws -> URL {
        let probe = CancellationProbe.shared
        probe.record("promote.enter")
        if probe.holdPromotion { await probe.promotionGate.wait() }
        // The original service delegates commit to a non-cancellable detached
        // installer. This explicit storage boundary preserves that contract.
        if Task.isCancelled { probe.record("promote.parentCancelled") }
        try probe.commitFixtureSnapshot(prepared.release)
        probe.record("promote.exit")
        return storage.finalDatabaseURL
    }
    func finishSuccessfulInstall(storage: OtzariaDatabaseStorage) async throws { CancellationProbe.shared.record("service.finish") }
    func rollbackFailedActivation(storage: OtzariaDatabaseStorage) async throws { CancellationProbe.shared.record("service.rollback") }
    func discardPrepared(_ prepared: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage) async {
        CancellationProbe.shared.record("service.discard")
        try? FileManager.default.removeItem(at: prepared.stagingURL)
    }
    func finishSuccessfulCorpusInstall(storage: OtzariaDatabaseStorage) async { CancellationProbe.shared.record("service.finish-corpus") }
}

struct ZayitPreparedCorpusIndex: Sendable { let stagingURL: URL }
struct OtzariaPreparedCorpusGeneration: Sendable {
    let previous: OtzariaCorpusGenerationInstaller.PreviousGeneration
    let index: ZayitPreparedCorpusIndex
}
enum OtzariaCorpusGenerationInstaller {
    struct PreviousGeneration: Sendable {}
    static var lexicalURL: URL { CancellationProbe.shared.root.appendingPathComponent("lexical.db") }
    static func recover(storage: OtzariaDatabaseStorage) throws { CancellationProbe.shared.record("corpus.recover") }
    static func capturePrevious(storage: OtzariaDatabaseStorage) throws -> PreviousGeneration {
        CancellationProbe.shared.record("corpus.capture")
        return .init()
    }
    static func publish(database: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage,
                        index: ZayitPreparedCorpusIndex, previous: PreviousGeneration,
                        selection: OtzariaDatabaseAccessController.SelectionObservation) throws -> URL {
        let probe = CancellationProbe.shared
        probe.record("corpus.publish.enter")
        if probe.holdGroup {
            guard probe.groupGate.wait(timeout: .now() + 5) == .success else {
                throw CancellationFixtureError.timedOut("grouped publication")
            }
        }
        try probe.commitFixtureSnapshot(database.release)
        probe.record("corpus.publish.exit")
        return storage.finalDatabaseURL
    }
}

@MainActor final class OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    var validatedDatabaseURL: URL? { OtzariaCorpusGenerationInstaller.lexicalURL }
    func refreshIfNeeded(force: Bool) async throws -> Bool {
        CancellationProbe.shared.record("dictionary.refresh")
        return true
    }
}

actor ZayitSearchArtifactService {
    enum Progress: Sendable { case downloading(Int64, Int64), installing(Int64, Int64), idle }
    static let shared = ZayitSearchArtifactService()
    func prepareForCorpus(database: OtzariaPreparedDatabaseInstallation, lexicalDatabaseURL: URL,
                          progress: @escaping @Sendable (Progress) -> Void) async throws -> ZayitPreparedCorpusIndex {
        let probe = CancellationProbe.shared
        probe.record("index.enter")
        defer { probe.record("index.exit") }
        try await withTaskCancellationHandler {
            if probe.holdIndex { await probe.indexGate.wait() }
            try Task.checkCancellation()
        } onCancel: { probe.record("index.cancel") }
        let staged = probe.root.appendingPathComponent("index-staging", isDirectory: true)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: false)
        return .init(stagingURL: staged)
    }
    func cancel() { CancellationProbe.shared.record("zayit.globalCancel") }
    func install(databaseURL: URL, lexicalDatabaseURL: URL,
                 progress: @escaping @Sendable (Progress) -> Void) async throws {
        throw CancellationFixtureError.unexpected("optional Zayit install")
    }
}

actor OtzariaSearchArtifactService {
    struct Progress: Sendable { let completedBytes: Int64; let totalBytes: Int64 }
    static let shared = OtzariaSearchArtifactService()
    func cancel() { CancellationProbe.shared.record("otzaria.globalCancel") }
    func install(databasePath: String, progress: @escaping @Sendable (Progress) -> Void) async throws -> Bool {
        throw CancellationFixtureError.unexpected("optional Otzaria install")
    }
}

final class OtzariaFileLogger: Sendable {
    static let shared = OtzariaFileLogger()
    func log(_ text: String) { CancellationProbe.shared.record("log") }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    enum StartupResolution { case ready(BackendID), chooseSource, configureOtzaria }
    enum Phase { case idle, preparing(from: BackendID, to: BackendID, token: UInt64) }
    var activeBackendID: BackendID = .otzaria
    var committedBackendID: BackendID? = .otzaria
    var usesNativeMaktabahDataPath: Bool { false }
    var activeTransitionToken: UInt64 = 0
    var transitionPhase: Phase = .idle
    var inFlightCancellations: [UUID: () -> Void] = [:]
    var generation: UInt64 = 0
    var resourceWitnesses: [BackendID: Int] = [:]
    var isTransitioning: Bool { if case .idle = transitionPhase { false } else { true } }
    func withExclusiveResourceUpdate<Result>(
        for backend: BackendID,
        operation: @MainActor () async throws -> Result
    ) async throws -> Result {
        guard backend == activeBackendID, !isTransitioning else {
            throw BackendTransitionError.transitionSuperseded
        }
        activeTransitionToken &+= 1
        let token = activeTransitionToken
        transitionPhase = .preparing(from: backend, to: backend, token: token)
        inFlightCancellations.values.forEach { $0() }
        inFlightCancellations.removeAll()
        generation &+= 1
        defer {
            inFlightCancellations.values.forEach { $0() }
            inFlightCancellations.removeAll()
            generation &+= 1
            resourceWitnesses.removeValue(forKey: backend)
            transitionPhase = .idle
        }
        return try await operation()
    }
    func beginConfiguration(of: BackendID) {}
    func cancelConfiguration() {}
    func resolveStartup(hasValidOtzariaInstallation: Bool) -> StartupResolution { .ready(.otzaria) }
    @discardableResult func commit(_ backend: BackendID) -> Bool {
        activeBackendID = backend; committedBackendID = backend
        CancellationProbe.shared.record("backend.commit")
        return true
    }
}
enum BackendTransitionError: Error { case transitionSuperseded }

@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    func resetState() { CancellationProbe.shared.record("library.reset") }
}
@MainActor final class DatabaseManager {
    static let shared = DatabaseManager()
    static func validateDatabaseFolder(_ url: URL) -> String? { nil }
    func reloadConnectionAndLibrary() { CancellationProbe.shared.record("maktabah.reload") }
}
@MainActor enum AppConfig {
    static func hasCustomDatabaseFolder() -> Bool { false }
    static var databaseFilesPath: String? { nil }
    static func resetCustomModeKey() {}
    static func setupBundleMode() -> Bool { true }
    static var isUsingBundleMode: Bool { false }
}
final class CoreDatabaseDownloader: Sendable {
    func areCoreFilesReady() -> Bool { false }
    func updateToVersion(_ version: String, onProgress: @escaping @Sendable (Double, String) -> Void,
                         onCompletion: @escaping @Sendable (Error?) -> Void) {}
}
enum CoreUpdateChecker {
    enum Result: Sendable { case updateAvailable(String), current }
    static func checkAsync() async -> Result { .current }
}
@MainActor enum WelcomeScreenManager {
    static func suppressForFreshInstall() { CancellationProbe.shared.record("welcome.suppress") }
}
@MainActor enum SettingsActions {
    static func cancelBundleModeSwitch() {}
    static func selectLibraryFolder(showSuccessAlert: Bool, shouldTerminateOnCancel: Bool,
                                    onCompletion: ((Bool) -> Void)? = nil) -> Bool { false }
}
extension Logger {
    static let app = Logger(subsystem: "OtzariaCancellationOwnerComponent", category: "fixture")
}
