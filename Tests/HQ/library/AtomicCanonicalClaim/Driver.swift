import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// The product is compiled as complete original Registry + Models files.
// This suite invokes only public CrossBackendBookIdentityIndex methods.
// A barrier coordinates real worker threads before each call; it neither
// instruments the product's locks nor recreates the matching algorithm.
private final class RoundBarrier: @unchecked Sendable {
    private let condition = NSCondition()
    private let width: Int
    private var arrived = 0
    private var phase = 0
    private var broken = false
    init(width: Int) { self.width = width }

    func arrive() -> Bool {
        condition.lock(); defer { condition.unlock() }
        if broken { return false }
        let previous = phase
        arrived += 1
        if arrived == width {
            arrived = 0
            phase += 1
            condition.broadcast()
            return true
        }
        let deadline = Date().addingTimeInterval(1)
        while phase == previous && !broken {
            if !condition.wait(until: deadline) {
                broken = true
                condition.broadcast()
            }
        }
        return !broken
    }

    func cancel() {
        condition.lock(); defer { condition.unlock() }
        broken = true
        condition.broadcast()
    }
}

private struct RoundFixture: Sendable {
    let index: CrossBackendBookIdentityIndex
    let works: [LibraryWork]
}

private final class ParallelResults: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [[Int?]]
    private var completed: [[Bool]]
    init(rounds: Int, workers: Int) {
        values = Array(repeating: Array(repeating: nil, count: workers), count: rounds)
        completed = Array(repeating: Array(repeating: false, count: workers), count: rounds)
    }
    func record(round: Int, worker: Int, value: Int?) {
        lock.lock(); defer { lock.unlock() }
        values[round][worker] = value
        completed[round][worker] = true
    }
    func snapshot() -> (values: [[Int?]], completed: [[Bool]]) {
        lock.lock(); defer { lock.unlock() }
        return (values, completed)
    }
}

private struct ContentionOutcome {
    let joined: Bool
    let completedCalls: Int
    let values: [[Int?]]
}

private func contend(_ fixtures: [RoundFixture], workers: Int) -> ContentionOutcome {
    let barrier = RoundBarrier(width: workers)
    let output = ParallelResults(rounds: fixtures.count, workers: workers)
    let group = DispatchGroup()
    for worker in 0..<workers {
        group.enter()
        Thread.detachNewThread {
            defer { group.leave() }
            for (round, fixture) in fixtures.enumerated() {
                guard barrier.arrive() else { return }
                let value = fixture.index.canonicalID(for: fixture.works[worker])
                output.record(round: round, worker: worker, value: value)
            }
        }
    }
    let joined = group.wait(timeout: .now() + 2) == .success
    if !joined {
        barrier.cancel()
        _ = group.wait(timeout: .now() + 0.5)
    }
    let snapshot = output.snapshot()
    return .init(joined: joined,
                 completedCalls: snapshot.completed.flatMap { $0 }.filter { $0 }.count,
                 values: snapshot.values)
}

@MainActor
private enum IdentityChecks {
    struct CaseResult: Codable {
        let name: String
        let assertions: Int
        let failures: [String]
        let metrics: [String: Int]
    }
    static var results: [CaseResult] = []
    static var assertions = 0
    static var failures: [String] = []
    static var metrics: [String: Int] = [:]
    static var duplicateSamples: [[String: String]] = []

    static func check(_ condition: Bool, _ message: String) {
        assertions += 1
        if !condition { failures.append(message) }
    }
    static func run(_ name: String, _ body: () -> Void) {
        assertions = 0; failures = []; metrics = [:]
        body()
        results.append(.init(name: name, assertions: assertions, failures: failures, metrics: metrics))
    }
    static func work(_ key: String, backend: BackendID = .sefaria,
                     title: String = "Genesis", heTitle: String? = nil) -> LibraryWork {
        .init(locator: .init(backend: backend, workKey: key, position: .canonicalRef(key)),
              title: title, heTitle: heTitle, categories: [], description: nil)
    }

    static func all() {
        run("parallel_distinct_works_cannot_share_one_same_backend_claim") {
            let workers = 16
            let rounds = 128
            let fixtures: [RoundFixture] = (0..<rounds).map { round in
                let index = CrossBackendBookIdentityIndex()
                let title = "ספר קנוני \(round)"
                index.prepare(otzariaBooks: [(id: 10000 + round, title: title)])
                let backend: BackendID = round % 2 == 0 ? .sefaria : .sefariaEmbedded
                let works = (0..<workers).map { worker in
                    work("independent-\(round)-\(worker)", backend: backend,
                         title: "English candidate \(worker)", heTitle: title)
                }
                return .init(index: index, works: works)
            }
            let outcome = contend(fixtures, workers: workers)
            var collisionRounds = 0
            var missingWinnerRounds = 0
            var returnPublicationMismatch = 0
            for (round, fixture) in fixtures.enumerated() {
                let canonical = 10000 + round
                let returned = outcome.values[round].filter { $0 == canonical }.count
                let published = fixture.works.filter { fixture.index.canonicalID(for: $0.locator) == canonical }.count
                if returned > 1 || published > 1 {
                    collisionRounds += 1
                    if duplicateSamples.count < 8 {
                        duplicateSamples.append(["round": String(round),
                            "backend": fixture.works[0].locator.backend.rawValue,
                            "canonicalID": String(canonical), "returnedClaims": String(returned),
                            "publishedClaims": String(published)])
                    }
                }
                if returned == 0 || published == 0 { missingWinnerRounds += 1 }
                if returned != published { returnPublicationMismatch += 1 }
            }
            metrics = ["workers": workers, "rounds": rounds, "requestedCalls": workers * rounds,
                       "completedCalls": outcome.completedCalls, "collisionRounds": collisionRounds,
                       "missingWinnerRounds": missingWinnerRounds,
                       "returnPublicationMismatchRounds": returnPublicationMismatch]
            check(outcome.joined, "All real contention workers must join within the bound")
            check(outcome.completedCalls == workers * rounds, "Every scheduled original product call must execute")
            check(collisionRounds == 0, "Two distinct work keys from one backend must never claim the same canonical ID")
            check(missingWinnerRounds == 0, "Each unambiguous round must retain one successful claimant")
            check(returnPublicationMismatch == 0, "Returned claims must equal the actual published product mapping")
        }

        run("parallel_repeated_same_work_returns_existing_claim") {
            let workers = 16, rounds = 16
            let fixtures: [RoundFixture] = (0..<rounds).map { round in
                let index = CrossBackendBookIdentityIndex()
                index.prepare(otzariaBooks: [(id: 20000 + round, title: "Same work")])
                return .init(index: index, works: Array(repeating: work("same-\(round)", title: "Same work"), count: workers))
            }
            let outcome = contend(fixtures, workers: workers)
            let wrong = outcome.values.enumerated().reduce(0) { total, entry in
                total + entry.element.filter { $0 != 20000 + entry.offset }.count
            }
            metrics = ["completedCalls": outcome.completedCalls, "wrongResults": wrong]
            check(outcome.joined && outcome.completedCalls == workers * rounds, "All repeated-work callers must complete")
            check(wrong == 0, "Concurrent callers for the same work must all receive its stable canonical ID")
        }

        run("parallel_independent_titles_do_not_block_one_another") {
            let workers = 16
            let index = CrossBackendBookIdentityIndex()
            index.prepare(otzariaBooks: (0..<workers).map { (id: 30000 + $0, title: "Independent title \($0)") })
            let works = (0..<workers).map { work("distinct-\($0)", title: "Independent title \($0)") }
            let outcome = contend([.init(index: index, works: works)], workers: workers)
            let wrong = outcome.values[0].enumerated().filter { $0.element != 30000 + $0.offset }.count
            check(outcome.joined && outcome.completedCalls == workers, "All independent callers must complete")
            check(wrong == 0, "Independent exact titles must preserve distinct canonical IDs")
        }

        run("different_backends_may_share_authoritative_identity") {
            let index = CrossBackendBookIdentityIndex()
            index.prepare(otzariaBooks: [(id: 41, title: "Genesis")])
            let legacy = work("Genesis", backend: .sefaria)
            let embedded = work("Genesis", backend: .sefariaEmbedded)
            check(index.canonicalID(for: legacy) == 41, "Legacy provider must link the unique exact title")
            check(index.canonicalID(for: embedded) == 41, "Embedded provider may independently link the same source book")
            check(index.areEquivalent(legacy.locator, embedded.locator), "Source-qualified cross-provider equivalence must remain valid")
            check(index.canonicalID(for: work("competing", backend: .sefaria)) == nil, "A second work in that same provider must remain unclaimed")
        }

        run("prepared_catalog_order_and_explicit_registration_unchanged") {
            let index = CrossBackendBookIdentityIndex()
            index.prepare(otzariaBooks: [(id: 51, title: "Genesis")])
            let first = work("first")
            let second = work("second")
            index.prepare(catalogWorks: [first, first, second])
            check(index.canonicalID(for: second) == nil, "Prepared competing work must not bypass catalog admission")
            check(index.canonicalID(for: first) == 51, "First unique prepared work must retain its existing claim")
            index.register(second, canonicalID: -901)
            check(index.canonicalID(for: second) == -901, "An explicit pre-existing registration must remain authoritative")
        }

        run("ambiguous_and_unmatched_titles_remain_unclaimed") {
            let index = CrossBackendBookIdentityIndex()
            index.prepare(otzariaBooks: [(id: 61, title: "Genesis"), (id: 62, title: "בראשית")])
            check(index.canonicalID(for: work("ambiguous", title: "Genesis", heTitle: "בראשית")) == nil,
                  "Two different exact source title matches must remain ambiguous")
            check(index.canonicalID(for: work("missing", title: "Unknown")) == nil, "Unmatched title must not invent a canonical ID")
            index.prepare(otzariaBooks: [(id: 71, title: "Repeated"), (id: 72, title: "Repeated")])
            check(index.canonicalID(for: work("duplicated-source", title: "Repeated")) == nil,
                  "Non-unique source catalog title must not be linked")
        }
    }
}

@main
private struct CanonicalClaimMain {
    @MainActor static func main() throws {
        IdentityChecks.all()
        let failed = IdentityChecks.results.filter { !$0.failures.isEmpty }.count
        let output: [String: Any] = [
            "schemaVersion": 1,
            "suite": "CrossBackendBookIdentityIndex original public concurrent claims",
            "scope": "Full original Swift product; actual threads, public methods and source-qualified locators; Foundation component, not app Native",
            "cases": IdentityChecks.results.count,
            "pass": IdentityChecks.results.count - failed,
            "fail": failed,
            "assertions": IdentityChecks.results.reduce(0) { $0 + $1.assertions },
            "assertionFailures": IdentityChecks.results.reduce(0) { $0 + $1.failures.count },
            "duplicateClaimSamples": IdentityChecks.duplicateSamples,
            "results": IdentityChecks.results.map { ["name": $0.name, "assertions": $0.assertions,
                    "failures": $0.failures, "metrics": $0.metrics] as [String: Any] }
        ]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}

