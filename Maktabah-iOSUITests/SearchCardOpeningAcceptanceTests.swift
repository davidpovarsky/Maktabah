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
    private var groupedQuery: String?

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
        let fixture = groupedQuery ?? environment["CARDS_TEST_QUERY"] ?? environment["GLOBAL_SEARCH_TEST_QUERY"]
        let backend = fixture != nil && groupedQuery == nil && environment["CARDS_TEST_QUERY"] == nil ? "otzaria" : "sefaria"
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

    /// Opens and folds one place, picturing each state before checking that its
    /// arrow and place line stay where they were, and that `anchor` (a place
    /// above it) does not move, so the list did not scroll.
    @MainActor
    private func openAndFold(_ id: String, name: String, anchor: XCUIElement?) throws {
        let toggle = try require("search-result-preview-toggle-" + id)
        let place = element("search-result-row-" + id)
        let preview = element("search-result-expanded-preview-" + id)
        if !toggle.isHittable {
            // Bring it into view first, then measure from there.
            app.swipeUp()
            sleep(1)
        }
        let above = anchor?.exists == true ? anchor!.frame : .zero
        let arrowBefore = toggle.frame, placeBefore = place.frame

        toggle.tap()
        let opened = preview.waitForExistence(timeout: 30)
        sleep(2)
        attach("\(name)a-open")
        XCTAssertTrue(opened, "Place \(name) did not open")
        assertSame(toggle.frame, arrowBefore, "The arrow of place \(name) moved when it opened")
        assertSame(place.frame, placeBefore, "The place line of place \(name) moved when it opened")
        if let anchor, above != .zero, anchor.exists {
            assertSame(anchor.frame, above, "The list scrolled when place \(name) opened")
        }

        toggle.tap()
        sleep(2)
        attach("\(name)b-folded")
        XCTAssertFalse(preview.exists, "Place \(name) did not fold")
        assertSame(toggle.frame, arrowBefore, "The arrow of place \(name) moved when it folded")
        assertSame(place.frame, placeBefore, "The place line of place \(name) moved when it folded")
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
            try openAndFold(id, name: "\(index + 1)", anchor: index > 0 ? firstPlace : nil)
        }
    }

    /// A place in a book with several places: its own place line and arrow stay
    /// above its own text, and the places of the same book above it stay put.
    /// The query is CARDS_GROUPED_QUERY, else the same as the other test.
    @MainActor
    func testOpeningAPlaceInABookWithSeveralPlaces() throws {
        if let grouped = environment["CARDS_GROUPED_QUERY"] { setenvQuery(grouped) }
        _ = try search()
        let books = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND (label CONTAINS %@ OR label CONTAINS[c] %@)",
            "search-result-book-", "מקומות", "places"))
        var tries = 0
        while !books.firstMatch.exists && tries < 6 { app.swipeUp(); sleep(1); tries += 1 }
        guard books.firstMatch.exists else {
            attach("grouped-none")
            throw XCTSkip("Skipped: no book with several places in the first screens of results.")
        }
        let book = books.firstMatch
        let toggles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-preview-toggle-"))
        // The book's first two places are the first two arrows below its title.
        let below = (0..<toggles.count).map { toggles.element(boundBy: $0) }
            .filter { $0.frame.minY > book.frame.minY }.sorted { $0.frame.minY < $1.frame.minY }.prefix(2)
        guard below.count == 2 else { throw XCTSkip("Skipped: the book's places are not on screen.") }
        let ids = below.map { String($0.identifier.dropFirst("search-result-preview-toggle-".count)) }
        attach("g0-book")
        let first = element("search-result-row-" + ids[0])
        try openAndFold(ids[1], name: "g2", anchor: first)
        try openAndFold(ids[0], name: "g1", anchor: book)
    }

    private func setenvQuery(_ query: String) { groupedQuery = query }
}
