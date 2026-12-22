import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// The iPhone library search shows the exact place for typed text in one row:
/// looking, then the place, "not found" or "could not check". The row used to
/// stay blank because its idle state had no view for the lookup to start from.
@MainActor
final class LibraryPassageLookupRowTests: XCTestCase {
    func testTypedPlaceStartsALookupThatIsShown() async throws {
        XCTAssertTrue(LibraryPassageMatch.mayNamePassage("שמות כ"))
        XCTAssertTrue(LibraryPassageMatch.mayNamePassage("בראשית א ה"))

        let host = UIHostingController(rootView: LibraryPassageLookupRow(query: "שמות כ", manager: iOSNavigationManager()))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var height: CGFloat = 0
        for _ in 0..<20 where height == 0 {
            try await Task.sleep(for: .milliseconds(100))
            height = host.sizeThatFits(in: CGSize(width: 390, height: 200)).height
        }
        XCTAssertGreaterThan(height, 0, "a typed place must show at least the looking row")
    }

    func testEveryFinishedLookupHasAnEnding() {
        typealias Row = LibraryPassageLookupRow
        XCTAssertEqual(Row.ending(for: .init(matches: [], couldNotCheck: false)), .notFound)
        XCTAssertEqual(Row.ending(for: .init(matches: [], couldNotCheck: true)), .couldNotCheck)
        let book = BooksData(id: -31, title: "Exodus",
                             backendLocator: TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus 20")))
        let match = LibraryPassageMatch(query: "שמות כ", locator: book.backendLocator!, book: book, detail: nil)
        XCTAssertEqual(Row.ending(for: .init(matches: [match], couldNotCheck: false)), .found)
        XCTAssertEqual(Row.ending(for: .init(matches: [match], couldNotCheck: true)), .found)
    }
}
