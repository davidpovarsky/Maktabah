import UIKit
import XCTest

/// Two real fingers on the iPad reader. A book opened from a search result shrinks back onto the results, whose
/// reader tab stays open; a small pinch returns to the full page; a book from the library or from History stays.
/// The runner gives READER_PINCH_QUERY, a query with results in the library it installed.
final class ReaderPinchBackAcceptanceTests: XCTestCase {
    // Lazy: XCTest creates the test case off the main actor, where the app object may not be made.
    @MainActor private lazy var app = XCUIApplication(bundleIdentifier: "com.davidpovarsky.chavrusatext")

    @MainActor private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    @MainActor private var reader: XCUIElement { app.textViews["reader-text"].firstMatch }
    @MainActor private var back: XCUIElement { app.buttons["reader-back-to-library"].firstMatch }

    /// Two fingers in the middle of the page, 400 points apart, taken to each share of that distance in turn.
    /// XCTest's own `pinch` starts in the corners of the page, on the buttons of its bars, and cannot turn back.
    @MainActor private func pinch(_ shares: [Double], seconds: Double = 0.6) throws {
        typealias Start = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        typealias Record = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<AnyObject>
        typealias Play = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool
        guard let paths = NSClassFromString("XCPointerEventPath"), let records = NSClassFromString("XCSynthesizedEventRecord") else {
            throw XCTSkip("this XCTest cannot play two fingers")
        }
        func call<F>(_ object: AnyObject, _ name: String, as type: F.Type) -> (F, Selector) {
            let selector = NSSelectorFromString(name)
            return (unsafeBitCast(object.method(for: selector), to: type), selector)
        }
        func new(_ type: AnyClass) -> AnyObject {
            (type as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue()
        }
        let middle = CGPoint(x: app.frame.midX, y: app.frame.midY)
        let blank = new(records)
        let (record, recordName) = call(blank, "initWithName:interfaceOrientation:", as: Record.self)
        let event = record(blank, recordName, "pinch", 1).takeUnretainedValue()
        for side in [-1.0, 1.0] {
            func place(_ share: Double) -> CGPoint { CGPoint(x: middle.x + side * 80 * share, y: middle.y + side * 183 * share) }
            let empty = new(paths)
            let (start, startName) = call(empty, "initForTouchAtPoint:offset:", as: Start.self)
            let path = start(empty, startName, place(1), 0).takeUnretainedValue()
            let (move, moveName) = call(path, "moveToPoint:atOffset:", as: Move.self)
            var from = 1.0, time = 0.1
            for share in shares {
                for step in 1...30 { move(path, moveName, place(from + (share - from) * Double(step) / 30), time + seconds * Double(step) / 30) }
                from = share
                time += seconds + 0.3
            }
            // Held still for a moment, so the release has no speed of its own.
            move(path, moveName, place(from), time)
            let (lift, liftName) = call(path, "liftUpAtOffset:", as: Lift.self)
            lift(path, liftName, time + 0.05)
            _ = event.perform(NSSelectorFromString("addPointerEventPath:"), with: path)
        }
        let (play, playName) = call(event, "synthesizeWithError:", as: Play.self)
        var error: NSError?
        XCTAssertTrue(play(event, playName, &error), "\(String(describing: error))")
    }

    /// Time to look, and for the recording.
    @MainActor private func settle(_ seconds: TimeInterval = 1.5) { _ = app.wait(for: .notRunning, timeout: seconds) }

    @MainActor
    func testAPinchLeavesOnlyABookFromAResult() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone has no zoom to pinch")
        let query = try XCTUnwrap(ProcessInfo.processInfo.environment["READER_PINCH_QUERY"], "the runner gives the query")
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(he)", "-activeLibraryBackend.v1", "sefaria"]
        app.launch()
        XCTAssertTrue(element("library-home").waitForExistence(timeout: 90))
        settle(3)

        // The library: the pinch does nothing.
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ויקרא")).firstMatch.tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 40))
        settle(3)
        try pinch([0.35])
        settle()
        XCTAssertTrue(back.isHittable, "a library book closed by a pinch")
        back.tap()
        settle(2.5)
        XCTAssertFalse(back.exists)

        // History: nothing either.
        app.buttons["היסטוריה"].firstMatch.tap()
        settle(2)
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "ויקרא")).firstMatch.tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 40))
        settle(3)
        try pinch([0.35])
        settle()
        XCTAssertTrue(back.isHittable, "a book from History closed by a pinch")
        back.tap()
        settle(2)

        // A search result.
        app.buttons["חיפוש"].firstMatch.tap()
        let field = element("global-search-query")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(query + "\n")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-row-"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 90))
        settle(3)
        let row = rows.element(boundBy: 1), id = row.identifier, place = row.frame
        row.tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 40))
        settle(3)
        try pinch([0.88])
        settle()
        XCTAssertTrue(back.isHittable, "a small pinch must return to the full page")
        try pinch([0.45, 0.95])
        settle()
        XCTAssertTrue(back.isHittable, "spreading the fingers again must return to the full page")
        try pinch([0.45])
        settle(2)
        XCTAssertFalse(back.exists, "the pinch must leave the reader")
        XCTAssertEqual(element(id).frame, place, "the results where they were left")

        // The same by the Back button, then the tab is still there from the library.
        element(id).tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 40))
        settle(3)
        back.tap()
        settle(2)
        XCTAssertEqual(element(id).frame, place)
        app.buttons["ספרייה"].firstMatch.tap()
        XCTAssertTrue(element("library-resume-reader").waitForExistence(timeout: 10), "the pinch closed the reader tab")
        element("library-resume-reader").tap()
        XCTAssertTrue(reader.waitForExistence(timeout: 20))
        settle(2)
        try pinch([0.35])
        settle()
        XCTAssertTrue(back.isHittable, "reopened from the library it is a book for study")
    }
}
