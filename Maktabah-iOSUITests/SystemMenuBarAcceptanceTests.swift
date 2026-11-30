import XCTest
import UIKit

/// Black-box system menu-bar acceptance. Only genuine XCUI menu-bar/menu-item
/// elements may satisfy these tests. A missing system AX surface fails with its
/// actual hierarchy and screenshot; no app button or model result substitutes.
final class SystemMenuBarAcceptanceTests: R27NativeUIBase {
    private enum Failure: Error { case unavailable(String) }

    @MainActor
    private func require(_ condition: Bool, _ message: String) throws {
        guard condition else { captureSystemMenus("failure"); XCTFail(message); throw Failure.unavailable(message) }
    }

    @MainActor
    private func wait(_ message: String, timeout: TimeInterval = 20, _ condition: @escaping @MainActor () -> Bool) throws {
        let predicate = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }, object: nil)
        try require(XCTWaiter.wait(for: [predicate], timeout: timeout) == .completed, message)
    }

    @MainActor
    private func captureSystemMenus(_ name: String) {
        for (label, application) in [("app", app!), ("system", XCUIApplication(bundleIdentifier: "com.apple.springboard"))] {
            let item = XCTAttachment(string: application.debugDescription)
            item.name = "system-menu-" + name + "-" + label
            item.lifetime = .keepAlways; add(item)
        }
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "system-menu-" + name + "-screen"; image.lifetime = .keepAlways; add(image)
    }

    @MainActor
    private func elements(_ title: String, bar: Bool, allowDisabled: Bool = false) -> [XCUIElement] {
        let predicate = NSPredicate(format: "label == %@ OR identifier == %@", title, title)
        // The OS may expose the menu bar through the owning app or SpringBoard.
        // Select one exact named surface, never an unrelated app or first menu.
        for application in [app!, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let query = bar ? application.menuBarItems : application.menuItems
            let rows = query.matching(predicate).allElementsBoundByIndex.filter {
                $0.exists && !$0.frame.isEmpty && (allowDisabled || $0.isHittable)
            }
            if !rows.isEmpty { return rows }
        }
        return []
    }

    @MainActor
    private func openMenu(_ title: String) throws {
        try require(isPad, "The native menu-bar acceptance requires iPad")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 1)).hover()
        try wait("The actual iPadOS menu bar must expose " + title) {
            self.elements(title, bar: true).count == 1
        }
        let item = try XCTUnwrap(elements(title, bar: true).only)
        item.click()
    }

    @MainActor
    @discardableResult
    private func item(_ title: String, allowDisabled: Bool = false) throws -> XCUIElement {
        try wait("The actual open system menu must expose one item named " + title) {
            self.elements(title, bar: false, allowDisabled: allowDisabled).count == 1
        }
        return try XCTUnwrap(elements(title, bar: false, allowDisabled: allowDisabled).only)
    }

    @MainActor
    private func path(_ key: String) throws -> [String] {
        let raw = try XCTUnwrap(ProcessInfo.processInfo.environment[key],
                               "The original installed SQLite fixture must supply the independent catalog path")
        let result = try JSONDecoder().decode([String].self, from: Data(raw.utf8))
        try require(result.count >= 2 && result.allSatisfy { !$0.isEmpty }, "Missing genuine catalog ancestry")
        return result
    }

    @MainActor
    private func expectedWork(_ key: String) throws -> String {
        let work = try XCTUnwrap(ProcessInfo.processInfo.environment[key])
        try require(work.hasPrefix("book:"), "The independent original DB must supply a canonical book key")
        return work
    }

    @MainActor
    private func openBook(path: [String], hebrew: Bool = false, preserving originalLocator: String? = nil) throws {
        try openMenu(hebrew ? "ספרייה" : "Library")
        try item(hebrew ? "עץ הספרים" : "Book Tree").click()
        for (index, label) in path.enumerated() {
            let entry = try item(label)
            if index == path.count - 1, let originalLocator {
                XCTAssertEqual(app.staticTexts["reader-current-locator"].label, originalLocator,
                               "Browsing the native menu must not navigate the application")
                captureSystemMenus("catalog-before-open")
            }
            entry.click()
        }
    }

    @MainActor
    private func assertWork(_ work: String, title: String) throws {
        try wait("The menu must navigate through the real reader to its exact catalog work", timeout: 60) {
            let locator = self.app.staticTexts["reader-current-locator"]
            let parts = locator.label.split(separator: "|", maxSplits: 2).map(String.init)
            return locator.exists && parts.count == 3 && parts[0] == "otzaria" && parts[1] == work
                && self.app.staticTexts["reader-header-title"].label.contains(title)
        }
        assertReaderHasText()
    }

    @MainActor
    private func originalTOCTitles() throws -> [String] {
        let page = app.buttons["reader-sidebar-page-1"]
        if page.exists && page.isHittable { page.tap() }
        else {
            tap(readerBottomChromeAction())
            tap(app.buttons["reader-toc-toggle"])
        }
        let list = app.descendants(matching: .any)["toc-content-list"]
        try require(list.waitForExistence(timeout: 30), "The original TOC screen must load")
        var labels: [String] = []
        try wait("The actual original TOC must expose real row titles", timeout: 30) {
            labels = list.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "toc-row-"))
                .allElementsBoundByIndex.filter { $0.isHittable && !$0.label.isEmpty }.map(\.label)
            return !labels.isEmpty
        }
        return labels
    }

    @MainActor
    private func matchCurrentTOC(_ labels: [String]) throws {
        try openMenu("Reader")
        try item("Table of Contents").click()
        try wait("The lazy system TOC must expose the current original reader's real titles") {
            labels.contains { self.elements($0, bar: false).count == 1 }
        }
        captureSystemMenus("active-reader-toc")
        app.typeKey(.escape, modifierFlags: [])
    }

    @MainActor
    func testActualMenuBarBrowsesCatalogAndOpensNonFirstRealWork() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        let original = try assertTarget(backend: "otzaria")
        let originalTitle = app.staticTexts["reader-header-title"].label
        let match = try path("HQ_SIDEBAR_MATCH_PATH")
        let useMatch = !originalTitle.contains(try XCTUnwrap(match.last))
        let selected = try useMatch ? match : path("HQ_SIDEBAR_EXCLUDED_PATH")
        let work = try expectedWork(useMatch ? "HQ_SIDEBAR_MATCH_BOOK_KEY" : "HQ_SIDEBAR_EXCLUDED_BOOK_KEY")
        try openBook(path: selected, preserving: original)
        try assertWork(work, title: try XCTUnwrap(selected.last))
        let originalTab = app.descendants(matching: .any)["reader-document-tabs"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "reader-document-tab-", originalTitle))
        XCTAssertEqual(originalTab.count, 1, "The original reader must remain in its original tab")
        captureSystemMenus("catalog-opened-real-new-tab")
    }

    @MainActor
    func testActualMenuTOCRefreshesForSelectedOriginalReader() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        _ = try assertTarget(backend: "otzaria")
        let originalTitle = app.staticTexts["reader-header-title"].label
        let match = try path("HQ_SIDEBAR_MATCH_PATH"), excluded = try path("HQ_SIDEBAR_EXCLUDED_PATH")
        let firstIsMatch = !originalTitle.contains(try XCTUnwrap(match.last))
        let first = firstIsMatch ? match : excluded, second = firstIsMatch ? excluded : match
        let firstKey = try expectedWork(firstIsMatch ? "HQ_SIDEBAR_MATCH_BOOK_KEY" : "HQ_SIDEBAR_EXCLUDED_BOOK_KEY")
        let secondKey = try expectedWork(firstIsMatch ? "HQ_SIDEBAR_EXCLUDED_BOOK_KEY" : "HQ_SIDEBAR_MATCH_BOOK_KEY")
        try openBook(path: first)
        try assertWork(firstKey, title: try XCTUnwrap(first.last))
        let firstLabels = try originalTOCTitles()
        try matchCurrentTOC(firstLabels)
        try openBook(path: second)
        try assertWork(secondKey, title: try XCTUnwrap(second.last))
        let secondLabels = try originalTOCTitles()
        try require(Set(firstLabels) != Set(secondLabels), "Use two real books with distinguishable original TOCs")
        try matchCurrentTOC(secondLabels)
        let firstTab = app.descendants(matching: .any)["reader-document-tabs"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "reader-document-tab-", try XCTUnwrap(first.last)))
        try require(firstTab.count == 1, "The genuine first reader tab must remain identifiable")
        firstTab.element(boundBy: 0).click()
        try assertWork(firstKey, title: try XCTUnwrap(first.last))
        try matchCurrentTOC(firstLabels)
    }

    @MainActor
    func testHebrewNativeLabelsBoundsKeyboardAndDisabledReaderState() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "he")
        _ = try assertTarget(backend: "otzaria")
        try openMenu("ספרייה")
        let tree = try item("עץ הספרים")
        XCTAssertTrue(tree.isEnabled)
        let screenSize = XCUIScreen.main.screenshot().image.size
        let visible = CGRect(origin: .zero, size: screenSize)
        XCTAssertTrue(visible.contains(tree.frame), "Hebrew native submenu content must remain on the display")
        captureSystemMenus("hebrew-native-menu")
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("f", modifierFlags: [.command, .shift])
        let search = app.descendants(matching: .any)["global-search-query"]
        try require(search.waitForExistence(timeout: 30) && search.isHittable,
                    "The actual keyboard shortcut must show the original global search field")
        app.typeKey("l", modifierFlags: [.command])
        try require(app.textViews["reader-text"].waitForExistence(timeout: 30),
                    "Command-L must return to the original Library/Reader")
        captureSystemMenus("hebrew-original-keyboard-navigation")

        // A fresh isolated original catalog launch supplies the real empty
        // reader precondition; no command/source object is mocked.
        launchWithTier(.realUI, scenario: "catalog", backend: "otzaria", extraArgs: [
            "-preferredBackend", "otzaria", "-smokeBackend", "otzaria",
            "-ChavrusaTextFaithfulReaderUIEnabled", "YES",
            "-studyWorkspaceTestingNamespace", UUID().uuidString
        ], language: "he", locale: "he_IL")
        try require(app.otherElements["library-column"].waitForExistence(timeout: 40), "Original catalog must mount")
        try openMenu("קורא")
        XCTAssertFalse(try item("הקטע הקודם", allowDisabled: true).isEnabled)
        XCTAssertFalse(try item("הקטע הבא", allowDisabled: true).isEnabled)
        captureSystemMenus("hebrew-empty-reader-disabled")
    }

    @MainActor
    func testTwoActualMenuWindowsKeepFocusSpecificReaderAndTabs() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        _ = try assertTarget(backend: "otzaria")
        let originalTitle = app.staticTexts["reader-header-title"].label
        let match = try path("HQ_SIDEBAR_MATCH_PATH"), excluded = try path("HQ_SIDEBAR_EXCLUDED_PATH")
        let firstIsMatch = !originalTitle.contains(try XCTUnwrap(match.last))
        let first = firstIsMatch ? match : excluded, second = firstIsMatch ? excluded : match
        let firstKey = try expectedWork(firstIsMatch ? "HQ_SIDEBAR_MATCH_BOOK_KEY" : "HQ_SIDEBAR_EXCLUDED_BOOK_KEY")
        let secondKey = try expectedWork(firstIsMatch ? "HQ_SIDEBAR_EXCLUDED_BOOK_KEY" : "HQ_SIDEBAR_MATCH_BOOK_KEY")
        try openBook(path: first)
        try assertWork(firstKey, title: try XCTUnwrap(first.last))
        try openMenu("Library")
        let create = try item("New window", allowDisabled: true)
        try require(create.isEnabled, "The actual original app must support a second native scene")
        create.click()
        try wait("The OS must expose two actual application windows", timeout: 60) { self.app.windows.count >= 2 }
        try openBook(path: second)
        let firstTitle = try XCTUnwrap(first.last), secondTitle = try XCTUnwrap(second.last)
        func window(_ title: String) -> [XCUIElement] {
            app.windows.allElementsBoundByIndex.filter {
                $0.staticTexts["reader-header-title"].exists && $0.staticTexts["reader-header-title"].label.contains(title)
            }
        }
        try wait("Both original windows must retain different genuine readers") {
            window(firstTitle).count == 1 && window(secondTitle).count == 1
        }
        let firstWindow = try XCTUnwrap(window(firstTitle).only)
        let secondWindow = try XCTUnwrap(window(secondTitle).only)
        let firstFrame = firstWindow.frame, secondFrame = secondWindow.frame
        let firstLocator = firstWindow.staticTexts["reader-current-locator"].label
        let secondLocator = secondWindow.staticTexts["reader-current-locator"].label
        try require(firstWindow.isHittable && secondWindow.isHittable && firstFrame != secondFrame,
                    "Two distinct foreground native windows must be exposed to the system UI driver; a hosted/model test cannot substitute")
        func originalWindow(at frame: CGRect) -> XCUIElement? {
            app.windows.allElementsBoundByIndex.filter { $0.frame == frame }.only
        }
        firstWindow.textViews["reader-text"].click()
        try openMenu("Tabs")
        try item("Next tab").click()
        try wait("The real menu command must change only the first window's original active tab") {
            guard let actualFirst = originalWindow(at: firstFrame), let actualSecond = originalWindow(at: secondFrame) else { return false }
            return actualFirst.staticTexts["reader-current-locator"].label != firstLocator
                && actualSecond.staticTexts["reader-current-locator"].label == secondLocator
        }
        let firstAfter = try XCTUnwrap(originalWindow(at: firstFrame)).staticTexts["reader-current-locator"].label
        captureSystemMenus("two-windows-first-menu-focus")
        try XCTUnwrap(originalWindow(at: secondFrame)).textViews["reader-text"].click()
        // Add the other genuine work through the focused second window's menu,
        // then switch that window's tabs. The first window remains unchanged.
        try openBook(path: first)
        try wait("The second focused menu must open the exact real work without changing the first reader", timeout: 60) {
            guard let actualFirst = originalWindow(at: firstFrame), let actualSecond = originalWindow(at: secondFrame) else { return false }
            let parts = actualSecond.staticTexts["reader-current-locator"].label.split(separator: "|", maxSplits: 2)
            return parts.count == 3 && String(parts[1]) == firstKey
                && actualFirst.staticTexts["reader-current-locator"].label == firstAfter
        }
        try openMenu("Tabs")
        try item("Next tab").click()
        try wait("Reverse focus must change only the second window's original selected reader") {
            guard let actualFirst = originalWindow(at: firstFrame), let actualSecond = originalWindow(at: secondFrame) else { return false }
            let parts = actualSecond.staticTexts["reader-current-locator"].label.split(separator: "|", maxSplits: 2)
            return parts.count == 3 && String(parts[1]) == secondKey
                && actualFirst.staticTexts["reader-current-locator"].label == firstAfter
        }
        captureSystemMenus("two-windows-second-menu-focus")
    }
}

private extension Array {
    var only: Element? { count == 1 ? self[0] : nil }
}
