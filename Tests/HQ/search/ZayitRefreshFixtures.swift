import Combine
import Foundation

// Explicit dependency boundaries only. The original controller and its state,
// manifest and error definitions are extracted byte-for-byte by the runner.
@MainActor
final class OtzariaDatabaseAccessController {
    static let shared = OtzariaDatabaseAccessController()
    enum Source: Equatable, Sendable { case managedInternal, externalBookmark }
    struct SelectionObservation: Equatable, Sendable {
        let url: URL?
        let source: Source?
        let revision: UInt64
        var sharedSelectionRevision: UUID? = nil
    }
    private var observation = SelectionObservation(
        url: URL(fileURLWithPath: "/fixture/database-A.db"),
        source: .managedInternal, revision: 1
    )
    func selectionObservation() -> SelectionObservation { observation }
    func select(_ url: URL?) {
        observation = .init(url: url, source: url == nil ? nil : .managedInternal,
                            revision: observation.revision &+ 1,
                            sharedSelectionRevision: UUID())
    }
    func republishSharedRevision() {
        observation = .init(url: observation.url, source: observation.source,
                            revision: observation.revision,
                            sharedSelectionRevision: UUID())
    }
}

enum OtzariaDataProfileRegistry {
    static let productionID = "production"
    @MainActor static var activeIdentity: (id: String, version: Int) = ("production", 1)
}

@MainActor
enum ZayitSearchExistingDatabaseProvider {
    // Original provider -> bridge -> access controller uses this same observation.
    static var currentURL: URL? { OtzariaDatabaseAccessController.shared.selectionObservation().url }
}

@MainActor
final class OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    var validatedDatabaseURL: URL? = URL(fileURLWithPath: "/fixture/lexical.db")
}

struct RefreshFixtureError: Error, CustomStringConvertible, Sendable {
    let description: String
}

actor ZayitSearchArtifactService {
    static let shared = ZayitSearchArtifactService()
    typealias Progress = @Sendable (ZayitSearchPackageState) -> Void
    struct Request: Sendable {
        enum Kind: String, Sendable { case status, discover, remove, install }
        let id: Int
        let kind: Kind
        let database: URL?
    }
    nonisolated let requests: AsyncStream<Request>
    private let publisher: AsyncStream<Request>.Continuation
    private var serial = 0
    private var statusWaiters: [Int: CheckedContinuation<ZayitSearchPackageState, Never>] = [:]
    private var discoveryWaiters: [Int: CheckedContinuation<ZayitSearchPackageState, Error>] = [:]
    private var installWaiters: [Int: CheckedContinuation<Void, Error>] = [:]
    private var installProgress: [Int: Progress] = [:]
    private var history: [Request] = []
    private var automaticStatus: ZayitSearchPackageState?

    init() {
        let channel = AsyncStream<Request>.makeStream()
        requests = channel.stream
        publisher = channel.continuation
    }
    private func request(_ kind: Request.Kind, database: URL?) -> Request {
        serial += 1
        let value = Request(id: serial, kind: kind, database: database)
        history.append(value)
        return value
    }
    func status(databaseURL: URL?) async -> ZayitSearchPackageState {
        let value = request(.status, database: databaseURL)
        if let automaticStatus {
            publisher.yield(value)
            return automaticStatus
        }
        return await withCheckedContinuation { continuation in
            statusWaiters[value.id] = continuation
            publisher.yield(value)
        }
    }
    func discover(databaseURL: URL) async throws -> ZayitSearchPackageState {
        let value = request(.discover, database: databaseURL)
        return try await withCheckedThrowingContinuation { continuation in
            discoveryWaiters[value.id] = continuation
            publisher.yield(value)
        }
    }
    func reply(_ request: Request, _ state: ZayitSearchPackageState) throws {
        switch request.kind {
        case .status:
            guard let continuation = statusWaiters.removeValue(forKey: request.id) else {
                throw RefreshFixtureError(description: "No held status \(request.id)")
            }
            continuation.resume(returning: state)
        case .discover:
            guard let continuation = discoveryWaiters.removeValue(forKey: request.id) else {
                throw RefreshFixtureError(description: "No held discovery \(request.id)")
            }
            continuation.resume(returning: state)
        case .remove, .install:
            throw RefreshFixtureError(description: "Remove does not use a held waiter")
        }
    }
    func reject(_ request: Request, _ error: ZayitSearchDistributionError) throws {
        guard let continuation = discoveryWaiters.removeValue(forKey: request.id) else {
            throw RefreshFixtureError(description: "No held discovery to reject")
        }
        continuation.resume(throwing: error)
    }
    func useAutomaticStatus(_ state: ZayitSearchPackageState) { automaticStatus = state }
    func recordedCalls() -> [Request] { history }
    func pendingCount() -> Int { statusWaiters.count + discoveryWaiters.count + installWaiters.count }
    func install(databaseURL: URL, lexicalDatabaseURL: URL, progress: @escaping Progress) async throws {
        let value = request(.install, database: databaseURL)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            installWaiters[value.id] = continuation
            installProgress[value.id] = progress
            publisher.yield(value)
        }
    }
    func emitProgress(_ request: Request, _ state: ZayitSearchPackageState) throws {
        guard let progress = installProgress[request.id], installWaiters[request.id] != nil else {
            throw RefreshFixtureError(description: "No held fixture installation")
        }
        progress(state)
    }
    func completeInstall(_ request: Request) throws {
        guard let continuation = installWaiters.removeValue(forKey: request.id) else {
            throw RefreshFixtureError(description: "No held installation to complete")
        }
        installProgress.removeValue(forKey: request.id)
        continuation.resume()
    }
    func cancel() {}
    func remove() async throws {
        let value = request(.remove, database: nil)
        publisher.yield(value)
    }
}

func nextValue<T: Sendable>(_ stream: AsyncStream<T>, label: String) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            var iterator = stream.makeAsyncIterator()
            guard let value = await iterator.next() else {
                throw RefreshFixtureError(description: "Closed event stream: \(label)")
            }
            return value
        }
        group.addTask {
            try await Task.sleep(for: .seconds(5))
            throw RefreshFixtureError(description: "Timed out awaiting \(label)")
        }
        defer { group.cancelAll() }
        guard let value = try await group.next() else {
            throw RefreshFixtureError(description: "No event for \(label)")
        }
        return value
    }
}

func nextRequest(_ kind: ZayitSearchArtifactService.Request.Kind) async throws
    -> ZayitSearchArtifactService.Request {
    let request = try await nextValue(ZayitSearchArtifactService.shared.requests, label: kind.rawValue)
    guard request.kind == kind else {
        throw RefreshFixtureError(description: "Expected \(kind), got \(request.kind)")
    }
    return request
}

func fixtureManifest(_ identity: String) -> ZayitSearchArtifactManifest {
    .init(manifestSchemaVersion: 1, artifactIdentity: "fixture-\(identity)", component: "fixture",
          version: "fixture-1",
          requiredDatabase: .init(releaseTag: "fixture-v1", compressedAssetSHA256: "fixture",
                                  canonicalSHA256: "fixture", bytes: 1),
          engine: .init(indexSchemaVersion: 2, builderVersion: "fixture", builderCommit: "fixture",
                        upstreamCommit: "fixture", tantivyVersion: "fixture"),
          counts: .init(books: 1, lines: 1, documents: 1, splitLines: 0),
          stableBookIdentity: .init(field: "fixture", fallback: "fixture"),
          sharedLexicalDatabase: .init(version: "fixture", sha256: "fixture", bytes: 1),
          extractedBytes: 1, packagedBytes: 1, parts: [])
}
