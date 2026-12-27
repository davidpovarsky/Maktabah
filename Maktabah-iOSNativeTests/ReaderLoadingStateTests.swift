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
            reader.contentText = ReaderViewModel.failureText(error)
            reader.noteSavedBookFailure(error)
            reader.state = .error(ReaderViewModel.failureText(error))
        }
        reader.unopenedTab = .init(session: .init(bookId: -9100, bookTitle: "Test Book Gone"), bookIsMissing: false)

        fail(LibraryBackendError.httpStatus(404))
        XCTAssertEqual(phase(), .waiting)
        XCTAssertTrue(reader.savedBookNeedsLookup)

        reader.unopenedTab?.wasLookedFor = true // the library has the book, so the failure is shown
        let words = ReaderViewModel.failureText(LibraryBackendError.httpStatus(404))
        XCTAssertEqual(phase(), .failed(words))
        XCTAssertFalse(words.contains("404"), words)
        XCTAssertFalse(reader.savedBookNeedsLookup)

        // A second try that fails is looked into again.
        fail(LibraryBackendError.httpStatus(404))
        XCTAssertEqual(phase(), .waiting)
        reader.unopenedTab?.bookIsMissing = true
        XCTAssertEqual(phase(), .missingBook)
    }

    @MainActor
    func testNoConnectionIsSaidAtOnce() {
        let lost = URLError(.notConnectedToInternet)
        // The second is what the online library really reports; the page went on loading for it.
        for offline in [lost, SefariaHTTPClient.userFacing(lost)] {
            let reader = ReaderViewModel()
            reader.unopenedTab = .init(session: .init(bookId: -9100, bookTitle: "Test Book Gone"), bookIsMissing: false)
            reader.noteSavedBookFailure(offline)
            reader.state = .error(ReaderViewModel.failureText(offline))
            XCTAssertEqual(ReaderLoadingPhase.of(contentIsEmpty: false, state: reader.state, savedTab: reader.unopenedTab),
                           .failed(offline.localizedDescription))
            XCTAssertTrue(reader.savedBookNeedsLookup, "A cached list can still show that the book is gone")
        }
    }

    /// The page showed "[READY_TIMEOUT] Timed out waiting for Sefaria JS runtime…" to the learner.
    @MainActor
    func testAFailureOfTheEmbeddedLibraryIsSaidInPlainWords() {
        for code in ["READY_TIMEOUT", "TIMEOUT", "RPC_ERROR"] {
            let error = SefariaRPCError(code: code, message: "Return to Nav")
            let words = ReaderViewModel.failureText(error)
            XCTAssertFalse(words.contains(code), words)
            XCTAssertFalse(words.contains(error.message), words)
            XCTAssertFalse(words.isEmpty)
        }
    }

    /// The app stopped when the last reference to a book's contents went away on another thread.
    @MainActor
    func testTheContentsCanBeReleasedOffTheMainThread() async {
        final class Holder: @unchecked Sendable {
            var contents: BookTOCViewModel?
            init(_ contents: BookTOCViewModel) { self.contents = contents }
        }
        let holder = Holder(BookTOCViewModel(connFactory: { BookConnection() }))
        weak var released = holder.contents
        XCTAssertNotNil(released)
        await Task.detached { holder.contents = nil }.value
        XCTAssertNil(released)
    }

    func testSpinnerWaitsLongEnoughNotToFlash() {
        XCTAssertEqual(ReaderLoadingOverlay.spinnerDelay, .milliseconds(300))
    }
}
