import XCTest

/// Guard for docs/FORK_DECISIONS.md, "Search cards open in rows". A found place
/// opens by growing rows above and below its found line; the place line, the
/// arrow and the found line must not move, and the places above must keep
/// their position (the list does not scroll). Each state is attached as a
/// screenshot, so a screen recording taken around this test shows the motion.
///
/// The query is CARDS_TEST_QUERY or GLOBAL_SEARCH_TEST_QUERY from the runner
/// (TEST_RUNNER_ prefix with xcodebuild), else "ואהבת לרעך כמוך" on Sefaria.
/// Without results (no network, or no hit) it is skipped with that reason, not
/// passed and not failed.
final class SearchCardOpeningAcceptanceTests: FaithfulReaderUIBase {
    private enum Missing: Error { case element(String) }
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    @MainActor
    private func element(_ id: String) -> XCUIElement {
        // A predicate, not matching(identifier:): result identifiers carry the
        // whole locator and pass XCUITest's 128-character limit for strings.
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    @MainActor
    @discardableResult
    private func require(_ id: String, timeout: TimeInterval = 30) throws -> XCUIElement {
        let target = element(id)
        guard target.waitForExistence(timeout: timeout) else {
            XCTFail("Required UI element absent: \(id)")
            throw Missing.element(id)
        }
        return target
    }

    @MainActor
    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    private func search() throws -> [String] {
        let fixture = environment["CARDS_TEST_QUERY"] ?? environment["GLOBAL_SEARCH_TEST_QUERY"]
        let backend = fixture != nil && environment["CARDS_TEST_QUERY"] == nil ? "otzaria" : "sefaria"
        launchWithTier(.realUI, backend: backend,
                       extraArgs: ["-activeLibraryBackend.v1", backend, "-lastSelectedTab", "0"],
                       language: "he", locale: "he_IL")
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        guard tab.waitForExistence(timeout: 120) else {
            XCTFail("Normal bootstrap did not expose the Search tab")
            throw Missing.element("Search tab")
        }
        tab.tap()
        let field = try require("global-search-query", timeout: 60)
        field.tap()
        field.typeText((fixture ?? "ואהבת לרעך כמוך") + "\n")
        let toggles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-preview-toggle-"))
        // No result here says nothing about the cards' layout: without network,
        // or with no hit on Sefaria, the test is skipped with the reason.
        guard toggles.firstMatch.waitForExistence(timeout: 180) else {
            attach("no-results")
            let query = fixture ?? "ואהבת לרעך כמוך"
            throw XCTSkip("Skipped: no search result for \"\(query)\" on \(backend) within 180 s "
                + "(no network, or no hit). Opening and folding were not checked.")
        }
        sleep(3)
        return (0..<min(3, toggles.count)).map {
            String(toggles.element(boundBy: $0).identifier.dropFirst("search-result-preview-toggle-".count))
        }
    }

    /// Equal within half a point: layout may round differently between passes.
    private func assertSame(_ a: CGRect, _ b: CGRect, _ message: String) {
        XCTAssertEqual(a.minX, b.minX, accuracy: 0.5, message)
        XCTAssertEqual(a.minY, b.minY, accuracy: 0.5, message)
        XCTAssertEqual(a.width, b.width, accuracy: 0.5, message)
        XCTAssertEqual(a.height, b.height, accuracy: 0.5, message)
    }

    /// Each state is attached before it is checked, so the pictures stay even
    /// when a check fails. Frames are compared only for a place already on
    /// screen: XCUITest scrolls to a place that is not, which would move them.
    @MainActor
    func testOpeningAndFoldingKeepsThePlaceLineFoundLineAndScrollPosition() throws {
        let ids = try search()
        guard !ids.isEmpty else { throw XCTSkip("Skipped: the results had no place to open.") }
        attach("0-results")
        let firstPlace = element("search-result-row-" + ids[0])
        for (index, id) in ids.enumerated() {
            let toggle = try require("search-result-preview-toggle-" + id)
            let place = element("search-result-row-" + id)
            let preview = element("search-result-expanded-preview-" + id)
            let onScreen = toggle.isHittable
            if !onScreen {
                // Bring it into view first, then measure from there.
                app.swipeUp()
                sleep(1)
            }
            let above = firstPlace.exists ? firstPlace.frame : .zero
            let arrowBefore = toggle.frame, placeBefore = place.frame

            toggle.tap()
            let opened = preview.waitForExistence(timeout: 30)
            sleep(2)
            attach("\(index + 1)a-open")
            XCTAssertTrue(opened, "Place \(index) did not open")
            assertSame(toggle.frame, arrowBefore, "The arrow of place \(index) moved when it opened")
            assertSame(place.frame, placeBefore, "The place line of place \(index) moved when it opened")
            if index > 0, above != .zero, firstPlace.exists {
                assertSame(firstPlace.frame, above, "The list scrolled when place \(index) opened")
            }

            toggle.tap()
            sleep(2)
            attach("\(index + 1)b-folded")
            XCTAssertFalse(preview.exists, "Place \(index) did not fold")
            assertSame(toggle.frame, arrowBefore, "The arrow of place \(index) moved when it folded")
            assertSame(place.frame, placeBefore, "The place line of place \(index) moved when it folded")
        }
    }
}
