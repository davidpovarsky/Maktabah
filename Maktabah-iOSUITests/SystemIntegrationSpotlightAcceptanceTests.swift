import Foundation
import XCTest

/// Real SpringBoard search and the system Quick Look presentation. An indexed
/// entity query alone is deliberately not counted as Spotlight preview/open.
class SystemIntegrationSpotlightAcceptanceTests: SystemIntegrationRuntimeBase {
    @MainActor
    func testSpotlightBookLongPressShowsOriginalPreviewThenColdOpenUsesOriginalReader() throws {
        let input = try prepareRuntime()
        let expectation = try XCTUnwrap(input.spotlight, "Supply original book/category oracle for Spotlight.")
        XCTAssertTrue(expectation.bookLabel.hasSuffix(" · " + expectation.sourceLabel))
        XCTAssertEqual(expectation.sourceLabel, BackendID(rawValue: input.source.backend)?.displayName)
        try searchSpotlight(expectation.bookQuery)
        let result = try spotlightResult(label: expectation.bookLabel)
        result.press(forDuration: 1.2)
        let preview = springboard.descendants(matching: .any)["spotlight-library-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 45),
            "Require the actual OS-hosted Quick Look extension, not a source-only preview view.")
        let text = preview.descendants(matching: .any).matching(NSPredicate(format:
            "value CONTAINS %@ OR label CONTAINS %@", expectation.previewText, expectation.previewText))
        XCTAssertTrue(text.firstMatch.waitForExistence(timeout: 30),
            "Quick Look must load original source text matching the independent source oracle.")
        requireHostTerminated("Spotlight native long-press preview")
        captureSystemState("real-spotlight-original-preview")
        // A normal system dismissal followed by a normal result tap exercises
        // continuing the real CSSearchableItem activity into a cold app scene.
        XCUIDevice.shared.press(.home)
        try searchSpotlight(expectation.bookQuery)
        try spotlightResult(label: expectation.bookLabel).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let locator = app.staticTexts["reader-current-locator"]
        XCTAssertTrue(locator.waitForExistence(timeout: 60))
        XCTAssertEqual(locator.label, expectation.bookOpenedLocator,
            "A work result must use the original first bounded reading unit.")
        XCTAssertTrue(app.otherElements["reader-detail-column"].exists)
        captureSystemState("real-spotlight-cold-book-open")
    }

    @MainActor
    func testSpotlightCategoryColdOpenShowsExactOriginalScopedTreeAndDescendant() throws {
        let input = try prepareRuntime()
        let expectation = try XCTUnwrap(input.spotlight)
        XCTAssertTrue(expectation.categoryLabel.hasSuffix(" · " + expectation.sourceLabel))
        XCTAssertEqual(expectation.sourceLabel, BackendID(rawValue: input.source.backend)?.displayName)
        XCTAssertFalse(expectation.excludedRootIdentifiers.isEmpty,
            "The independent tree oracle must distinguish scoped success from the library root.")
        try searchSpotlight(expectation.categoryQuery)
        try spotlightResult(label: expectation.categoryLabel).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let list = app.descendants(matching: .any)["library-contents-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 60))
        let category = app.collectionViews.cells[expectation.categoryScopeIdentifier]
        XCTAssertTrue(category.waitForExistence(timeout: 30)); XCTAssertTrue(category.isHittable)
        for excluded in expectation.excludedRootIdentifiers {
            XCTAssertFalse(app.collectionViews.cells[excluded].exists,
                "Opening the unscoped library root must never pass a category result test.")
        }
        category.tap()
        let descendant = app.collectionViews.cells[expectation.categoryDescendantIdentifier]
        XCTAssertTrue(descendant.waitForExistence(timeout: 20),
            "Require the original category's independently identified descendant, not a matching title.")
        captureSystemState("real-spotlight-exact-category-owner")
    }

    @MainActor
    private func searchSpotlight(_ query: String) throws {
        XCTAssertFalse(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 10))
        springboard.swipeDown()
        try waitUntil("Exactly one visible SpringBoard Spotlight search field", timeout: 15) {
            self.springboard.searchFields.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        let field = try XCTUnwrap(springboard.searchFields.allElementsBoundByIndex.first(where: { $0.isHittable }))
        replaceText(field, with: query)
    }

    @MainActor
    private func spotlightResult(label: String) throws -> XCUIElement {
        // OS accessibility may expose a result as a button or cell. Only actual
        // visible controls bearing the exact source-bound label are eligible.
        let buttons = springboard.buttons.matching(NSPredicate(format: "label == %@", label))
        let cells = springboard.cells.containing(.staticText, identifier: label)
        let labels = springboard.staticTexts.matching(NSPredicate(format: "label == %@", label))
        try waitUntil("One actual Spotlight result \(label)", timeout: 60) {
            for query in [buttons, cells, labels] {
                let matches = query.allElementsBoundByIndex.filter { $0.isHittable }
                if matches.count == 1 { return true }
                if matches.count > 1 { return false }
            }
            return false
        }
        for query in [buttons, cells, labels] {
            let matches = query.allElementsBoundByIndex.filter { $0.isHittable }
            if matches.count == 1 { return matches[0] }
            if matches.count > 1 { break }
        }
        throw SystemIntegrationRuntimeFailure.condition("Ambiguous real Spotlight item")
    }
}
