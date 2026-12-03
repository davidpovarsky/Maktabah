import XCTest
import UIKit
@testable import DuckDuckGoBookTabs

final class TabsLifecycleTests: XCTestCase {
    @MainActor
    func testContextMenuKeepsItsOriginalBookAfterReorderAndRetiresAfterClose() throws {
        let controller = TabsBarViewController(showsToolbarButtons: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 650, height: 44))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        controller.loadViewIfNeeded()
        controller.view.frame = window.bounds
        let tabs = ["בראשית", "שמות", "ויקרא"].map { ReaderBookTabAdapter(id: UUID(), title: $0) }
        let model = ReaderBookTabsModel(tabs: tabs, currentIndex: 0)
        controller.refresh(tabsModel: model)
        controller.view.layoutIfNeeded()
        let collectionView = controller.collectionView
        let originalBook = tabs[1]
        let configuration = try XCTUnwrap(controller.collectionView(
            collectionView, contextMenuConfigurationForItemAt: IndexPath(item: 1, section: 0), point: .zero))
        XCTAssertEqual(configuration.identifier as? NSUUID, originalBook.id as NSUUID)

        // UIKit retains this configuration while the same scene's live tabs
        // change. Its preview must follow the book, not whoever inherits row 1.
        model.tabs = [tabs[1], tabs[2], tabs[0]]
        controller.refresh(tabsModel: model)
        controller.view.layoutIfNeeded()
        let originalCell = try XCTUnwrap(collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertIdentical(originalCell.window, window)
        let preview = try XCTUnwrap(controller.collectionView(
            collectionView, previewForHighlightingContextMenuWithConfiguration: configuration))
        XCTAssertIdentical(preview.view, originalCell)

        model.tabs = [tabs[2], tabs[0]]
        controller.refresh(tabsModel: model)
        controller.view.layoutIfNeeded()
        XCTAssertNil(controller.collectionView(
            collectionView, previewForHighlightingContextMenuWithConfiguration: configuration),
            "A closed book must not transfer its old menu to another row")
        XCTAssertNil(controller.collectionView(
            collectionView, previewForDismissingContextMenuWithConfiguration: configuration))
    }

    @MainActor
    func testInjectedReaderThemeUpdatesTheLoadedNativeStrip() throws {
        let controller = TabsBarViewController(showsToolbarButtons: false)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 650, height: 40)
        let tab = ReaderBookTabAdapter(id: UUID(), title: "ספר")
        let model = ReaderBookTabsModel(tabs: [tab], currentIndex: 0)
        controller.refresh(tabsModel: model)
        controller.view.layoutIfNeeded()
        let theme = ReaderTabsTheme(tabsBarBackgroundColor: .brown, omniBarBackgroundColor: .brown)
        controller.theme = theme
        controller.view.layoutIfNeeded()
        XCTAssertEqual(controller.view.backgroundColor, .brown)
        XCTAssertEqual(controller.collectionView.numberOfItems(inSection: 0), 1)
        XCTAssertEqual(model.selectedID, tab.id)
        let cell = try XCTUnwrap(controller.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
        controller.theme = theme
        controller.view.layoutIfNeeded()
        XCTAssertTrue(cell === controller.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)),
                      "An unchanged theme must preserve the original cell and active interactions")
    }

    @MainActor
    func testToolbarHostedActionsLeaveTheOriginalStripOnlyBookCells() {
        let controller = TabsBarViewController(showsToolbarButtons: false)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 650, height: 40)
        let model = ReaderBookTabsModel()
        for count in [0, 1, 2, 30, 1, 0] {
            model.tabs = (0..<count).map { ReaderBookTabAdapter(id: UUID(), title: "ספר \($0)") }
            model.selectedID = model.tabs.last?.id
            controller.refresh(tabsModel: model)
            controller.view.layoutIfNeeded()
            XCTAssertTrue(controller.addTabButton.isHidden)
            XCTAssertTrue(controller.buttonsStack.isHidden)
            XCTAssertEqual(controller.buttonsStack.bounds.width, 0)
            XCTAssertEqual(controller.collectionView.frame.maxX, controller.view.bounds.maxX, accuracy: 0.5)
            XCTAssertEqual(controller.collectionView.numberOfItems(inSection: 0), count)
            if count > 0 {
                let layout = controller.collectionView.collectionViewLayout as! TabsBarCollectionViewLayout
                XCTAssertNotNil(layout.frameForCurrentTabAtRest())
            }
        }
    }

    @MainActor
    func testBookTitleChangesUpdateTheOriginalCellWithoutReloadingIt() throws {
        let model = ReaderBookTabAdapter(id: UUID(), title: "כותרת זמנית")
        let cell = TabsBarCell(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        cell.closeButtonTitleFormat = "סגור %@"
        cell.update(model: model, isCurrent: true, isNextCurrent: false, hidesInactiveCloseButton: false, isFireModeEnabled: false, withTheme: ReaderTabsTheme())
        let label = try XCTUnwrap(cell.accessibilityElements?.first as? UILabel)
        XCTAssertEqual(label.text, "כותרת זמנית")
        model.title = "בראשית"
        XCTAssertEqual(label.text, "בראשית")
        XCTAssertEqual(cell.removeButton.accessibilityLabel, "סגור בראשית")
    }

    @MainActor
    func testHostLanguageUpdatesNativeLabelsWithoutReloadingTheBookCells() throws {
        let controller = TabsBarViewController()
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 650, height: 44)
        let tab = ReaderBookTabAdapter(id: UUID(), title: "בראשית")
        let model = ReaderBookTabsModel(tabs: [tab], currentIndex: 0)
        controller.refresh(tabsModel: model)
        controller.view.layoutIfNeeded()
        let cell = try XCTUnwrap(controller.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) as? TabsBarCell)
        let languages: [(ReaderTabsLabels, String)] = [
            (.init(openBook: "Open a book from the library", allTabs: "All Tabs", closeTab: "Close Tab",
                   closeOtherTabs: "Close Other Tabs", closeBookFormat: "Close %@"), "Close "),
            (.init(openBook: "פתח ספר מהספרייה", allTabs: "כל הכרטיסיות", closeTab: "סגור כרטיסייה",
                   closeOtherTabs: "סגור כרטיסיות אחרות", closeBookFormat: "סגור %@"), "סגור ")
        ]
        for (labels, closePrefix) in languages {
            controller.labels = labels
            XCTAssertEqual(controller.addTabButton.accessibilityLabel, labels.openBook)
            XCTAssertEqual(controller.tabSwitcherButton.accessibilityLabel, labels.allTabs)
            XCTAssertEqual(cell.removeButton.accessibilityLabel, closePrefix + tab.title)
            XCTAssertIdentical(cell, controller.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)))
            tab.title += " %"
            XCTAssertEqual(cell.removeButton.accessibilityLabel, closePrefix + tab.title,
                           "The existing title observer must retain the injected language and literal book title")
        }
    }

    @MainActor
    func testEmptySingleManyEmptyLifecycleAndStaleLayoutQueries() {
        let controller = TabsBarViewController()
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 650, height: 44)
        let model = ReaderBookTabsModel()
        for _ in 0..<20 {
            for count in [0, 1, 2, 30, 1, 0] {
                model.tabs = (0..<count).map { ReaderBookTabAdapter(id: UUID(), title: "ספר \($0)") }
                model.selectedID = model.tabs.last?.id
                controller.refresh(tabsModel: model, scrollToSelected: true)
                controller.view.layoutIfNeeded()
                XCTAssertEqual(controller.collectionView.numberOfItems(inSection: 0), count)
                guard let layout = controller.collectionView.collectionViewLayout as? TabsBarCollectionViewLayout else {
                    XCTFail("Original accordion layout must be retained"); return
                }
                XCTAssertNil(layout.layoutAttributesForItem(at: IndexPath(item: count + 1, section: 0)))
                XCTAssertNil(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 1)))
                if count == 0 { XCTAssertNil(layout.frameForCurrentTabAtRest()) }
                else { XCTAssertNotNil(layout.frameForCurrentTabAtRest()) }
            }
        }
    }

    @MainActor
    func testUnattachedCollectionViewHasNoSectionZeroCrash() {
        let view = TabsBarView(frame: CGRect(x: 0, y: 0, width: 600, height: 44))
        let layout = view.collectionView.collectionViewLayout as! TabsBarCollectionViewLayout
        layout.currentIndex = { 0 }
        XCTAssertNil(layout.frameForCurrentTabAtRest())
        XCTAssertNil(layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        _ = layout.layoutAttributesForElements(in: view.bounds)
    }
}
