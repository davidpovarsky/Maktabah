import Foundation
import OtzariaActionCore

/// Identity observed from the original Otzaria book owner. The canonical root
/// remains the catalog's existing key; bookID is only the legacy provider input.
struct ActionOtzariaWorkIdentity: Sendable {
    let bookID: Int
    let canonicalRoot: TextLocator
}

/// Invocation-local join of private source records and public Action identities.
/// It is neither cached nor used as a new source/catalog authority.
private struct ActionPublicCatalogSnapshot: Sendable {
    let sourceWorks: [LibraryWork]
    let works: [LibraryWork]
    let workKeys: Set<String>
    let identitiesBySourceKey: [String: ActionOtzariaWorkIdentity]
    let identitiesByPublicKey: [String: ActionOtzariaWorkIdentity]
}

/// Additive facade over the real application coordinator. No automatic backend
/// selection, app composition, UI command, private registration or new engine.
@MainActor
final class ActionBackendCoordinatorFacade: ActionBackendStatePort, ActionResolverDataPort, ActionSearchPort, ActionCommentaryDataPort, ActionOccurrenceCountPort, ActionSearchPreparationObservationPort, ActionTableOfContentsPort, ActionSourceTextPort, ActionVersionListPort, ActionNavigationStructurePort, ActionNavigationItemsPort, ActionCatalogAuthorsPort, ActionRelatedSourcesPort, ActionRelatedRefsPort, ActionRelatedTopicsPort, ActionOfflinePackageObservationPort, ActionOfflinePackageCancellationPort {
    typealias ReadinessProbe = @MainActor @Sendable (ActionBackendSnapshot) async throws -> ActionBackendRuntimeEvidence
    typealias EpochProbe = @Sendable () async -> UInt64?
    typealias EmbeddedSearch = @Sendable (ActionSearchQuery, ActionPortInvocation) async throws -> ActionSearchPage
    typealias EmbeddedReferenceProof = @Sendable (ActionTextRef, ActionPortInvocation) async throws -> Void
    typealias EmbeddedCatalog = @Sendable (ActionPortInvocation) async throws -> [LibraryCatalogNode]
    typealias OtzariaWorkLookup = @Sendable (String, ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity
    typealias OtzariaCatalogLookup = @Sendable (ActionPortInvocation) async throws -> [ActionOtzariaWorkIdentity]
    typealias OccurrenceReadiness = @Sendable (ActionBackendSnapshot) async -> ActionReadinessEvidence
    typealias OccurrenceCounter = @Sendable (ActionOccurrenceQuery, ActionPortInvocation) async throws -> ActionExactOccurrenceCount
    typealias SearchExecutionWork = @Sendable () async throws -> Void
    typealias SearchExecutionPreparation = @MainActor @Sendable (ActionSearchQuery, ActionPortInvocation) throws -> SearchExecutionWork
    typealias SearchPreparationObservation = @MainActor @Sendable (ActionPortInvocation) async throws -> ActionExistingSearchPreparationObservation
    private let coordinator: BackendCoordinator
    private let readiness: ReadinessProbe
    private let epoch: EpochProbe
    private let currentEpoch: (@MainActor @Sendable () throws -> UInt64?)?
    private let resourceWitness: (@MainActor @Sendable () throws -> BackendCoordinator.ResourceWitness)?
    private let embeddedSearch: EmbeddedSearch?
    private let embeddedReferenceProof: EmbeddedReferenceProof?
    private let embeddedCatalog: EmbeddedCatalog?
    private let otzariaWorkLookup: OtzariaWorkLookup?
    private let otzariaCatalogLookup: OtzariaCatalogLookup?
    private let occurrenceReadiness: OccurrenceReadiness?
    private let occurrenceCounter: OccurrenceCounter?
    private let searchExecutionPreparation: SearchExecutionPreparation?
    private let searchPreparationObservation: SearchPreparationObservation?
    nonisolated let hasSearchExecutionPreparation: Bool

    init(coordinator: BackendCoordinator, epoch: @escaping EpochProbe = { nil },
         currentEpoch: (@MainActor @Sendable () throws -> UInt64?)? = nil,
         resourceWitness: (@MainActor @Sendable () throws -> BackendCoordinator.ResourceWitness)? = nil,
         readiness: @escaping ReadinessProbe = { .init(snapshot: $0) },
         embeddedSearch: EmbeddedSearch? = nil,
         embeddedReferenceProof: EmbeddedReferenceProof? = nil,
         embeddedCatalog: EmbeddedCatalog? = nil,
         occurrenceReadiness: OccurrenceReadiness? = nil,
         occurrenceCounter: OccurrenceCounter? = nil,
         searchExecutionPreparation: SearchExecutionPreparation? = nil,
         searchPreparationObservation: SearchPreparationObservation? = nil,
         otzariaWorkLookup: OtzariaWorkLookup? = nil,
         otzariaCatalogLookup: OtzariaCatalogLookup? = nil) {
        self.coordinator = coordinator; self.epoch = epoch; self.currentEpoch = currentEpoch; self.readiness = readiness
        self.resourceWitness = resourceWitness
        self.embeddedSearch = embeddedSearch; self.embeddedReferenceProof = embeddedReferenceProof
        self.embeddedCatalog = embeddedCatalog
        self.otzariaWorkLookup = otzariaWorkLookup
        self.otzariaCatalogLookup = otzariaCatalogLookup
        self.occurrenceReadiness = occurrenceReadiness
        self.occurrenceCounter = occurrenceCounter
        self.searchPreparationObservation = searchPreparationObservation
        self.searchExecutionPreparation = searchExecutionPreparation
        self.hasSearchExecutionPreparation = searchExecutionPreparation != nil
    }

    func snapshot() async throws -> ActionBackendSnapshot {
        try Task.checkCancellation()
        if currentEpoch != nil { return try currentBackendSnapshot() }
        try observeCurrentResources()
        let backend = ActionAppIdentityBridge.actionBackend(coordinator.activeBackendID)
        let generation = coordinator.generation
        let rpcEpoch = backend == .sefariaEmbedded ? await epoch() : nil
        try observeCurrentResources()
        guard generation == coordinator.generation,
              backend == ActionAppIdentityBridge.actionBackend(coordinator.activeBackendID) else { throw ActionPortError.staleState }
        return .init(backend: backend, generation: generation, rpcEpoch: rpcEpoch)
    }

    /// P's synchronous commit guard reads the same production authority as the
    /// async port. An async-only Embedded composition cannot invent a value.
    func currentBackendSnapshot() throws -> ActionBackendSnapshot {
        try observeCurrentResources()
        let backend = ActionAppIdentityBridge.actionBackend(coordinator.activeBackendID)
        let epoch: UInt64?
        if backend == .sefariaEmbedded {
            guard let currentEpoch, let actual = try currentEpoch() else { throw ActionPortError.unavailable }
            epoch = actual
        } else { epoch = nil }
        return .init(backend: backend, generation: coordinator.generation, rpcEpoch: epoch)
    }

    private func observeCurrentResources() throws {
        if coordinator.activeBackendID == .otzaria, let resourceWitness {
            coordinator.observeResourceWitness(try resourceWitness(), for: .otzaria)
        }
    }

    private func currentEvidence(for backend: ActionBackendID) async throws -> ActionBackendRuntimeEvidence {
        let before = try await snapshot()
        if before.backend != backend { return .init(snapshot: before) }
        var result = try await readiness(before)
        guard result.snapshot == before, try await snapshot() == before else { throw ActionPortError.staleState }
        // Bits establish provider registration only; operation readiness comes
        // exclusively from the separate snapshot-bound observation above.
        result.registeredCapabilities = ActionAppIdentityBridge.capabilityNames(coordinator.capabilities)
        if backend == .sefariaEmbedded {
            if embeddedCatalog == nil { result.catalog = .unavailable; result.references = .unavailable }
            if embeddedSearch == nil { result.embeddedResponseFidelity = .unknown }
            if embeddedReferenceProof == nil { result.references = .unavailable }
        }
        return result
    }

    func report(for backend: ActionBackendID) async throws -> ActionBackendReport {
        let evidence = try await currentEvidence(for: backend)
        var operations = try ActionBackendSemanticProfile(backend: backend).report(evidence: evidence).operations
        operations["search.countOccurrences"] = await occurrenceAssessment(backend: backend, evidence: evidence)
        guard try await snapshot() == evidence.snapshot else { throw ActionPortError.staleState }
        return .init(id: backend, operations: operations)
    }

    /// The generic source profile continues to fail closed. Only this optional
    /// app-owned composition can attest qualified complete managed artifacts.
    /// A registered search provider or a nonempty index alone is insufficient.
    private func occurrenceAssessment(backend: ActionBackendID, query: ActionOccurrenceQuery? = nil,
                                      evidence: ActionBackendRuntimeEvidence) async -> ActionCapabilityAssessment {
        let registered = evidence.registeredCapabilities.contains("search") && occurrenceCounter != nil
        guard backend == .otzaria, occurrenceCounter != nil, let occurrenceReadiness else {
            return .init(registered: registered, supported: false, availableNow: false,
                         reasonCode: "exact_count_unavailable")
        }
        if let query, let reason = query.unsupportedReason {
            return .init(registered: registered, supported: false, availableNow: false, reasonCode: reason)
        }
        guard evidence.snapshot.backend == backend else {
            return .init(registered: registered, supported: true, availableNow: false,
                         reasonCode: "backend_selection_required")
        }
        guard registered else {
            return .init(registered: false, supported: true, availableNow: false,
                         reasonCode: "provider_not_registered")
        }
        guard evidence.catalog.isReady, evidence.search.isReady,
              await occurrenceReadiness(evidence.snapshot) == .ready else {
            return .init(registered: true, supported: true, availableNow: false,
                         reasonCode: "occurrence_coverage_unverified")
        }
        return .init(registered: true, supported: true, availableNow: true)
    }

    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        let target = try ActionBackendArgumentTarget.resolve(arguments, fallback: invocation.snapshot.backend)
        let before = try await snapshot()
        try ActionBackendInvocationGuard.check(invocation, current: before, target: before.backend)
        if action == "search.countOccurrences" {
            let query = try ActionOccurrenceQuery.arguments(arguments, backend: target)
            let result = await occurrenceAssessment(backend: target, query: query,
                evidence: try await currentEvidence(for: target))
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: before.backend)
            return result
        }
        let query = ["search.query", "search.openResults"].contains(action) ? try ActionSearchArgumentMapping.query(arguments, backend: target) : nil
        let result = try ActionBackendSemanticProfile(backend: target).assess(action: action, query: query,
                    evidence: await currentEvidence(for: target))
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: before.backend)
        return result
    }

    private func require(_ action: String, backend: ActionBackendID, query: ActionSearchQuery? = nil,
                         invocation: ActionPortInvocation) async throws {
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        let result = try ActionBackendSemanticProfile(backend: backend).assess(action: action, query: query,
                        evidence: await currentEvidence(for: backend))
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard result.registered else { throw ActionPortError.unavailable }
        guard result.supported else { throw ActionPortError.notSupported }
        guard result.availableNow else { throw ActionPortError.unavailable }
    }

    private func sourceCatalogWorks(backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> ActionAppCatalogSnapshot {
        try await require("catalog.resolveWork", backend: backend, invocation: invocation)
        // Projecting the whole catalogue took about 25 s per place lookup on a clean iPhone (app 5). The projection
        // is kept for the active library and reused while its generation and catalogue load are unchanged.
        let key = ActionCatalogProjectionCache.Key(backend: backend, generation: invocation.snapshot.generation,
                                                    catalogRevision: ActionCatalogProjectionCache.shared.catalogRevision)
        // On the main actor: the closure uses this facade's isolated members; the projection itself is detached below.
        let result = try await ActionCatalogProjectionCache.shared.snapshot(for: key) { @MainActor [self] in
            let nodes: [LibraryCatalogNode]
            do {
                if backend == .sefariaEmbedded {
                    guard let embeddedCatalog else { throw ActionPortError.notSupported }
                    nodes = try await embeddedCatalog(invocation)
                } else { nodes = try await coordinator.catalog(for: ActionAppIdentityBridge.appBackend(backend)) }
            }
            catch {
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
                throw safe(error)
            }
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            guard !nodes.isEmpty else { throw ActionPortError.unavailable }
            let task = Task.detached {
                let works = try ActionLibraryProjection.works(nodes, invocation: invocation)
                return ActionAppCatalogSnapshot(works: works, workKeys: Set(works.map { $0.locator.workKey }))
            }
            return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !result.works.isEmpty else { throw ActionPortError.unavailable }
        return result
    }

    private func catalogWorks(backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> ActionPublicCatalogSnapshot {
        let source = try await sourceCatalogWorks(backend: backend, invocation: invocation)
        guard backend == .otzaria else {
            return .init(sourceWorks: source.works, works: source.works, workKeys: source.workKeys,
                         identitiesBySourceKey: [:], identitiesByPublicKey: [:])
        }
        guard let otzariaCatalogLookup else { throw ActionPortError.notSupported }
        let identities: [ActionOtzariaWorkIdentity]
        do { identities = try await otzariaCatalogLookup(invocation) }
        catch {
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            throw safe(error)
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !identities.isEmpty, identities.count <= 100_000 else { throw ActionPortError.invalidResponse }
        var bySource: [String: ActionOtzariaWorkIdentity] = [:]
        var byPublic: [String: ActionOtzariaWorkIdentity] = [:]
        for (index, identity) in identities.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            let root = identity.canonicalRoot
            guard identity.bookID > 0, root.backend == .otzaria, root.position == .legacyLine(0),
                  !root.workKey.isEmpty, root.workKey.count <= 512 else { throw ActionPortError.invalidResponse }
            let publicKey = "book:\(identity.bookID)"
            guard bySource.updateValue(identity, forKey: root.workKey) == nil,
                  byPublic.updateValue(identity, forKey: publicKey) == nil else { throw ActionPortError.invalidResponse }
        }
        // The original resolver also matches trimmed paths with leading slashes
        // removed. A private path cannot impersonate another public book ID.
        for (index, identity) in identities.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            let key = identity.canonicalRoot.workKey.trimmingCharacters(in: .whitespacesAndNewlines)
            // Match the original resolver's numeric parse before any SQL path
            // slash handling. A numeric canonical key must name its own row.
            let parsedID = key.hasPrefix("book:")
                ? Int(key.dropFirst("book:".count)) : Int(key)
            if let parsedID, parsedID != identity.bookID { throw ActionPortError.invalidResponse }
            let publicAlias = String(key.drop(while: { $0 == "/" }))
            if let other = byPublic[publicAlias], other.bookID != identity.bookID {
                throw ActionPortError.invalidResponse
            }
            if let other = bySource["book:\(identity.bookID)"], other.bookID != identity.bookID {
                throw ActionPortError.invalidResponse
            }
        }
        var works: [LibraryWork] = []
        works.reserveCapacity(source.works.count)
        var admittedBySource: [String: ActionOtzariaWorkIdentity] = [:]
        var admittedByPublic: [String: ActionOtzariaWorkIdentity] = [:]
        for (index, work) in source.works.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            guard let identity = bySource[work.locator.workKey],
                  work.locator == identity.canonicalRoot else { throw ActionPortError.invalidResponse }
            let publicKey = "book:\(identity.bookID)"
            works.append(Self.publicWork(work, key: publicKey))
            admittedBySource[work.locator.workKey] = identity
            admittedByPublic[publicKey] = identity
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        return .init(sourceWorks: source.works, works: works, workKeys: Set(works.map { $0.locator.workKey }),
                     identitiesBySourceKey: admittedBySource, identitiesByPublicKey: admittedByPublic)
    }

    private static func publicWork(_ source: LibraryWork, key: String) -> LibraryWork {
        var work = LibraryWork(locator: .init(backend: source.locator.backend, workKey: key,
                                              position: source.locator.position),
                               title: source.title, heTitle: source.heTitle, categories: source.categories,
                               description: source.description)
        work.searchPath = source.searchPath
        return work
    }

    /// Retain the caller's source observation and bind supplied Otzaria records
    /// to the current original catalog with one bulk identity read, not N lookups.
    func publicCatalogWorks(_ sourceWorks: [LibraryWork], invocation: ActionPortInvocation) async throws -> [LibraryWork] {
        let backend = invocation.snapshot.backend
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard sourceWorks.count <= 100_000,
              sourceWorks.allSatisfy({ ActionAppIdentityBridge.actionBackend($0.locator.backend) == backend }) else {
            throw ActionPortError.invalidResponse
        }
        // An empty source page conveys no completeness or deletion authority.
        // Preserve original successful empty/past-end pagination without a DB read.
        guard !sourceWorks.isEmpty, backend == .otzaria else { return sourceWorks }
        let catalog = try await catalogWorks(backend: backend, invocation: invocation)
        let originals = Set(catalog.sourceWorks)
        var result: [LibraryWork] = []
        result.reserveCapacity(sourceWorks.count)
        for (index, source) in sourceWorks.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            guard originals.contains(source), let identity = catalog.identitiesBySourceKey[source.locator.workKey],
                  source.locator == identity.canonicalRoot else { throw ActionPortError.notFound }
            result.append(Self.publicWork(source, key: "book:\(identity.bookID)"))
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        return result
    }

    /// Accept original private or numeric provider locators. This proves identity;
    /// the existing action/route rights remain independently required.
    func publicReference(for source: TextLocator, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        let backend = ActionAppIdentityBridge.actionBackend(source.backend)
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        let catalog = try await catalogWorks(backend: backend, invocation: invocation)
        if backend == .otzaria {
            guard case .legacyLine(let line) = source.position, line >= 0 else { throw ActionPortError.invalidResponse }
            let identity = try await otzariaIdentity(for: source.workKey, invocation: invocation)
            let publicKey = "book:\(identity.bookID)"
            guard let admitted = catalog.identitiesByPublicKey[publicKey],
                  admitted.canonicalRoot == identity.canonicalRoot, admitted.bookID == identity.bookID else {
                throw ActionPortError.notFound
            }
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            return .init(backend: .otzaria, workKey: publicKey, position: .legacyLine(Int64(line)))
        }
        guard catalog.workKeys.contains(source.workKey),
              case .canonicalRef(let value) = source.position,
              value == source.workKey || value.hasPrefix(source.workKey + " ") else { throw ActionPortError.notFound }
        let result = try ActionAppIdentityBridge.actionRef(source)
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        return result
    }

    func sourceLocator(for reference: ActionWorkRef, invocation: ActionPortInvocation) async throws -> TextLocator {
        try await sourceLocator(for: ActionTextRef(backend: reference.backend, workKey: reference.workKey,
            position: reference.backend == .otzaria ? .legacyLine(0) : .canonicalRef(reference.workKey),
            catalogRevision: reference.catalogRevision),
            invocation: invocation)
    }

    func sourceLocator(for reference: ActionTextRef, invocation: ActionPortInvocation) async throws -> TextLocator {
        let native = try ActionAppIdentityBridge.appLocator(reference)
        let catalog = try await catalogWorks(backend: reference.backend, invocation: invocation)
        let work = try await sourceWork(for: .init(backend: reference.backend, workKey: reference.workKey,
                                                 catalogRevision: reference.catalogRevision),
                                        catalog: catalog, invocation: invocation)
        if reference.backend == .otzaria {
            guard case .legacyLine(let line) = native.position, line >= 0 else { throw ActionPortError.invalidResponse }
        } else {
            guard case .canonicalRef(let value) = native.position,
                  value == native.workKey || value.hasPrefix(native.workKey + " ") else { throw ActionPortError.notFound }
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: reference.backend)
        return .init(backend: native.backend, workKey: work.locator.workKey, position: native.position)
    }

    private func sourceWork(for reference: ActionWorkRef, catalog: ActionPublicCatalogSnapshot,
                            invocation: ActionPortInvocation) async throws -> LibraryWork {
        guard reference.catalogRevision == nil else { throw ActionPortError.notSupported }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: reference.backend)
        guard catalog.workKeys.contains(reference.workKey) else { throw ActionPortError.notFound }
        let sourceKey: String
        if reference.backend == .otzaria {
            guard reference.workKey.hasPrefix("book:"), let parsed = Int(reference.workKey.dropFirst(5)),
                  parsed > 0, reference.workKey == "book:\(parsed)" else { throw ActionPortError.notFound }
            let identity = try await otzariaIdentity(for: reference.workKey, invocation: invocation)
            guard identity.bookID == parsed,
                  let admitted = catalog.identitiesByPublicKey[reference.workKey],
                  admitted.bookID == identity.bookID, admitted.canonicalRoot == identity.canonicalRoot else {
                throw ActionPortError.notFound
            }
            sourceKey = identity.canonicalRoot.workKey
        } else { sourceKey = reference.workKey }
        guard let work = catalog.sourceWorks.first(where: { $0.locator.workKey == sourceKey &&
            ActionAppIdentityBridge.actionBackend($0.locator.backend) == reference.backend }) else { throw ActionPortError.notFound }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: reference.backend)
        return work
    }

    private func publicLocator(_ locator: TextLocator, catalog: ActionPublicCatalogSnapshot,
                               expectedWorkKey: String? = nil, invocation: ActionPortInvocation) throws -> TextLocator {
        let backend = ActionAppIdentityBridge.actionBackend(locator.backend)
        try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: invocation.snapshot.backend)
        guard backend == invocation.snapshot.backend else { throw ActionPortError.invalidResponse }
        let result: TextLocator
        if backend == .otzaria {
            guard case .legacyLine(let line) = locator.position, line >= 0,
                  let identity = catalog.identitiesBySourceKey[locator.workKey] ?? catalog.identitiesByPublicKey[locator.workKey] else {
                throw ActionPortError.invalidResponse
            }
            result = .init(backend: .otzaria, workKey: "book:\(identity.bookID)", position: .legacyLine(line))
        } else {
            guard catalog.workKeys.contains(locator.workKey) else { throw ActionPortError.invalidResponse }
            result = locator
        }
        guard expectedWorkKey == nil || result.workKey == expectedWorkKey else { throw ActionPortError.invalidResponse }
        return result
    }

    private func publicEntries(_ entries: [ActionSourceSectionEntry], catalog: ActionPublicCatalogSnapshot,
                               expectedWorkKey: String, invocation: ActionPortInvocation) throws -> [ActionSourceSectionEntry] {
        try entries.map { entry in
            .init(locator: try ActionAppIdentityBridge.actionRef(publicLocator(
                ActionAppIdentityBridge.appLocator(entry.locator), catalog: catalog,
                expectedWorkKey: expectedWorkKey, invocation: invocation)), title: entry.title)
        }
    }

    func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] {
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        let task = Task.detached { try ActionLibraryProjection.catalog(works.works, backend: backend, invocation: invocation) }
        let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        return result
    }

    /// Execution-only optional seam. It cannot manufacture registration,
    /// capability readiness or a read grant; Core reassesses after it returns.
    func prepareSearchExecution(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws {
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        guard query.backend == .otzaria, let searchExecutionPreparation else { throw ActionPortError.unavailable }
        try ActionSearchSemantics.validateBounds(query)
        guard ActionSearchSemantics.unsupportedReason(query) == nil else { throw ActionPortError.notSupported }
        let evidence = try await currentEvidence(for: query.backend)
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        guard evidence.catalog.isReady, evidence.registeredCapabilities.contains("search") else {
            throw ActionPortError.unavailable
        }
        // Capture the app's source synchronously, then check this same facade's
        // authority before starting work. A source change between the first
        // await and capture must not open the newly selected source by accident.
        let work = try searchExecutionPreparation(query, invocation)
        try ActionBackendInvocationGuard.check(invocation, current: currentBackendSnapshot(), target: query.backend)
        do { try await work() }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
    }


    /// Observation only: keep execution preparation and capability assessment
    /// untouched. No returned work is invoked and no readiness bit is promoted.
    func observeExistingSearchPreparation(invocation: ActionPortInvocation) async throws
        -> ActionExistingSearchPreparationObservation {
        let backend = invocation.snapshot.backend
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard backend == .otzaria, searchExecutionPreparation != nil,
              let searchPreparationObservation else { return .unavailable }
        let evidence = try await currentEvidence(for: backend)
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard evidence.snapshot == invocation.snapshot, evidence.catalog.isReady,
              evidence.registeredCapabilities.contains("search") else { return .unavailable }
        let observed = try await searchPreparationObservation(invocation)
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard observed == .eligible(invocation: invocation) else { return .unavailable }
        return observed
    }

    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage {
        try await require("search.query", backend: query.backend, query: query, invocation: invocation)
        let works = try await catalogWorks(backend: query.backend, invocation: invocation)
        if query.backend == .otzaria {
            for reference in query.scopeWorkRefs {
                _ = try await sourceWork(for: reference, catalog: works, invocation: invocation)
            }
        }
        if query.backend == .sefariaEmbedded {
            guard let embeddedSearch else { throw ActionPortError.notSupported }
            let result: ActionSearchPage
            do { result = try await embeddedSearch(query, invocation) }
            catch { throw safe(error) }
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
            try await require("search.query", backend: query.backend, query: query, invocation: invocation)
            guard result.hits.allSatisfy({ $0.locator.backend == query.backend && works.workKeys.contains($0.locator.workKey) }) else {
                throw ActionPortError.invalidResponse
            }
            return result
        }
        let scopeTask = Task.detached {
            let scoped = works.works.map { ActionSearchScopeEntry(workRef: .init(backend: query.backend, workKey: $0.locator.workKey),
                                                           authoritativeFilter: $0.searchPath) }
            return try ActionSearchScopeMapping.filters(for: query, catalog: scoped)
        }
        let filters = try await withTaskCancellationHandler { try await scopeTask.value } onCancel: { scopeTask.cancel() }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        var request = LibrarySearchRequest(query: query.text, offset: query.offset, limit: query.limit)
        request.filters = filters
        // Legacy may perform unbounded postfilter scans when these are passed
        // without authoritative filters. Never enter that fallback here.
        request.scopeWorkKeys = []
        guard let mode = LibrarySearchMode(rawValue: query.searchMode.rawValue),
              let match = LibrarySearchMatchMode(rawValue: query.matchMode.rawValue),
              let order = LibrarySearchSortOrder(rawValue: query.sortOrder.rawValue) else { throw ActionPortError.notSupported }
        request.options.searchMode = mode
        request.options.matchMode = match
        request.options.sortOrder = order
        request.options.wordDistance = query.wordDistance
        let page: LibrarySearchPage
        do { page = try await coordinator.search(request) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        // Recheck operation-specific readiness after provider execution too.
        try await require("search.query", backend: query.backend, query: query, invocation: invocation)
        let publicPage: LibrarySearchPage
        if query.backend == .otzaria {
            var hits: [LibrarySearchHit] = []
            for (index, hit) in page.hits.enumerated() {
                if index.isMultiple(of: 256) {
                    await Task.yield()
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                }
                let locator = try publicLocator(hit.locator, catalog: works, invocation: invocation)
                var projected = LibrarySearchHit(locator: locator, displayRef: hit.displayRef, heRef: hit.heRef,
                                                 snippet: hit.snippet, score: hit.score)
                projected.versionTitle = hit.versionTitle
                projected.language = hit.language
                projected.isTranslation = hit.isTranslation
                hits.append(projected)
            }
            publicPage = .init(hits: hits, total: page.total, nextOffset: page.nextOffset, sourceEvidence: page.sourceEvidence)
        } else { publicPage = page }
        let task = Task.detached { try ActionLibraryProjection.searchPage(publicPage, query: query, works: works.works) }
        let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        return result
    }

    func countOccurrences(_ query: ActionOccurrenceQuery,
                          invocation: ActionPortInvocation) async throws -> ActionExactOccurrenceCount {
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        guard query.unsupportedReason == nil else { throw ActionOccurrenceFailure.unsupportedQuery }
        guard let occurrenceCounter else { throw ActionPortError.notSupported }
        let assessment = await occurrenceAssessment(backend: query.backend, query: query,
            evidence: try await currentEvidence(for: query.backend))
        guard assessment.supported else { throw ActionPortError.notSupported }
        guard assessment.registered, assessment.availableNow else { throw ActionOccurrenceFailure.incompleteCoverage }
        let works = try await catalogWorks(backend: query.backend, invocation: invocation)
        guard query.scopeWorkRefs.allSatisfy({ $0.backend == query.backend && works.workKeys.contains($0.workKey) }) else {
            throw ActionPortError.notFound
        }
        if query.backend == .otzaria {
            for reference in query.scopeWorkRefs {
                _ = try await sourceWork(for: reference, catalog: works, invocation: invocation)
            }
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        let result: ActionExactOccurrenceCount
        do { result = try await occurrenceCounter(query, invocation) }
        catch let error as ActionOccurrenceFailure { throw error }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        let after = await occurrenceAssessment(backend: query.backend, query: query,
            evidence: try await currentEvidence(for: query.backend))
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        guard after.registered, after.supported, after.availableNow else { throw ActionOccurrenceFailure.staleIndex }
        guard result.requestId == invocation.requestId, result.snapshot == invocation.snapshot,
              result.query == query, result.query.text.utf8.elementsEqual(query.text.utf8) else {
            throw ActionPortError.invalidResponse
        }
        return result
    }

    func catalogAuthors(backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogAuthor] {
        try await require("catalog.listAuthors", backend: backend, invocation: invocation)
        let original: [LibraryAuthor]
        do { original = try await coordinator.authors() }
        catch { throw safe(error) }
        try await require("catalog.listAuthors", backend: backend, invocation: invocation)
        return original.map { .init(id: $0.id, name: $0.name) }
    }

    func navigationStructures(for work: ActionWorkRef, invocation: ActionPortInvocation)
        async throws -> [ActionNavigationStructure] {
        try await require("reader.getNavigationStructures", backend: work.backend, invocation: invocation)
        let catalog = try await catalogWorks(backend: work.backend, invocation: invocation)
        let sourceWork = try await sourceWork(for: work, catalog: catalog, invocation: invocation)
        let original: [LibraryNavigationStructure]
        do { original = try await coordinator.navigationStructures(for: sourceWork) }
        catch { throw safe(error) }
        try await require("reader.getNavigationStructures", backend: work.backend, invocation: invocation)
        return original.map { .init(id: $0.id, title: $0.title) }
    }

    func navigationItems(for work: ActionWorkRef, structureID: String?, maximumEntries: Int,
                         invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        guard work.catalogRevision == nil, (1...101).contains(maximumEntries) else {
            throw ActionContractError.invalid("workRef")
        }
        try await require("reader.navigationItems", backend: work.backend, invocation: invocation)
        let catalog = try await catalogWorks(backend: work.backend, invocation: invocation)
        let sourceWork = try await sourceWork(for: work, catalog: catalog, invocation: invocation)

        let entries: [ActionSourceSectionEntry]
        do {
            if let structureID {
                let structures = try await coordinator.navigationStructures(for: sourceWork)
                let matches = structures.filter { $0.id.utf8.elementsEqual(structureID.utf8) }
                guard matches.count <= 1 else { throw ActionPortError.invalidResponse }
                guard let structure = matches.first else { throw ActionPortError.notFound }
                let task = Task.detached {
                    try ActionLibraryProjection.sourceSections(structure.nodes, invocation: invocation,
                                                               maximumEntries: maximumEntries, leavesOnly: true)
                }
                entries = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            } else {
                let items = try await coordinator.navigationItems(for: sourceWork)
                entries = try items.prefix(maximumEntries).map {
                    .init(locator: try ActionAppIdentityBridge.actionRef($0.locator), title: $0.title)
                }
            }
        } catch let error as ActionPortError { throw error }
        catch { throw safe(error) }
        let publicResult = try publicEntries(entries, catalog: catalog, expectedWorkKey: work.workKey, invocation: invocation)
        try await require("reader.navigationItems", backend: work.backend, invocation: invocation)
        return publicResult
    }

    func versions(for work: ActionWorkRef, invocation: ActionPortInvocation) async throws -> [ActionTextVersion] {
        try await require("reader.listVersions", backend: work.backend, invocation: invocation)
        let catalog = try await catalogWorks(backend: work.backend, invocation: invocation)
        let sourceWork = try await sourceWork(for: work, catalog: catalog, invocation: invocation)
        let original: [TextVersionMetadata]
        do { original = try await coordinator.versions(for: sourceWork.locator.workKey) }
        catch { throw safe(error) }
        try await require("reader.listVersions", backend: work.backend, invocation: invocation)
        return original.map {
            .init(title: $0.title, language: $0.language, actualLanguage: $0.actualLanguage,
                  sourceURL: $0.sourceURL?.absoluteString, license: $0.license, notes: $0.notes, isPrimary: $0.isPrimary)
        }
    }

    func tableOfContents(for work: ActionWorkRef, maximumEntries: Int,
                         invocation: ActionPortInvocation) async throws -> [ActionSourceSectionEntry] {
        guard work.catalogRevision == nil, (1...101).contains(maximumEntries) else {
            throw ActionContractError.invalid("workRef")
        }
        try await require("reader.getTOC", backend: work.backend, invocation: invocation)
        let catalog = try await catalogWorks(backend: work.backend, invocation: invocation)
        let sourceWork = try await sourceWork(for: work, catalog: catalog, invocation: invocation)
        let nodes: [LibraryTOCNode]
        do { nodes = try await coordinator.tableOfContents(for: sourceWork) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: work.backend)
        let task = Task.detached {
            try ActionLibraryProjection.sourceSections(nodes, invocation: invocation, maximumEntries: maximumEntries)
        }
        let entries = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        let publicResult = try publicEntries(entries, catalog: catalog, expectedWorkKey: work.workKey, invocation: invocation)
        try await require("reader.getTOC", backend: work.backend, invocation: invocation)
        return publicResult
    }

    func offlinePackages(forceRefresh: Bool, invocation: ActionPortInvocation) async throws -> [ActionOfflinePackage] {
        let backend = invocation.snapshot.backend
        try await require("packages.list", backend: backend, invocation: invocation)
        guard let provider = coordinator.offlineProvider() else { throw ActionPortError.invalidResponse }
        // The Embedded provider has no force-refresh operation.
        guard backend != .sefariaEmbedded || !forceRefresh else { throw ActionContractError.invalid("forceRefresh") }
        let packages: [OfflinePackage]
        do { packages = try await provider.packages(forceRefresh: forceRefresh) }
        catch { throw safe(error) }
        try await require("packages.list", backend: backend, invocation: invocation)
        return packages.map {
            .init(id: $0.id, title: $0.title, heTitle: $0.heTitle, parentID: $0.parentID,
                  compressedSize: $0.compressedSize, indexTitles: $0.indexTitles, isCompleteLibrary: $0.isCompleteLibrary)
        }
    }

    func offlinePackageStatus(includeWorks: Bool, invocation: ActionPortInvocation) async throws -> ActionOfflinePackageStatus {
        let backend = invocation.snapshot.backend
        try await require("packages.status", backend: backend, invocation: invocation)
        guard let provider = coordinator.offlineProvider() else { throw ActionPortError.invalidResponse }
        let packages = await provider.installedPackageIDs().sorted()
        let active = await (provider as? SefariaPackageManager)?.activeInstallID()
        try await require("packages.status", backend: backend, invocation: invocation)
        guard includeWorks else {
            return .init(installedPackageIDs: packages, installedWorkKeys: nil, activeOperationHandle: active)
        }
        guard let workProvider = coordinator.offlineWorkProvider() else { throw ActionPortError.invalidResponse }
        let works = await workProvider.installedWorkKeys().sorted()
        try await require("packages.status", backend: backend, invocation: invocation)
        return .init(installedPackageIDs: packages, installedWorkKeys: works, activeOperationHandle: active)
    }

    func offlinePackageCancellationAvailable(invocation: ActionPortInvocation) async throws -> Bool {
        try await require("packages.cancel", backend: .sefaria, invocation: invocation)
        guard let manager = coordinator.offlineProvider() as? SefariaPackageManager else { return false }
        let active = await manager.activeInstallID() != nil
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .sefaria)
        return active
    }

    func cancelOfflinePackage(operationHandle: UUID?, sceneID: String, invocation: ActionPortInvocation,
                              authorization: ActionNavigationPreparation) async throws -> UUID {
        try await require("packages.cancel", backend: .sefaria, invocation: invocation)
        guard let manager = coordinator.offlineProvider() as? SefariaPackageManager else {
            throw ActionPortError.notSupported
        }
        guard let operation = await manager.installOperation(matching: operationHandle) else {
            throw ActionPortError.notFound
        }
        try authorization.authorizeCommit(invocation: invocation, sceneID: sceneID)
        // This handle only points at the captured original task. Even if the
        // manager has moved on, cancellation cannot affect a replacement.
        operation.task.cancel()
        return operation.id
    }

    func offlinePackageUpdates(invocation: ActionPortInvocation) async throws -> ActionOfflinePackageUpdates {
        let backend = invocation.snapshot.backend
        try await require("packages.checkUpdates", backend: backend, invocation: invocation)
        guard let provider = coordinator.offlineProvider() else { throw ActionPortError.invalidResponse }
        let updates: OfflineUpdateSummary
        do { updates = try await provider.availableUpdates() }
        catch { throw safe(error) }
        try await require("packages.checkUpdates", backend: backend, invocation: invocation)
        return .init(changedWorkCount: updates.changedWorkCount, affectedPackageIDs: updates.affectedPackageIDs.sorted())
    }

    func relatedRefs(for locator: ActionTextRef, invocation: ActionPortInvocation) async throws -> [ActionTextRef] {
        let backend = locator.backend
        try await require("reader.relatedRefs", backend: backend, invocation: invocation)
        guard try await validate(locator, invocation: invocation) == locator else { throw ActionPortError.invalidResponse }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        let refs: [TextLocator]
        do { refs = try await coordinator.related(to: native) }
        catch { throw safe(error) }
        guard refs.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        var result: [ActionTextRef] = []
        for (index, ref) in refs.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            let target = try publicLocator(ref, catalog: works, invocation: invocation)
            result.append(try ActionAppIdentityBridge.actionRef(target))
        }
        try await require("reader.relatedRefs", backend: backend, invocation: invocation)
        return result
    }

    func relatedTopics(for locator: ActionTextRef, invocation: ActionPortInvocation) async throws -> [ActionRelatedTopic] {
        let backend = locator.backend
        try await require("reader.relatedTopics", backend: backend, invocation: invocation)
        guard try await validate(locator, invocation: invocation) == locator else { throw ActionPortError.invalidResponse }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        let topics: [LibraryRelatedTopic]
        do { topics = try await coordinator.topics(for: native) }
        catch { throw safe(error) }
        guard topics.count <= 10_000 else { throw ActionPortError.invalidResponse }
        try await require("reader.relatedTopics", backend: backend, invocation: invocation)
        return topics.map { .init(slug: $0.slug, titleHe: $0.titleHe, titleEn: $0.titleEn) }
    }

    func relatedSources(for locator: ActionTextRef,
                        invocation: ActionPortInvocation) async throws -> [ActionRelatedSource] {
        let backend = locator.backend
        try await require("reader.relatedSources", backend: backend, invocation: invocation)
        guard try await validate(locator, invocation: invocation) == locator else { throw ActionPortError.invalidResponse }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        let providerLocator = try await originalRelationshipLocator(native, invocation: invocation, identities: &identities)
        let original: [LibraryRelatedSource]
        do { original = try await coordinator.links(for: providerLocator) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard original.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        var result: [ActionRelatedSource] = []
        for (index, link) in original.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            let target = try publicLocator(link.locator, catalog: works, invocation: invocation)
            guard ActionAppIdentityBridge.actionBackend(target.backend) == backend,
                  works.workKeys.contains(target.workKey) else { throw ActionPortError.invalidResponse }
            result.append(.init(locator: try ActionAppIdentityBridge.actionRef(target),
                                displayRef: link.displayRef, category: link.category, relationshipType: link.type))
        }
        try await require("reader.relatedSources", backend: backend, invocation: invocation)
        return result
    }

    func commentaryLinks(for baseLocator: ActionTextRef,
                         invocation: ActionPortInvocation) async throws -> [ActionCommentaryLink] {
        let backend = baseLocator.backend
        try await require("reader.openCommentary", backend: backend, invocation: invocation)
        guard try await validate(baseLocator, invocation: invocation) == baseLocator else { throw ActionPortError.invalidResponse }
        let nativeBase = try ActionAppIdentityBridge.appLocator(baseLocator)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        let providerLocator = try await originalRelationshipLocator(nativeBase, invocation: invocation, identities: &identities)
        let sources: [LibraryRelatedSource]
        do { sources = try await coordinator.links(for: providerLocator) }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard sources.count <= 10_000 else { throw ActionPortError.invalidResponse }
        let catalog = backend == .otzaria
            ? try await catalogWorks(backend: backend, invocation: invocation) : nil
        var result: [ActionCommentaryLink] = []
        for (index, source) in sources.enumerated() {
            if index.isMultiple(of: 256) {
                await Task.yield()
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            }
            // The inspector's original classifier distinguishes actual
            // commentary from quoting commentary, translations and other links.
            guard OtzariaRelationshipClassifier.classify(category: source.category, type: source.type).relationshipKind == .commentary else { continue }
            let target: TextLocator
            if let catalog { target = try publicLocator(source.locator, catalog: catalog, invocation: invocation) }
            else { target = source.locator }
            guard ActionAppIdentityBridge.actionBackend(target.backend) == backend else { throw ActionPortError.invalidResponse }
            let original = ReaderDestinationResolver.resolve(locator: target)
            let destination = ActionReaderDestination(sectionLocator: try ActionAppIdentityBridge.actionRef(original.sectionLocator),
                focusLocator: try original.focusLocator.map(ActionAppIdentityBridge.actionRef))
            let names = [source.displayRef, source.heRef, source.collectiveTitle, source.heCollectiveTitle]
                .compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let title = names.last ?? source.displayRef
            result.append(.init(baseLocator: baseLocator, destination: destination, title: title, aliases: Array(Set(names)).sorted()))
        }
        try await require("reader.openCommentary", backend: backend, invocation: invocation)
        return result
    }

    func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        if let work = query.workRef {
            guard work.backend == query.backend, !work.workKey.isEmpty, work.workKey.count <= 512 else {
                throw ActionContractError.invalid("workRef")
            }
            guard work.catalogRevision == nil else { throw ActionPortError.notSupported }
        }
        if let text = query.text, let section = query.section, text != section { throw ActionContractError.invalid("reference") }
        guard (query.text?.count ?? 0) <= 1_000, (query.section?.count ?? 0) <= 500 else { throw ActionContractError.invalid("reference") }
        try await require("catalog.resolveReference", backend: query.backend, invocation: invocation)
        let works = try await catalogWorks(backend: query.backend, invocation: invocation)
        let input = query.text ?? query.section
        guard var input, !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .notFound }
        if query.text == nil, let work = query.workRef {
            guard works.workKeys.contains(work.workKey) else { return .notFound }
            if query.backend == .otzaria {
                if let line = Int64(input) {
                    guard line >= 0, Int(exactly: line) != nil else { return .notFound }
                    let identity: ActionOtzariaWorkIdentity
                    do { identity = try await otzariaIdentity(for: work.workKey, invocation: invocation) }
                    catch ActionPortError.notFound {
                        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                        return .notFound
                    }
                    guard "book:\(identity.bookID)" == work.workKey,
                          works.identitiesByPublicKey[work.workKey]?.canonicalRoot == identity.canonicalRoot else { return .notFound }
                    input = "\(identity.bookID)|\(line)"
                } else {
                    let sourceWork: LibraryWork
                    do { sourceWork = try await self.sourceWork(for: work, catalog: works, invocation: invocation) }
                    catch ActionPortError.notFound {
                        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                        return .notFound
                    }
                    let nodes: [LibraryTOCNode]
                    do { nodes = try await coordinator.tableOfContents(for: sourceWork) }
                    catch { throw safe(error) }
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                    let section = input
                    let task = Task.detached { try ActionLibraryProjection.sourceSections(nodes, invocation: invocation) }
                    let sourceEntries = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                    let entries = try publicEntries(sourceEntries, catalog: works, expectedWorkKey: work.workKey, invocation: invocation)
                    let matchTask = Task.detached {
                        try CatalogActionResolver.sourceSectionCandidates(section: section, work: work,
                            entries: entries, invocation: invocation)
                    }
                    let result = try await withTaskCancellationHandler { try await matchTask.value } onCancel: { matchTask.cancel() }
                    try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                    try await require("catalog.resolveReference", backend: query.backend, invocation: invocation)
                    return result
                }
            } else if input != work.workKey, !input.hasPrefix(work.workKey + " ") {
                input = work.workKey + " " + input
            }
        }
        // Never use Embedded's trim-only normalizer as identity proof. The work
        // must already come from the shared resolver's actual catalog selection.
        if query.backend == .sefariaEmbedded {
            let work: ActionWorkRef
            if let selected = query.workRef { work = selected }
            else {
                // A Hebrew name with a Hebrew address ("שמות כג:ד") is read
                // locally; anything else is left to the general resolver.
                if let english = EmbeddedHebrewReference.english(input, works: works.works) { input = english }
                let lookupInput = input
                let matchTask = Task.detached {
                    try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: query.backend)
                    return works.workKeys.filter { lookupInput.hasPrefix($0 + " ") }
                }
                let keys = try await withTaskCancellationHandler { try await matchTask.value } onCancel: { matchTask.cancel() }
                try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
                // General alias/ambiguity handling belongs to the shared resolver.
                // Only one exact source-owned canonical work prefix is usable here.
                guard keys.count == 1, let key = keys.first else { throw ActionPortError.notSupported }
                work = .init(backend: query.backend, workKey: key)
            }
            guard works.workKeys.contains(work.workKey) else { throw ActionPortError.notFound }
            let value = input == work.workKey || input.hasPrefix(work.workKey + " ") ? input : work.workKey + " " + input
            let ref = ActionTextRef(backend: query.backend, workKey: work.workKey, position: .canonicalRef(value))
            return .unique(try await validate(ref, invocation: invocation))
        }
        var normalized: TextLocator
        do { normalized = try await coordinator.normalize(input) }
        catch LibraryBackendError.invalidLocator { return .notFound }
        catch { throw safe(error) }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
        var identities: [String: ActionOtzariaWorkIdentity] = [:]
        do { normalized = try await publicOtzariaLocator(normalized, invocation: invocation, identities: &identities) }
        catch ActionPortError.notFound {
            // Preserve the resolver's absence value so its original named-work
            // fallback remains available. A stale or cancelled source wins.
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: query.backend)
            return .notFound
        }
        guard ActionAppIdentityBridge.actionBackend(normalized.backend) == query.backend,
              works.workKeys.contains(normalized.workKey),
              query.workRef == nil || query.workRef?.workKey == normalized.workKey else { return .notFound }
        let ref = try ActionAppIdentityBridge.actionRef(normalized)
        return .unique(try await validate(ref, invocation: invocation))
    }

    /// The original provider's numeric alias is not a catalog identity. Only the
    /// injected original book owner can relate it to the current catalog key.
    private func otzariaIdentity(for workKey: String, invocation: ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity {
        guard invocation.snapshot.backend == .otzaria, !workKey.isEmpty, workKey.count <= 512,
              let otzariaWorkLookup else { throw ActionPortError.notSupported }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
        let identity: ActionOtzariaWorkIdentity
        do { identity = try await otzariaWorkLookup(workKey, invocation) }
        catch {
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
            throw safe(error)
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
        guard identity.bookID > 0, identity.canonicalRoot.backend == .otzaria,
              identity.canonicalRoot.position == .legacyLine(0),
              !identity.canonicalRoot.workKey.isEmpty, identity.canonicalRoot.workKey.count <= 512 else {
            throw ActionPortError.invalidResponse
        }
        return identity
    }

    private func publicOtzariaLocator(_ locator: TextLocator, invocation: ActionPortInvocation,
                                         identities: inout [String: ActionOtzariaWorkIdentity]) async throws -> TextLocator {
        guard locator.backend == .otzaria else { return locator }
        guard case .legacyLine(let line) = locator.position, line >= 0 else { throw ActionPortError.invalidResponse }
        let identity: ActionOtzariaWorkIdentity
        if let retained = identities[locator.workKey] {
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: .otzaria)
            identity = retained
        } else {
            identity = try await otzariaIdentity(for: locator.workKey, invocation: invocation)
            identities[locator.workKey] = identity
        }
        return .init(backend: .otzaria, workKey: "book:\(identity.bookID)", position: .legacyLine(line))
    }

    private func originalRelationshipLocator(_ locator: TextLocator, invocation: ActionPortInvocation,
                                             identities: inout [String: ActionOtzariaWorkIdentity]) async throws -> TextLocator {
        guard locator.backend == .otzaria else { return locator }
        guard case .legacyLine(let line) = locator.position, line >= 0 else { throw ActionPortError.invalidResponse }
        let identity = try await otzariaIdentity(for: locator.workKey, invocation: invocation)
        // Keep this invocation's source identity for repeated targets only. No
        // lookup result survives the original source/deadline checks or the call.
        identities[locator.workKey] = identity
        return .init(backend: .otzaria, workKey: "book:\(identity.bookID)", position: .legacyLine(line))
    }

    func section(at locator: ActionTextRef, maximumSegments: Int,
                 invocation: ActionPortInvocation) async throws -> ActionSourceTextSection {
        guard (1...100).contains(maximumSegments) else { throw ActionContractError.invalid("maxSegments") }
        let native = try ActionAppIdentityBridge.appLocator(locator)
        try await require("reader.getSection", backend: locator.backend, invocation: invocation)
        let section = try await provenSection(at: native, invocation: invocation)
        let window = try LibraryTextSectionWindow.make(section: section, focus: native, maximumSegments: maximumSegments)
        let segments = try window.segments.map { segment in
            ActionSourceTextSegment(locator: try ActionAppIdentityBridge.actionRef(segment.locator),
                                    sourceText: segment.sourceText)
        }
        return try .init(sectionLocator: ActionAppIdentityBridge.actionRef(section.locator),
                         displayRef: section.displayRef, segments: segments,
                         truncated: window.isTruncated)
    }

    func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        let native = try ActionAppIdentityBridge.appLocator(ref)
        try await require("catalog.resolveReference", backend: ref.backend, invocation: invocation)
        if ref.backend == .sefariaEmbedded {
            try await requireSourceWork(for: native, invocation: invocation)
            guard case .canonicalRef(let value) = ref.position, value != ref.workKey else { throw ActionPortError.notSupported }
            guard let embeddedReferenceProof else { throw ActionPortError.notSupported }
            do { try await embeddedReferenceProof(ref, invocation) }
            catch { throw safe(error) }
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: ref.backend)
            return ref
        }
        _ = try await provenSection(at: native, invocation: invocation)
        return ref
    }

    private func requireSourceWork(for locator: TextLocator, invocation: ActionPortInvocation) async throws {
        let backend = ActionAppIdentityBridge.actionBackend(locator.backend)
        let works = try await catalogWorks(backend: backend, invocation: invocation)
        _ = try await sourceWork(for: .init(backend: backend, workKey: locator.workKey), catalog: works, invocation: invocation)
        if backend != .otzaria {
            guard case .canonicalRef(let value) = locator.position,
                  value == locator.workKey || value.hasPrefix(locator.workKey + " ") else {
                throw ActionPortError.notFound
            }
        }
    }

    private func provenSection(at native: TextLocator,
                               invocation: ActionPortInvocation) async throws -> LibraryTextSection {
        let backend = ActionAppIdentityBridge.actionBackend(native.backend)
        let catalog = try await catalogWorks(backend: backend, invocation: invocation)
        let source = try await sourceWork(for: .init(backend: backend, workKey: native.workKey),
                                          catalog: catalog, invocation: invocation)
        if backend == .otzaria {
            guard case .legacyLine(let line) = native.position, line >= 0 else { throw ActionPortError.invalidResponse }
        } else {
            guard case .canonicalRef(let value) = native.position,
                  value == native.workKey || value.hasPrefix(native.workKey + " ") else { throw ActionPortError.notFound }
        }
        let providerLocator = TextLocator(backend: native.backend, workKey: source.locator.workKey, position: native.position)
        let original: LibraryTextSection
        do { original = try await coordinator.section(at: providerLocator) }
        catch {
            try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
            if let error = error as? LibraryBackendError, error == .invalidLocator { throw ActionPortError.notFound }
            throw safe(error)
        }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        let section: LibraryTextSection
        if backend == .otzaria {
            let locator = try publicLocator(original.locator, catalog: catalog, expectedWorkKey: native.workKey, invocation: invocation)
            let segments = try original.segments.map { segment in
                LibraryTextSegment(locator: try publicLocator(segment.locator, catalog: catalog,
                    expectedWorkKey: native.workKey, invocation: invocation), heRef: segment.heRef,
                    primaryText: segment.primaryText, translation: segment.translation)
            }
            let previous = try original.previous.map { try publicLocator($0, catalog: catalog,
                expectedWorkKey: native.workKey, invocation: invocation) }
            let next = try original.next.map { try publicLocator($0, catalog: catalog,
                expectedWorkKey: native.workKey, invocation: invocation) }
            section = .init(locator: locator, displayRef: original.displayRef, heRef: original.heRef,
                segments: segments, previous: previous, next: next, versions: original.versions,
                links: original.links, origin: original.origin)
        } else { section = original }
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
        guard !section.segments.isEmpty,
              section.locator.backend == native.backend, section.locator.workKey == native.workKey,
              section.locator == native || section.segments.contains(where: { $0.locator == native }) else {
            throw ActionPortError.notFound
        }
        return section
    }

    private func safe(_ error: any Error) -> any Error {
        if error is CancellationError { return CancellationError() }
        if let error = error as? ActionPortError { return error }
        if let error = error as? LibraryBackendError, error == .staleRequest { return ActionPortError.staleState }
        return ActionPortError.unavailable
    }
}

/// Reads a Hebrew title and Hebrew numerals the way the catalogue names them,
/// so a Hebrew reference does not need the online resolver.
enum EmbeddedHebrewReference {
    static func english(_ input: String, works: [LibraryWork]) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.unicodeScalars.contains(where: { (0x05D0...0x05EA).contains($0.value) }) else { return nil }
        // The longest Hebrew title that the input starts with.
        var best: (title: String, work: LibraryWork)?
        var ambiguous = false
        for work in works {
            guard let he = work.heTitle?.trimmingCharacters(in: .whitespaces), !he.isEmpty,
                  text.hasPrefix(he + " ") else { continue }
            if he == best?.title {
                if work.locator.workKey != best?.work.locator.workKey { ambiguous = true }
            } else if he.count > (best?.title.count ?? 0) {
                best = (he, work)
                ambiguous = false
            }
        }
        guard let best, !ambiguous else { return nil }
        var rest = text.dropFirst(best.title.count).trimmingCharacters(in: .whitespaces)
        // The app appends ":ג׳" to a section label such as "י״ב ע״ב".
        // Only a tractate's separate amud label means a side. Elsewhere ע״ב is 72.
        var side: String?
        if best.work.categories.contains("Talmud") {
            if rest.hasPrefix("דף ") { rest = String(rest.dropFirst(3)).trimmingCharacters(in: .whitespaces) }
            let section = rest.prefix { $0 != ":" }
            let words = section.split(whereSeparator: \.isWhitespace)
            if words.count == 2 {
                switch words[1] {
                case "ע״א", "ע\"א": side = "a"
                case "ע״ב", "ע\"ב": side = "b"
                default: break
                }
                if side != nil { rest = String(words[0]) + rest.dropFirst(section.count) }
            }
        }
        guard let address = address(rest, side: side) else { return nil }
        return best.work.locator.workKey + " " + address
    }

    /// "כג:ד" -> "23:4", "כג ד" -> "23:4", "ב." -> "2a", "ב:" -> "2b".
    static func address(_ text: String, side: String? = nil) -> String? {
        var parts: [String] = []
        var token = ""
        var amud = side
        func flush() -> Bool {
            guard !token.isEmpty else { return true }
            guard let number = number(token) else { return false }
            parts.append(String(number)); token = ""; return true
        }
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            if ("א"..."ת").contains(String(character)) || "ךםןףץ".contains(character) {
                token.append(character)
            } else if "׳״'\"".contains(character) {
                continue
            } else if character == "." || (character == ":" && index == characters.count - 1) {
                guard flush(), parts.count == 1, amud == nil else { return nil }
                amud = character == "." ? "a" : "b"
            } else if character == ":" || character == " " || character == "," {
                guard flush() else { return nil }
            } else {
                return nil
            }
        }
        guard flush(), !parts.isEmpty, parts.count <= 3 else { return nil }
        if let amud { parts[0] += amud }
        return parts.joined(separator: ":")
    }

    static func number(_ letters: String) -> Int? {
        let values: [Character: Int] = ["א": 1, "ב": 2, "ג": 3, "ד": 4, "ה": 5, "ו": 6, "ז": 7, "ח": 8, "ט": 9,
            "י": 10, "כ": 20, "ך": 20, "ל": 30, "מ": 40, "ם": 40, "נ": 50, "ן": 50, "ס": 60, "ע": 70,
            "פ": 80, "ף": 80, "צ": 90, "ץ": 90, "ק": 100, "ר": 200, "ש": 300, "ת": 400]
        var total = 0
        for letter in letters {
            guard let value = values[letter] else { return nil }
            total += value
        }
        return total > 0 ? total : nil
    }
}

/// The catalogue projection of the active library, shared by every lookup while the library, its generation and
/// its catalogue load are unchanged. Holds one snapshot only, so a library switch frees the previous one; two
/// lookups at the same time share one projection.
final class ActionCatalogProjectionCache: @unchecked Sendable {
    static let shared = ActionCatalogProjectionCache()

    struct Key: Equatable, Sendable {
        let backend: ActionBackendID
        let generation: UInt64
        let catalogRevision: Int
    }

    private let lock = NSLock()
    private var entry: (key: Key, task: Task<ActionAppCatalogSnapshot, Error>)?
    private var revision = 0
    private var projectionsStarted = 0
    private var observer: (any NSObjectProtocol)?

    init(center: NotificationCenter = .default) {
        observer = center.addObserver(forName: .libraryCatalogDidLoad, object: nil, queue: nil) { [weak self] _ in
            self?.catalogDidLoad()
        }
    }

    /// Changes with every catalogue load; part of the key.
    var catalogRevision: Int { lock.withLock { revision } }
    /// How many projections were started, for tests.
    var projectionCount: Int { lock.withLock { projectionsStarted } }

    func catalogDidLoad() {
        lock.withLock { revision += 1; entry = nil }
    }

    func snapshot(for key: Key, make: @escaping @Sendable () async throws -> ActionAppCatalogSnapshot) async throws -> ActionAppCatalogSnapshot {
        let (task, shared): (Task<ActionAppCatalogSnapshot, Error>, Bool) = lock.withLock {
            if let entry, entry.key == key { return (entry.task, true) }
            let task = Task { try await make() }
            entry = (key, task)
            projectionsStarted += 1
            return (task, false)
        }
        do {
            return try await task.value
        } catch {
            lock.withLock { if entry?.key == key, entry?.task == task { entry = nil } }
            // A shared projection can fail for another lookup's reason (its cancellation): try once with our own.
            guard shared, !Task.isCancelled else { throw error }
            return try await make()
        }
    }
}
