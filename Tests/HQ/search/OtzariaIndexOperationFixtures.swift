import Foundation
import Combine
import Synchronization

// Explicit boundary: no SQLite, Rust indexer, package transport or native UI is
// exercised by this file. The generated VM declarations and artifact service
// ownership wrapper are complete verbatim product excerpts.
actor OtzariaSearchIndexingService {
    static let shared = OtzariaSearchIndexingService()
    struct Plan: Sendable {
        let failure: Bool
        init(failure: Bool = false) { self.failure = failure }
    }
    struct Facts: Sendable {
        let active: Bool
        let calls: Int
        let held: Bool
        let cancellationObserved: Bool
    }
    private var active = false
    private var plans: [Plan] = []
    private var calls = 0
    private var entered: Set<Int> = []
    private var enteredWaiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
    private var callbacks: [Int: @Sendable (OtzariaSearchIndexProgress) -> Void] = [:]
    private var cancellationObserved = false

    func fixturePrepare(_ values: [Plan]) {
        precondition(!active && pending.isEmpty)
        plans = values; calls = 0; entered = []; enteredWaiters = [:]
        callbacks = [:]; cancellationObserved = false
    }
    func fixtureEntered(_ index: Int = 0) async {
        if entered.contains(index) { return }
        await withCheckedContinuation { enteredWaiters[index, default: []].append($0) }
    }
    func fixtureRelease(_ index: Int = 0) {
        guard let value = pending.removeValue(forKey: index) else {
            preconditionFailure("No owned index boundary to release")
        }
        value.resume()
    }
    func fixtureEmit(_ progress: OtzariaSearchIndexProgress, index: Int = 0) {
        guard let callback = callbacks[index] else { preconditionFailure("No original callback") }
        callback(progress)
    }
    func fixtureFacts() -> Facts {
        .init(active: active, calls: calls, held: !pending.isEmpty,
              cancellationObserved: cancellationObserved)
    }
    func rebuildIndex(databasePath: String,
                      progress: @escaping @Sendable (OtzariaSearchIndexProgress) -> Void) async throws -> UInt64 {
        guard !active else {
            throw OtzariaSearchError.invalidEngineResponse("An Otzaria index build is already running")
        }
        active = true
        defer { active = false }
        let index = calls; calls += 1
        precondition(index < plans.count, "Unexpected index boundary dispatch")
        let plan = plans[index]
        callbacks[index] = progress
        await withCheckedContinuation { continuation in
            pending[index] = continuation
            entered.insert(index)
            for waiter in enteredWaiters.removeValue(forKey: index) ?? [] { waiter.resume() }
        }
        cancellationObserved = Task.isCancelled
        try Task.checkCancellation()
        if plan.failure {
            throw OtzariaSearchError.invalidEngineResponse("owned-index-boundary-error")
        }
        return 73
    }
}

enum OtzariaIndexFileLogger {
    static func clearLog() {}
    static func logError(_ message: String, error: Error) {}
}

struct FixtureIndexCheckpoint {
    let committedBooks: Int
    let totalBooks: Int
}
extension OtzariaSearchIndexManager {
    // Explicit checkpoint presentation boundary, not disk/checkpoint acceptance.
    func buildingIndexURL(for path: String) -> URL {
        URL(fileURLWithPath: path).appendingPathExtension("owned-building")
    }
    func checkpoint(indexURL: URL) -> FixtureIndexCheckpoint? {
        .init(committedBooks: 2, totalBooks: 5)
    }
}

actor FixtureSearchLatch {
    private var pending: CheckedContinuation<Void, Never>?
    private var entering: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        await withCheckedContinuation { continuation in
            pending = continuation
            for waiter in entering { waiter.resume() }
            entering = []
        }
    }
    func entered() async {
        if pending != nil { return }
        await withCheckedContinuation { entering.append($0) }
    }
    func release() {
        precondition(pending != nil)
        pending?.resume()
        pending = nil
    }
}

// Appended in the same generated file as the verbatim VM. These observers
// capture original owned task handles; they do not replace product terminals.
extension OtzariaTextSearchViewModel {
    func fixtureIndexCompletion() -> Task<Void, Never>? {
__COMPLETION_ADAPTER__
    }
    func fixtureSearchHandoff(_ task: Task<Void, Never>) {
        // Boundary for the real search() generation/slot handoff. This test does
        // not claim to run an engine query, result mapping or pagination.
        searchGeneration += 1
        currentTask = task
    }
    func fixtureHasSearchTask() -> Bool { currentTask != nil }
}
