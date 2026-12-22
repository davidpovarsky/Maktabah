import UIKit
import XCTest

/// Guard for docs/FORK_DECISIONS.md, "No zoom on iPhone". With the zoom from a
/// search result, closing the book crashed on iPhone (UIKit asserts that the
/// zoom's source is in a window). Opening and closing three times must leave the
/// app running on the results. Uses the installed miniTest10 Otzaria fixture
/// and the runner's GLOBAL_SEARCH_TEST_QUERY, as the search acceptance tests do;
/// no network.
final class iPhoneSearchZoomAcceptanceTests: FaithfulReaderUIBase {
    private enum Missing: Error { case element(String) }
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    @MainActor
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    @discardableResult
    private func require(_ id: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        let target = element(id)
        guard target.waitForExistence(timeout: timeout) else {
            XCTFail("Required UI element absent: \(id)")
            throw Missing.element(id)
        }
        return target
    }

    @MainActor
    private func launchSearchOnPhone() throws {
        launchWithTier(.realUI, backend: "otzaria",
                       extraArgs: ["-preferredBackend", "otzaria", "-smokeBackend", "otzaria", "-lastSelectedTab", "0"],
                       language: "he", locale: "he_IL")
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        guard tab.waitForExistence(timeout: 60) else {
            XCTFail("Normal bootstrap did not expose the Search tab")
            throw Missing.element("Search tab")
        }
        tab.tap()
        try require("global-search-screen", timeout: 40)
    }

    @MainActor
    private func firstResultID() throws -> String {
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@",
                                                   "search-result-preview-toggle-")).firstMatch
        guard row.waitForExistence(timeout: 90) else {
            XCTFail("The fixture query produced no result row")
            throw Missing.element("result row")
        }
        return String(row.identifier.dropFirst("search-result-preview-toggle-".count))
    }

    /// The system Back button of the stack that pushed the book; tapping the
    /// text first brings back reader chrome that has scrolled away.
    @MainActor
    private func closeBook() throws {
        let back = app.navigationBars.buttons.matching(identifier: "BackButton").firstMatch
        if !(back.waitForExistence(timeout: 5) && back.isHittable) {
            app.textViews["reader-text"].firstMatch.tap()
        }
        guard back.waitForExistence(timeout: 10), back.isHittable else {
            XCTFail("The reader's Back button is not reachable")
            throw Missing.element("BackButton")
        }
        back.tap()
    }

    @MainActor
    func testOpeningAndClosingAResultThreeTimesKeepsTheResults() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("Skipped: this guard is for iPhone, where the zoom is off. Run it on an iPhone simulator.")
        }
        let query = try XCTUnwrap(environment["GLOBAL_SEARCH_TEST_QUERY"],
                                  "Runner must derive GLOBAL_SEARCH_TEST_QUERY from the installed fixture")
        try launchSearchOnPhone()
        let field = try require("global-search-query")
        field.tap()
        field.typeText(query + "\n")
        let id = try firstResultID()

        for round in 1...3 {
            try require("search-result-row-" + id).tap()
            XCTAssertTrue(app.textViews["reader-text"].firstMatch.waitForExistence(timeout: 30),
                          "Round \(round): the book did not open")
            try closeBook()
            XCTAssertEqual(app.state, .runningForeground, "Round \(round): the app stopped after closing the book")
            XCTAssertTrue(element("search-result-row-" + id).waitForExistence(timeout: 15),
                          "Round \(round): closing the book did not return to the results")
            XCTAssertTrue(element("global-search-results-header").exists,
                          "Round \(round): the results header is gone")
        }
        XCTAssertEqual(app.state, .runningForeground)
    }
}
