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
        let gone = UnopenedSavedTab(session: .init(bookId: -9100, bookTitle: "Test Book Gone"), bookIsMissing: true)
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .error("x"), savedTab: gone), .missingBook)
        // The book came back and is loading: the notice makes way.
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: true, state: .loading, savedTab: gone), .waiting)
    }

    /// The server's answer about a missing book ("HTTP 404") used to show for seconds before the right notice.
    @MainActor
    func testASavedBookKeepsLoadingUntilItIsKnownWhetherItIsMissing() {
        let reader = ReaderViewModel()
        func phase() -> ReaderLoadingPhase {
            .of(contentIsEmpty: reader.contentText.isEmpty, state: reader.state, savedTab: reader.unopenedTab)
        }
        func fail(_ error: any Error) {
            reader.contentText = error.localizedDescription
            reader.noteSavedBookFailure(error)
            reader.state = .error(error.localizedDescription)
        }
        reader.unopenedTab = .init(session: .init(bookId: -9100, bookTitle: "Test Book Gone"), bookIsMissing: false)

        fail(LibraryBackendError.httpStatus(404))
        XCTAssertEqual(phase(), .waiting)
        XCTAssertTrue(reader.savedBookNeedsLookup)

        reader.unopenedTab?.wasLookedFor = true // the library has the book, so the failure is shown
        XCTAssertEqual(phase(), .failed(LibraryBackendError.httpStatus(404).localizedDescription))
        XCTAssertFalse(reader.savedBookNeedsLookup)
        XCTAssertFalse(LibraryBackendError.httpStatus(404).localizedDescription.contains("404"))

        // A second try that fails is looked into again.
        fail(LibraryBackendError.httpStatus(404))
        XCTAssertEqual(phase(), .waiting)
        reader.unopenedTab?.bookIsMissing = true
        XCTAssertEqual(phase(), .missingBook)
    }

    @MainActor
    func testNoConnectionIsSaidAtOnce() {
        let reader = ReaderViewModel()
        reader.unopenedTab = .init(session: .init(bookId: -9100, bookTitle: "Test Book Gone"), bookIsMissing: false)
        let offline = URLError(.notConnectedToInternet)
        reader.noteSavedBookFailure(offline)
        reader.state = .error(offline.localizedDescription)
        XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: false, state: reader.state, savedTab: reader.unopenedTab),
                       .failed(offline.localizedDescription))
        XCTAssertTrue(reader.savedBookNeedsLookup, "A cached list can still show that the book is gone")
    }

    func testSpinnerWaitsLongEnoughNotToFlash() {
        XCTAssertEqual(ReaderLoadingOverlay.spinnerDelay, .milliseconds(300))
    }
}
