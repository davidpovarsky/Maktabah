import XCTest
final class TrialTests: XCTestCase {
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    @MainActor func openEditor(_ app: XCUIApplication, _ n: String) -> Bool {
        app.buttons["TrialOpen"].tap()
        let ok = app.buttons["TrialSave"].waitForExistence(timeout: 120)
        _ = app.textViews.firstMatch.waitForExistence(timeout: 20); shot(n)
        if !ok { print("TRIALTREE", app.debugDescription) }
        return ok
    }
    @MainActor func testJourney() throws {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launch(); shot("1-home")
        XCTAssertTrue(openEditor(app, "2-first-open"), "editor did not open")
        print("TRIALTREE", app.debugDescription)
        let v = app.textViews.allElementsBoundByIndex.last!; v.tap(); v.typeText("\n")
        app.typeText("# "); app.typeText("כותרת בעברית\n"); app.typeText("* "); app.typeText("פריט ראשון\n"); app.typeText("פריט שני")
        shot("3-typed"); print("TRIALTREE2", app.debugDescription)
        app.buttons["TrialSave"].tap(); XCTAssertTrue(app.buttons["TrialOpen"].waitForExistence(timeout: 60)); shot("4-saved")
        XCTAssertTrue(openEditor(app, "5-reopened")); app.buttons["TrialSave"].tap(); XCTAssertTrue(app.buttons["TrialOpen"].waitForExistence(timeout: 60))
        app.terminate(); app.launch()
        XCTAssertTrue(openEditor(app, "6-after-relaunch")); print("TRIALTREE3", app.debugDescription)
    }
}
