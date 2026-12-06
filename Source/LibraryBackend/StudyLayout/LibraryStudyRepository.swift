import Foundation

/// Scene/reader-owned data cache. Replacing a backend resource, changing the
/// document or cancelling a UI task cannot publish an earlier request's data.
@MainActor
final class LibraryStudyRepository {
    typealias GraphLoader = @MainActor @Sendable (LibraryTextSection) async throws -> LibraryStudyGraph
    typealias TextLoader = @MainActor @Sendable (LibraryStudyLink, LibraryTextVersionSelection?) async throws -> [LibraryTextSegment]

    private let resourceGeneration: @MainActor @Sendable () async -> UInt64
    private let graphLoader: GraphLoader
    private let textLoader: TextLoader
    private var epoch: UInt64 = 0
    private var lastGeneration: UInt64?
    private var graphs = StudyCache<GraphKey, LibraryStudyGraph>(maximumEntries: 8, maximumCost: 2 * 1_024 * 1_024)
    private var texts = StudyCache<TextKey, [LibraryTextSegment]>(maximumEntries: 80, maximumCost: 4 * 1_024 * 1_024)

    init(generation: @escaping @MainActor @Sendable () async -> UInt64,
         graphLoader: @escaping GraphLoader, textLoader: @escaping TextLoader) {
        self.resourceGeneration = generation
        self.graphLoader = graphLoader
        self.textLoader = textLoader
    }

    func invalidate() {
        epoch &+= 1
        graphs.removeAll()
        texts.removeAll()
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
        let result = try await cancellable { try await loader(link, version) }
        try await validate(generation: generation, epoch: requestEpoch)
        guard !result.isEmpty else { throw LibraryBackendError.invalidResponse("Linked text has no matching segments") }
        guard result.allSatisfy({ $0.locator.backend == link.source.locator.backend && $0.locator.workKey == link.source.locator.workKey }) else {
            throw LibraryBackendError.invalidResponse("Linked text changed source identity")
        }
        texts.insert(result, for: key, cost: result.reduce(0) {
            $0 + $1.primaryText.utf8.count + ($1.translation?.utf8.count ?? 0) + $1.locator.persistenceKey.utf8.count + 64
        })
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
    private struct TextKey: Hashable { let targets: [TextLocator]; let version: LibraryTextVersionSelection? }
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
