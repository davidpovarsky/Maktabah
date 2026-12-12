//
//  iPadTabBarAcceptanceTests.swift
//  Maktabah-iOSUITests
//
//  Owner correction 2026-12-13: the global system tab bar must be absent
//  while reading. Keep the historical selector names for the existing
//  native runners; their formerly contradictory expectations are superseded.
//

import XCTest

final class iPadTabBarAcceptanceTests: MaktabahUITestBase {
    private var historyButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "היסטוריה", "History"))
    }

    private func assertGlobalBarHidden(file: StaticString = #file, line: UInt = #line) {
        let exposed = historyButtons.allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        XCTAssertTrue(exposed.isEmpty, "System History tab must not be visible or hittable in Reader",
                      file: file, line: line)
        for bar in app.tabBars.allElementsBoundByIndex where bar.exists {
            XCTAssertFalse(bar.isHittable, "System tab bar must be hidden in Reader", file: file, line: line)
        }
    }

    private func assertReaderUsesTopSpace(file: StaticString = #file, line: UInt = #line) {
        let reader = app.textViews["reader-text"]
        XCTAssertTrue(reader.waitForExistence(timeout: 15), file: file, line: line)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(reader.frame.height, 0, file: file, line: line)
        XCTAssertTrue(window.intersects(reader.frame), file: file, line: line)
        // Actual viewport, not just a color-painted gap: the scrolling text
        // surface must extend into the native top toolbar region.
        let study = app.buttons["reader-study-toggle"]
        XCTAssertTrue(study.waitForExistence(timeout: 8), file: file, line: line)
        XCTAssertLessThanOrEqual(reader.frame.minY, study.frame.midY,
                                 "Reader viewport must extend behind its floating toolbar",
                                 file: file, line: line)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "reader-edge-to-edge"
        capture.lifetime = .keepAlways
        add(capture)
    }

    func testiPadTabBarVisibleAndHittableInReader() throws {
        launchWithScenario("reader", backend: "sefaria")
        dismissAlertsIfNeeded()
        let reader = app.textViews["reader-text"]
        XCTAssertTrue(reader.waitForExistence(timeout: 15))
        assertGlobalBarHidden()
        if isPad {
            assertReaderUsesTopSpace()
            reader.swipeUp()
            assertGlobalBarHidden()
            reader.swipeDown()
            assertGlobalBarHidden()
            let more = app.buttons["reader-more-menu"]
            XCTAssertTrue(more.waitForExistence(timeout: 8))
            more.tap()
            let destination = app.buttons["reader-global-destination-3"]
            XCTAssertTrue(destination.waitForExistence(timeout: 8))
            destination.tap()
            let history = historyButtons.firstMatch
            XCTAssertTrue(history.waitForExistence(timeout: 10))
            XCTAssertTrue(history.isHittable, "System destinations must return outside Reader")
        }
    }

    func testiPadTabBarPersistsAcrossTOCAndInspectorTransitions() throws {
        guard isPad else {
            throw XCTSkip("This case covers iPad multi-column reader transitions")
        }
        launchWithScenario("reader", backend: "sefaria")
        dismissAlertsIfNeeded()
        XCTAssertTrue(app.textViews["reader-text"].waitForExistence(timeout: 15))
        assertGlobalBarHidden()

        let more = app.buttons["reader-more-menu"]
        XCTAssertTrue(more.waitForExistence(timeout: 8))
        more.tap()
        let tocToggle = app.buttons["reader-toc-toggle"]
        XCTAssertTrue(tocToggle.waitForExistence(timeout: 8))
        tocToggle.tap()
        XCTAssertTrue(app.otherElements["toc-column"].waitForExistence(timeout: 10))
        assertGlobalBarHidden()
        let tocClose = app.buttons["toc-close"]
        if tocClose.exists && tocClose.isHittable { tocClose.tap() }

        let studyToggle = app.buttons["reader-study-toggle"]
        XCTAssertTrue(studyToggle.waitForExistence(timeout: 8))
        studyToggle.tap()
        assertGlobalBarHidden()
        studyToggle.tap()
        assertGlobalBarHidden()
        assertReaderUsesTopSpace()
    }
}
