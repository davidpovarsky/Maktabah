import Foundation
import Dispatch
import OtzariaActionCore
import MaktabahBackgroundCore

/// A process entry point for Shortcuts, Share/Action and content previews.
/// It never needs a SwiftUI scene, a reader manager, or a foreground selection.
@MainActor
final class MaktabahBackgroundLibraryService {
    static let shared = MaktabahBackgroundLibraryService()

    @MainActor private final class Session {
        let coordinator: BackendCoordinator
        let facade: ActionBackendCoordinatorFacade
        let actions: BackgroundActionSession
        let executor: ActionExecutor

        init(backend: BackendID) throws {
            let coordinator = BackendCoordinator(initialBackend: backend)
            BackendComposition.registerAll(with: coordinator)
            let facade = ActionLiveBackendBridge.make(coordinator: coordinator)
            self.coordinator = coordinator
            self.facade = facade
            let executor = try ActionExecutor(state: facade,
                resolver: CatalogActionResolver(data: facade, state: facade), search: facade, ui: nil)
            self.executor = executor
            actions = BackgroundActionSession(backend: ActionAppIdentityBridge.actionBackend(backend),
                                               executor: executor)
        }
    }

    /// Internal trusted composition seam for separately authorized typed
    /// user-data commands. Generic read admission stays in BackgroundActionSession.
    func preparedExecutor(for backend: BackendID) async throws -> ActionExecutor {
        try await preparedSession(for: backend).executor
    }

    private var sessions: [BackendID: Session] = [:]
    private init() {}

    /// COMPLETE source snapshot. Callers batch their own output; this method
    /// never returns a prefix that could be mistaken for a deletion authority.
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        try await sourceCatalog(for: backend, requireComplete: true).nodes
    }

    func books(in backend: BackendID, offset: Int = 0, limit: Int = 25) async throws -> [LibraryWork] {
        guard (0...100_000).contains(offset), (1...100).contains(limit) else {
            throw BackgroundActionFailure.invalidArgument("page")
        }
        let works = try await sourceWorks(for: backend)
        var seen = Set<String>()
        return Array(works.filter { seen.insert($0.locator.workKey).inserted }.dropFirst(offset).prefix(limit))
    }

    func books(matching query: String, backend: BackendID) async throws -> [LibraryWork] {
        let session = try await preparedSession(for: backend)
        let matches = try await session.actions.resolveWorks(query: query)
        let keys = Set(matches.map { $0.reference.workKey })
        return try await sourceWorks(for: backend).filter { keys.contains($0.locator.workKey) }
            .reduce(into: [LibraryWork]()) { values, work in
                if !values.contains(where: { $0.locator.workKey == work.locator.workKey }) { values.append(work) }
            }
    }

    func work(for reference: ActionWorkRef) async throws -> LibraryWork {
        let backend = ActionAppIdentityBridge.appBackend(reference.backend)
        let session = try await preparedSession(for: backend)
        let matches = try await session.actions.resolveWorks(reference: reference)
        guard matches.count == 1, matches[0].reference == reference,
              let work = try await sourceWorks(for: backend).first(where: { $0.locator.workKey == reference.workKey }) else {
            throw MaktabahBackgroundLibraryError.itemUnavailable
        }
        return work
    }

    func resolveReference(_ text: String, backend: BackendID) async throws -> [BackgroundResolvedLocation] {
        try await preparedSession(for: backend).actions.resolveReference(text)
    }

    func execute(action: String, backend: BackendID, arguments: ActionObject = [:]) async throws -> ActionResult {
        // Reject navigation/writes before starting any process resource.
        guard BackgroundActionSession.readActions.contains(action) else { throw BackgroundActionFailure.unsupportedAction }
        let session = try await preparedSession(for: backend, search: action.hasPrefix("search."))
        return try await session.actions.execute(action: action, arguments: arguments)
    }

    func search(_ query: ActionSearchQuery) async throws -> ActionSearchPage {
        let session = try await preparedSession(for: ActionAppIdentityBridge.appBackend(query.backend), search: true)
        return try await session.actions.search(query)
    }

    func tableOfContents(for work: ActionWorkRef, limit: Int = 100) async throws -> BackgroundPage<ActionSourceSectionEntry> {
        try await preparedSession(for: ActionAppIdentityBridge.appBackend(work.backend))
            .actions.tableOfContents(for: work, limit: limit)
    }

    func related(to locator: ActionTextRef, limit: Int = 25) async throws -> BackgroundPage<ActionRelatedSource> {
        try await preparedSession(for: ActionAppIdentityBridge.appBackend(locator.backend))
            .actions.related(to: locator, limit: limit)
    }

    func sourceText(at locator: ActionTextRef, maximumSegments: Int = 32) async throws -> ActionSourceTextSection {
        let native = try ActionAppIdentityBridge.appLocator(locator)
        let session = try await preparedSession(for: native.backend)
        let bounded = try await boundedLocator(native, session: session)
        return try await session.actions.section(at: ActionAppIdentityBridge.actionRef(bounded),
                                                 maximumSegments: maximumSegments)
    }

    /// Keeps original primary/translation content for the native compact reader.
    /// A root is resolved by the source's reading-unit policy before text loads.
    func text(at locator: TextLocator, maximumSegments: Int = 32) async throws -> LibraryTextSection {
        try await textPreview(at: locator, maximumSegments: maximumSegments).section
    }

    func textPreview(at locator: TextLocator, maximumSegments: Int = 32) async throws -> MaktabahBackgroundTextPreview {
        guard (1...100).contains(maximumSegments) else { throw BackgroundActionFailure.invalidArgument("maximumSegments") }
        let session = try await preparedSession(for: locator.backend)
        let invocation = try await invocation(for: session)
        let resolved = try await boundedLocator(locator, session: session)
        let section = try await session.coordinator.section(at: resolved)
        try await check(invocation, session: session)
        guard !section.segments.isEmpty, section.locator.backend == resolved.backend,
              section.locator.workKey == resolved.workKey,
              section.locator == resolved || section.segments.contains(where: { $0.locator == resolved }),
              section.segments.allSatisfy({ $0.locator.backend == resolved.backend && $0.locator.workKey == resolved.workKey }) else {
            throw MaktabahBackgroundLibraryError.itemUnavailable
        }
        let window = try LibraryTextSectionWindow.make(section: section, focus: resolved, maximumSegments: maximumSegments)
        let segments = window.segments
        guard segments.reduce(0, { $0 + $1.primaryText.utf8.count + ($1.translation?.utf8.count ?? 0) }) <= 65_536 else {
            throw MaktabahBackgroundLibraryError.resultTooLarge
        }
        let bounded = LibraryTextSection(locator: section.locator, displayRef: section.displayRef, heRef: section.heRef,
            segments: segments, previous: section.previous, next: section.next,
            versions: section.versions, links: [], origin: section.origin)
        return .init(section: bounded, isTruncated: window.isTruncated, totalSegments: window.totalSegments)
    }

    private func boundedLocator(_ locator: TextLocator, session: Session) async throws -> TextLocator {
        guard LibraryReadingUnitPolicy.isWorkRoot(locator) else { return locator }
        guard let work = try await sourceWorks(for: locator.backend).first(where: { $0.locator.workKey == locator.workKey }) else {
            throw MaktabahBackgroundLibraryError.itemUnavailable
        }
        let items = try await session.coordinator.navigationItems(for: work)
        let resolved = try LibraryReadingUnitPolicy.resolve(locator, navigationItems: items)
        guard resolved.backend == locator.backend, resolved.workKey == locator.workKey else {
            throw MaktabahBackgroundLibraryError.itemUnavailable
        }
        return resolved
    }

    private struct SourceCatalogSnapshot {
        let nodes: [LibraryCatalogNode]
        let works: [LibraryWork]
    }

    private func sourceWorks(for backend: BackendID) async throws -> [LibraryWork] {
        try await sourceCatalog(for: backend, requireComplete: false).works
    }

    private func sourceCatalog(for backend: BackendID, requireComplete: Bool) async throws -> SourceCatalogSnapshot {
        let session = try await preparedSession(for: backend)
        let invocation = try await invocation(for: session)
        let nodes: [LibraryCatalogNode]
        let providerSnapshot: LibraryCatalogSnapshot?
        if requireComplete && backend == .sefaria {
            // Use the same original provider registered by SefariaBackend.
            // Ordinary book discovery keeps its installed-work fallback.
            let snapshot = try await SefariaBackend.shared.catalog.catalogSnapshot(forceRefresh: false)
            nodes = snapshot.nodes
            providerSnapshot = snapshot
        } else {
            nodes = try await session.coordinator.catalog(for: backend)
            providerSnapshot = nil
        }
        try await check(invocation, session: session)
        if let providerSnapshot, !providerSnapshot.isComplete {
            throw MaktabahBackgroundLibraryError.sourceUnavailable
        }
        let task = Task.detached(priority: .utility) {
            try ActionLibraryProjection.works(nodes, invocation: invocation)
        }
        let works = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        try await check(invocation, session: session)
        // A restored Otzaria database can authoritatively contain no books.
        // Its provider throws on read failure; a successful empty snapshot must
        // reach indexing so the last removed book is deleted and categories stay.
        // Other providers do not attest a complete empty catalog.
        guard backend == .otzaria || !works.isEmpty else {
            throw MaktabahBackgroundLibraryError.sourceUnavailable
        }
        return .init(nodes: nodes, works: works)
    }

    private func preparedSession(for backend: BackendID, search: Bool = false) async throws -> Session {
        try Task.checkCancellation()
        #if MAKTABAH_EXTENSION
        try MaktabahUserDataEnvironment.activateOriginalSharedState(mayMigrate: false)
        #endif
        switch backend {
        case .otzaria:
            let task = Task.detached(priority: .utility) {
                // A physical-device AppGroup error must not become a private
                // empty library. Restoration belongs to the existing owner.
                _ = try ITorahSharedContainer.resolveSharedRootURL()
                guard try OtzariaMaktabahBridge.shared.restoreDatabaseIfPossible() else {
                    throw MaktabahBackgroundLibraryError.sourceUnavailable
                }
            }
            try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        case .sefaria:
            _ = try ITorahSharedContainer.resolveSharedRootURL()
            guard SefariaBackend.shared.sharedStorageIsReady else {
                throw MaktabahBackgroundLibraryError.storagePreparationRequired
            }
        case .sefariaEmbedded:
            do { try SefariaExpoLifecycleAdapter.shared.ensureHeadlessHostStarted() }
            catch is BackgroundSharedStorageError { throw MaktabahBackgroundLibraryError.storagePreparationRequired }
            catch let error as SefariaRPCError where error.code == "HEADLESS_RUNTIME_UNAVAILABLE" {
                throw MaktabahBackgroundLibraryError.unsupportedRuntime
            }
            if search { try await SefariaRuntimeManager.shared.ensureSearchReady(timeoutSeconds: 20) }
            else { try await SefariaRuntimeManager.shared.ensureCatalogReady(timeoutSeconds: 20) }
            do { try await SefariaEmbeddedSharedStorage.verifyRuntimePaths() }
            catch let error as CancellationError { throw error }
            catch is BackgroundSharedStorageError { throw MaktabahBackgroundLibraryError.storagePreparationRequired }
            catch { throw MaktabahBackgroundLibraryError.unsupportedRuntime }
        }
        try Task.checkCancellation()
        if let session = sessions[backend] { return session }
        let session = try Session(backend: backend)
        sessions[backend] = session
        return session
    }

    private func invocation(for session: Session) async throws -> ActionPortInvocation {
        .init(requestId: UUID(), snapshot: try await session.facade.snapshot(),
              deadlineUptimeNanoseconds: DispatchTime.now().uptimeNanoseconds + 20_000_000_000)
    }

    private func check(_ invocation: ActionPortInvocation, session: Session) async throws {
        try Task.checkCancellation()
        try ActionBackendInvocationGuard.check(invocation, current: await session.facade.snapshot(),
                                              target: invocation.snapshot.backend)
    }
}

struct MaktabahBackgroundTextPreview: Sendable {
    let section: LibraryTextSection
    let isTruncated: Bool
    let totalSegments: Int
}

enum MaktabahBackgroundLibraryError: Error, LocalizedError {
    case sourceUnavailable, itemUnavailable, resultTooLarge, unsupportedRuntime, storagePreparationRequired

    var errorDescription: String? {
        switch self {
        case .storagePreparationRequired: String(localized: "Open the app once to finish preparing shared library access.", table: "SystemIntegration")
        case .sourceUnavailable: String(localized: "This library is not available. Check its installed content or connection.", table: "SystemIntegration")
        case .itemUnavailable: String(localized: "This item is no longer available in the selected library.", table: "SystemIntegration")
        case .resultTooLarge: String(localized: "This passage is too large. Choose fewer segments.", table: "SystemIntegration")
        case .unsupportedRuntime: String(localized: "This library runtime is not included in this extension.", table: "SystemIntegration")
        }
    }
}
