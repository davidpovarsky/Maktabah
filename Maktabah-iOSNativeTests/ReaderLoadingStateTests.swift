import XCTest
@testable import Maayanot

/// The page's three states while a book loads (FORK_DECISIONS: reader loading state).
final class ReaderLoadingStateTests: XCTestCase {
    func testEmptyPageWaitsTextShowsAndFailureOffersRetry() {
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .idle), .waiting)
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .loading), .waiting)
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: false, state: .loaded), .text)
        // The failed load also writes its message into the page text; the failure must still win.
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: false, state: .error("offline")), .failed("offline"))
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .error("x"), bookIsMissing: true), .missingBook)
        // The book came back and is loading: the notice makes way.
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .loading, bookIsMissing: true), .waiting)
    }

    func testSpinnerWaitsLongEnoughNotToFlash() {
        XCTAssertEqual(ReaderLoadingOverlay.spinnerDelay, .milliseconds(300))
    }
}
