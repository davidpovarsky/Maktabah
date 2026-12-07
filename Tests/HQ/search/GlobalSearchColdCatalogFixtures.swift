// Readiness and external RPC are explicit boundaries. No live catalog or network runs.
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var booksById: [Int: BooksData] = [:]
    var isDataLoaded = false
    var loadedBackendID: BackendID?
    var loadedBackendGeneration: UInt64?
    var requested: [[Int]] = []
    var startedLoads = 0
    private var pending: [CheckedContinuation<Void, Never>] = []
    private var arrivals: [(Int, CheckedContinuation<Void, Never>)] = []
    func reset() {
        precondition(pending.isEmpty)
        booksById = [:]; isDataLoaded = false; loadedBackendID = nil
        loadedBackendGeneration = nil; startedLoads = 0; requested = []
    }
    nonisolated func getBook(_ ids: [Int]) -> [BooksData] {
        // The original synchronous resolver is nonisolated. All controls call it on MainActor.
        MainActor.assumeIsolated {
            requested.append(ids); return ids.compactMap { booksById[$0] }
        }
    }
    func loadData() async {
        startedLoads += 1
        let ready = arrivals.filter { startedLoads >= $0.0 }
        arrivals.removeAll { startedLoads >= $0.0 }
        for (_, waiter) in ready { waiter.resume() }
        await withCheckedContinuation { pending.append($0) }
    }
    func awaitLoad(_ count: Int = 1) async {
        if startedLoads >= count { return }
        await withCheckedContinuation { arrivals.append((count, $0)) }
    }
    func finishLoad(books: [Int: BooksData], backend: BackendID,
                    generation: UInt64, loaded: Bool = true) {
        precondition(!pending.isEmpty)
        booksById = books; isDataLoaded = loaded
        loadedBackendID = backend; loadedBackendGeneration = generation
        pending.removeFirst().resume()
    }
    func performSearch(params: LibrarySearchParams, callbacks: LibrarySearchCallbacks) async {
        preconditionFailure("Native scanner outside cold generic catalog controls")
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    @MainActor func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData {
        guard let book = LibraryDataManager.shared.booksById[expectedBookId] else { throw LibraryBackendError.invalidLocator }
        return book
    }
}
enum MaktabahSearchSnippetFormatter {
    static func formatSnippet(_ snippet: String) -> (NSAttributedString, [String]) {
        (NSAttributedString(string: snippet), [])
    }
}
struct SefariaRPCError: Error, Sendable { let code: String; let message: String }
struct SefariaRPCResponse: Sendable {
    let isSuccess: Bool
    let resultJson: String?
    let error: SefariaRPCError?
}
actor SefariaRuntimeManager {
    static let shared = SefariaRuntimeManager()
    var readinessFailure = false
    func setFailure(_ failed: Bool) { readinessFailure = failed }
    func ensureSearchReady() async throws {
        if readinessFailure { throw SefariaRPCError(code: "FIXTURE_NOT_READY", message: "Explicit readiness failure") }
    }
}
actor SefariaJSRPCBridge {
    static let shared = SefariaJSRPCBridge()
    struct Call: Sendable { let method: String; let json: String?; let timeout: Int }
    private var calls: [Call] = []
    private var failure = false
    func reset(failure: Bool = false) { calls = []; self.failure = failure }
    func snapshot() -> [Call] { calls }
    func call(method: String, paramsJson: String?, timeoutMs: Int) async throws -> SefariaRPCResponse {
        calls.append(Call(method: method, json: paramsJson, timeout: timeoutMs))
        if failure { return SefariaRPCResponse(isSuccess: false, resultJson: nil,
                     error: SefariaRPCError(code: "EXPLICIT_RPC_FAILURE", message: "fixture")) }
        return SefariaRPCResponse(isSuccess: true,
            resultJson: #"{"hits":[],"total":0,"start":0}"#, error: nil)
    }
}
