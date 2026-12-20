#if canImport(CoreSpotlight)
import CoreSpotlight
import Foundation
import OSLog

/// Main-application composition only; the preview target contains the read-only
/// store, not this writer. Catalogs come from the same headless source service
/// used by App Intents and share actions.
@MainActor
final class MaktabahSpotlightCoordinator: NSObject, CSSearchableIndexDelegate {
    static let shared = MaktabahSpotlightCoordinator()
    private var store: SpotlightProjectionStore?
    private var writer: SpotlightCatalogIndexer?
    private var refreshes: [BackendID: Task<SpotlightIndexReceipt, Error>] = [:]
    private var revisions: [BackendID: UUID] = [:]
    private let logger = Logger(subsystem: "com.davidpovarsky.chavrusatext", category: "LibrarySpotlight")

    /// Call after successful catalog publication, installation/removal, and on
    /// launch. An unavailable source throws, leaving its previous index intact.
    @discardableResult
    func refresh(backend: BackendID, force: Bool = false) async throws -> SpotlightIndexReceipt {
        try configure()
        let revision = UUID()
        revisions[backend] = revision
        refreshes[backend]?.cancel()
        let task = Task { [weak self] () throws -> SpotlightIndexReceipt in
            guard let self, let writer = self.writer else { throw SpotlightLibraryError.cacheUnavailable }
            let roots = try await MaktabahBackgroundLibraryService.shared.catalog(for: backend)
            try Task.checkCancellation()
            let locale = Locale.preferredLanguages.first ?? "en"
            let projection = Task.detached(priority: .utility) {
                try SpotlightCatalogProjection.make(backend: backend, roots: roots, localeIdentifier: locale)
            }
            let snapshot = try await withTaskCancellationHandler {
                try await projection.value
            } onCancel: { projection.cancel() }
            try Task.checkCancellation()
            guard self.revisions[backend] == revision else { throw CancellationError() }
            return try await writer.reconcile(snapshot, force: force)
        }
        refreshes[backend] = task
        defer {
            if revisions[backend] == revision { refreshes[backend] = nil; revisions[backend] = nil }
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func cancelPendingRefreshes() {
        for task in refreshes.values { task.cancel() }
        refreshes.removeAll()
        revisions.removeAll()
    }

    func refreshAll(force: Bool = false) async {
        for backend in BackendID.allCases {
            do { try await refresh(backend: backend, force: force) }
            catch is CancellationError { return }
            catch { logger.error("Library indexing did not complete for \(backend.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)") }
        }
    }

    func item(identifier: String) async throws -> SpotlightLibraryItem? {
        try configure()
        return try await store?.item(identifier: identifier)
    }

    /// Use only for an explicit complete removal of a source's catalog. A load
    /// failure, network outage or partially fetched tree is not a removal.
    func removeCatalog(backend: BackendID) async throws {
        try configure()
        refreshes[backend]?.cancel()
        refreshes[backend] = nil
        revisions[backend] = UUID()
        _ = try await writer?.reconcile(.init(backend: backend, items: []))
    }

    private func configure() throws {
        guard writer == nil else { return }
        let store = try SpotlightProjectionStore(url: SpotlightLibraryStorage.databaseURL())
        self.store = store
        writer = SpotlightCatalogIndexer(sink: CoreSpotlightLibrarySink(delegate: self), store: store)
    }

    nonisolated func searchableIndex(_ searchableIndex: CSSearchableIndex,
        reindexAllSearchableItemsWithAcknowledgementHandler acknowledgementHandler: @escaping () -> Void) {
        let acknowledge = SpotlightReindexAcknowledgement(acknowledgementHandler)
        Task { @MainActor [weak self] in
            guard let self else { acknowledge(); return }
            guard await self.recordReindexRequest(for: BackendID.allCases) else { return }
            await self.refreshAll(force: true)
            acknowledge()
        }
    }

    nonisolated func searchableIndex(_ searchableIndex: CSSearchableIndex,
        reindexSearchableItemsWithIdentifiers identifiers: [String], acknowledgementHandler: @escaping () -> Void) {
        let acknowledge = SpotlightReindexAcknowledgement(acknowledgementHandler)
        Task { @MainActor [weak self] in
            guard let self else { acknowledge(); return }
            let sources = Set(identifiers.compactMap { SpotlightLibraryIdentity(searchableIdentifier: $0)?.backend })
            guard await self.recordReindexRequest(for: Array(sources)) else { return }
            for backend in sources {
                do { try await self.refresh(backend: backend, force: true) }
                catch { self.logger.error("Requested library reindex did not complete: \(error.localizedDescription, privacy: .public)") }
            }
            acknowledge()
        }
    }

    private func recordReindexRequest(for backends: [BackendID]) async -> Bool {
        do {
            try configure()
            for backend in backends { try await writer?.invalidateAcknowledgements(backend: backend) }
            return true
        } catch {
            // Apple requires durable client state before acknowledgement. Leave
            // an unsaved request unacknowledged so the system can deliver it again.
            logger.error("Could not save the system reindex request: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

/// Core Spotlight passes an Objective-C block that must outlive the delegate call.
private final class SpotlightReindexAcknowledgement: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (() -> Void)?

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @MainActor
    func callAsFunction() {
        let callback = lock.withLock {
            let callback = handler
            handler = nil
            return callback
        }
        callback?()
    }
}
#endif
