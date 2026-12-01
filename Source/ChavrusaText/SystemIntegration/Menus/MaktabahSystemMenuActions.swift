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
        source.perform { source in
            do {
                let locator = try await initialLocator(for: work, source: source)
                let resolved = ReaderDestinationResolver.resolve(locator: locator)
                let content = ActionReaderDestination(
                    sectionLocator: try ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
                    focusLocator: try resolved.focusLocator.map(ActionAppIdentityBridge.actionRef),
                    presentationMode: .newTab)
                let intent = PublicNavigationSpecV2(
                    destination: UIDestinationID(rawValue: "native.reader")!,
                    backend: ActionAppIdentityBridge.actionBackend(source.backend),
                    content: content, presentation: .newTab)
                try await navigate(intent, source: source)
            } catch { report(error, source: source) }
        }
    }


    /// Saved locations and provider relationships carry their own exact source
    /// identity. Revalidate that original publication before and after awaits;
    /// a menu selection must never substitute another book's recent location.
    static func open(_ locator: TextLocator, title: String, source: MaktabahSystemMenuSource, hasExplicitLocator: Bool = true,
                     isCurrent: @escaping @MainActor () -> Bool) {
        guard locator.backend == source.backend, isCurrent() else { return }
        source.perform { source in
            do {
                guard isCurrent() else { return }
                var target = locator
                if LibraryReadingUnitPolicy.requiresBoundedResolution(target, hasExplicitLocator: hasExplicitLocator) {
                    let work = LibraryWork(locator: target, title: title, heTitle: nil, categories: [], description: nil)
                    let items = try await BackendCoordinator.shared.navigationItems(for: work)
                    guard source.owner(requireFocus: true) != nil, isCurrent(), !Task.isCancelled else { return }
                    target = try LibraryReadingUnitPolicy.resolve(target, navigationItems: items)
                }
                guard isCurrent() else { return }
                let resolved = ReaderDestinationResolver.resolve(locator: target)
                let content = ActionReaderDestination(
                    sectionLocator: try ActionAppIdentityBridge.actionRef(resolved.sectionLocator),
                    focusLocator: try resolved.focusLocator.map(ActionAppIdentityBridge.actionRef),
                    presentationMode: .newTab)
                let intent = PublicNavigationSpecV2(
                    destination: UIDestinationID(rawValue: "native.reader")!,
                    backend: ActionAppIdentityBridge.actionBackend(source.backend),
                    content: content, presentation: .newTab)
                try await navigate(intent, source: source)
            } catch { report(error, source: source) }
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
    private static func initialLocator(for work: LibraryWork, source: MaktabahSystemMenuSource) async throws -> TextLocator {
        var locator = work.locator
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let entries = await QualifiedLocatorStore.shared.entries()
            guard source.owner(requireFocus: true) != nil, !Task.isCancelled else { throw CancellationError() }
            let recent = entries.first { $0.locator.backend == locator.backend && $0.locator.workKey == locator.workKey }
            locator = LibraryReadingUnitPolicy.preferringRecent(locator, recentLocator: recent?.locator)
        }
        if LibraryReadingUnitPolicy.isWorkRoot(locator) {
            let items = try await BackendCoordinator.shared.navigationItems(for: work)
            guard source.owner(requireFocus: true) != nil, !Task.isCancelled else { throw CancellationError() }
            locator = try LibraryReadingUnitPolicy.resolve(locator, navigationItems: items)
        }
        return locator
    }

    private static func root(_ destination: String, source: MaktabahSystemMenuSource) -> PublicNavigationSpecV2 {
        PublicNavigationSpecV2(destination: UIDestinationID(rawValue: destination)!,
            backend: ActionAppIdentityBridge.actionBackend(source.backend),
            presentation: destination == "native.settings" ? .sheet : .currentTab)
    }

    private static func navigate(_ intent: PublicNavigationSpecV2, source: MaktabahSystemMenuSource) async throws {
        try Task.checkCancellation()
        guard let manager = source.owner(requireFocus: true) else { throw CancellationError() }
        let (end, overflow) = SystemActionClock().now().addingReportingOverflow(5_000_000_000)
        let outcome = try await MaktabahNativeRoutingComposition.shared.open(
            public: intent, manager: manager, origin: .inApp, until: overflow ? UInt64.max : end)
        try NativeIntentOutcome.requireVisibleAcknowledgement(outcome)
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
