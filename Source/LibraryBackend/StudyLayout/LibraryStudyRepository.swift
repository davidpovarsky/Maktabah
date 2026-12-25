import Foundation

/// Scene/reader-owned data cache. Replacing a backend resource, changing the
/// document or cancelling a UI task cannot publish an earlier request's data.
@MainActor
final class LibraryStudyRepository {
    typealias GraphLoader = @MainActor @Sendable (LibraryTextSection) async throws -> LibraryStudyGraph
    typealias TextLoader = @MainActor @Sendable (LibraryStudyLink, LibraryTextVersionSelection?) async throws -> [LibraryTextSegment]

    typealias BatchLoader = @MainActor @Sendable (LibraryStudyTextBatch) async throws -> [String: [LibraryTextSegment]]

    static let noMatchingText = "Linked text has no matching segments"

    private let resourceGeneration: @MainActor @Sendable () async -> UInt64
    private let graphLoader: GraphLoader
    private let textLoader: TextLoader
    private let batchLoader: BatchLoader
    private var epoch: UInt64 = 0
    private var lastGeneration: UInt64?
    private var graphs = StudyCache<GraphKey, LibraryStudyGraph>(maximumEntries: 8, maximumCost: 2 * 1_024 * 1_024)
    private var texts = StudyCache<TextKey, [LibraryTextSegment]>(maximumEntries: 80, maximumCost: 4 * 1_024 * 1_024)
    private let textRequests = StudyTextRequests<TextKey, [LibraryTextSegment]>(maximumConcurrent: 3)

    init(generation: @escaping @MainActor @Sendable () async -> UInt64,
         graphLoader: @escaping GraphLoader, textLoader: @escaping TextLoader,
         batchLoader: @escaping BatchLoader = { _ in [:] }) {
        self.resourceGeneration = generation
        self.graphLoader = graphLoader
        self.textLoader = textLoader
        self.batchLoader = batchLoader
    }

    func invalidate() {
        epoch &+= 1
        graphs.removeAll()
        texts.removeAll()
        textRequests.invalidate()
    }

    func graph(for section: LibraryTextSection, sourceVersion: LibraryTextVersionSelection? = nil) async throws -> LibraryStudyGraph {
        try Task.checkCancellation()
        let generation = await currentGeneration()
        let requestEpoch = epoch
        let key = GraphKey(section: section.locator, anchors: section.segments.map(\.locator), sourceVersion: sourceVersion)
        if let cached = graphs.value(for: key) {
            try await validate(generation: generation, epoch: requestEpoch)
            return cached
        }
        let loader = graphLoader
        let result = try await cancellable { try await loader(section) }
        try await validate(generation: generation, epoch: requestEpoch)
        guard result.sectionLocator == section.locator else { throw LibraryBackendError.invalidResponse("Study graph belongs to another section") }
        graphs.insert(result, for: key, cost: result.links.reduce(0) { $0 + $1.id.utf8.count
            + $1.sourceLocators.reduce(0) { $0 + $1.persistenceKey.utf8.count }
            + $1.targetLocators.reduce(0) { $0 + $1.persistenceKey.utf8.count }
            + ($1.source.primaryText?.utf8.count ?? 0) + ($1.source.translation?.utf8.count ?? 0) + 256 })
        return result
    }

    func text(for link: LibraryStudyLink, version: LibraryTextVersionSelection? = nil) async throws -> [LibraryTextSegment] {
        try Task.checkCancellation()
        let generation = await currentGeneration()
        let requestEpoch = epoch
        let key = TextKey(targets: link.targetLocators, version: version)
        if let cached = texts.value(for: key) {
            try await validate(generation: generation, epoch: requestEpoch)
            return cached
        }
        let loader = textLoader
        let lease = try await textRequests.acquire(for: key) { try await loader(link, version) }
        defer { textRequests.release(lease) }
        let result = lease.value
        try await validate(generation: generation, epoch: requestEpoch)
        guard !result.isEmpty else { throw LibraryBackendError.invalidResponse(Self.noMatchingText) }
        guard result.allSatisfy({ $0.locator.backend == link.source.locator.backend && $0.locator.workKey == link.source.locator.workKey }) else {
            throw LibraryBackendError.invalidResponse("Linked text changed source identity")
        }
        texts.insert(result, for: key, cost: result.reduce(0) {
            $0 + $1.primaryText.utf8.count + ($1.translation?.utf8.count ?? 0) + $1.locator.persistenceKey.utf8.count + 64
        })
        return result
    }

    /// Many comments in one read, by link. The caller keeps them with the section.
    func texts(for batch: LibraryStudyTextBatch) async throws -> [String: [LibraryTextSegment]] {
        try Task.checkCancellation()
        let generation = await currentGeneration()
        let requestEpoch = epoch
        let loader = batchLoader
        let result = try await cancellable { try await loader(batch) }
        try await validate(generation: generation, epoch: requestEpoch)
        let works = Dictionary(batch.links.map { ($0.id, $0.source.locator) }, uniquingKeysWith: { first, _ in first })
        guard result.allSatisfy({ id, segments in
            guard let work = works[id] else { return false }
            return segments.allSatisfy { $0.locator.backend == work.backend && $0.locator.workKey == work.workKey }
        }) else { throw LibraryBackendError.invalidResponse("Linked text changed source identity") }
        return result
    }

    private func currentGeneration() async -> UInt64 {
        let current = await resourceGeneration()
        if lastGeneration != current { invalidate(); lastGeneration = current }
        return current
    }

    private func validate(generation: UInt64, epoch requestEpoch: UInt64) async throws {
        try Task.checkCancellation()
        let currentGeneration = await resourceGeneration()
        try Task.checkCancellation()
        guard currentGeneration == generation, epoch == requestEpoch else { throw LibraryBackendError.staleRequest }
    }

    private func cancellable<T: Sendable>(_ operation: @escaping @MainActor @Sendable () async throws -> T) async throws -> T {
        let task = Task { try await operation() }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            return value
        } onCancel: { task.cancel() }
    }

    private struct GraphKey: Hashable {
        let section: TextLocator
        let anchors: [TextLocator]
        let sourceVersion: LibraryTextVersionSelection?
    }
    private struct TextKey: Hashable, Sendable { let targets: [TextLocator]; let version: LibraryTextVersionSelection? }
}

/// Coalesces visible-row loads within this reader, while keeping independent
/// cancellation and one physical concurrency budget for the original provider.
/// A completed value remains shared until every consumer has passed the
/// repository's original source/epoch validation and released its lease.
@MainActor
private final class StudyTextRequests<Key: Hashable & Sendable, Value: Sendable> {
    struct Lease: Sendable {
        let key: Key
        let requestID: UUID
        let consumerID: UUID
        let value: Value
    }
    private struct Request {
        let id = UUID()
        let operation: @MainActor @Sendable () async throws -> Value
        var consumers: Set<UUID> = []
        var waiters: [UUID: CheckedContinuation<Lease, Error>] = [:]
        var task: Task<Void, Never>?
        var value: Value?
    }
    private let maximumConcurrent: Int
    private var requests: [Key: Request] = [:]
    private var queue: [(key: Key, id: UUID)] = []
    private var queueIndex = 0
    /// Cancelled native callbacks retain their slot until actual completion.
    private var running: Set<UUID> = []

    init(maximumConcurrent: Int) { self.maximumConcurrent = max(1, maximumConcurrent) }

    func acquire(for key: Key, operation: @escaping @MainActor @Sendable () async throws -> Value) async throws -> Lease {
        try Task.checkCancellation()
        let consumerID = UUID()
        let lease: Lease
        do {
            lease = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    guard !Task.isCancelled else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    var request: Request
                    if let existing = requests[key] { request = existing }
                    else {
                        request = Request(operation: operation)
                        queue.append((key, request.id))
                    }
                    request.consumers.insert(consumerID)
                    if let value = request.value {
                        requests[key] = request
                        continuation.resume(returning: Lease(key: key, requestID: request.id,
                            consumerID: consumerID, value: value))
                    } else {
                        request.waiters[consumerID] = continuation
                        requests[key] = request
                        startAvailable()
                    }
                }
            } onCancel: {
                Task { @MainActor [weak self] in self?.cancel(key: key, consumerID: consumerID) }
            }
        } catch {
            try Task.checkCancellation()
            throw error
        }
        // Completion and caller cancellation can race on the main actor.
        // Never leave an already delivered, cancelled consumer holding a lease.
        if Task.isCancelled {
            release(lease)
            throw CancellationError()
        }
        return lease
    }

    func release(_ lease: Lease) {
        guard let request = requests[lease.key], request.id == lease.requestID else { return }
        cancel(key: lease.key, consumerID: lease.consumerID)
    }

    func invalidate() {
        let previous = requests
        requests.removeAll()
        queue.removeAll(keepingCapacity: true)
        queueIndex = 0
        for request in previous.values {
            request.task?.cancel()
            for waiter in request.waiters.values { waiter.resume(throwing: LibraryBackendError.staleRequest) }
        }
        // Running callbacks may ignore cancellation. Their completion owns the
        // slot release; a fresh source cannot start extra physical loads early.
    }

    private func cancel(key: Key, consumerID: UUID) {
        guard var request = requests[key], request.consumers.remove(consumerID) != nil else { return }
        let waiter = request.waiters.removeValue(forKey: consumerID)
        if request.consumers.isEmpty {
            requests.removeValue(forKey: key)
            request.task?.cancel()
        } else {
            requests[key] = request
        }
        waiter?.resume(throwing: CancellationError())
        startAvailable()
    }

    private func startAvailable() {
        while running.count < maximumConcurrent, queueIndex < queue.count {
            let queued = queue[queueIndex]
            queueIndex += 1
            guard var request = requests[queued.key], request.id == queued.id,
                  request.task == nil, request.value == nil else { continue }
            let operation = request.operation
            running.insert(request.id)
            request.task = Task { @MainActor [weak self] in
                let result: Result<Value, Error>
                do { result = .success(try await operation()) }
                catch { result = .failure(error) }
                self?.complete(key: queued.key, requestID: queued.id, result: result)
            }
            requests[queued.key] = request
        }
        if queueIndex == queue.count {
            queue.removeAll(keepingCapacity: true)
            queueIndex = 0
        }
    }

    private func complete(key: Key, requestID: UUID, result: Result<Value, Error>) {
        guard running.remove(requestID) != nil else { return }
        if var request = requests[key], request.id == requestID {
            let waiters = request.waiters
            request.waiters.removeAll()
            request.task = nil
            switch result {
            case .success(let value):
                request.value = value
                requests[key] = request
                for (consumerID, waiter) in waiters {
                    waiter.resume(returning: Lease(key: key, requestID: requestID,
                        consumerID: consumerID, value: value))
                }
            case .failure(let error):
                requests.removeValue(forKey: key)
                for waiter in waiters.values { waiter.resume(throwing: error) }
            }
        }
        startAvailable()
    }
}

private struct StudyCache<Key: Hashable, Value> {
    let maximumEntries: Int
    let maximumCost: Int
    private var entries: [Key: (value: Value, cost: Int)] = [:]
    private var order: [Key] = []
    private var totalCost = 0

    init(maximumEntries: Int, maximumCost: Int) {
        self.maximumEntries = maximumEntries; self.maximumCost = maximumCost
    }

    mutating func value(for key: Key) -> Value? {
        guard let entry = entries[key] else { return nil }
        order.removeAll { $0 == key }; order.append(key)
        return entry.value
    }

    mutating func insert(_ value: Value, for key: Key, cost: Int) {
        guard cost <= maximumCost else { return }
        if let previous = entries.removeValue(forKey: key) { totalCost -= previous.cost }
        order.removeAll { $0 == key }
        entries[key] = (value, cost); order.append(key); totalCost += cost
        while (order.count > maximumEntries || totalCost > maximumCost), let first = order.first {
            order.removeFirst()
            if let removed = entries.removeValue(forKey: first) { totalCost -= removed.cost }
        }
    }

    mutating func removeAll() { entries.removeAll(); order.removeAll(); totalCost = 0 }
}
