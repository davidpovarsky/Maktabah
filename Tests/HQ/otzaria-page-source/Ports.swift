import Foundation
import Combine

// Explicit component ports. The real view model, result item, source locators,
// request/page/store, and page ledger are compiled whole and unchanged.
// No real FFI/index, installer, network, database, app or UI is exercised here.
enum FixtureEnvironment {
    static let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["OTZ_PAGE_FIXTURE_ROOT"]!, isDirectory: true)
}
enum FixtureFailure: LocalizedError {
    case unexpected, page, newQuery, gateTimeout
    var errorDescription: String? {
        switch self {
        case .unexpected: "unused component boundary"
        case .page: "fixture page error"
        case .newQuery: "fixture new search error"
        case .gateTimeout: "fixture gate timeout"
        }
    }
}
protocol CopyableResult { func formatForClipboard() -> String }
extension String { func convertToArabicDigits() -> String { self } }
extension NSAttributedString {
    func archivedData() -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        NSAttributedString(string: String(decoding: data, as: UTF8.self))
    }
}
final class FixtureValue<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func read() -> Value { lock.lock(); defer { lock.unlock() }; return value }
    func update<T>(_ body: (inout Value) -> T) -> T {
        lock.lock(); defer { lock.unlock() }; return body(&value)
    }
}
final class FixtureGate: @unchecked Sendable {
    private struct State {
        var entered = false
        var released = false
        var exited = false
        var arrivals: [CheckedContinuation<Void, Never>] = []
    }
    private let state = FixtureValue(State())
    private let semaphore = DispatchSemaphore(value: 0)
    func block() throws {
        let arrivals = state.update { state in
            precondition(!state.entered)
            state.entered = true
            let values = state.arrivals; state.arrivals = []
            return values
        }
        arrivals.forEach { $0.resume() }
        let result = semaphore.wait(timeout: .now() + 10)
        state.update { $0.exited = true }
        guard result == .success else { throw FixtureFailure.gateTimeout }
    }
    func waitUntilEntered() async {
        await withCheckedContinuation { continuation in
            let resume = state.update { state in
                if state.entered { return true }
                state.arrivals.append(continuation)
                return false
            }
            if resume { continuation.resume() }
        }
    }
    func release() {
        let signal = state.update { state in
            if state.released { return false }
            state.released = true
            return true
        }
        if signal { semaphore.signal() }
    }
    var isClosed: Bool { let s = state.read(); return s.entered && s.released && s.exited && s.arrivals.isEmpty }
}
enum OtzariaDataProfileRegistry {
    private static let selected = FixtureValue("fixture-profile")
    static var activeProfileID: String {
        get { selected.read() }
        set { selected.update { $0 = newValue } }
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let selected = FixtureValue<String?>(nil)
    var databasePath: String? {
        get { selected.read() }
        set { selected.update { $0 = newValue } }
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 0
}
final class OtzariaDatabaseAccessController: @unchecked Sendable {
    enum Source: Sendable { case managedInternal, external }
    struct SelectionObservation: Equatable, Sendable { let url: URL? }
    static let shared = OtzariaDatabaseAccessController()
    var source: Source { .external }
    func selectionObservation() -> SelectionObservation {
        .init(url: OtzariaMaktabahBridge.shared.databasePath.map { URL(fileURLWithPath: $0) })
    }
}
struct OtzariaSearchArtifactStorage: Sendable {
    init() throws {}
    func stagingURL(databasePath: String) -> URL { FixtureEnvironment.root.appendingPathComponent("absent-staging") }
}
final class OtzariaSearchIndexManager: Sendable {
    static let shared = OtzariaSearchIndexManager()
    func indexURL(for path: String) -> URL { FixtureEnvironment.root.appendingPathComponent("index") }
    func previousIndexURL(for path: String) -> URL { FixtureEnvironment.root.appendingPathComponent("absent-previous") }
    func buildingIndexURL(for path: String) -> URL { FixtureEnvironment.root.appendingPathComponent("absent-building") }
    func validateCurrentIndex(databasePath: String) throws -> UInt64 { 300 }
    func trustedManagedArtifactIdentity(databasePath: String) -> String? { nil }
    func compatibility(databasePath: String) -> OtzariaIndexCompatibility? { nil }
    func checkpoint(indexURL: URL) -> OtzariaIndexCheckpoint? { nil }
}
struct FixtureIndexingProgress: Sendable {
    let processedBooks: Int; let totalBooks: Int; let processedLines: Int
}
actor OtzariaSearchIndexingService {
    static let shared = OtzariaSearchIndexingService()
    func rebuildIndex(databasePath: String, progress: @escaping @Sendable (FixtureIndexingProgress) -> Void) throws -> UInt64 {
        throw FixtureFailure.unexpected
    }
}
struct OtzariaSearchArtifactProgress: Sendable {
    enum Stage: Sendable { case downloading, verifying, extracting, installing, ready }
    let stage: Stage; let completedBytes: Int64; let totalBytes: Int64
}
struct FixtureArtifactPackage: Sendable { let packagedBytes: Int64 }
struct FixtureArtifactManifest: Sendable { let artifactIdentity: String; let lexicalArtifact: FixtureArtifactPackage }
struct FixtureResolvedArtifact: Sendable { let manifest: FixtureArtifactManifest }
struct OtzariaSearchArtifactAvailability: Sendable {
    let artifact: FixtureResolvedArtifact; let requiredFreeBytes: Int64; let availableFreeBytes: Int64
}
actor OtzariaSearchArtifactService {
    static let shared = OtzariaSearchArtifactService()
    func install(databasePath: String, progress: @escaping @Sendable (OtzariaSearchArtifactProgress) -> Void) throws -> UInt64 {
        throw FixtureFailure.unexpected
    }
    func checkAvailability(databasePath: String) throws -> OtzariaSearchArtifactAvailability { throw FixtureFailure.unexpected }
    func cancel() {}
    func recoverInterruptedInstallation(databasePath: String, profileID: String) async throws { throw FixtureFailure.unexpected }
    func removeManagedIndex(databasePath: String, admit: @escaping @MainActor @Sendable () throws -> Void) async throws {
        throw FixtureFailure.unexpected
    }
}
enum OtzariaSearchArtifactPolicy {
    enum Disposition { case repairRequired, updateAvailable, available }
    static func managedDiscoveryDisposition(trustedArtifactIdentity: String?, availableArtifactIdentity: String) -> Disposition {
        .available
    }
}
enum OtzariaSearchArtifactError: Error { case incompatible(String) }
enum ITorahStorageLock {
    struct AcquisitionError: Error { static let errorDomain = "FixtureUnusedLockError" }
}
actor OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    private(set) var completedRefreshes = 0
    func refreshIfNeeded() async throws -> Bool { completedRefreshes += 1; return false }
}
enum OtzariaIndexFileLogger {
    static func logError(_ message: String, error: Error) {}
    static func log(_ message: String) {}
    static func clearLog() {}
    static func logFileURL() -> URL? { nil }
    static func readLogText() -> String { "" }
}
enum OtzariaSearchEngineBridge {
    static func buildInfo() throws -> OtzariaSearchEngineBuildInfo { throw FixtureFailure.unexpected }
}
struct FixtureWitness: Equatable, Sendable {
    let revision: UInt64
    let fingerprint: Data?
}
struct FixtureRequest: Sendable {
    let request: OtzariaSearchRequest
    let witness: FixtureWitness
}
final class OtzariaTantivySearchRepository: @unchecked Sendable {
    enum Reply: Sendable {
        case page(OtzariaSearchPage)
        case failure(FixtureFailure)
        case held(OtzariaSearchPage, FixtureGate)
    }
    private struct State {
        var revision: UInt64 = 0
        var fingerprint: Data? = nil
        var replies: [String: [Int: Reply]] = [:]
        var requests: [FixtureRequest] = []
        var observationGate: FixtureGate?
        var mappingGate: FixtureGate?
        var dropMapping = false
        var gates: [FixtureGate] = []
        var activeQueries = 0
        var observations = 0
    }
    static let shared = OtzariaTantivySearchRepository()
    private let state = FixtureValue(State())
    var witness: FixtureWitness { state.update { .init(revision: $0.revision, fingerprint: $0.fingerprint) } }
    var requests: [FixtureRequest] { state.read().requests }
    var activeQueries: Int { state.read().activeQueries }
    var observations: Int { state.read().observations }
    var allGatesClosed: Bool { state.read().gates.allSatisfy(\.isClosed) }
    func reset(_ identity: String) {
        state.update { state in
            precondition(state.activeQueries == 0 && state.gates.allSatisfy(\.isClosed))
            state = State(revision: state.revision + 100, fingerprint: Data(identity.utf8))
        }
    }
    func replace(_ fingerprint: Data?, advance: UInt64 = 1) {
        state.update { $0.revision += advance; $0.fingerprint = fingerprint }
    }
    func invalidate(databasePath: String) { state.update { $0.revision += 1 } }
    func resourceObservation(databasePath: String) -> (revision: UInt64, fingerprint: Data?) {
        let (witness, gate) = state.update { state in
            state.observations += 1
            let gate = state.observationGate
            state.observationGate = nil
            return (FixtureWitness(revision: state.revision, fingerprint: state.fingerprint), gate)
        }
        if let gate { try! gate.block() }
        return (witness.revision, witness.fingerprint)
    }
    func holdNextObservation() -> FixtureGate {
        let gate = FixtureGate()
        state.update { precondition($0.observationGate == nil); $0.observationGate = gate; $0.gates.append(gate) }
        return gate
    }
    func holdNextMapping() -> FixtureGate {
        let gate = FixtureGate()
        state.update { precondition($0.mappingGate == nil); $0.mappingGate = gate; $0.gates.append(gate) }
        return gate
    }
    func dropNextMappedItem() { state.update { $0.dropMapping = true } }
    func set(query: String, offset: Int, reply: Reply) {
        state.update {
            $0.replies[query, default: [:]][offset] = reply
            if case .held(_, let gate) = reply { $0.gates.append(gate) }
        }
    }
    func search(databasePath: String, request: OtzariaSearchRequest) throws -> OtzariaSearchPage {
        let reply = state.update { state in
            state.activeQueries += 1
            state.requests.append(.init(request: request, witness: .init(revision: state.revision, fingerprint: state.fingerprint)))
            return state.replies[request.query]?[request.offset] ?? .failure(.unexpected)
        }
        defer { state.update { $0.activeQueries -= 1 } }
        switch reply {
        case .page(let page): return page
        case .failure(let failure): throw failure
        case .held(let page, let gate): try gate.block(); return page
        }
    }
    func navigationItems(from page: OtzariaSearchPage) -> [SearchResultItem] {
        let (gate, drop) = state.update { state in
            let values = (state.mappingGate, state.dropMapping)
            state.mappingGate = nil; state.dropMapping = false
            return values
        }
        if let gate { try! gate.block() }
        var items = page.results.map { hit in
            SearchResultItem(
                archive: "Otzaria", tableName: hit.filePath, bookId: 7,
                bookTitle: hit.title, page: Int(hit.id), part: 1,
                attributedText: NSAttributedString(string: hit.text),
                backendLocator: .init(backend: .otzaria, workKey: "book:7", position: .legacyLine(Int(hit.id))),
                locationDisplayText: hit.reference, backendHitID: hit.stableHitID
            )
        }
        if drop, !items.isEmpty { items.removeLast() }
        return items
    }
    func documentCount(databasePath: String) throws -> UInt64 { 300 }
}
