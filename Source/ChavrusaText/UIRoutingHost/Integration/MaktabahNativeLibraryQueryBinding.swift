#if os(iOS)
import Foundation
@preconcurrency import Combine
import UIKit
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// One private query operation on the ORIGINAL Library model and collection.
/// Effects use the original base-category and searchQuery setters; filtering,
/// debounce, snapshots, rows and search-field bindings remain owned by the original UI.
@MainActor final class MaktabahNativeLibraryQueryBinding {
    static let destination = NativeLibraryQueryIntentService.destination
    @MainActor private final class Host {
        let token: UUID
        weak var controller: iOSLibraryViewController?
        weak var model: LibraryViewModel?
        var blocked: @MainActor () -> Bool
        var snapshots: AnyCancellable?
        init(controller: iOSLibraryViewController, model: LibraryViewModel, token: UUID,
             blocked: @escaping @MainActor () -> Bool) {
            self.controller = controller; self.model = model; self.token = token; self.blocked = blocked
        }
    }
    @MainActor private final class ScopeCatalog {
        typealias Record = NativeLibraryQueryIntentService.ScopeRecord
        struct Entry {
            let record: Record
            let identity: LibraryTreeItemIdentifier
            let category: CategoryData
        }
        let host: Host
        private let sceneID: UIStableID
        private let backend: ActionBackendID
        private let generation: UInt64
        private let rootRevision: UInt64
        private let roots: [ObjectIdentifier]
        private let rows: [(identity: LibraryTreeItemIdentifier, category: CategoryData)]
        private let childRevisions: [(NativeLibraryCategoryRevision, UInt64)]
        private let observation: MaktabahNativeComponentSourceObservation
        private let dataPublication: NativeComponentSourceObservation
        private let dataEvents: [AnyCancellable]
        private var entries: [Entry] = []
        private var valid = true

        init(host: Host, sceneID: UIStableID) throws {
            guard let model = host.model, model.state == .loaded, model.hasLoadedLibrary,
                  model.viewMode == .category, !model.isFlatMode,
                  let generation = model.loadedBackendGeneration,
                  let revision = model.nativeRoutingPublication.query.rootRevision else { throw Self.stale() }
            self.host = host; self.sceneID = sceneID; self.generation = generation; rootRevision = revision
            backend = ActionAppIdentityBridge.actionBackend(BackendCoordinator.shared.activeBackendID)
            let data = NativeComponentSourceObservation(read: {})
            dataPublication = data
            dataEvents = [Notification.Name.booksChanged, .bookIntegrated, .bookIdMigrated, .libraryFolderChanged]
                .map { NotificationCenter.default.publisher(for: $0).sink { _ in data.invalidate() } }
            observation = MaktabahNativeComponentSourceObservation {
                _ = model.state; _ = model.hasLoadedLibrary
                _ = model.loadedBackendID; _ = model.loadedBackendGeneration; _ = model.rootCategories
                _ = model.viewMode; _ = model.filterMode; _ = model.isFlatMode
                _ = BackendCoordinator.shared.activeBackendID; _ = BackendCoordinator.shared.generation
                _ = BackendCoordinator.shared.isTransitioning
            }
            let originalRoots = model.rootCategories
            roots = originalRoots.map(ObjectIdentifier.init)
            let original = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories(originalRoots)
            childRevisions = try original.map {
                guard let revision = $0.category.nativeQueryChildrenRevision.revision else { throw Self.stale() }
                return ($0.category.nativeQueryChildrenRevision, revision)
            }
            // A second read through the SAME planner binds metadata to this
            // stable original image; no custom path/id/title resolver is used.
            let current = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories(originalRoots)
            guard current.count == original.count,
                  zip(current, original).allSatisfy({ pair in pair.0.identity == pair.1.identity && pair.0.category === pair.1.category }) else {
                throw Self.stale()
            }
            rows = current
            try validate()
        }
        func validate() throws {
            try dataPublication.validate(); try observation.validate()
            guard valid, let model = host.model, host.controller?.viewModel === model,
                  model.state == .loaded, model.hasLoadedLibrary, model.viewMode == .category, !model.isFlatMode,
                  ActionAppIdentityBridge.actionBackend(BackendCoordinator.shared.activeBackendID) == backend,
                  BackendCoordinator.shared.generation == generation, !BackendCoordinator.shared.isTransitioning,
                  model.loadedBackendGeneration == generation,
                  model.nativeRoutingPublication.query.rootRevision == rootRevision,
                  model.rootCategories.map(ObjectIdentifier.init) == roots,
                  childRevisions.allSatisfy({ $0.0.revision == $0.1 }) else { throw Self.stale() }
            try dataPublication.validate(); try observation.validate()
            guard valid else { throw Self.stale() }
        }
        func retire() { valid = false; dataPublication.invalidate() }
        func records(_ lookup: NativeLibraryQueryIntentService.Lookup) throws -> [Record] {
            try validate()
            if case .identifiers(let ids) = lookup {
                return entries.filter { ids.contains($0.record.id) }.map(\.record)
            }
            let candidates: [(identity: LibraryTreeItemIdentifier, category: CategoryData)]
            switch lookup {
            case .suggested: candidates = Array(rows.prefix(32))
            case .matching(let query):
                candidates = rows.filter { title($0.identity).localizedCaseInsensitiveContains(query) }
                guard candidates.count <= 64 else {
                    throw UIRouteError(.needsDisambiguation, "native_library_category_query_ambiguous")
                }
            case .identifiers: throw Self.stale()
            }
            var result: [Record] = []
            for row in candidates {
                result.append(try record(for: row))
            }
            try validate()
            return result
        }
        func canonicalRecord(backend: BackendID, path: [String], category: CategoryData) throws -> Record {
            try validate()
            guard self.backend == ActionAppIdentityBridge.actionBackend(backend) else { throw Self.stale() }
            let row = try Self.canonicalRow(rows, backend: backend, path: path)
            guard row.category === category else { throw Self.stale() }
            let result = try record(for: row)
            try validate()
            return result
        }
        static func canonicalRow(_ rows: [(identity: LibraryTreeItemIdentifier, category: CategoryData)],
                                 backend: BackendID, path: [String]) throws
            -> (identity: LibraryTreeItemIdentifier, category: CategoryData) {
            guard !path.isEmpty, path.count <= 128, path.allSatisfy({ !$0.isEmpty }) else { throw stale() }
            let matches = rows.filter { row in
                let ids = row.identity.path.compactMap { component -> String? in
                    guard component.kind == .category else { return nil }
                    return LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: component.canonicalID,
                        backend: backend, registeredLocator: LegacyIdentityRegistry.shared.locator(for: component.canonicalID))
                }
                return ids.count == row.identity.path.count && LibraryCatalogCategoryIdentity.samePath(ids, path)
            }
            guard matches.count == 1, let row = matches.first else {
                throw UIRouteError(.staleState, "native_library_category_path_missing_or_ambiguous")
            }
            return row
        }
        private func record(for row: (identity: LibraryTreeItemIdentifier, category: CategoryData)) throws -> Record {
            if let entry = entries.first(where: { $0.identity == row.identity && $0.category === row.category }) {
                return entry.record
            }
            guard entries.count < 512 else { throw UIRouteError(.unavailable, "native_library_category_catalog_full") }
            let record = try Record(reference: .init(backend: backend, token: UUID()),
                title: title(row.identity), sceneID: sceneID)
            entries.append(.init(record: record, identity: row.identity, category: row.category))
            return record
        }
        private func title(_ identity: LibraryTreeItemIdentifier) -> String {
            let value = identity.path.map {
                $0.title + ($0.siblingOccurrence == 0 ? "" : " [\($0.siblingOccurrence + 1)]")
            }.joined(separator: " / ")
            return String(String.UnicodeScalarView(value.unicodeScalars.prefix(256)))
        }
        func entry(_ record: Record) throws -> Entry {
            try validate()
            let matches = entries.filter { $0.record == record }
            guard matches.count == 1, let value = matches.first else { throw Self.stale() }
            return value
        }
        private static func stale() -> UIRouteError {
            UIRouteError(.staleState, "native_library_canonical_category_source_changed")
        }
    }

    @MainActor private final class Source {
        enum Phase { case retained, assigning, applied, retired }
        let requestID: UUID
        let query: String
        let scope: NativeLibraryQueryIntentService.ScopeRecord?
        let scopeSource: ScopeCatalog?
        let targetBase: [CategoryData]?
        let unscopedBase: [CategoryData]
        let host: Host
        let queryPublication: NativeLibraryQueryPublication.Witness
        let initialModel: MaktabahNativeLibraryListPublication.Witness
        let initialCollection: MaktabahNativeLibraryListPublication.Witness
        let window: MaktabahNativeWindowObservation
        let stable: @MainActor () throws -> Void
        let dataPublication: NativeComponentSourceObservation
        let dataEvents: [AnyCancellable]
        var phase = Phase.retained
        var valid: Bool { phase != .retired }
        init(requestID: UUID, query: String, scope: NativeLibraryQueryIntentService.ScopeRecord?,
             scopeSource: ScopeCatalog?, targetBase: [CategoryData]?, unscopedBase: [CategoryData], host: Host,
             queryPublication: NativeLibraryQueryPublication.Witness,
             initialModel: MaktabahNativeLibraryListPublication.Witness,
             initialCollection: MaktabahNativeLibraryListPublication.Witness,
             window: MaktabahNativeWindowObservation,
             dataPublication: NativeComponentSourceObservation, dataEvents: [AnyCancellable],
             stable: @escaping @MainActor () throws -> Void) {
            self.requestID = requestID; self.query = query; self.scope = scope; self.scopeSource = scopeSource
            self.targetBase = targetBase; self.unscopedBase = unscopedBase; self.host = host
            self.queryPublication = queryPublication; self.initialModel = initialModel
            self.initialCollection = initialCollection; self.window = window
            self.dataPublication = dataPublication; self.dataEvents = dataEvents; self.stable = stable
        }
        func retire() {
            guard phase != .retired else { return }
            phase = .retired; queryPublication.retire(); dataPublication.invalidate()
        }
    }
    @MainActor private final class Pending {
        enum Phase { case ready, applying, applied }
        let source: Source
        let validate: @MainActor () throws -> Void
        var phase = Phase.ready
        init(source: Source, validate: @escaping @MainActor () throws -> Void) {
            self.source = source; self.validate = validate
        }
    }
    let sceneID: UIStableID
    private let bindings: MaktabahNativeSceneBindings
    private let workspaceSource: MaktabahNativeWorkspaceProjectionSource
    private weak var workspacePresentation: MaktabahNativeWorkspacePresentationBinding?
    private let commonReady: @MainActor () -> Bool
    private let originalLibrarySurfaceReady: @MainActor () -> Bool
    private let windowReady: @MainActor () -> Bool
    private let retainWindow: @MainActor () throws -> MaktabahNativeWindowObservation
    private let readForeign: @MainActor () -> Void
    private var host: Host?
    private var categoryCatalog: ScopeCatalog?
    private var retained: Source?
    private var completed: Source?
    private var pending: Pending?
    private var accessing = false
    private var checking = false
    private var checkingPending = false
    private var reporting = false
    private var retiring = false
    private var mounted = true
    private var lifetime: UInt64? = 0
    private var changed: (@MainActor () -> Void)?
    private var invalidated: (@MainActor () -> Void)?

    init(sceneID: UIStableID, bindings: MaktabahNativeSceneBindings,
         workspaceSource: MaktabahNativeWorkspaceProjectionSource,
         workspacePresentation: MaktabahNativeWorkspacePresentationBinding,
         commonReady: @escaping @MainActor () -> Bool, windowReady: @escaping @MainActor () -> Bool,
         originalLibrarySurfaceReady: @escaping @MainActor () -> Bool,
         retainWindow: @escaping @MainActor () throws -> MaktabahNativeWindowObservation,
         readForeignPresentations: @escaping @MainActor () -> Void) {
        self.sceneID = sceneID; self.bindings = bindings; self.workspaceSource = workspaceSource
        self.workspacePresentation = workspacePresentation; self.commonReady = commonReady
        self.windowReady = windowReady; self.originalLibrarySurfaceReady = originalLibrarySurfaceReady
        self.retainWindow = retainWindow; readForeign = readForeignPresentations
    }
    func install(changed: @escaping @MainActor () -> Void, invalidated: @escaping @MainActor () -> Void) {
        self.changed = changed; self.invalidated = invalidated
    }

    /// The admitted operation remains presentation-ready while its ORIGINAL
    /// asynchronous filter runs. Discovery still requires a settled catalog.
    var isAvailable: Bool {
        guard stableReady(), let host, let controller = host.controller, let model = host.model else { return false }
        if let source = retained, source.valid { return source.host === host }
        return controller.nativeRoutingHasPublishedSource && !model.nativeRoutingPublication.searchPending
    }
    private func stableReady() -> Bool {
        guard mounted, !retiring, lifetime != nil, let host, let controller = host.controller,
              let model = host.model, model === bindings.manager.libraryViewModel,
              controller.viewModel === model, model.state == .loaded, model.hasLoadedLibrary,
              model.loadedBackendID == BackendCoordinator.shared.activeBackendID,
              model.loadedBackendGeneration == BackendCoordinator.shared.generation,
              !model.isSelectionMode, !model.isBulkDownloading, !host.blocked(), commonReady(),
              bindings.selectedTab.wrappedValue.canonical == .viewer, bindings.manager.currentMode == .viewer,
              !bindings.showSettings.wrappedValue, bindings.isPresentationReady,
              bindings.manager.alertMessage == nil, !BackendCoordinator.shared.isTransitioning,
              MaktabahNativeRootDestination.library.isAvailable, originalLibrarySurfaceReady() else { return false }
        return true
    }

    func scopeCatalog(_ lookup: NativeLibraryQueryIntentService.Lookup) throws -> [NativeLibraryQueryIntentService.ScopeRecord] {
        guard !accessing, !retiring, retained == nil, pending == nil else { return [] }
        accessing = true; defer { accessing = false }
        guard isAvailable, let host, let model = host.model, model.viewMode == .category, !model.isFlatMode else { return [] }
        if let existing = categoryCatalog {
            do { try existing.validate() } catch { existing.retire(); categoryCatalog = nil }
        }
        if categoryCatalog == nil { categoryCatalog = try ScopeCatalog(host: host, sceneID: sceneID) }
        guard let source = categoryCatalog, source.host === host else { throw stale() }
        let records = try source.records(lookup)
        guard categoryCatalog === source, self.host === host, mounted else { throw stale() }
        try source.validate()
        return records
    }

    struct CanonicalScope {
        let record: NativeLibraryQueryIntentService.ScopeRecord
        let validate: @MainActor () throws -> Void
    }

    /// A system item carries durable source node IDs, never a retained UI UUID.
    /// Resolve them on the SAME original unfiltered planner before changing any
    /// presentation preference, then retain a fresh original scope for the
    /// existing guarded Library query route.
    func prepareCanonicalCategory(backend: BackendID, path: [String],
                                  validateRequest: @MainActor () throws -> Void) throws -> CanonicalScope {
        guard !accessing, !retiring, retained == nil, pending == nil,
              stableReady(), let host, let model = host.model,
              BackendCoordinator.shared.activeBackendID == backend else { throw stale() }
        accessing = true; defer { accessing = false }
        let generation = BackendCoordinator.shared.generation
        let roots = model.rootCategories.map(ObjectIdentifier.init)
        let rootRevision = model.nativeRoutingPublication.query.rootRevision
        let query = model.searchQuery
        let rows = try iOSHierarchicalCollectionViewController.nativeRoutingCanonicalCategories(model.rootCategories)
        let selected = try ScopeCatalog.canonicalRow(rows, backend: backend, path: path)
        let window = try retainWindow()
        @MainActor func requireSource() throws {
            try validateRequest(); _ = try window.validate()
            guard self.host === host, host.model === model, host.controller?.viewModel === model,
                  BackendCoordinator.shared.activeBackendID == backend,
                  BackendCoordinator.shared.generation == generation, !BackendCoordinator.shared.isTransitioning,
                  model.rootCategories.map(ObjectIdentifier.init) == roots,
                  model.nativeRoutingPublication.query.rootRevision == rootRevision,
                  model.searchQuery.utf8.elementsEqual(query.utf8), stableReady() else { throw stale() }
        }
        try requireSource()
        clearCompletedProof(); categoryCatalog?.retire(); categoryCatalog = nil
        // These are the original Library controls' setters and reload owner.
        // The final category/query effect still goes through the existing route.
        if model.viewMode != .category { model.viewMode = .category; try requireSource() }
        if model.filterMode != .all || model.isFlatMode || model.showOnlyDownloaded {
            model.applyFilter(.all); try requireSource()
        }
        if model.selectedAuthorId != nil { model.selectedAuthorId = nil; try requireSource() }
        let source = try ScopeCatalog(host: host, sceneID: sceneID)
        let record = try source.canonicalRecord(backend: backend, path: path, category: selected.category)
        categoryCatalog = source
        return CanonicalScope(record: record, validate: { [weak self, weak model] in
            guard let self, let model, self.categoryCatalog === source, self.host === host,
                  model.searchQuery.utf8.elementsEqual(query.utf8) else { throw Self.scopeChanged() }
            try source.validate(); _ = try window.validate()
        })
    }

    private static func scopeChanged() -> UIRouteError {
        UIRouteError(.staleState, "native_library_canonical_category_source_changed")
    }

    func retainSource(query: String, scope: NativeLibraryQueryIntentService.ScopeRecord? = nil, requestID: UUID) throws {
        guard !accessing, !retiring, retained == nil, pending == nil, let revision = lifetime else { throw stale() }
        accessing = true; defer { accessing = false }
        clearCompletedProof()
        guard query.count <= 1_000, query.utf8.count <= 4_000, isAvailable,
              let host, let controller = host.controller, let model = host.model,
              let workspacePresentation, let workspaceRevision = workspacePresentation.originalStateRevision,
              workspaceSource.isAuthoritative, let workspace = try workspaceSource.read(),
              workspace.attached, !workspace.isSwitching, workspace.sceneID == sceneID.rawValue,
              workspace.errorMessage == nil, workspace.store.loadError == nil,
              let mapping = workspace.mappingOwnershipObservation(),
              let stored = workspace.store.mappingObservation(scene: sceneID.rawValue),
              mapping.owner == ObjectIdentifier(bindings.manager), mapping.scene == sceneID.rawValue,
              mapping.coverage == .liveNativeSetters, stored.coverage == .workspaceStoreOnly,
              let root = bindings.rootPublications, let selectionRevision = root.selectionRevision,
              let settingsRevision = root.settingsRevision,
              let modeRevision = bindings.manager.nativeModePresentationRevision,
              let bookRevision = bindings.manager.selectedBookPresentationRevision else { throw stale() }
        let restoration = model.nativeRoutingPublication.originalUnscopedQueryBase()
        let unscopedBase = restoration ?? model.baseCategories
        var targetBase = restoration
        var scopeSource: ScopeCatalog?
        if let scope {
            guard model.viewMode == .category, !model.isFlatMode, scope.sceneID == sceneID,
                  let source = categoryCatalog, source.host === host else {
                throw UIRouteError(.staleState, "native_library_category_scope_unavailable")
            }
            let entry = try source.entry(scope)
            targetBase = [entry.category]
            scopeSource = source
        }
        let initialModel = try model.nativeRoutingPublication.capture()
        let initialCollection = try controller.libraryNativePublication.capture()
        let dataPublication = NativeComponentSourceObservation(read: {})
        let dataEvents = [Notification.Name.booksChanged, .bookIntegrated, .bookIdMigrated, .libraryFolderChanged]
            .map { NotificationCenter.default.publisher(for: $0).sink { _ in dataPublication.invalidate() } }
        let manager = bindings.manager
        let book = manager.selectedBook, bookMode = manager.selectedBookPresentationMode
        let reader = manager.activeReaderViewModel
        let observation = MaktabahNativeComponentSourceObservation {
            _ = try? self.workspaceSource.read(); _ = workspace.attached; _ = workspace.isSwitching
            _ = workspace.errorMessage; _ = workspace.store.loadError
            _ = mapping.source.event; _ = stored.source.event
            _ = root.selectionRevision; _ = root.settingsRevision
            _ = manager.currentMode; _ = manager.selectedBook; _ = manager.selectedBookPresentationMode
            _ = manager.openTabs; _ = manager.activeTabId; _ = manager.selectedContentId
            _ = manager.libraryViewModel; _ = manager.selectedBookForInfo
            _ = manager.showingTabsList; _ = manager.alertMessage
            _ = reader?.currentBook; _ = reader?.currentDestination; _ = reader?.isPopoverPresented
            _ = reader?.readerInspectorVisible; _ = DonationManager.shared.showDonationSheet
            _ = bindings.sidebar?.page; _ = bindings.sidebar?.requestsLibrary
            _ = model.state; _ = model.hasLoadedLibrary; _ = model.loadedBackendID; _ = model.loadedBackendGeneration
            _ = model.viewMode; _ = model.filterMode; _ = model.showOnlyDownloaded
            _ = model.isFlatMode; _ = model.selectedAuthorId; _ = model.rootCategories
            _ = model.isSelectionMode; _ = model.selectedBookIds; _ = model.isBulkDownloading
            _ = model.showingImportSheet; _ = model.showingUpdateSheet; _ = model.showingDeleteConfirmation
            _ = model.singleBookToDelete; _ = model.importErrorMessage; _ = model.showImportSuccessAlert
            _ = model.isDownloadModal
            _ = BackendCoordinator.shared.activeBackendID; _ = BackendCoordinator.shared.generation
            _ = BackendCoordinator.shared.isTransitioning
            _ = self.originalLibrarySurfaceReady(); self.readForeign()
        }
        let window = try retainWindow()
        _ = try window.validate()
        let queryPublication = try model.nativeRoutingPublication.query.retain(original: model.searchQuery, requested: query,
            base: targetBase?.map(ObjectIdentifier.init)) {
            [weak self] in self?.changed?()
        }
        let source = Source(requestID: requestID, query: query, scope: scope, scopeSource: scopeSource,
            targetBase: targetBase, unscopedBase: unscopedBase, host: host,
            queryPublication: queryPublication, initialModel: initialModel, initialCollection: initialCollection,
            window: window, dataPublication: dataPublication, dataEvents: dataEvents) {
                [weak self, weak workspace, weak manager, weak model, weak workspacePresentation] in
            try observation.validate(); try dataPublication.validate(); _ = try window.validate()
            guard let self, let workspace, let manager, let model, let workspacePresentation,
                  self.mounted, self.lifetime == revision, self.stableReady(), self.host === host,
                  self.workspaceSource.isAuthoritative, try self.workspaceSource.read() === workspace,
                  workspace.attached, !workspace.isSwitching, workspace.sceneID == self.sceneID.rawValue,
                  workspace.store.loadError == nil, workspace.errorMessage == nil,
                  self.workspacePresentation === workspacePresentation,
                  workspacePresentation.originalStateRevision == workspaceRevision,
                  let current = workspace.mappingOwnershipObservation(),
                  let currentStored = workspace.store.mappingObservation(scene: self.sceneID.rawValue),
                  current.source === mapping.source, current.epoch == mapping.epoch,
                  current.owner == mapping.owner, current.projection == mapping.projection,
                  currentStored.source === stored.source, currentStored.epoch == stored.epoch,
                  currentStored.owner == stored.owner, currentStored.projection == stored.projection,
                  self.bindings.rootPublications === root, root.selectionRevision == selectionRevision,
                  root.settingsRevision == settingsRevision, manager.nativeModePresentationRevision == modeRevision,
                  manager.selectedBookPresentationRevision == bookRevision,
                  manager.selectedBook === book, manager.selectedBookPresentationMode == bookMode,
                  manager.libraryViewModel === model, host.model === model else {
                throw UIRouteError(.staleState, "native_library_query_foreign_source_changed")
            }
            try observation.validate(); try dataPublication.validate(); _ = try window.validate()
        }
        guard mounted, lifetime == revision, self.host === host, retained == nil, pending == nil else {
            source.retire(); throw stale()
        }
        retained = source
        do { try validate(source) }
        catch { retire(); throw error }
    }
    func validateSource(requestID: UUID) throws {
        guard let source = retained, source.requestID == requestID else { throw stale() }
        try validate(source)
    }
    func begin(requestID: UUID, validate: @escaping @MainActor () throws -> Void) throws {
        guard !accessing, !retiring, pending == nil, let source = retained,
              source.requestID == requestID else { throw stale() }
        accessing = true; defer { accessing = false }
        try self.validate(source); try validate(); try self.validate(source); try requireHost(source)
        guard retained === source, pending == nil else { throw stale() }
        pending = Pending(source: source, validate: validate)
    }
    func apply(requestID: UUID) throws {
        guard !reporting, let value = pending, value.source === retained,
              value.source.requestID == requestID, value.phase == .ready else { throw stale() }
        value.phase = .applying
        do {
            try validatePending(value); try requireHost(value.source)
            guard let model = value.source.host.model, value.source.phase == .retained else { throw stale() }
            // Only the exact original assignment may change the initial query
            // publication. Every unrelated model/root/source witness stays live.
            value.source.phase = .assigning
            let sameQuery = model.searchQuery == value.source.query
            try model.nativeRoutingPublication.query.assign(value.source.queryPublication) {
                if let base = value.source.targetBase {
                    model.setBaseCategories(base, reload: false)
                }
                model.searchQuery = value.source.query
                if value.source.targetBase != nil, sameQuery {
                    model.nativeRoutingPublication.query.scopeWillApply()
                    model.performSearch(value.source.query)
                    model.nativeRoutingPublication.query.scopeDidApply()
                }
            }
            value.source.phase = .applied
            if value.source.scope != nil {
                try model.nativeRoutingPublication.rememberOriginalQueryBase(value.source.unscopedBase)
            }
            try validatePending(value)
            guard value.phase == .applying else { throw stale() }
            value.phase = .applied
            changed?()
            try validatePending(value)
        } catch { retire(); throw error }
    }
    func hasVisibleSurface(requestID: UUID) -> Bool {
        guard let source = pending?.source ?? completed, source.requestID == requestID else { return false }
        return (try? validateVisible(source)) != nil
    }
    func validateCompletedSurface(requestID: UUID) throws {
        guard let source = completed, source.requestID == requestID else { throw stale() }
        try validateVisible(source)
    }
    func withValidatedSurface<T>(requestID: UUID, report: @MainActor () throws -> T) throws -> T {
        guard !reporting, let value = pending, value.source.requestID == requestID else { throw stale() }
        reporting = true; defer { reporting = false }
        try requireSurface(value)
        let result = try report()
        try requireSurface(value)
        return result
    }
    func finish(requestID: UUID, completed success: Bool) {
        guard !accessing, let value = pending, value.source.requestID == requestID else { return }
        accessing = true; defer { accessing = false }
        let accepted = success && (try? requireSurface(value)) != nil
        guard pending === value, retained === value.source, value.source.valid else { return }
        pending = nil
        if accepted { completed = value.source } else { retire() }
    }
    func releaseSource(requestID: UUID) {
        guard let source = retained, source.requestID == requestID else { return }
        if pending != nil || completed !== source { retire() }
        if retained === source { retained = nil }
    }
    func clearCompletedProof() { let old = completed; completed = nil; old?.retire() }

    func attach(controller: iOSLibraryViewController, model: LibraryViewModel, owner: UUID,
                blocked: @escaping @MainActor () -> Bool) {
        guard mounted, !retiring, model === bindings.manager.libraryViewModel,
              controller.viewModel === model else { return }
        if let host, host.token == owner, host.controller === controller, host.model === model {
            host.blocked = blocked; return
        }
        retire()
        guard mounted, !retiring else { return }
        let value = Host(controller: controller, model: model, token: owner, blocked: blocked)
        host = value
        value.snapshots = NotificationCenter.default.publisher(for: .librarySnapshotDidApply, object: controller)
            .sink { [weak self, weak controller] _ in
                Task { @MainActor [weak self, weak controller] in
                    guard let self, let controller else { return }
                    self.hostLayoutChanged(controller: controller, owner: owner)
                }
            }
        changed?()
    }
    func detach(controller: iOSLibraryViewController, owner: UUID) {
        guard let host, host.token == owner, host.controller === controller else { return }
        self.host = nil; retire(); changed?()
    }
    func originalModalWillChange(owner: UUID) {
        guard host?.token == owner else { return }
        retire()
    }
    func hostLayoutChanged(controller: iOSLibraryViewController, owner: UUID) {
        guard let host, host.token == owner, host.controller === controller else { return }
        // Actual original layout/snapshot publication only wakes the existing
        // observation; it cannot apply a query or capture a replacement source.
        changed?()
    }
    func retire() {
        guard !retiring else { return }
        retiring = true; defer { retiring = false }
        if let old = lifetime { lifetime = old < .max ? old + 1 : nil }
        let hadSource = retained != nil || pending != nil || completed != nil
        let first = retained, last = completed
        retained = nil; pending = nil; completed = nil
        first?.retire(); last?.retire()
        categoryCatalog?.retire(); categoryCatalog = nil
        if hadSource { invalidated?() }
    }
    func unmount() { mounted = false; host = nil; retire(); changed = nil; invalidated = nil }

    private func validate(_ source: Source) throws {
        guard !checking, mounted, source.valid, retained === source || completed === source,
              host === source.host else { throw stale() }
        checking = true; defer { checking = false }
        try source.stable(); try source.dataPublication.validate(); try source.scopeSource?.validate()
        guard let model = source.host.model, source.host.controller?.viewModel === model else { throw stale() }
        try source.queryPublication.validate(actual: model.searchQuery)
        if source.phase == .retained {
            try source.initialModel.validate(); try source.initialCollection.validate()
        }
        guard mounted, source.valid, retained === source || completed === source,
              host === source.host else { throw stale() }
        try source.stable(); try source.queryPublication.validate(actual: model.searchQuery)
    }
    private func validatePending(_ value: Pending) throws {
        guard !checkingPending, pending === value, retained === value.source, value.source.valid else { throw stale() }
        checkingPending = true; defer { checkingPending = false }
        try validate(value.source); try value.validate(); try validate(value.source)
        guard pending === value, retained === value.source, value.source.valid else { throw stale() }
    }
    private func requireHost(_ source: Source) throws {
        let window = try source.window.validate()
        guard windowReady(), let controller = source.host.controller,
              let original = controller.viewIfLoaded, original.window === window,
              !controller.isBeingDismissed, !controller.isMovingFromParent,
              window.windowScene?.session.persistentIdentifier == sceneID.rawValue else { throw stale() }
        let actual = MaktabahNativeSavedResultsGeometry.evidence(original)
        guard actual.foreground, !actual.hidden, !actual.transitioning, actual.alpha >= 0.95,
              actual.visible.width > 1, actual.visible.height > 1 else {
            throw UIRouteError(.unavailable, "native_library_query_list_not_visible")
        }
    }
    private func validateVisible(_ source: Source) throws {
        try validate(source); try requireHost(source)
        guard source.phase == .applied, source.queryPublication.isSettled,
              pending?.source !== source || pending?.phase == .applied,
              let model = source.host.model, let controller = source.host.controller,
              let list = controller.collectionView,
              !model.nativeRoutingPublication.searchPending, controller.nativeRoutingHasPublishedSource,
              list.window === (try source.window.validate()),
              model.searchQuery.utf8.elementsEqual(source.query.utf8) else {
            throw UIRouteError(.unavailable, "native_library_query_results_not_published")
        }
        let actual = MaktabahNativeSavedResultsGeometry.evidence(list)
        guard actual.foreground, !actual.hidden, !actual.transitioning, actual.alpha >= 0.95,
              actual.visible.width > 1, actual.visible.height > 1,
              actual.frame.width.isFinite, actual.frame.height.isFinite else {
            throw UIRouteError(.unavailable, "native_library_query_results_not_visible")
        }
        let window = try source.window.validate()
        let point = CGPoint(x: actual.visible.midX, y: actual.visible.midY)
        guard let hit = window.hitTest(point, with: nil), hit === list || hit.isDescendant(of: list) else {
            throw UIRouteError(.unavailable, "native_library_query_results_obscured")
        }
        try validate(source)
    }
    private func requireSurface(_ value: Pending) throws {
        try validatePending(value)
        guard value.phase == .applied else { throw stale() }
        try validateVisible(value.source); try validatePending(value)
    }
    private func stale() -> UIRouteError {
        UIRouteError(.staleState, "native_library_query_source_changed")
    }
}
#endif
