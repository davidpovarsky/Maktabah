import Foundation
import Dispatch
import OtzariaActionCore
import MaktabahBackgroundCore

/// A process entry point for Shortcuts, Share/Action and content previews.
/// It never needs a SwiftUI scene, a reader manager, or a foreground selection.
@MainActor
final class MaayanotBackgroundLibraryService {
    static let shared = MaayanotBackgroundLibraryService()

    @MainActor private final class Session {
        let coordinator: BackendCoordinator
        let facade: ActionBackendCoordinatorFacade
        let actions: BackgroundActionSession
        let executor: ActionExecutor

        init(backend: BackendID) throws {
            let coordinator = BackendCoordinator(initialBackend: backend)
            BackendComposition.registerAll(with: coordinator)
            let facade = ActionLiveBackendBridge.make(coordinator: coordinator,
                legacyNetwork: { await MaayanotBackgroundLibraryService.searchServiceEvidence() })
            self.coordinator = coordinator
            self.facade = facade
            let executor = try ActionExecutor(state: facade,
                resolver: CatalogActionResolver(data: facade, state: facade), search: facade, ui: nil)
            self.executor = executor
            actions = BackgroundActionSession(backend: ActionAppIdentityBridge.actionBackend(backend),
                                               executor: executor)
        }
    }

    /// A share window asks for the first time from a new process, and Sefaria's first answer often takes longer than
    /// the two seconds the app's own check allows: the search said "library not available" without being tried.
    /// Without a connection the check still ends at once. The rest of the action's 15 seconds is for the search.
    static func searchServiceEvidence(store: SefariaRemoteStore? = nil) async -> ActionReadinessEvidence {
        let store = store ?? SefariaBackend.shared.remote
        return (try? await store.observeSearchService(timeout: 8)) == true ? .ready : .unavailable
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
        let session = try await preparedSession(for: backend)
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let sourceWorks = try await sourceWorks(for: backend)
        try await validateSource()
        let works = try await session.facade.publicCatalogWorks(sourceWorks, invocation: invocation)
        try await validateSource()
        var seen = Set<String>()
        return Array(works.filter { seen.insert($0.locator.workKey).inserted }.dropFirst(offset).prefix(limit))
    }

    func books(matching query: String, backend: BackendID) async throws -> [LibraryWork] {
        let session = try await preparedSession(for: backend)
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let matches = try await session.actions.resolveWorks(query: query)
        try await validateSource()
        let keys = Set(matches.map { $0.reference.workKey })
        let sourceWorks = try await sourceWorks(for: backend)
        try await validateSource()
        let works = try await session.facade.publicCatalogWorks(sourceWorks, invocation: invocation)
        try await validateSource()
        return works.filter { keys.contains($0.locator.workKey) }
            .reduce(into: [LibraryWork]()) { values, work in
                if !values.contains(where: { $0.locator.workKey == work.locator.workKey }) { values.append(work) }
            }
    }

    func work(for reference: ActionWorkRef) async throws -> LibraryWork {
        let backend = ActionAppIdentityBridge.appBackend(reference.backend)
        let session = try await preparedSession(for: backend)
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let matches = try await session.actions.resolveWorks(reference: reference)
        try await validateSource()
        guard matches.count == 1, matches[0].reference == reference else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        let canonical = try await session.facade.sourceLocator(for: reference, invocation: invocation)
        try await validateSource()
        let sourceWorks = try await sourceWorks(for: backend)
        try await validateSource()
        guard let work = sourceWorks.first(where: {
            $0.locator.backend == canonical.backend
                && $0.locator.workKey.utf8.elementsEqual(canonical.workKey.utf8)
        }) else { throw MaayanotBackgroundLibraryError.itemUnavailable }
        let publicWorks = try await session.facade.publicCatalogWorks([work], invocation: invocation)
        try await validateSource()
        guard publicWorks.count == 1, publicWorks[0].locator.workKey == reference.workKey else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        return publicWorks[0]
    }

    func resolveReference(_ text: String, backend: BackendID) async throws -> [BackgroundResolvedLocation] {
        let session = try await preparedSession(for: backend)
        #if os(iOS)
        // The general resolver matches a title and one heading; the library's
        // own reference index also knows verses, pages and mishnayot.
        if backend == .otzaria {
            let places = try await Task.detached(priority: .userInitiated) {
                try OtzariaMaayanotBridge.shared.passages(named: text)
            }.value
            if !places.isEmpty {
                return places.map {
                    .init(reference: ActionTextRef(backend: .otzaria, workKey: "book:\($0.bookID)",
                                                   position: .legacyLine(Int64($0.lineIndex))), title: $0.heRef)
                }
            }
        }
        #endif
        return try await session.actions.resolveReference(text)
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
        let session = try await preparedSession(for: ActionAppIdentityBridge.appBackend(locator.backend))
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let native = try await session.facade.sourceLocator(for: locator, invocation: invocation)
        try await validateSource()
        let bounded = try await boundedLocator(native, session: session, invocation: invocation)
        try await validateSource()
        let reference = try await session.facade.publicReference(for: bounded, invocation: invocation)
        try await validateSource()
        let section = try await session.actions.section(at: reference, maximumSegments: maximumSegments)
        // The inner action owns its own invocation. This outer proof must still
        // reject a changed source between public/private joins and publication.
        try await validateSource()
        return section
    }

    /// Keeps original primary/translation content for the native compact reader.
    /// A root is resolved by the original provider's bounded reading unit.
    func text(at locator: TextLocator, maximumSegments: Int = 32) async throws -> LibraryTextSection {
        try await textPreview(at: locator, maximumSegments: maximumSegments).section
    }

    func textPreview(at requested: TextLocator, maximumSegments: Int = 32) async throws -> MaayanotBackgroundTextPreview {
        guard (1...100).contains(maximumSegments) else { throw BackgroundActionFailure.invalidArgument("maximumSegments") }
        let session = try await preparedSession(for: requested.backend)
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let locator: TextLocator
        if requested.backend == .otzaria {
            let reference = try await session.facade.publicReference(for: requested, invocation: invocation)
            try await validateSource()
            locator = try await session.facade.sourceLocator(for: reference, invocation: invocation)
            try await validateSource()
        } else { locator = requested }
        let resolved: TextLocator
        let section: LibraryTextSection
        if locator.backend == .otzaria {
            if LibraryReadingUnitPolicy.isWorkRoot(locator) {
                let works = try await sourceWorks(for: locator.backend)
                try await validateSource()
                guard works.contains(where: {
                    $0.locator.workKey.utf8.elementsEqual(locator.workKey.utf8)
                }) else { throw MaayanotBackgroundLibraryError.itemUnavailable }
            }
            section = try await MaayanotOriginalReadingUnit.otzariaSection(at: locator,
                coordinator: session.coordinator, invocation: invocation) {
                    try await validateSource()
                }
            resolved = LibraryReadingUnitPolicy.isWorkRoot(locator) ? section.locator : locator
        } else {
            resolved = try await boundedLocator(locator, session: session, invocation: invocation)
            section = try await session.coordinator.section(at: resolved)
        }
        try await validateSource()
        guard !section.segments.isEmpty, section.locator.backend == resolved.backend,
              section.locator.workKey == resolved.workKey,
              section.locator == resolved || section.segments.contains(where: { $0.locator == resolved }),
              section.segments.allSatisfy({ $0.locator.backend == resolved.backend && $0.locator.workKey == resolved.workKey }) else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        let window = try LibraryTextSectionWindow.make(section: section, focus: resolved, maximumSegments: maximumSegments)
        let segments = window.segments
        guard segments.reduce(0, { $0 + $1.primaryText.utf8.count + ($1.translation?.utf8.count ?? 0) }) <= 65_536 else {
            throw MaayanotBackgroundLibraryError.resultTooLarge
        }
        let bounded = LibraryTextSection(locator: section.locator, displayRef: section.displayRef, heRef: section.heRef,
            segments: segments, previous: section.previous, next: section.next,
            versions: section.versions, links: [], origin: section.origin)
        return .init(section: bounded, isTruncated: window.isTruncated, totalSegments: window.totalSegments)
    }

    /// Projects the original bounded source through the same public identity
    /// facade used by typed system actions. Native previews keep provider keys.
    func publicSelection(at requested: TextLocator) async throws -> MaayanotBackgroundSourceSelection {
        let session = try await preparedSession(for: requested.backend)
        let invocation = try await invocation(for: session)
        let validateSource = try sourceValidation(invocation, session: session)
        let reference = try await session.facade.publicReference(for: requested, invocation: invocation)
        try await validateSource()
        let publicRequest = try ActionAppIdentityBridge.appLocator(reference)
        let work = try await work(for: .init(backend: reference.backend, workKey: reference.workKey,
                                             catalogRevision: reference.catalogRevision))
        try await validateSource()
        let preview = try await textPreview(at: requested, maximumSegments: 1)
        try await validateSource()
        guard preview.section.segments.count == 1, let original = preview.section.segments.first else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        @MainActor func project(_ locator: TextLocator) async throws -> TextLocator {
            let proven = try await session.facade.publicReference(for: locator, invocation: invocation)
            try await validateSource()
            let value = try ActionAppIdentityBridge.appLocator(proven)
            guard value.backend == publicRequest.backend, value.workKey == publicRequest.workKey else {
                throw MaayanotBackgroundLibraryError.itemUnavailable
            }
            return value
        }
        let sectionLocator = try await project(preview.section.locator)
        let segmentLocator = try await project(original.locator)
        try await validateSource()
        return .init(requested: publicRequest, work: work, sectionLocator: sectionLocator,
                     segment: .init(locator: segmentLocator, heRef: original.heRef,
                                    primaryText: original.primaryText, translation: original.translation))
    }

    private func boundedLocator(_ locator: TextLocator, session: Session,
                                invocation: ActionPortInvocation) async throws -> TextLocator {
        guard LibraryReadingUnitPolicy.isWorkRoot(locator) else { return locator }
        guard let work = try await sourceWorks(for: locator.backend).first(where: {
            $0.locator.workKey.utf8.elementsEqual(locator.workKey.utf8)
        }) else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        return try await MaayanotOriginalReadingUnit.firstLocator(for: work, coordinator: session.coordinator,
            invocation: invocation) {
                try await self.check(invocation, session: session)
            }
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
            throw MaayanotBackgroundLibraryError.sourceUnavailable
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
            throw MaayanotBackgroundLibraryError.sourceUnavailable
        }
        return .init(nodes: nodes, works: works)
    }

    private func preparedSession(for backend: BackendID, search: Bool = false) async throws -> Session {
        try Task.checkCancellation()
        #if MAKTABAH_EXTENSION
        try MaayanotUserDataEnvironment.activateOriginalSharedState(mayMigrate: false)
        #endif
        switch backend {
        case .otzaria:
            let task = Task.detached(priority: .utility) {
                // A physical-device AppGroup error must not become a private
                // empty library. Restoration belongs to the existing owner.
                _ = try ITorahSharedContainer.resolveSharedRootURL()
                guard try OtzariaMaayanotBridge.shared.restoreDatabaseIfPossible() else {
                    throw MaayanotBackgroundLibraryError.sourceUnavailable
                }
            }
            try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        case .sefaria:
            _ = try ITorahSharedContainer.resolveSharedRootURL()
            guard SefariaBackend.shared.sharedStorageIsReady else {
                throw MaayanotBackgroundLibraryError.storagePreparationRequired
            }
        case .sefariaEmbedded:
            do { try SefariaExpoLifecycleAdapter.shared.ensureHeadlessHostStarted() }
            catch is BackgroundSharedStorageError { throw MaayanotBackgroundLibraryError.storagePreparationRequired }
            catch let error as SefariaRPCError where error.code == "HEADLESS_RUNTIME_UNAVAILABLE" {
                throw MaayanotBackgroundLibraryError.unsupportedRuntime
            }
            if search { try await SefariaRuntimeManager.shared.ensureSearchReady(timeoutSeconds: 20) }
            else { try await SefariaRuntimeManager.shared.ensureCatalogReady(timeoutSeconds: 20) }
            do { try await SefariaEmbeddedSharedStorage.verifyRuntimePaths() }
            catch let error as CancellationError { throw error }
            catch is BackgroundSharedStorageError { throw MaayanotBackgroundLibraryError.storagePreparationRequired }
            catch { throw MaayanotBackgroundLibraryError.unsupportedRuntime }
        }
        try Task.checkCancellation()
        if let session = sessions[backend] { return session }
        let session = try Session(backend: backend)
        sessions[backend] = session
        return session
    }

    /// Retain the original owner witness across multiple action invocations and
    /// canonical/public joins; a later successful inner request cannot revive it.
    private func sourceValidation(_ invocation: ActionPortInvocation, session: Session) throws
        -> @MainActor () async throws -> Void {
        let original: @Sendable () throws -> Void
        if invocation.snapshot.backend == .otzaria {
            original = try MaayanotOriginalReadingUnit.sourceValidation(for: invocation)
        } else {
            original = { try ActionBackendInvocationGuard.check(invocation,
                current: invocation.snapshot, target: invocation.snapshot.backend) }
        }
        return {
            try original()
            try await self.check(invocation, session: session)
            try original()
        }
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

/// Consumes the original reading provider without changing its catalog identity
/// or its actual line positions. The active caller owns source/window admission.
@MainActor
enum MaayanotOriginalReadingUnit {
    static func sourceValidation(for invocation: ActionPortInvocation) throws -> @Sendable () throws -> Void {
        try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
        let bridge = OtzariaMaayanotBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let generation = bridge.generationSnapshot()
        guard let path = selection.url?.path, path == bridge.databasePath else {
            throw MaayanotBackgroundLibraryError.sourceUnavailable
        }
        return {
            try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
            guard selection == access.selectionObservation(), profile == OtzariaDataProfileRegistry.activeProfileID,
                  generation == bridge.generationSnapshot(), path == bridge.databasePath else {
                throw ActionPortError.staleState
            }
        }
    }

    static func firstLocator(for work: LibraryWork, coordinator: BackendCoordinator,
                             invocation: ActionPortInvocation,
                             validateSource: @MainActor () async throws -> Void) async throws -> TextLocator {
        try await validateSource()
        guard LibraryReadingUnitPolicy.isWorkRoot(work.locator) else { return work.locator }
        let resolved: TextLocator
        if work.locator.backend == .otzaria {
            // The original provider has a first-reading-unit fallback for books
            // without TOC rows. Its real first line may itself be zero.
            resolved = try await otzariaSection(at: work.locator, coordinator: coordinator,
                invocation: invocation, validateSource: validateSource).locator
        } else {
            resolved = try await coordinator.firstReadingUnit(for: work)
        }
        try await validateSource()
        guard resolved.backend == work.locator.backend,
              resolved.workKey.utf8.elementsEqual(work.locator.workKey.utf8) else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        return resolved
    }

    static func otzariaSection(at locator: TextLocator, coordinator: BackendCoordinator,
                              invocation: ActionPortInvocation,
                              validateSource: @MainActor () async throws -> Void) async throws -> LibraryTextSection {
        try await validateSource()
        guard locator.backend == .otzaria, case .legacyLine(let line) = locator.position,
              line >= 0, !locator.workKey.isEmpty, locator.workKey.count <= 512 else {
            throw MaayanotBackgroundLibraryError.itemUnavailable
        }
        let bridge = OtzariaMaayanotBridge.shared
        let validateIdentity = try sourceValidation(for: invocation)
        let resolveBook: @Sendable (String) throws -> BooksData? = { key in
            try validateIdentity()
            do {
                let value = try bridge.resolveBook(stableKey: key, expectedBookId: 0)
                try validateIdentity()
                return value
            } catch {
                try validateIdentity()
                throw error
            }
        }
        do {
            try validateIdentity()
            let identityTask = Task.detached(priority: .utility) {
                guard let book = try resolveBook(locator.workKey) else {
                    throw MaayanotBackgroundLibraryError.itemUnavailable
                }
                let canonical = try OtzariaSearchHitIdentity.locator(bookID: book.id, lineIndex: line,
                    rawLocator: locator, resolveBook: resolveBook)
                guard canonical.workKey.utf8.elementsEqual(locator.workKey.utf8) else {
                    throw MaayanotBackgroundLibraryError.itemUnavailable
                }
                return book.id
            }
            let bookID = try await withTaskCancellationHandler { try await identityTask.value }
                onCancel: { identityTask.cancel() }
            try await validateSource()
            try validateIdentity()
            let source = try await coordinator.section(at: locator)
            try await validateSource()
            try validateIdentity()
            let sectionTask = Task.detached(priority: .utility) {
                try canonicalSection(source, requested: locator, bookID: bookID,
                    resolveBook: resolveBook, validateSource: validateIdentity)
            }
            let section = try await withTaskCancellationHandler { try await sectionTask.value }
                onCancel: { sectionTask.cancel() }
            try await validateSource()
            try validateIdentity()
            return section
        } catch {
            // Cancellation or a changed source takes precedence over apparent
            // absence, including errors returned by the original provider.
            try await validateSource()
            try validateIdentity()
            throw error
        }
    }

    private nonisolated static func canonicalSection(_ source: LibraryTextSection, requested: TextLocator,
        bookID: Int, resolveBook: (String) throws -> BooksData?,
        validateSource: () throws -> Void) throws -> LibraryTextSection {
        guard !source.segments.isEmpty else { throw MaayanotBackgroundLibraryError.itemUnavailable }
        // Resolve each distinct byte-exact source key once, not once per line.
        // The original identity helper proves the book and canonical round-trip.
        var provenKeys = Set<Data>()
        func canonical(_ raw: TextLocator) throws -> TextLocator {
            try validateSource()
            guard raw.backend == .otzaria, case .legacyLine(let line) = raw.position,
                  line >= 0, !raw.workKey.isEmpty, raw.workKey.count <= 512 else {
                throw MaayanotBackgroundLibraryError.itemUnavailable
            }
            let key = Data(raw.workKey.utf8)
            if !provenKeys.contains(key) {
                let proven = try OtzariaSearchHitIdentity.locator(bookID: bookID, lineIndex: line,
                    rawLocator: raw, resolveBook: resolveBook)
                guard proven.workKey.utf8.elementsEqual(requested.workKey.utf8) else {
                    throw MaayanotBackgroundLibraryError.itemUnavailable
                }
                provenKeys.insert(key)
            }
            return TextLocator(backend: .otzaria, workKey: requested.workKey, position: raw.position)
        }
        let locator = try canonical(source.locator)
        let segments = try source.segments.map {
            LibraryTextSegment(locator: try canonical($0.locator), heRef: $0.heRef,
                               primaryText: $0.primaryText, translation: $0.translation)
        }
        return LibraryTextSection(locator: locator, displayRef: source.displayRef, heRef: source.heRef,
            segments: segments, previous: try source.previous.map(canonical), next: try source.next.map(canonical),
            versions: source.versions, links: source.links, origin: source.origin)
    }
}

struct MaayanotBackgroundTextPreview: Sendable {
    let section: LibraryTextSection
    let isTruncated: Bool
    let totalSegments: Int
}

enum MaayanotBackgroundLibraryError: Error, LocalizedError {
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

struct MaayanotBackgroundSourceSelection: Sendable {
    let requested: TextLocator
    let work: LibraryWork
    let sectionLocator: TextLocator
    let segment: LibraryTextSegment
}
