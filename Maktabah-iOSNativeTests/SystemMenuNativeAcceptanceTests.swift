import XCTest
import UIKit
@testable import Maktabah

/// Executes in the original application host with its mounted SwiftUI scenes,
/// coordinator, reader and routing session. No replacement engine, scene,
/// provider or catalog is admitted. Model traversal and actual scene routing are
/// recorded separately from the visible menu-bar XCUITest acceptance.
@MainActor
final class SystemMenuNativeAcceptanceTests: XCTestCase {
    private enum Failure: Error { case precondition(String), timeout(String) }

    @MainActor
    private final class Expansions {
        var values: [ObjectIdentifier: MaktabahSystemMenuContent.NativeDeferredExpansion] = [:]
        var count = 0

        func attach() {
            MaktabahSystemMenuContent.nativeAcceptanceDeferredObserver = { [weak self] element, expansion in
                self?.values[ObjectIdentifier(element)] = expansion
            }
        }

        func drain(_ elements: [UIMenuElement]) throws -> [UIMenuElement] {
            var result: [UIMenuElement] = []
            for element in elements {
                if let deferred = element as? UIDeferredMenuElement {
                    guard let expansion = values.removeValue(forKey: ObjectIdentifier(deferred)) else {
                        throw Failure.precondition("Missing the actual production deferred closure")
                    }
                    count += 1
                    result += try drain(expansion.resolve())
                } else if let menu = element as? UIMenu {
                    result.append(menu)
                    result += try drain(menu.children)
                } else {
                    result.append(element)
                }
            }
            return result
        }
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    private func requireOwnedSimulator() throws {
        try require(UIDevice.current.userInterfaceIdiom == .pad,
                    "This acceptance requires the original iPad application host")
        try require(ProcessInfo.processInfo.environment["OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE"] == "1",
                    "Run only on the owned isolated native acceptance simulator")
        let namespace = UserDefaults.standard.string(forKey: "studyWorkspaceTestingNamespace") ?? ""
        try require(UUID(uuidString: namespace) != nil,
                    "The actual app must receive an isolated workspace namespace before bootstrap")
        try require(!ProcessInfo.processInfo.arguments.contains("-smokeBypassBootstrap"),
                    "Original normal bootstrap is mandatory")
    }

    private func require(_ value: Bool, _ message: String) throws {
        guard value else { XCTFail(message); throw Failure.precondition(message) }
    }

    private func wait(_ message: String, seconds: Double = 60,
                      until condition: () -> Bool) async throws {
        let end = ContinuousClock.now.advanced(by: .milliseconds(Int64(seconds * 1_000)))
        while ContinuousClock.now < end {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail(message)
        throw Failure.timeout(message)
    }

    private func contexts() -> [MaktabahSystemMenuContext] {
        // Test discovery enumerates observed windows. Production menu routing
        // uses its exact UIKit responder and never this enumeration.
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).compactMap { MaktabahSystemMenuRegistry.context(in: $0) }
            .filter { $0.source() != nil }
    }

    private func readyContext() async throws -> MaktabahSystemMenuContext {
        try requireOwnedSimulator()
        try await wait("The original normal bootstrap must mount exactly one acceptance scene", seconds: 120) {
            contexts().count == 1 && BackendCoordinator.shared.activeBackendID == .otzaria
                && !BackendCoordinator.shared.isTransitioning
        }
        return try XCTUnwrap(contexts().only)
    }

    private func focus(_ context: MaktabahSystemMenuContext) async throws {
        let window = try XCTUnwrap(context.window)
        let scene = try XCTUnwrap(window.windowScene)
        if #available(iOS 17.0, *) {
            // Reactivating the focused scene can retire an in-flight menu action.
            // Require the same UIKit responder and original owner before returning.
            if window.isKeyWindow, scene.activationState == .foregroundActive,
               context.session?.foreground == true,
               MaktabahSystemMenuRegistry.focused() === context,
               context.source()?.owner(requireFocus: true) != nil {
                return
            }
            UIApplication.shared.activateSceneSession(for: UISceneSessionActivationRequest(session: scene.session),
                                                       errorHandler: nil)
        } else {
            throw Failure.precondition("Public scene activation requires iOS17 or newer")
        }
        try await wait("The OS must activate the requested actual app scene") {
            scene.activationState == .foregroundActive && context.session?.foreground == true
        }
        window.makeKey()
        try await wait("UIKit target/action must resolve the exact requested native window", seconds: 15) {
            MaktabahSystemMenuRegistry.focused() === context && context.source()?.owner(requireFocus: true) != nil
        }
    }

    private func source(_ context: MaktabahSystemMenuContext) throws -> MaktabahSystemMenuSource {
        try XCTUnwrap(context.source(), "The original scene/window lease is mandatory")
    }

    private func works(_ roots: [LibraryCatalogNode]) -> [LibraryWork] {
        var seen: Set<String> = []
        func visit(_ nodes: [LibraryCatalogNode]) -> [LibraryWork] {
            nodes.flatMap { node -> [LibraryWork] in
                let current: [LibraryWork]
                if let work = node.work, work.locator.backend == .otzaria,
                   seen.insert(work.locator.persistenceKey).inserted { current = [work] }
                else { current = [] }
                return current + visit(node.children)
            }
        }
        return visit(roots)
    }

    private func open(_ work: LibraryWork, in context: MaktabahSystemMenuContext) async throws {
        try await focus(context)
        let owner = try XCTUnwrap(context.manager)
        let before = Set(owner.openTabs.map(\.id))
        MaktabahSystemMenuActions.open(work, source: try source(context))
        try await wait("The original menu action must open the exact real catalog work in a new reader tab") {
            guard let current = context.source(),
                  let reader = MaktabahSystemMenuReader(source: current)?.reader(),
                  let active = owner.activeTabId else { return false }
            return !before.contains(active) && reader.currentLocator?.backend == work.locator.backend
                && reader.currentLocator?.workKey == work.locator.workKey
        }
    }

    private func receipt(_ name: String, _ values: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func assertCompleteOriginalTOC(_ elements: [UIMenuElement],
                                          lease: MaktabahSystemMenuReader) throws -> Int {
        let reader = try XCTUnwrap(lease.reader(), "Compare the exact current original reader owner")
        let model = reader.tocViewModel
        try require(!model.isLoading && model.loadFailure == nil && !model.tocNodes.isEmpty,
                    "The original reader's complete TOC must really load")
        var expected: [String: String] = [:]
        var nodeCount = 0
        func visit(_ nodes: [TOCNode], _ path: [Int]) {
            for (index, node) in nodes.enumerated() {
                let location = path + [index], suffix = location.map(String.init).joined(separator: ".")
                let label = node.bab.isEmpty ? MaktabahSystemMenuText.string("Untitled") : node.bab
                nodeCount += 1
                if !node.children.isEmpty { expected["org.otzaria.system.toc.node." + suffix] = label }
                expected["org.otzaria.system.toc.open." + suffix] = node.children.isEmpty
                    ? label : MaktabahSystemMenuText.string("Open section")
                visit(node.children, location)
            }
        }
        visit(model.tocNodes, [])
        var observed: [String: String] = [:]
        for element in elements {
            let identifier: String?
            if let menu = element as? UIMenu,
               menu.identifier.rawValue.hasPrefix("org.otzaria.system.toc.node.") {
                identifier = menu.identifier.rawValue
            } else if let action = element as? UIAction,
                      action.identifier.rawValue.hasPrefix("org.otzaria.system.toc.open.") {
                identifier = action.identifier.rawValue
            } else { identifier = nil }
            if let identifier {
                try require(observed[identifier] == nil, "An original TOC node/action was duplicated")
                observed[identifier] = element.title
            }
        }
        XCTAssertEqual(observed, expected,
                       "Every original heading and action must match this reader, including all lazy pages")
        try require(lease.reader() === reader, "Full TOC comparison must retain the exact original reader owner")
        return nodeCount
    }

    func testEveryOriginalCatalogNodeSurvivesProductionLazyExpansion() async throws {
        let context = try await readyContext()
        let source = try source(context)
        let roots = try await BackendCoordinator.shared.catalog()
        try require(!roots.isEmpty, "The actual installed original catalog must be nonempty")
        let observer = Expansions(); observer.attach()
        defer { MaktabahSystemMenuContent.nativeAcceptanceDeferredObserver = nil }
        let rendered = try observer.drain(await MaktabahSystemMenuContent.library(source: source))
        var expected: [String: String] = [:]
        var originalWorks = 0
        func visit(_ nodes: [LibraryCatalogNode], _ path: [Int]) throws {
            for (index, node) in nodes.enumerated() {
                let location = path + [index], suffix = location.map(String.init).joined(separator: ".")
                let title = LibraryPresentationPolicy.categoryTitle(title: node.title, heTitle: node.heTitle)
                let label = title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : title
                if !node.children.isEmpty { expected["org.otzaria.system.catalog.node." + suffix] = label }
                if let work = node.work, work.locator.backend == source.backend {
                    originalWorks += 1
                    expected["org.otzaria.system.catalog.open." + suffix] = node.children.isEmpty
                        ? label : MaktabahSystemMenuText.string("Open book in new tab")
                } else if node.children.isEmpty {
                    expected["org.otzaria.system.catalog.empty." + suffix] = label
                }
                try visit(node.children, location)
            }
        }
        try visit(roots, [])
        var observed: [String: String] = [:]
        for element in rendered {
            let identifier: String?
            if let menu = element as? UIMenu,
               menu.identifier.rawValue.hasPrefix("org.otzaria.system.catalog.node.") {
                identifier = menu.identifier.rawValue
            } else if let action = element as? UIAction {
                identifier = action.identifier.rawValue
            } else { identifier = nil }
            if let identifier {
                try require(observed[identifier] == nil, "A catalog item was duplicated during lazy expansion")
                observed[identifier] = element.title
            }
        }
        XCTAssertEqual(observed, expected,
                       "Every real source node/work must occur exactly once; pagination must not truncate siblings")
        try require(source.owner() != nil, "Catalog comparison must stay in the original backend generation")
        XCTAssertGreaterThan(originalWorks, 0)
        try receipt("system-menu-full-original-catalog", [
            "backend": source.backend.rawValue, "generation": source.generation,
            "originalCatalogRoots": roots.count, "originalWorkOccurrences": originalWorks,
            "expectedElements": expected.count, "actualElements": observed.count,
            "actualDeferredClosuresExpanded": observer.count,
            "source": "BackendCoordinator.shared.catalog",
            "rendering": "actual production UIKit menu elements and deferred closures",
            "providerDoubles": false, "visibleSystemMenuAcceptance": false
        ])
    }

    func testOriginalReaderTOCRebuildsAndRejectsRetiredTabLease() async throws {
        let context = try await readyContext()
        let catalog = try await BackendCoordinator.shared.catalog()
        let candidates = works(catalog)
        try require(candidates.count > 1, "The real fixture must contain two distinct works")
        try await open(candidates[0], in: context)
        let source = try source(context)
        let lease = try XCTUnwrap(MaktabahSystemMenuReader(source: source))
        let reader = try XCTUnwrap(lease.reader())
        let observer = Expansions(); observer.attach()
        defer { MaktabahSystemMenuContent.nativeAcceptanceDeferredObserver = nil }
        let first = await MaktabahSystemMenuContent.tableOfContents(source: source)
        try require(!reader.tocViewModel.isLoading && reader.tocViewModel.loadFailure == nil
                    && !reader.tocViewModel.tocNodes.isEmpty, "Original reader TOC must really load")
        let oldDeferred = observer.values.values.first
        let rendered = try observer.drain(first)
        let firstNodeCount = try assertCompleteOriginalTOC(rendered, lease: lease)
        let originalTab = lease.tabID
        try await open(candidates[1], in: context)
        XCTAssertNil(lease.reader(), "An old menu may not act on the replacement active reader")
        if let oldDeferred {
            let retired = oldDeferred.resolve()
            XCTAssertEqual(retired.count, 1)
            XCTAssertTrue((retired.first as? UIAction)?.attributes.contains(.disabled) == true,
                          "An already opened submenu must refuse its retired reader")
        }
        let currentSource = try self.source(context)
        let current = try XCTUnwrap(MaktabahSystemMenuReader(source: currentSource))
        XCTAssertNotEqual(current.tabID, originalTab)
        let next = await MaktabahSystemMenuContent.tableOfContents(source: currentSource)
        let nextElements = try observer.drain(next)
        let secondNodeCount = try assertCompleteOriginalTOC(nextElements, lease: current)
        try receipt("system-menu-original-reader-toc", [
            "firstTab": originalTab.uuidString, "secondTab": current.tabID.uuidString,
            "firstWork": candidates[0].locator.persistenceKey, "secondWork": candidates[1].locator.persistenceKey,
            "firstTOCNodes": firstNodeCount, "secondTOCNodes": secondNodeCount,
            "bothCompleteTOCsCompared": true, "actualDeferredClosuresExpanded": observer.count,
            "oldLeaseRejected": lease.reader() == nil,
            "source": "original ReaderViewModel.tocViewModel",
            "visibleSystemMenuAcceptance": false
        ])
    }

    func testTwoRealScenesRouteNativeCommandsOnlyToFocusedReader() async throws {
        let first = try await readyContext()
        try require(UIApplication.shared.supportsMultipleScenes,
                    "Actual application scene manifest must support multiple scenes")
        let catalog = try await BackendCoordinator.shared.catalog()
        let candidates = works(catalog)
        try require(candidates.count > 1, "Require two genuine original catalog works")
        try await open(candidates[0], in: first)
        try await open(candidates[1], in: first)
        let firstManager = try XCTUnwrap(first.manager)
        let firstScene = try XCTUnwrap(first.window?.windowScene)
        let firstSource = try source(first)
        let existing = Set(UIApplication.shared.openSessions.map(\.persistentIdentifier))
        if #available(iOS 17.0, *) {
            UIApplication.shared.activateSceneSession(for: UISceneSessionActivationRequest(role: .windowApplication),
                                                       errorHandler: nil)
        } else { throw Failure.precondition("Native scene activation is unavailable") }
        try await wait("The OS must create and mount a distinct original SwiftUI scene") {
            contexts().filter { context in
                context.window?.windowScene.map { !existing.contains($0.session.persistentIdentifier) } ?? false
            }.count == 1
        }
        let second = try XCTUnwrap(contexts().filter {
            $0.window?.windowScene.map { !existing.contains($0.session.persistentIdentifier) } ?? false
        }.only)
        let secondScene = try XCTUnwrap(second.window?.windowScene)
        let secondManager = try XCTUnwrap(second.manager)
        try require(firstScene !== secondScene && firstManager !== secondManager,
                    "Different OS scenes must retain distinct original navigation managers")
        addTeardownBlock {
            await MainActor.run {
                UIApplication.shared.requestSceneSessionDestruction(secondScene.session, options: nil, errorHandler: nil)
            }
        }
        try await open(candidates[0], in: second)
        let secondTabs = secondManager.openTabs.map(\.id)
        let secondActive = secondManager.activeTabId
        let firstTabs = firstManager.openTabs.map(\.id)
        let firstActive = firstManager.activeTabId
        XCTAssertNil(firstSource.owner(requireFocus: true))
        MaktabahSystemMenuActions.perform(.closeTab, source: firstSource)
        XCTAssertEqual(firstManager.openTabs.map(\.id), firstTabs,
                       "A source from another window cannot execute while the second window has focus")
        XCTAssertEqual(firstManager.activeTabId, firstActive)
        try await focus(first)
        let command = MaktabahSystemMenus.keyCommand(.closeTab)
        MaktabahSystemMenus.validate(command)
        XCTAssertFalse(command.attributes.contains(.disabled))
        XCTAssertTrue(UIApplication.shared.sendAction(try XCTUnwrap(command.action), to: nil, from: command, for: nil),
                      "The real application responder chain must receive the original menu selector")
        try await wait("The focused original reader tab must actually close") {
            firstManager.openTabs.count == firstTabs.count - 1
        }
        XCTAssertEqual(secondManager.openTabs.map(\.id), secondTabs)
        XCTAssertEqual(secondManager.activeTabId, secondActive,
                       "A command focused in the first scene must leave the second reader intact")
        try await focus(second)
        XCTAssertTrue(MaktabahSystemMenuRegistry.focused() === second)
        try receipt("system-menu-two-actual-scenes", [
            "firstScene": firstScene.session.persistentIdentifier,
            "secondScene": secondScene.session.persistentIdentifier,
            "separateOriginalManagers": true,
            "firstBeforeTabs": firstTabs.count, "firstAfterTabs": firstManager.openTabs.count,
            "secondBeforeTabs": secondTabs.count, "secondAfterTabs": secondManager.openTabs.count,
            "staleUnfocusedActionRejected": true,
            "activation": "UIApplication.activateSceneSession",
            "commandDelivery": "UIApplication.sendAction to original AppDelegate selector",
            "visibleSystemMenuFocusAcceptance": false
        ])
    }


    func testOriginalSavedPositionsRemainDistinctAndDeletedBookmarkCannotNavigate() async throws {
        let context = try await readyContext()
        let candidates = works(try await BackendCoordinator.shared.catalog())
        try require(candidates.count > 1, "The original fixture must contain two real works")
        let work = candidates.first {
            $0.locator.workKey == ProcessInfo.processInfo.environment["HQ_SIDEBAR_MATCH_BOOK_KEY"]
        } ?? candidates[0]
        try await open(work, in: context)
        let manager = try XCTUnwrap(context.manager)
        let reader = try XCTUnwrap(MaktabahSystemMenuReader(source: try source(context))?.reader())
        try await wait("The original reader must finish its real content request") {
            if case .loading = reader.state { return false }
            return reader.currentLocator != nil
        }
        let units = try await BackendCoordinator.shared.navigationItems(for: work)
        let locators = Array(units.map(\.locator).filter {
            $0.backend == work.locator.backend && $0.workKey == work.locator.workKey
                && !LibraryReadingUnitPolicy.isWorkRoot($0)
        }.prefix(2))
        try require(locators.count == 2 && Set(locators).count == 2,
                    "The original fixture must supply two distinct bounded positions in one book")
        let previous = await QualifiedLocatorStore.shared.entries()
        addTeardownBlock {
            for locator in locators {
                let original = previous.first { $0.locator == locator }
                try await QualifiedLocatorStore.shared.setFavorite(original?.isFavorite ?? false,
                    locator: locator, title: original?.title ?? work.title)
                if original == nil { try await QualifiedLocatorStore.shared.removeHistory(locator) }
            }
        }
        for locator in locators {
            try await QualifiedLocatorStore.shared.setFavorite(true, locator: locator, title: work.title)
        }
        let source = try source(context)
        let snapshotPublication = await MaktabahSystemMenuSavedLocations.capture(.bookmarks, source: source)
        let snapshot = try XCTUnwrap(snapshotPublication)
        XCTAssertEqual(Set(snapshot.items.map(\.locator)).intersection(locators), Set(locators),
                       "Two original bookmarks in the same work must retain both exact positions")
        let observer = Expansions(); observer.attach()
        defer { MaktabahSystemMenuContent.nativeAcceptanceDeferredObserver = nil }
        let elements = try observer.drain(await MaktabahSystemMenuContent.savedLocations(.bookmarks, source: source))
        let actions = elements.compactMap { $0 as? UIAction }.filter {
            $0.identifier.rawValue.hasPrefix("org.otzaria.system.bookmarks.open.")
        }
        XCTAssertEqual(actions.count, snapshot.items.count,
                       "The actual deferred UIKit menu must preserve every original saved position")
        try await open(try XCTUnwrap(candidates.first { $0.locator.workKey != work.locator.workKey }), in: context)
        let exactSource = try self.source(context)
        _ = await QualifiedLocatorStore.shared.entries()
        let exactPublication = await MaktabahSystemMenuSavedLocations.capture(.bookmarks, source: exactSource)
        let exact = try XCTUnwrap(exactPublication)
        let before = Set(manager.openTabs.map(\.id))
        MaktabahSystemMenuActions.open(locators[0], title: work.title, source: exactSource) { exact.isCurrent() }
        try await wait("The original router must open the bookmark's exact passage in the focused window") {
            guard let currentSource = context.source(),
                  let lease = MaktabahSystemMenuReader(source: currentSource),
                  let current = lease.reader(), !before.contains(lease.tabID) else { return false }
            return current.currentDestination?.focusLocator == locators[0]
                && current.selectedSegmentLocator == locators[0]
        }
        _ = await QualifiedLocatorStore.shared.entries()
        let deletionSource = try self.source(context)
        let stalePublication = await MaktabahSystemMenuSavedLocations.capture(.bookmarks, source: deletionSource)
        let stale = try XCTUnwrap(stalePublication)
        let tabs = manager.openTabs.map(\.id)
        let active = manager.activeTabId
        try await QualifiedLocatorStore.shared.setFavorite(false, locator: locators[1], title: work.title)
        XCTAssertFalse(stale.isCurrent(), "The original store's publication must retire immediately after deletion")
        MaktabahSystemMenuActions.open(locators[1], title: work.title, source: deletionSource) { stale.isCurrent() }
        await Task.yield()
        XCTAssertEqual(manager.openTabs.map(\.id), tabs)
        XCTAssertEqual(manager.activeTabId, active, "A deleted cached bookmark cannot navigate another tab")
        let refreshedPublication = await MaktabahSystemMenuSavedLocations.capture(.bookmarks, source: deletionSource)
        let refreshed = try XCTUnwrap(refreshedPublication)
        XCTAssertFalse(refreshed.items.contains { $0.locator == locators[1] })
        let historyPublication = await MaktabahSystemMenuSavedLocations.capture(.history, source: deletionSource)
        let history = try XCTUnwrap(historyPublication)
        XCTAssertTrue(history.items.contains { $0.locator == locators[0] },
                      "History must retain the exact original qualified saved position")
        try receipt("system-menu-original-saved-positions", [
            "originalStore": "QualifiedLocatorStore.shared",
            "sameWorkExactPositions": locators.map(\.persistenceKey),
            "actualBookmarkActions": actions.count,
            "exactOriginalReaderFocus": locators[0].persistenceKey,
            "deletedCachedActionRejected": true, "visibleSystemMenuAcceptance": false
        ])
    }

    func testOriginalCommentaryMenuRetiresAfterSameTabPassageABA() async throws {
        let context = try await readyContext()
        try await focus(context)
        let raw = try XCTUnwrap(ProcessInfo.processInfo.environment["OTZARIA_MENU_COMMENTARY_LOCATOR_JSON"],
                               "Supply an independently selected real database passage with relationships and a next reading unit")
        let target = try JSONDecoder().decode(TextLocator.self, from: Data(raw.utf8))
        try require(target.backend == .otzaria && !LibraryReadingUnitPolicy.isWorkRoot(target),
                    "The original fixture must supply an exact bounded Otzaria passage")
        let openingSource = try source(context)
        MaktabahSystemMenuActions.open(target, title: target.workKey, source: openingSource) {
            openingSource.owner() != nil
        }
        try await wait("The exact original fixture passage must be visible") {
            guard let source = context.source(),
                  let reader = MaktabahSystemMenuReader(source: source)?.reader() else { return false }
            if case .loading = reader.state { return false }
            return reader.selectedSegmentLocator == target
        }
        let source = try self.source(context)
        let passage = try XCTUnwrap(MaktabahSystemMenuPassage(source: source))
        XCTAssertEqual(passage.locator, target)
        let original = try await BackendCoordinator.shared.links(for: target)
        try require(!original.isEmpty && Set(original.map(\.id)).count == original.count && original.allSatisfy { $0.locator.backend == target.backend },
                    "The real installed database must contain genuine relationships for this passage")
        let observer = Expansions(); observer.attach()
        defer { MaktabahSystemMenuContent.nativeAcceptanceDeferredObserver = nil }
        let menu = await MaktabahSystemMenuContent.commentaries(source: source)
        let oldExpansion = try XCTUnwrap(observer.values.values.first)
        let elements = try observer.drain(menu)
        let actions = elements.compactMap { $0 as? UIAction }.filter {
            $0.identifier.rawValue.hasPrefix("org.otzaria.system.commentary.open.")
        }
        XCTAssertEqual(actions.count, Set(original.map(\.id)).count,
                       "Actual deferred groups must retain every original provider relationship")
        XCTAssertEqual(actions.map(\.title).sorted(), original.map {
            let title = LibraryPresentationPolicy.workTitle(title: $0.displayRef, heTitle: $0.heRef)
            return title.isEmpty ? MaktabahSystemMenuText.string("Untitled") : title
        }.sorted())
        let reader = try XCTUnwrap(passage.reader.reader())
        let originalPage = try XCTUnwrap(reader.currentLocator)
        let originalTab = passage.reader.tabID
        reader.goToNextPage()
        try await wait("The original next-page action must change this same reader's passage") {
            if case .loading = reader.state { return false }
            return reader.currentLocator != originalPage
        }
        XCTAssertFalse(passage.isCurrent())
        reader.goToPrevPage()
        try await wait("The original previous-page action must return to the same locator") {
            if case .loading = reader.state { return false }
            return reader.currentLocator == originalPage
        }
        XCTAssertEqual(context.manager?.activeTabId, originalTab)
        XCTAssertFalse(passage.isCurrent(), "Returning to the same page cannot revive a retired commentary menu")
        let retired = oldExpansion.resolve()
        XCTAssertEqual(retired.count, 1)
        XCTAssertTrue((retired.first as? UIAction)?.attributes.contains(.disabled) == true)
        let manager = try XCTUnwrap(context.manager), tabs = manager.openTabs.map(\.id)
        let link = try XCTUnwrap(original.first)
        MaktabahSystemMenuActions.open(link.locator, title: link.displayRef, source: source) { passage.isCurrent() }
        await Task.yield()
        XCTAssertEqual(manager.openTabs.map(\.id), tabs)
        XCTAssertEqual(manager.activeTabId, originalTab)
        try receipt("system-menu-original-commentary-passage", [
            "source": target.persistenceKey, "provider": "BackendCoordinator.shared.links",
            "originalRelationships": original.count, "actualMenuActions": actions.count,
            "sameTabPageABARetired": true, "staleCommentaryActionRejected": true,
            "visibleSystemMenuAcceptance": false
        ])
    }

    func testActualReaderAbsenceDisablesReaderAndTabCommands() async throws {
        let context = try await readyContext()
        try await focus(context)
        let manager = try XCTUnwrap(context.manager)
        for id in manager.openTabs.map(\.id) { manager.closeTab(id: id) }
        try await wait("The original manager must publish no active reader") {
            manager.openTabs.isEmpty && manager.activeTabId == nil
        }
        for action in [MaktabahSystemMenuCommand.closeTab, .previousTab, .nextTab, .previousSection, .nextSection] {
            let command = MaktabahSystemMenus.keyCommand(action)
            MaktabahSystemMenus.validate(command)
            XCTAssertTrue(command.attributes.contains(.disabled), action.rawValue)
        }
        let source = try source(context)
        let toc = await MaktabahSystemMenuContent.tableOfContents(source: source)
        XCTAssertEqual(toc.count, 1)
        XCTAssertTrue((toc.first as? UIAction)?.attributes.contains(.disabled) == true)
        let catalog = try await BackendCoordinator.shared.catalog()
        let candidate = try XCTUnwrap(works(catalog).first)
        try await open(candidate, in: context)
        let close = MaktabahSystemMenus.keyCommand(.closeTab)
        MaktabahSystemMenus.validate(close)
        XCTAssertFalse(close.attributes.contains(.disabled),
                       "Validation must re-enable the original close action after a real reader appears")
        try receipt("system-menu-original-disabled-state", [
            "emptyReaderCommandsDisabled": 5, "actualTOCEmptyStateDisabled": true,
            "realReaderReenabledClose": true, "visibleSystemMenuAcceptance": false
        ])
    }
}

private extension Array {
    var only: Element? { count == 1 ? self[0] : nil }
}
