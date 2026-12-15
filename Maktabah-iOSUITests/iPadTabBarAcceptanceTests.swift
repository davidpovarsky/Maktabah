//
//  iPadTabBarAcceptanceTests.swift
//  Maktabah-iOSUITests
//
//  Owner-approved 2026-12-13: hidden by default; only the native
//  toolbar toggle explicitly reveals the ORIGINAL system TabView.
//  Existing selectors are retained for the original native runners.
//

import XCTest

final class iPadTabBarAcceptanceTests: MaktabahUITestBase {
    private var toggle: XCUIElement { app.buttons["reader-system-tabs-toggle"] }
    private var history: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "היסטוריה", "History")).firstMatch
    }
    private func waitHidden(_ element: XCUIElement, file: StaticString = #file, line: UInt = #line) {
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in !element.exists || !element.isHittable }, object: element
        )], timeout: 15), .completed, "System destination must not remain hittable", file: file, line: line)
    }
    private func waitVisible(_ element: XCUIElement, file: StaticString = #file, line: UInt = #line) {
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in element.exists && element.isHittable && !element.frame.isEmpty }, object: element
        )], timeout: 15), .completed, "Original native control must be visible and hittable", file: file, line: line)
    }
    private func capture(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private func assertStableViewport(_ reader: XCUIElement, _ frame: CGRect, file: StaticString = #file, line: UInt = #line) {
        XCTAssertEqual(reader.frame.minX, frame.minX, accuracy: 2, file: file, line: line)
        XCTAssertEqual(reader.frame.minY, frame.minY, accuracy: 2, file: file, line: line)
        XCTAssertEqual(reader.frame.width, frame.width, accuracy: 2, file: file, line: line)
        XCTAssertEqual(reader.frame.height, frame.height, accuracy: 2, file: file, line: line)
    }

    func testiPadTabBarVisibleAndHittableInReader() throws {
        launchWithScenario("reader", backend: "sefaria")
        dismissAlertsIfNeeded()
        let reader = app.textViews["reader-text"]
        XCTAssertTrue(reader.waitForExistence(timeout: 30))
        guard isPad else {
            // Preserve the original compact-phone acceptance, unchanged.
            let tabBar = app.tabBars.firstMatch
            if tabBar.exists {
                XCTAssertFalse(tabBar.isHittable, "Tab bar must not be hittable in full-screen reader on iPhone")
            }
            return
        }
        waitVisible(toggle)
        waitHidden(history)
        let locator = app.staticTexts["reader-current-locator"].label
        XCTAssertFalse(locator.isEmpty)
        let frame = reader.frame
        let study = app.buttons["reader-study-toggle"]
        waitVisible(study)
        XCTAssertLessThanOrEqual(frame.minY, study.frame.midY,
                                 "Reader viewport must extend behind its floating toolbar")
        capture("reader-system-tabs-hidden")

        toggle.tap()
        waitVisible(history)
        assertStableViewport(reader, frame)
        XCTAssertEqual(app.staticTexts["reader-current-locator"].label, locator)
        capture("reader-system-tabs-revealed")
        toggle.tap()
        waitHidden(history)
        assertStableViewport(reader, frame)

        toggle.tap()
        waitVisible(history)
        reader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        waitHidden(history)

        toggle.tap()
        waitVisible(history)
        reader.swipeUp()
        waitHidden(history)
        reader.swipeDown()
        waitHidden(history) // scroll reversal must never reveal system tabs

        // Manual overscroll may navigate to an adjacent unit. Prove the
        // round trip preserves the unit actually visible just before leaving.
        let returnLocator = app.staticTexts["reader-current-locator"].label
        XCTAssertFalse(returnLocator.isEmpty)
        toggle.tap()
        waitVisible(history)
        history.tap()
        waitVisible(history)
        let library = findTabButton(hebrew: "ספר", english: "Library")
        waitVisible(library)
        library.tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 30))
        waitHidden(history)
        XCTAssertEqual(app.staticTexts["reader-current-locator"].label, returnLocator)
        capture("reader-system-tabs-return")
    }

    func testiPadTabBarPersistsAcrossTOCAndInspectorTransitions() throws {
        guard isPad else { throw XCTSkip("Tablet reader transition case") }
        launchWithScenario("reader", backend: "sefaria")
        dismissAlertsIfNeeded()
        XCTAssertTrue(app.textViews["reader-text"].waitForExistence(timeout: 30))
        waitVisible(toggle)
        waitHidden(history)
        let study = app.buttons["reader-study-toggle"]
        waitVisible(study)
        // Establish that the actual native destinations are visible before
        // opening the Inspector; starting hidden cannot prove dismissal.
        toggle.tap()
        waitVisible(history)
        study.tap()
        waitHidden(history)
        capture("reader-system-tabs-dismissed-by-inspector")
        waitVisible(study)
        study.tap()
        waitHidden(history)

        let more = app.buttons["reader-more-menu"]
        waitVisible(more)
        // Exercise the original More -> TOC path from the revealed state.
        // The menu itself may dismiss the bar; opening TOC must never restore it.
        toggle.tap()
        waitVisible(history)
        more.tap()
        let toc = app.buttons["reader-toc-toggle"]
        waitVisible(toc)
        toc.tap()
        waitHidden(history)
        capture("reader-system-tabs-dismissed-by-toc")
        let close = app.buttons["toc-close"]
        if close.exists && close.isHittable { close.tap() }
        waitVisible(toggle)
        waitHidden(history)
        toggle.tap()
        waitVisible(history)
        toggle.tap()
        waitHidden(history)
    }
}
