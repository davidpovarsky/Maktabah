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

    /// While text is typed the screen always shows something: the library loading,
    /// the lookup, or "not found" when neither a book nor a place matches.
    func testTypedTextNeverLeavesTheScreenEmpty() {
        typealias Row = LibraryPassageLookupRow
        XCTAssertEqual(Row.shown(query: "", libraryLoading: true, listIsEmpty: true, lookup: .idle), .nothing)
        // First install: the catalogue arrives after the text was typed.
        XCTAssertEqual(Row.shown(query: "בראשית א ה", libraryLoading: true, listIsEmpty: true, lookup: .idle), .libraryLoading)
        XCTAssertEqual(Row.shown(query: "בראשית א ה", libraryLoading: false, listIsEmpty: false, lookup: .looking), .lookup)
        // Nonsense, with or without a space, once the library has loaded.
        XCTAssertEqual(Row.shown(query: "קשקשזזזפפ", libraryLoading: false, listIsEmpty: true, lookup: .idle), .nothingFound)
        XCTAssertEqual(Row.shown(query: "קשקש זזז", libraryLoading: false, listIsEmpty: true, lookup: .notFound), .nothingFound)
        // Books matched: the list shows them; a place that was not found still says so.
        XCTAssertEqual(Row.shown(query: "שמות", libraryLoading: false, listIsEmpty: false, lookup: .idle), .nothing)
        XCTAssertEqual(Row.shown(query: "שמות קקק", libraryLoading: false, listIsEmpty: false, lookup: .notFound), .lookup)
    }

    /// The row that waited for the catalogue shows the loading text, and asks again
    /// with the same text when the catalogue has loaded: it then shows the lookup.
    func testLookupStartsAgainWhenTheCatalogueHasLoaded() async throws {
        let manager = iOSNavigationManager()
        let host = UIHostingController(rootView: LibraryPassageLookupRow(query: "שמות כ", manager: manager,
                                                                         libraryLoading: true, listIsEmpty: true))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertGreaterThan(host.sizeThatFits(in: CGSize(width: 390, height: 300)).height, 0, "loading must be shown")

        host.rootView = LibraryPassageLookupRow(query: "שמות כ", manager: manager, libraryLoading: false, listIsEmpty: true)
        var height: CGFloat = 0
        for _ in 0..<20 where height == 0 {
            try await Task.sleep(for: .milliseconds(100))
            height = host.sizeThatFits(in: CGSize(width: 390, height: 300)).height
        }
        XCTAssertGreaterThan(height, 0, "after loading, the same text must be looked up without new typing")
    }

    /// The app case of app 5: the lookup never answers, and the list around the row keeps redrawing while
    /// it waits. The row must still end in "could not check" (not "looking" for good), and redrawing must
    /// not restart the lookup.
    func testALookupThatNeverAnswersEndsInCouldNotCheckWhileTheListRedraws() async throws {
        typealias Row = LibraryPassageLookupRow
        let saved = (Row.lookup, Row.lookupLimit, Row.retryDelay)
        let calls = CallCount()
        var states: [Row.Lookup] = []
        Row.lookup = { _ in
            calls.add()
            // Never answers and ignores cancellation, like a session that is never ready.
            await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
            return .init()
        }
        Row.lookupLimit = .milliseconds(500)
        Row.retryDelay = .milliseconds(100)
        Row.stateObserver = { states.append($0) }
        defer { (Row.lookup, Row.lookupLimit, Row.retryDelay) = saved; Row.stateObserver = nil }

        let manager = iOSNavigationManager()
        let host = UIHostingController(rootView: Row(query: "שמות כ", manager: manager, libraryLoading: false, listIsEmpty: true))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for step in 0..<40 where states.last != .couldNotCheck {
            try await Task.sleep(for: .milliseconds(100))
            // The list's filtered state changes while the lookup waits.
            host.rootView = Row(query: "שמות כ", manager: manager, libraryLoading: false, listIsEmpty: step % 2 == 0)
        }
        XCTAssertEqual(states.last, .couldNotCheck, "states: \(states)")
        XCTAssertEqual(calls.value, 3, "one lookup and two retries, not restarted by redraws")
    }
}

private final class CallCount: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.lock(); count += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}
