#if os(iOS)
import Foundation
@preconcurrency import Combine
import UIKit
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// A fixed app-owned validator of the SAME Book Info request and applied
/// original setter. This protocol does not authorize presentation or create a
/// replacement Library source; the root owner retains those separate proofs.
@MainActor protocol MaktabahNativeOriginalBookInformationCoverageOwner: AnyObject {
    func validateOriginalLibraryCoverage(
        source: MaktabahNativeLibrarySelectionBinding.OriginalBookInformationSource
    ) throws
}

/// One scene's ORIGINAL Library collection. This owner has no book-open,
/// database, download, filter, selection-mode or replacement-view operation.
/// Its sole effect is a retained original category/book occurrence reveal.
@MainActor final class MaktabahNativeLibrarySelectionBinding {
    typealias Record = NativeLibrarySelectionIntentService.Record
    typealias OriginalRow = iOSLibraryViewController.NativeRoutingRow
    static let destination = NativeLibrarySelectionIntentService.destination

    @MainActor private final class Host {
        let token: UUID
        weak var controller: iOSLibraryViewController?
        weak var model: LibraryViewModel?
        var blocked: @MainActor () -> Bool
        init(controller: iOSLibraryViewController, model: LibraryViewModel, token: UUID,
             blocked: @escaping @MainActor () -> Bool) {
            self.controller = controller; self.model = model; self.token = token; self.blocked = blocked
        }
    }
    @MainActor private final class Catalog {
        struct Entry { let record: Record; let row: OriginalRow }
        let host: Host
        let sceneID: UIStableID
        private var entries: [Entry] = []
        private let modelPublication: MaktabahNativeLibraryListPublication.Witness
        private let collectionPublication: MaktabahNativeLibraryListPublication.Witness
        private let observation: MaktabahNativeComponentSourceObservation
        private let dataPublication: NativeComponentSourceObservation
        private let dataEvents: [AnyCancellable]
        private var valid = true

        init(host: Host, sceneID: UIStableID) throws {
            guard let controller = host.controller, let model = host.model, controller.viewModel === model,
                  controller.nativeRoutingHasPublishedSource, !host.blocked() else { throw Self.stale() }
            self.host = host; self.sceneID = sceneID
            // These publications precede every original getter/row read. The
            // database notifications are POST-transaction signals, not a DB lock.
            modelPublication = try model.nativeRoutingPublication.capture()
            collectionPublication = try controller.libraryNativePublication.capture()
            let dataPublication = NativeComponentSourceObservation(read: {})
            self.dataPublication = dataPublication
            dataEvents = [Notification.Name.booksChanged, .bookIntegrated, .bookIdMigrated, .libraryFolderChanged]
                .map { NotificationCenter.default.publisher(for: $0).sink { _ in dataPublication.invalidate() } }
            observation = MaktabahNativeComponentSourceObservation {
                _ = model.state; _ = model.hasLoadedLibrary
                _ = model.loadedBackendID; _ = model.loadedBackendGeneration
                _ = model.updateTrigger; _ = model.displayedCategories
                _ = model.searchQuery; _ = model.viewMode; _ = model.filterMode
                _ = model.showOnlyDownloaded; _ = model.isFlatMode; _ = model.selectedAuthorId
                _ = model.isSelectionMode; _ = model.selectedBookIds; _ = model.isBulkDownloading
                _ = model.showingImportSheet; _ = model.showingUpdateSheet; _ = model.showingDeleteConfirmation
                _ = model.singleBookToDelete; _ = model.importErrorMessage; _ = model.showImportSuccessAlert
                _ = model.isDownloadModal
            }
            try validate()
        }
        func retire() { valid = false; dataPublication.invalidate() }
        func validate() throws {
            try dataPublication.validate(); try observation.validate()
            try modelPublication.validate(); try collectionPublication.validate()
            guard valid, let model = host.model, let controller = host.controller,
                  controller.viewModel === model, controller.nativeRoutingHasPublishedSource,
                  model.loadedBackendID == BackendCoordinator.shared.activeBackendID,
                  model.loadedBackendGeneration == BackendCoordinator.shared.generation,
                  !host.blocked() else { throw Self.stale() }
            try dataPublication.validate(); try observation.validate()
            try modelPublication.validate(); try collectionPublication.validate()
            guard valid else { throw Self.stale() }
        }
        func records(_ lookup: NativeLibrarySelectionIntentService.Lookup) throws -> [Record] {
            try validate()
            guard let controller = host.controller else { throw Self.stale() }
            if case .identifiers(let identifiers) = lookup {
                let current = entries.filter { identifiers.contains($0.record.id) }
                for entry in current {
                    guard controller.nativeRoutingMatches(entry.row) else { throw Self.stale() }
                }
                try validate()
                return current.map(\.record)
            }
            let query: String?
            switch lookup {
            case .matching(let value): query = value
            case .suggested: query = nil
            case .identifiers: throw Self.stale()
            }
            let rows = try controller.nativeRoutingRows(matching: query)
            let backend = ActionAppIdentityBridge.actionBackend(BackendCoordinator.shared.activeBackendID)
            var result: [Record] = []
            for row in rows {
                if case .book(_, let book) = row.item {
                    if let locator = book.backendLocator {
                        guard ActionAppIdentityBridge.actionBackend(locator.backend) == backend else { continue }
                    } else { guard backend == .otzaria, book.id > 0 else { continue } }
                }
                if let existing = entries.first(where: { $0.row.identity == row.identity }) {
                    guard controller.nativeRoutingMatches(existing.row), existing.row.kind == row.kind else {
                        throw Self.stale()
                    }
                    result.append(existing.record)
                } else {
                    guard entries.count < 512 else {
                        throw UIRouteError(.unavailable, "native_library_catalog_full")
                    }
                    let record = try Record(reference: .init(backend: backend, kind: row.kind, token: UUID()),
                                            title: row.title, sceneID: sceneID)
                    entries.append(.init(record: record, row: row)); result.append(record)
                }
            }
            try validate()
            return result
        }
        func entry(_ record: Record) throws -> Entry {
            try validate()
            let matches = entries.filter { $0.record == record }
            guard matches.count == 1, let entry = matches.first,
                  host.controller?.nativeRoutingMatches(entry.row) == true else { throw Self.stale() }
            try validate()
            return entry
        }
        private static func stale() -> UIRouteError {
            UIRouteError(.staleState, "native_library_catalog_changed")
        }
    }
    /// Immutable original book identity captured from the already-published
    /// Library catalog before the caller's first await. It has an independent
    /// source lifetime; generic catalog retirement and reveal completion are
    /// not permission to replace it or to discard its own coverage history.
    @MainActor final class OriginalBookInformationSource {
        let requestID: UUID
        let sourceID = UUID()
        let record: Record
        let book: BooksData
        let originalAttachmentToken: UUID
        let originalControllerIdentity: ObjectIdentifier
        private(set) weak var originalController: iOSLibraryViewController?
        private weak var model: LibraryViewModel?
        private let row: OriginalRow
        private let locator: TextLocator?
        private let searchPath: String?
        private let backend: BackendID
        private let backendGeneration: UInt64
        private let modelPublication: MaktabahNativeLibraryListPublication.Witness
        fileprivate let collectionPublication: MaktabahNativeLibraryListPublication.BookWitness
        private let observation: MaktabahNativeComponentSourceObservation
        private let dataPublication: NativeComponentSourceObservation
        private var dataEvents: [AnyCancellable]
        private let originalHostIsCurrent: @MainActor () -> Bool
        fileprivate var valid = true
        private var checking = false
        private var coverageIssued = false
        fileprivate var coverage: MaktabahNativeOriginalBookInformationCoverage?
        private(set) var hasObservedOwnCoverage = false

        fileprivate init(requestID: UUID, record: Record, book: BooksData, row: OriginalRow,
                         controller: iOSLibraryViewController, model: LibraryViewModel, owner: UUID,
                         backend: BackendID, backendGeneration: UInt64,
                         modelPublication: MaktabahNativeLibraryListPublication.Witness,
                         collectionPublication: MaktabahNativeLibraryListPublication.BookWitness,
                         observation: MaktabahNativeComponentSourceObservation,
                         dataPublication: NativeComponentSourceObservation, dataEvents: [AnyCancellable],
                         originalHostIsCurrent: @escaping @MainActor () -> Bool) {
            self.requestID = requestID; self.record = record; self.book = book; self.row = row
            originalController = controller; originalControllerIdentity = ObjectIdentifier(controller)
            self.model = model; originalAttachmentToken = owner
            locator = book.backendLocator; searchPath = book.backendSearchPath
            self.backend = backend; self.backendGeneration = backendGeneration
            self.modelPublication = modelPublication; self.collectionPublication = collectionPublication
            self.observation = observation; self.dataPublication = dataPublication; self.dataEvents = dataEvents
            self.originalHostIsCurrent = originalHostIsCurrent
        }

        /// Source only: the root owner independently checks its captured window,
        /// root/Workspace/Reader and finite original Book Info setter proof.
        func validate() throws {
            guard valid, !checking else { retire(); throw stale() }
            checking = true; defer { checking = false }
            do {
                try validatePublications()
                guard let controller = originalController, let model,
                      ObjectIdentifier(controller) == originalControllerIdentity,
                      controller.viewModel === model, originalHostIsCurrent(),
                      model.loadedBackendID == backend, model.loadedBackendGeneration == backendGeneration,
                      BackendCoordinator.shared.activeBackendID == backend,
                      BackendCoordinator.shared.generation == backendGeneration,
                      !BackendCoordinator.shared.isTransitioning,
                      book.backendLocator == locator, book.backendSearchPath == searchPath,
                      controller.nativeRoutingMatches(row) else { throw stale() }
                try validatePublications()
                guard valid, originalController === controller, self.model === model,
                      controller.viewModel === model, originalHostIsCurrent(),
                      book.backendLocator == locator, book.backendSearchPath == searchPath else { throw stale() }
                try validatePublications()
                guard valid else { throw stale() }
            } catch { retire(); throw error }
        }

        /// Called once by the canonical Book Info apply, immediately before its
        /// original setter. Arming has no UI effect. Coverage is accepted only
        /// later by the exact original controller and the root owner's SAME
        /// fully applied setter proof; zero coverage events are also legitimate.
        func armOwnSheetCoverage(owner: any MaktabahNativeOriginalBookInformationCoverageOwner) throws {
            guard valid, !coverageIssued else { retire(); throw stale() }
            coverageIssued = true
            do {
                try validate()
                guard let controller = originalController else { throw stale() }
                let permit = MaktabahNativeOriginalBookInformationCoverage(source: self, owner: owner)
                coverage = permit
                guard controller.nativeRoutingArmOriginalBookInformationCoverage(
                    permit, owner: originalAttachmentToken) else { throw stale() }
                try validate()
                guard valid, coverage === permit else { throw stale() }
            } catch { retire(); throw error }
        }

        func retire() {
            guard valid else { return }
            valid = false
            collectionPublication.retire(); dataPublication.invalidate()
            let permit = coverage; coverage = nil
            if let permit {
                originalController?.nativeRoutingDisarmOriginalBookInformationCoverage(permit)
                permit.retire()
            }
            dataEvents.removeAll()
        }

        fileprivate func didObserveOwnCoverage(_ permit: MaktabahNativeOriginalBookInformationCoverage) throws {
            guard valid, coverage === permit, !hasObservedOwnCoverage else { throw stale() }
            hasObservedOwnCoverage = true
        }
        private func validatePublications() throws {
            try dataPublication.validate(); try observation.validate()
            try modelPublication.validate(); try collectionPublication.validate()
        }
        private func stale() -> UIRouteError {
            UIRouteError(.staleState, "native_library_original_book_source_changed")
        }
    }

    private final class WeakBookInformationSource {
        weak var value: OriginalBookInformationSource?
        init(_ value: OriginalBookInformationSource) { self.value = value }
    }

    @MainActor private final class Source {
        let requestID: UUID
        let catalog: Catalog
        let entry: Catalog.Entry
        let window: MaktabahNativeWindowObservation
        let validateForeign: @MainActor () throws -> Void
        var valid = true
        var applied = false
        init(requestID: UUID, catalog: Catalog, entry: Catalog.Entry, window: MaktabahNativeWindowObservation,
             validateForeign: @escaping @MainActor () throws -> Void) {
            self.requestID = requestID; self.catalog = catalog; self.entry = entry
            self.window = window; self.validateForeign = validateForeign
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
    private var catalogSource: Catalog?
    private var bookInformationSources: [WeakBookInformationSource] = []
    private var retained: Source?
    private var completed: Source?
    private var pending: Pending?
    private var accessing = false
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
        self.windowReady = windowReady; self.retainWindow = retainWindow; readForeign = readForeignPresentations
        self.originalLibrarySurfaceReady = originalLibrarySurfaceReady
    }
    func install(changed: @escaping @MainActor () -> Void, invalidated: @escaping @MainActor () -> Void) {
        self.changed = changed; self.invalidated = invalidated
    }

    /// Metadata may remain available in a background scene. The actual window
    /// and foreground admission are independently required before any effect.
    var isAvailable: Bool {
        guard mounted, !retiring, lifetime != nil, let host, let controller = host.controller,
              let model = host.model, model === bindings.manager.libraryViewModel,
              controller.viewModel === model, controller.nativeRoutingHasPublishedSource,
              !model.nativeRoutingPublication.searchPending, !host.blocked(), commonReady(),
              bindings.selectedTab.wrappedValue.canonical == .viewer, bindings.manager.currentMode == .viewer,
              !bindings.showSettings.wrappedValue, bindings.isPresentationReady,
              bindings.manager.alertMessage == nil, !BackendCoordinator.shared.isTransitioning,
              MaktabahNativeRootDestination.library.isAvailable, originalLibrarySurfaceReady() else { return false }
        return true
    }

    func catalog(_ lookup: NativeLibrarySelectionIntentService.Lookup) throws -> [Record] {
        guard !accessing, !retiring, retained == nil, pending == nil, let revision = lifetime else { return [] }
        accessing = true; defer { accessing = false }
        guard isAvailable, let host else { return [] }
        if let current = catalogSource {
            do { try current.validate() }
            catch { current.retire(); catalogSource = nil }
        }
        if catalogSource == nil {
            let next = try Catalog(host: host, sceneID: sceneID)
            guard self.host === host, lifetime == revision, mounted, isAvailable,
                  retained == nil, pending == nil, catalogSource == nil else {
                next.retire(); throw stale()
            }
            catalogSource = next
        }
        guard let source = catalogSource, source.host === host else { throw stale() }
        try source.validate()
        guard catalogSource === source, self.host === host, lifetime == revision,
              retained == nil, pending == nil else { throw stale() }
        let records = try source.records(lookup)
        guard catalogSource === source, self.host === host, lifetime == revision,
              retained == nil, pending == nil, mounted else { throw stale() }
        try source.validate()
        return records
    }

    /// Rejoins only an actual cached BOOK entry. The independent source is
    /// captured before getters and before the caller's first foreground/Core
    /// await. It never becomes a new discovery catalog after sheet coverage.
    func captureOriginalBookInformationSource(record: Record, requestID: UUID) throws -> OriginalBookInformationSource {
        guard !accessing, !retiring, retained == nil, pending == nil, let revision = lifetime else { throw stale() }
        accessing = true; defer { accessing = false }
        bookInformationSources.removeAll { $0.value?.valid != true }
        guard bookInformationSources.count < 64, record.reference.kind == .book,
              record.sceneID == sceneID, isAvailable, let host, let controller = host.controller,
              let model = host.model, let catalog = catalogSource, catalog.host === host else { throw stale() }
        let modelPublication = try model.nativeRoutingPublication.capture()
        let collectionPublication = try controller.libraryNativePublication.captureBookInformationSource()
        let dataPublication = NativeComponentSourceObservation(read: {})
        let dataEvents = [Notification.Name.booksChanged, .bookIntegrated, .bookIdMigrated, .libraryFolderChanged]
            .map { NotificationCenter.default.publisher(for: $0).sink { _ in dataPublication.invalidate() } }
        let manager = bindings.manager
        let observation = MaktabahNativeComponentSourceObservation {
            _ = manager.libraryViewModel
            _ = BackendCoordinator.shared.activeBackendID; _ = BackendCoordinator.shared.generation
            _ = BackendCoordinator.shared.isTransitioning
            _ = model.state; _ = model.hasLoadedLibrary; _ = model.loadedBackendID; _ = model.loadedBackendGeneration
            _ = model.updateTrigger; _ = model.displayedCategories; _ = model.searchQuery
            _ = model.viewMode; _ = model.filterMode; _ = model.showOnlyDownloaded
            _ = model.isFlatMode; _ = model.selectedAuthorId; _ = model.selectedBookName
            _ = model.isSelectionMode; _ = model.selectedBookIds; _ = model.isBulkDownloading
            _ = model.showingImportSheet; _ = model.showingUpdateSheet; _ = model.showingDeleteConfirmation
            _ = model.singleBookToDelete; _ = model.importErrorMessage; _ = model.showImportSuccessAlert
            _ = model.isDownloadModal
        }
        let entry = try catalog.entry(record)
        let backend = BackendCoordinator.shared.activeBackendID, generation = BackendCoordinator.shared.generation
        guard entry.row.kind == .book, case .book(_, let book) = entry.row.item,
              record.reference.backend == ActionAppIdentityBridge.actionBackend(backend),
              model.loadedBackendID == backend, model.loadedBackendGeneration == generation,
              self.host === host, catalogSource === catalog, lifetime == revision, mounted else { throw stale() }
        let source = OriginalBookInformationSource(requestID: requestID, record: record, book: book, row: entry.row,
            controller: controller, model: model, owner: host.token, backend: backend, backendGeneration: generation,
            modelPublication: modelPublication, collectionPublication: collectionPublication,
            observation: observation, dataPublication: dataPublication, dataEvents: dataEvents,
            originalHostIsCurrent: { [weak self, weak host, weak controller, weak model, weak manager] in
                guard let self, let host, let controller, let model, let manager,
                      self.mounted, !self.retiring, self.lifetime == revision, self.host === host,
                      host.controller === controller, host.model === model,
                      self.bindings.manager === manager, manager.libraryViewModel === model,
                      controller.viewModel === model else { return false }
                return !host.blocked()
            })
        do {
            try source.validate()
            guard mounted, lifetime == revision, self.host === host, catalogSource === catalog,
                  retained == nil, pending == nil else { throw stale() }
            bookInformationSources.append(WeakBookInformationSource(source))
            try source.validate()
            return source
        } catch { source.retire(); throw error }
    }

    /// Called before the FIRST foreground/Core await. No alternate catalog,
    /// model, row, window or source can join this request after this capture.
    func retain(record: Record, requestID: UUID) throws {
        guard !accessing, !retiring, retained == nil, pending == nil, let revision = lifetime else { throw stale() }
        accessing = true; defer { accessing = false }
        guard isAvailable, let host, let catalog = catalogSource, catalog.host === host,
              record.sceneID == sceneID, let workspacePresentation,
              let workspaceRevision = workspacePresentation.originalStateRevision,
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
        let entry = try catalog.entry(record)
        let window = try retainWindow()
        _ = try window.validate()
        let manager = bindings.manager, model = manager.libraryViewModel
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
            _ = self.originalLibrarySurfaceReady()
            self.readForeign()
        }
        let source = Source(requestID: requestID, catalog: catalog, entry: entry, window: window) {
            [weak self, weak workspace, weak manager, weak model, weak workspacePresentation] in
            try observation.validate(); _ = try window.validate()
            guard let self, let workspace, let manager, let model, let workspacePresentation,
                  self.mounted, self.lifetime == revision, self.isAvailable,
                  self.host === host, self.catalogSource === catalog,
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
                  manager.libraryViewModel === model, host.model === model else { throw UIRouteError(.staleState, "native_library_foreign_source_changed") }
            try observation.validate(); _ = try window.validate()
        }
        guard mounted, lifetime == revision, self.host === host, catalogSource === catalog,
              retained == nil, pending == nil else { source.valid = false; throw stale() }
        completed?.valid = false; completed = nil; retained = source
        do { try validate(source) }
        catch { releaseSource(requestID: requestID); throw error }
    }

    func validateSource(requestID: UUID) throws {
        guard let source = retained, source.requestID == requestID else { throw stale() }
        try validate(source)
    }
    func selectedItem(requestID: UUID) throws -> UIStableID {
        guard let source = retained, source.requestID == requestID else { throw stale() }
        try validate(source); return source.entry.record.itemID
    }
    func begin(requestID: UUID, validate: @escaping @MainActor () throws -> Void) throws {
        guard !accessing, !retiring, pending == nil, let source = retained,
              source.requestID == requestID else { throw stale() }
        accessing = true; defer { accessing = false }
        try self.validate(source); try validate(); try self.validate(source)
        guard retained === source, pending == nil, windowReady() else { throw stale() }
        try requireHost(source)
        guard retained === source, pending == nil else { throw stale() }
        pending = Pending(source: source, validate: validate)
    }
    func apply(requestID: UUID) throws {
        guard !reporting, let value = pending, value.source === retained,
              value.source.requestID == requestID, value.phase == .ready else { throw stale() }
        // Consume before ANY validation/UI callback; a callback cannot enter a
        // second apply on the same request, even while the first is validating.
        value.phase = .applying
        do {
            try validatePending(value); try requireHost(value.source)
            guard let controller = value.source.catalog.host.controller else { throw stale() }
            try controller.nativeRoutingReveal(value.source.entry.row) { [weak self, weak value] in
                guard let self, let value, value.phase == .applying else {
                    throw UIRouteError(.staleState, "native_library_apply_retired")
                }
                try self.validatePending(value); try self.requireHost(value.source)
            }
            try validatePending(value)
            guard value.phase == .applying else { throw stale() }
            value.source.applied = true; value.phase = .applied
            changed?()
            try validatePending(value)
        } catch { retire(); throw error }
    }

    func observedItem(requestID: UUID) -> UIStableID? {
        guard let source = pending?.source ?? completed, source.requestID == requestID else { return nil }
        do { try validateVisible(source); return source.entry.record.itemID } catch { return nil }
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
        if accepted { completed = value.source }
        else { retire() }
    }
    func releaseSource(requestID: UUID) {
        guard let source = retained, source.requestID == requestID else { return }
        if pending != nil || completed !== source { retire() }
        if retained === source { retained = nil }
    }
    func clearCompletedProof() { completed?.valid = false; completed = nil }

    func attach(controller: iOSLibraryViewController, model: LibraryViewModel, owner: UUID,
                blocked: @escaping @MainActor () -> Bool) {
        guard mounted, !retiring, model === bindings.manager.libraryViewModel,
              controller.viewModel === model else { return }
        if let host, host.token == owner, host.controller === controller, host.model === model {
            host.blocked = blocked; return
        }
        retire()
        guard mounted, !retiring else { return }
        host = Host(controller: controller, model: model, token: owner, blocked: blocked)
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
        // Layout only wakes the existing bounded observation. It cannot grant,
        // select, scroll, reattach a source or issue another preparation.
        changed?()
    }
    func retire() {
        guard !retiring else { return }
        retiring = true; defer { retiring = false }
        let originalBookSources = bookInformationSources
        bookInformationSources.removeAll(keepingCapacity: true)
        for entry in originalBookSources { entry.value?.retire() }
        if let old = lifetime { lifetime = old < .max ? old + 1 : nil }
        let active = retained != nil || pending != nil || completed != nil
        retained?.valid = false; completed?.valid = false
        retained = nil; pending = nil; completed = nil
        catalogSource?.retire(); catalogSource = nil
        if active { invalidated?() }
    }
    func unmount() {
        mounted = false; host = nil; retire(); changed = nil; invalidated = nil
    }

    private func validate(_ source: Source) throws {
        guard mounted, source.valid, retained === source || completed === source,
              catalogSource === source.catalog, host === source.catalog.host else { throw stale() }
        try source.validateForeign(); try source.catalog.validate()
        guard source.catalog.host.controller?.nativeRoutingMatches(source.entry.row) == true else { throw stale() }
        guard mounted, source.valid, retained === source || completed === source,
              catalogSource === source.catalog, host === source.catalog.host else { throw stale() }
        try source.catalog.validate()
    }
    private func validatePending(_ value: Pending) throws {
        guard !checkingPending, pending === value, retained === value.source, value.source.valid else { throw stale() }
        checkingPending = true; defer { checkingPending = false }
        try validate(value.source); try value.validate(); try validate(value.source)
        guard pending === value, retained === value.source, value.source.valid else { throw stale() }
    }
    private func requireHost(_ source: Source) throws {
        let window = try source.window.validate()
        guard windowReady(), let controller = source.catalog.host.controller,
              let original = controller.viewIfLoaded, original.window === window,
              !controller.isBeingDismissed, !controller.isMovingFromParent,
              window.windowScene?.session.persistentIdentifier == sceneID.rawValue else { throw stale() }
        let actual = MaktabahNativeSavedResultsGeometry.evidence(original)
        guard actual.foreground, !actual.hidden, !actual.transitioning, actual.alpha >= 0.95,
              actual.visible.width > 1, actual.visible.height > 1 else {
            throw UIRouteError(.unavailable, "native_library_original_list_not_visible")
        }
    }
    private func validateVisible(_ source: Source) throws {
        try validate(source); try requireHost(source)
        guard source.applied, pending?.source !== source || pending?.phase == .applied,
              let controller = source.catalog.host.controller, let original = controller.viewIfLoaded,
              let cell = controller.nativeRoutingSelectedCell(source.entry.row), cell.isDescendant(of: original),
              cell.window === (try source.window.validate()) else {
            throw UIRouteError(.unavailable, "native_library_selected_cell_not_visible")
        }
        let actual = MaktabahNativeSavedResultsGeometry.evidence(cell)
        guard actual.foreground, !actual.hidden, !actual.transitioning, actual.alpha >= 0.95,
              actual.frame.origin.x.isFinite, actual.frame.origin.y.isFinite,
              actual.frame.width.isFinite, actual.frame.height.isFinite,
              actual.frame.width > 1, actual.frame.height > 1, !actual.visible.isNull,
              actual.visible.width * actual.visible.height >= actual.frame.width * actual.frame.height * 0.98 else {
            throw UIRouteError(.unavailable, "native_library_selected_cell_not_visible")
        }
        let window = try source.window.validate()
        let point = CGPoint(x: actual.visible.midX, y: actual.visible.midY)
        guard let hit = window.hitTest(point, with: nil), hit === cell || hit.isDescendant(of: cell) else {
            throw UIRouteError(.unavailable, "native_library_selected_cell_obscured")
        }
        try validate(source)
    }
    private func requireSurface(_ value: Pending) throws {
        try validatePending(value)
        guard value.phase == .applied else { throw stale() }
        try validateVisible(value.source); try validatePending(value)
    }
    private func stale() -> UIRouteError {
        UIRouteError(.staleState, "native_library_selection_source_changed")
    }
}
/// Only the original Library controller can supply the disappearance event.
/// An already-retained permit is consumed before any owner/source callback;
/// callback-time detach, replacement, equal publication or retirement wins.
@MainActor final class MaktabahNativeOriginalBookInformationCoverage {
    private enum Phase { case armed, consuming, consumed, retired }
    private weak var source: MaktabahNativeLibrarySelectionBinding.OriginalBookInformationSource?
    private weak var owner: (any MaktabahNativeOriginalBookInformationCoverageOwner)?
    private var phase = Phase.armed

    fileprivate init(source: MaktabahNativeLibrarySelectionBinding.OriginalBookInformationSource,
                     owner: any MaktabahNativeOriginalBookInformationCoverageOwner) {
        self.source = source; self.owner = owner
    }

    /// Identity-only lookup; it neither calls the owner nor recaptures source.
    func bookWitness(controller: iOSLibraryViewController, owner attachment: UUID?)
        -> MaktabahNativeLibraryListPublication.BookWitness? {
        guard phase == .armed, let source, source.valid, source.coverage === self,
              source.originalController === controller,
              source.originalAttachmentToken == attachment else { return nil }
        return source.collectionPublication
    }

    func consume(controller: iOSLibraryViewController, owner attachment: UUID?) throws {
        guard phase == .armed, let source, let owner, source.valid, source.coverage === self,
              source.originalController === controller,
              source.originalAttachmentToken == attachment else {
            retire(); throw stale()
        }
        phase = .consuming
        do {
            try source.validate()
            try owner.validateOriginalLibraryCoverage(source: source)
            try source.validate()
            guard phase == .consuming, self.source === source, self.owner === owner,
                  source.valid, source.coverage === self, source.originalController === controller,
                  source.originalAttachmentToken == attachment else { throw stale() }
            try source.didObserveOwnCoverage(self)
            phase = .consumed
        } catch { retire(); throw error }
    }

    func retire() {
        guard phase != .retired else { return }
        phase = .retired
        source?.retire()
    }
    private func stale() -> UIRouteError {
        UIRouteError(.staleState, "native_library_book_coverage_changed")
    }
}
#endif
