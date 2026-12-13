#if os(iOS)
import Foundation
import UIKit
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

@MainActor
enum MaktabahSystemMenuActions {
    static func open(_ work: LibraryWork, source: MaktabahSystemMenuSource) {
        guard work.locator.backend == source.backend else { return }
        source.perform(readerOpen: true) { source in
            do {
                let request = try ReaderRequest(source: source, openingReader: true)
                try await ActionLiveBackendBridge.shared.withMenuReaderCatalog(request.invocation) {
                    let locator = try await initialLocator(for: work, request: request)
                    let content = try await request.content(for: ReaderDestinationResolver.resolve(locator: locator))
                    let intent = PublicNavigationSpecV2(
                        destination: UIDestinationID(rawValue: "native.reader")!,
                        backend: ActionAppIdentityBridge.actionBackend(source.backend),
                        content: content, presentation: .newTab)
                    try await request.navigate(intent)
                }
            } catch { report(error, source: source) }
        }
    }


    /// Saved locations and provider relationships carry their own exact source
    /// identity. Keep that publication through preparation and the original
    /// receiver's pre-mutation boundary; successful navigation can retire it.
    /// A menu selection must never substitute another book's recent location.
    static func open(_ locator: TextLocator, title: String, source: MaktabahSystemMenuSource, hasExplicitLocator: Bool = true,
                     isCurrent: @escaping @MainActor () -> Bool) {
        guard locator.backend == source.backend, isCurrent() else { return }
        source.perform(readerOpen: true) { source in
            do {
                let request = try ReaderRequest(source: source, openingReader: true, isCurrent: isCurrent)
                try await ActionLiveBackendBridge.shared.withMenuReaderCatalog(request.invocation) {
                    var target = locator
                    if LibraryReadingUnitPolicy.requiresBoundedResolution(target, hasExplicitLocator: hasExplicitLocator) {
                        let work = LibraryWork(locator: target, title: title, heTitle: nil, categories: [], description: nil)
                        target = try await firstLocator(for: work, request: request)
                    }
                    let content = try await request.content(for: ReaderDestinationResolver.resolve(locator: target))
                    let intent = PublicNavigationSpecV2(
                        destination: UIDestinationID(rawValue: "native.reader")!,
                        backend: ActionAppIdentityBridge.actionBackend(source.backend),
                        content: content, presentation: .newTab)
                    try await request.navigate(intent)
                }
            } catch {
                // A later selection may have retired this menu publication
                // while its original route was waiting for the renderer.
                guard isCurrent() else { return }
                report(error, source: source)
            }
        }
    }

    static func openRoot(_ destination: String, source: MaktabahSystemMenuSource) {
        guard source.isAvailable(destination: destination) else { return }
        source.perform { source in
            do { try await navigate(root(destination, source: source), source: source) }
            catch { report(error, source: source) }
        }
    }

    static func selectTab(_ tab: iOSNavigationManager.ReaderTab, source: MaktabahSystemMenuSource) {
        source.perform { source in
            do {
                guard let manager = source.owner(requireFocus: true), contains(tab, in: manager) else { return }
                if manager.currentMode != .viewer {
                    try await navigate(root("native.library", source: source), source: source)
                }
                guard source.owner(requireFocus: true) === manager,
                      manager.currentMode == .viewer, contains(tab, in: manager),
                      source.isAvailable(destination: "native.library") else { return }
                manager.selectTab(id: tab.id)
                UIMenuSystem.main.setNeedsRevalidate()
            } catch { report(error, source: source) }
        }
    }

    static func selectTOC(_ node: TOCNode, path: [Int], structure: String,
                          reader lease: MaktabahSystemMenuReader) {
        guard let reader = lease.reader(requireFocus: true),
              lease.node(at: path, expected: node, structure: structure) != nil else { return }
        reader.didSelectTOCNode(node)
        UIMenuSystem.main.setNeedsRevalidate()
    }

    static func changeStructure(_ id: String, reader lease: MaktabahSystemMenuReader) {
        guard let reader = lease.reader(requireFocus: true),
              reader.tocViewModel.navigationStructures.filter({ $0.id == id }).count == 1 else { return }
        reader.tocViewModel.selectStructure(id: id)
        UIMenuSystem.main.setNeedsRevalidate()
    }

    static func perform(_ command: MaktabahSystemMenuCommand, source: MaktabahSystemMenuSource) {
        guard let manager = source.owner(requireFocus: true) else { return }
        if let destination = command.destination { openRoot(destination, source: source); return }
        switch command {
        case .newWindow:
            guard UIApplication.shared.supportsMultipleScenes else { return }
            if #available(iOS 17.0, *) {
                UIApplication.shared.activateSceneSession(
                    for: UISceneSessionActivationRequest(role: .windowApplication)) { error in
                    Task { @MainActor in report(error, source: source) }
                }
            }
        case .previousSection:
            MaktabahSystemMenuReader(source: source)?.reader(requireFocus: true)?.goToPrevPage()
        case .nextSection:
            MaktabahSystemMenuReader(source: source)?.reader(requireFocus: true)?.goToNextPage()
        case .closeTab:
            guard let reader = MaktabahSystemMenuReader(source: source), reader.reader(requireFocus: true) != nil else { return }
            manager.closeTab(id: reader.tabID)
        case .previousTab, .nextTab:
            guard let id = manager.activeTabId,
                  manager.openTabs.filter({ $0.id == id }).count == 1,
                  let index = manager.openTabs.firstIndex(where: { $0.id == id }),
                  manager.openTabs.count > 1 else { return }
            let next = command == .nextTab
                ? (index + 1) % manager.openTabs.count
                : (index + manager.openTabs.count - 1) % manager.openTabs.count
            selectTab(manager.openTabs[next], source: source)
        default: break
        }
        UIMenuSystem.main.setNeedsRevalidate()
    }

    private static func contains(_ tab: iOSNavigationManager.ReaderTab, in manager: iOSNavigationManager) -> Bool {
        let matches = manager.openTabs.filter { $0.id == tab.id }
        return matches.count == 1 && matches[0].viewModel === tab.viewModel && matches[0].book === tab.book
    }

    /// Catalog entries may be work roots. Reuse the reader's original saved
    /// position and bounded-reading-unit policies before entering Core's exact
    /// destination route; never invent a chapter or send a whole-work root as
    /// though it were a bounded section.
    private static func initialLocator(for work: LibraryWork, request: ReaderRequest) async throws -> TextLocator {
        try request.validate()
        var locator = work.locator
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let entries = await QualifiedLocatorStore.shared.entries()
            try request.validate()
            let recent = entries.first { $0.locator.backend == locator.backend && $0.locator.workKey == locator.workKey }
            locator = LibraryReadingUnitPolicy.preferringRecent(locator, recentLocator: recent?.locator)
        }
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            locator = try await firstLocator(for: work, request: request)
        }
        try request.validate()
        return locator
    }

    /// Every identity conversion and the final route retain the original menu
    /// publication, focused manager, backend snapshot and one bounded deadline.
    @MainActor private struct ReaderRequest {
        let source: MaktabahSystemMenuSource
        let manager: iOSNavigationManager
        let invocation: ActionPortInvocation
        let isCurrent: @MainActor () -> Bool

        init(source: MaktabahSystemMenuSource, openingReader: Bool = false,
             isCurrent: @escaping @MainActor () -> Bool = { true }) throws {
            guard let manager = source.owner(requireFocus: true), isCurrent() else { throw CancellationError() }
            let snapshot = try MaktabahNativeRoutingComposition.shared.systemNavigationSnapshot()
            // Opening an Otzaria reader validates the live catalog before routing.
            let budget: UInt64 = openingReader && source.backend == .otzaria ? 15_000_000_000 : 5_000_000_000
            let (end, overflow) = SystemActionClock().now().addingReportingOverflow(budget)
            self.source = source; self.manager = manager; self.isCurrent = isCurrent
            invocation = .init(requestId: UUID(), snapshot: snapshot,
                               deadlineUptimeNanoseconds: overflow ? UInt64.max : end)
            try validate()
        }

        /// Pure original ownership/publication check for the retained receiver.
        /// Snapshot refresh stays outside its synchronous mutation callback.
        func validatePublication() throws {
            try Task.checkCancellation()
            guard source.owner(requireFocus: true) === manager, isCurrent() else { throw CancellationError() }
        }

        func validate() throws {
            try validatePublication()
            try ActionBackendInvocationGuard.check(invocation,
                current: MaktabahNativeRoutingComposition.shared.systemNavigationSnapshot(),
                target: ActionAppIdentityBridge.actionBackend(source.backend))
        }

        func content(for resolved: ResolvedReaderDestination) async throws -> ActionReaderDestination {
            try validate()
            let section = try await ActionLiveBackendBridge.publicReference(
                for: resolved.sectionLocator, invocation: invocation)
            try validate()
            let focus: ActionTextRef?
            if let locator = resolved.focusLocator {
                if locator == resolved.sectionLocator {
                    focus = section
                } else {
                    focus = try await ActionLiveBackendBridge.publicReference(for: locator, invocation: invocation)
                }
                try validate()
            } else { focus = nil }
            return ActionReaderDestination(sectionLocator: section, focusLocator: focus, presentationMode: .newTab)
        }

        func navigate(_ intent: PublicNavigationSpecV2) async throws {
            try validate()
            let openingReader = intent.destination.rawValue == "native.reader" && intent.content != nil
            let outcome = try await MaktabahNativeRoutingComposition.shared.open(
                public: intent, manager: manager, invocation: invocation, origin: .inApp,
                forwardReaderRetirement: openingReader, validateSource: { try validatePublication() })
            try Task.checkCancellation()
            if openingReader {
                switch outcome {
                case .staleState, .cancelled: throw CancellationError()
                default: break
                }
            }
            try NativeIntentOutcome.requireVisibleAcknowledgement(outcome)
            // The original receiver validates its retained scene/window and the
            // actual post-commit observation. Correlate that returned result;
            // do not revive a source publication retired by this new tab/history.
            guard case .acknowledged(let receipt) = outcome,
                  receipt.requestId == invocation.requestId,
                  receipt.route.requestId == invocation.requestId,
                  receipt.backendSnapshot == invocation.snapshot,
                  receipt.route.backend == invocation.snapshot.backend,
                  receipt.route.destination == intent.destination,
                  receipt.route.content == intent.content,
                  receipt.route.presentation.kind.rawValue == intent.presentation.rawValue,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision else {
                throw ActionPortError.invalidResponse
            }
            if let content = intent.content {
                guard let core = receipt.coreReceipt, core.requestId == invocation.requestId,
                      core.snapshot == invocation.snapshot, core.sceneID == receipt.sceneID.rawValue,
                      core.destination == content else { throw ActionPortError.invalidResponse }
            } else if receipt.coreReceipt != nil { throw ActionPortError.invalidResponse }
        }
    }

    private static func firstLocator(for work: LibraryWork, request: ReaderRequest) async throws -> TextLocator {
        try request.validate()
        let coordinator = BackendCoordinator.shared
        guard work.locator.backend == request.source.backend else { throw ActionPortError.staleState }
        if work.locator.backend != .otzaria {
            let items = try await coordinator.navigationItems(for: work)
            try request.validate()
            let locator = try LibraryReadingUnitPolicy.resolve(work.locator, navigationItems: items)
            guard locator.backend == work.locator.backend,
                  locator.workKey.utf8.elementsEqual(work.locator.workKey.utf8) else { throw ActionPortError.staleState }
            return locator
        }

        // R1 uses the original provider directly; it does not depend on the later
        // background/Spotlight module. The DB owner witness spans every await.
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let generation = bridge.generationSnapshot()
        guard let path = selection.url?.path, path == bridge.databasePath else { throw ActionPortError.unavailable }
        func validateSource() throws {
            try request.validate()
            guard selection == access.selectionObservation(), profile == OtzariaDataProfileRegistry.activeProfileID,
                  generation == bridge.generationSnapshot(), path == bridge.databasePath else {
                throw ActionPortError.staleState
            }
        }
        do {
            try validateSource()
            let originalWork = try await ActionLiveBackendBridge.publicReference(for: work.locator,
                invocation: request.invocation)
            try validateSource()
            let section = try await coordinator.section(at: work.locator)
            try validateSource()
            guard !section.segments.isEmpty, section.locator.backend == .otzaria,
                  case .legacyLine(let line) = section.locator.position, line >= 0,
                  section.segments.allSatisfy({
                      $0.locator.backend == .otzaria
                          && $0.locator.workKey.utf8.elementsEqual(section.locator.workKey.utf8)
                  }) else { throw ActionPortError.invalidResponse }
            let first = try await ActionLiveBackendBridge.publicReference(for: section.locator,
                invocation: request.invocation)
            try validateSource()
            guard first.backend == originalWork.backend, first.workKey == originalWork.workKey else {
                throw ActionPortError.invalidResponse
            }
            // Only the original returned line supplies the position. A genuine
            // zero remains zero and the original Reader resolver retains focus.
            return TextLocator(backend: work.locator.backend, workKey: work.locator.workKey,
                               position: section.locator.position)
        } catch {
            try validateSource()
            throw error
        }
    }

    private static func root(_ destination: String, source: MaktabahSystemMenuSource) -> PublicNavigationSpecV2 {
        PublicNavigationSpecV2(destination: UIDestinationID(rawValue: destination)!,
            backend: ActionAppIdentityBridge.actionBackend(source.backend),
            presentation: destination == "native.settings" ? .sheet : .currentTab)
    }

    private static func navigate(_ intent: PublicNavigationSpecV2, source: MaktabahSystemMenuSource) async throws {
        let request = try ReaderRequest(source: source)
        try await request.navigate(intent)
    }

    private static func report(_ error: any Error, source: MaktabahSystemMenuSource) {
        guard !(error is CancellationError), !Task.isCancelled,
              let manager = source.owner(requireFocus: true) else { return }
        // Neither a private reference nor arbitrary provider error text enters
        // the system menu or diagnostics. The original router retains evidence.
        manager.alertMessage = .init(
            title: MaktabahSystemMenuText.string("Unable to complete menu action"),
            message: MaktabahSystemMenuText.string("The selected item is no longer available in this window. Open the menu and try again."))
    }
}
#endif
