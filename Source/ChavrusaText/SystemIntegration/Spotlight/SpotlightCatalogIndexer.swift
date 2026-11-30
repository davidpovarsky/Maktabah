import Foundation

protocol SpotlightIndexSink: Sendable {
    func upsert(_ items: [SpotlightLibraryItem]) async throws
    func delete(_ identifiers: [String]) async throws
}

struct SpotlightIndexReceipt: Sendable, Equatable {
    let backend: BackendID
    let indexed: Int
    let deleted: Int
    let unchanged: Int
}

/// One serialized index writer. A successful OS batch is acknowledged durably;
/// interruption or an OS error leaves that batch eligible for an idempotent retry.
actor SpotlightCatalogIndexer {
    private let sink: any SpotlightIndexSink
    private let store: SpotlightProjectionStore
    private let batchSize: Int
    private var tail: (id: UUID, task: Task<SpotlightIndexReceipt, Error>)?

    init(sink: any SpotlightIndexSink, store: SpotlightProjectionStore, batchSize: Int = 200) {
        self.sink = sink
        self.store = store
        self.batchSize = min(500, max(1, batchSize))
    }

    func reconcile(_ snapshot: SpotlightCatalogSnapshot, force: Bool = false) async throws -> SpotlightIndexReceipt {
        try await enqueue { [self] in try await apply(snapshot, force: force) }
    }

    func invalidateAcknowledgements(backend: BackendID) async throws {
        _ = try await enqueue { [store] in
            try await store.invalidateAcknowledgements(backend: backend)
            return .init(backend: backend, indexed: 0, deleted: 0, unchanged: 0)
        }
    }

    private func enqueue(_ operation: @escaping @Sendable () async throws -> SpotlightIndexReceipt) async throws -> SpotlightIndexReceipt {
        let previous = tail?.task
        let id = UUID()
        let task = Task {
            _ = await previous?.result
            try Task.checkCancellation()
            return try await operation()
        }
        tail = (id, task)
        defer { if tail?.id == id { tail = nil } }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: { task.cancel() }
    }

    private func apply(_ snapshot: SpotlightCatalogSnapshot, force: Bool) async throws -> SpotlightIndexReceipt {
        try Task.checkCancellation()
        let previous = try await store.indexedFingerprints(backend: snapshot.backend)
        var desired: Set<String> = []
        var changed: [SpotlightLibraryItem] = []
        for item in snapshot.items {
            try Task.checkCancellation()
            guard item.identity.backend == snapshot.backend, item.identity.isValid,
                  desired.insert(item.id).inserted else { throw SpotlightLibraryError.inconsistentSource }
            let fingerprint = try item.fingerprint()
            if force || previous[item.id] != fingerprint { changed.append(item) }
        }
        let deleted = previous.keys.filter { !desired.contains($0) }.sorted()
        // Index new metadata before removing old rows. A failed addition never
        // turns a complete source into an accidentally empty system library.
        for start in stride(from: 0, to: changed.count, by: batchSize) {
            try Task.checkCancellation()
            let batch = Array(changed[start..<min(start + batchSize, changed.count)])
            try await store.stage(batch)
            try await sink.upsert(batch)
            // Once accepted by the OS, checkpoint even if cancellation arrived
            // during its callback. The next batch observes cancellation.
            try await store.acknowledge(batch)
        }
        for start in stride(from: 0, to: deleted.count, by: batchSize) {
            try Task.checkCancellation()
            let batch = Array(deleted[start..<min(start + batchSize, deleted.count)])
            try await sink.delete(batch)
            try await store.remove(batch)
        }
        return .init(backend: snapshot.backend, indexed: changed.count, deleted: deleted.count,
            unchanged: snapshot.items.count - changed.count)
    }
}
