#if os(iOS)
import CoreSpotlight
import Foundation
import Combine
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

/// One receiver per original iOSMainView. A system activity cannot borrow a
/// different manager/window, and a newer activity retires unfinished work.
@MainActor
final class MaktabahSpotlightRouter {
    private var current = UUID()
    private var identifier: String?
    private var operation: Task<Void, Never>?

    func receive(_ activity: NSUserActivity, manager: iOSNavigationManager) {
        guard activity.activityType == CSSearchableItemActionType else { return }
        guard let value = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              SpotlightLibraryIdentity(searchableIdentifier: value) != nil else {
            cancel()
            report(SpotlightLibraryError.invalidIdentity, manager: manager)
            return
        }
        if identifier == value, operation != nil { return }
        let previous = operation
        cancel()
        let request = current
        identifier = value
        operation = Task { @MainActor [weak self, weak manager] in
            guard let self, let manager else { return }
            defer {
                if current == request { operation = nil; identifier = nil }
            }
            do {
                let (end, overflow) = SystemActionClock().now().addingReportingOverflow(30_000_000_000)
                guard !overflow else { throw SpotlightNavigationError.unavailable }
                try await NativeObservationDeadline.run(until: end, clock: SystemActionClock()) {
                    await previous?.value
                    try await self.navigate(value, request: request, manager: manager, until: end)
                }
            } catch {
                guard current == request, !(error is CancellationError), !Task.isCancelled else { return }
                report(error, manager: manager)
            }
        }
    }

    func cancel() {
        current = UUID()
        operation?.cancel(); operation = nil; identifier = nil
    }

    private func requireCurrent(_ request: UUID) throws {
        try Task.checkCancellation()
        guard current == request else { throw CancellationError() }
    }

    private func navigate(_ identifier: String, request: UUID, manager: iOSNavigationManager,
                          until end: UInt64) async throws {
        try requireCurrent(request)
        guard let identity = SpotlightLibraryIdentity(searchableIdentifier: identifier) else {
            throw SpotlightLibraryError.invalidIdentity
        }
        let composition = MaktabahNativeRoutingComposition.shared
        // The original continuation waits only for THIS receiving manager's
        // mount/activation. It never scans for a preferred foreground window.
        let session = try await composition.sessionForSystemNavigation(manager: manager, until: end)
        let window = try session.retainOriginalWindowObservation()
        @MainActor func requireWindow() throws {
            try requireCurrent(request)
            guard session.mounted, session.foreground else { throw SpotlightNavigationError.windowChanged }
            _ = try window.validate()
        }
        try requireWindow()
        let store = try SpotlightProjectionStore(url: SpotlightLibraryStorage.databaseURL(), readOnly: true)
        guard let item = try await store.item(identifier: identifier), item.id == identifier else {
            throw SpotlightLibraryError.missingItem
        }
        try requireWindow()
        let coordinator = BackendCoordinator.shared
        try await SpotlightNativeObservationWaiter.wait(changes: coordinator.objectWillChange.eraseToAnyPublisher()) {
            try requireWindow()
            return !coordinator.isTransitioning
        }
        let initial = try composition.systemNavigationSnapshot()
        let originalBackend = coordinator.activeBackendID
        let originalGeneration = coordinator.generation
        let catalog = try await coordinator.catalog(for: identity.backend)
        try requireWindow()
        guard try composition.systemNavigationSnapshot() == initial else { throw SpotlightNavigationError.sourceChanged }
        _ = try SpotlightCatalogDestination.resolve(identity, in: catalog)

        if coordinator.activeBackendID != identity.backend {
            // Preserve the original participant preparation, workspace rollback,
            // cancellation and source publication transaction. During precommit
            // its transition is intentionally active; validate its prior owner
            // directly rather than asking the idle-only facade for a snapshot.
            try await coordinator.commitCheckedAsync(identity.backend, beforeCommit: {
                try requireWindow()
                guard coordinator.activeBackendID == originalBackend,
                      coordinator.generation == originalGeneration else {
                    throw SpotlightNavigationError.sourceChanged
                }
            })
        }
        try requireWindow()
        guard coordinator.activeBackendID == identity.backend, !coordinator.isTransitioning else {
            throw SpotlightNavigationError.sourceChanged
        }
        let snapshot = try composition.systemNavigationSnapshot()
        let activeGeneration = coordinator.generation
        let invocation = ActionPortInvocation(requestId: request, snapshot: snapshot,
            deadlineUptimeNanoseconds: end)
        // The receiver owns the full invocation/resource/RPC check. This pure
        // callback only rereads this retained window and original source owner.
        @MainActor func requireNavigationSource() throws {
            try requireWindow()
            guard coordinator.activeBackendID == identity.backend,
                  coordinator.generation == activeGeneration, !coordinator.isTransitioning else {
                throw SpotlightNavigationError.sourceChanged
            }
        }
        @MainActor func requireSource() throws {
            try requireNavigationSource()
            guard try composition.systemNavigationSnapshot() == snapshot else { throw SpotlightNavigationError.sourceChanged }
        }
        // After an actual source switch, use that original active provider's
        // current catalog. Preflight metadata is not the committed source.
        let activeCatalog: [LibraryCatalogNode]
        if originalBackend == identity.backend { activeCatalog = catalog }
        else { activeCatalog = try await coordinator.catalog() }
        try requireSource()
        let destination = try SpotlightCatalogDestination.resolve(identity, in: activeCatalog)
        switch destination {
        case .work(let work):
            var locator = work.locator
            if LibraryReadingUnitPolicy.isWorkRoot(locator) {
                let history = await QualifiedLocatorStore.shared.entries()
                try requireSource()
                let recent = history.first { $0.locator.backend == locator.backend
                    && $0.locator.workKey.utf8.elementsEqual(locator.workKey.utf8) }
                locator = LibraryReadingUnitPolicy.preferringRecent(locator, recentLocator: recent?.locator)
            }
            if LibraryReadingUnitPolicy.isWorkRoot(locator) {
                locator = try await MaktabahOriginalReadingUnit.firstLocator(for: work,
                    coordinator: coordinator, invocation: invocation) { try requireSource() }
            }
            guard locator.backend == identity.backend,
                  locator.workKey.utf8.elementsEqual(work.locator.workKey.utf8) else {
                throw SpotlightLibraryError.inconsistentSource
            }
            let original = ReaderDestinationResolver.resolve(locator: locator)
            let section = try await ActionLiveBackendBridge.publicReference(
                for: original.sectionLocator, invocation: invocation)
            try requireSource()
            let focus: ActionTextRef?
            if let locator = original.focusLocator {
                focus = try await ActionLiveBackendBridge.publicReference(for: locator, invocation: invocation)
                try requireSource()
            } else { focus = nil }
            let content = ActionReaderDestination(sectionLocator: section, focusLocator: focus, presentationMode: .newTab)
            try requireSource()
            let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.reader")!,
                backend: snapshot.backend, content: content, presentation: .newTab)
            let result = try await composition.open(public: intent, manager: manager,
                invocation: invocation, origin: .deepLink, validateSource: requireNavigationSource)
            // Completion uses the retained window and the original receiver's
            // validated result, not a source refresh after its own mutation.
            try requireWindow()
            try NativeIntentOutcome.requireVisibleAcknowledgement(result)
            guard case .acknowledged(let receipt) = result, receipt.sceneID == session.sceneID,
                  receipt.requestId == invocation.requestId,
                  receipt.route.requestId == invocation.requestId,
                  receipt.backendSnapshot == snapshot, receipt.route.backend == snapshot.backend,
                  receipt.route.destination == intent.destination, receipt.route.content == content,
                  receipt.route.presentation.kind == .newTab,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision,
                  let core = receipt.coreReceipt, core.requestId == invocation.requestId,
                  core.snapshot == snapshot, core.sceneID == session.sceneID.rawValue,
                  core.destination == content else {
                throw SpotlightNavigationError.windowChanged
            }
        case .category(let path):
            let intent = PublicNavigationSpecV2(destination: UIDestinationID(rawValue: "native.library")!,
                backend: snapshot.backend)
            let root = try await composition.open(public: intent, manager: manager,
                invocation: invocation, origin: .deepLink, validateSource: requireNavigationSource)
            try requireWindow()
            try NativeIntentOutcome.requireVisibleAcknowledgement(root)
            guard case .acknowledged(let receipt) = root, receipt.sceneID == session.sceneID,
                  receipt.requestId == invocation.requestId,
                  receipt.route.requestId == invocation.requestId,
                  receipt.backendSnapshot == snapshot, receipt.route.backend == snapshot.backend,
                  receipt.route.destination == intent.destination, receipt.route.content == nil,
                  receipt.route.presentation.kind == .currentTab, receipt.coreReceipt == nil,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision else {
                throw SpotlightNavigationError.windowChanged
            }
            // This is the precondition for the NEXT category/query mutation.
            // Keep its complete source check after the root's own success.
            try requireSource()
            // A visible original Library root can precede its asynchronous
            // catalog/list publication. Observe its actual model and UIKit
            // publication before touching the original category controls.
            try await SpotlightNativeObservationWaiter.wait(changes: coordinator.objectWillChange.eraseToAnyPublisher()) {
                try requireSource()
                guard session.isPresentationReady(for: UIDestinationID(rawValue: "native.library")!),
                      try session.surface(.library) != nil else { throw SpotlightNavigationError.windowChanged }
                return session.libraryQueryBinding?.isAvailable == true
            }
            guard let owner = session.libraryQueryBinding else { throw SpotlightNavigationError.unavailable }
            let scope = try owner.prepareCanonicalCategory(backend: identity.backend, path: path,
                                                           validateRequest: requireSource)
            try await SpotlightNativeObservationWaiter.wait(changes: coordinator.objectWillChange.eraseToAnyPublisher()) {
                try requireSource(); try scope.validate()
                guard session.isPresentationReady(for: UIDestinationID(rawValue: "native.library")!),
                      try session.surface(.library) != nil else { throw SpotlightNavigationError.windowChanged }
                guard session.libraryQueryBinding === owner else { throw SpotlightNavigationError.windowChanged }
                return owner.isAvailable
            }
            let service = composition.originalLibraryQueryService(sceneID: session.sceneID)
            let windows = try service.windows().filter { $0.sceneID == session.sceneID }
            guard windows.count == 1, let target = windows.first else { throw SpotlightNavigationError.windowChanged }
            try requireSource(); try scope.validate()
            let result = try await service.apply(query: "", categoryScopeIdentifier: scope.record.id,
                                                 windowIdentifier: target.id)
            // The original service validates this SAME completed category,
            // source and visible original list. Its request ID and completion
            // proof belong to that service; do not re-run a retired publication.
            try requireWindow()
            try NativeIntentOutcome.requireVisibleAcknowledgement(result)
            guard case .acknowledged(let receipt) = result, receipt.sceneID == session.sceneID,
                  receipt.backendSnapshot == snapshot,
                  receipt.route.destination == NativeLibraryQueryIntentService.destination else {
                throw SpotlightNavigationError.windowChanged
            }
        }
    }

    private func report(_ error: any Error, manager: iOSNavigationManager) {
        guard manager.alertMessage == nil else { return }
        let message: String
        if let library = error as? SpotlightLibraryError { message = library.localizedDescription }
        else { message = String(localized: "This library item could not be opened in this window. Try again.", table: "SystemIntegration") }
        manager.alertMessage = .init(title: String(localized: "Unable to Open Library Item", table: "SystemIntegration"),
                                    message: message)
    }
}

private enum SpotlightNavigationError: Error { case unavailable, windowChanged, sourceChanged }
#endif
