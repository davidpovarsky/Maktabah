import XCTest
@testable import Maayanot

/// A book chosen on the shelf must be the open tab as soon as the tap returns.
/// When the open went through a Task it waited for a free main actor, which
/// right after launch took seconds, and the tap looked lost.
@MainActor
final class LibraryOpenRequestTests: XCTestCase {
    func testShelfBookIsOpenWhenTheTapReturns() {
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true
        let book = BooksData(id: -21, title: "Exodus",
                             backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus 1")))
        let token = manager.readerOpenRequestToken

        manager.openBook(book)

        XCTAssertNotEqual(manager.readerOpenRequestToken, token)
        XCTAssertEqual(manager.activeTab?.book.id, book.id, "the request and the open tab must arrive together")
        XCTAssertEqual(manager.selectedBook?.id, book.id)
    }

    /// The card of a recent book named chapter 20 while its restored tab stood
    /// at chapter 1, and the reader opened at chapter 1.
    func testRecentCardOpensAtThePlaceItNames() {
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true
        manager.openBook(exodus(1))
        manager.activeTab?.viewModel.readerState.currentLocator = exodus(1).backendLocator

        manager.libraryViewModel.continueReading(exodus(20), using: manager)

        XCTAssertEqual(manager.openTabs.count, 1)
        XCTAssertEqual(manager.activeTab?.viewModel.currentDestination?.sectionLocator, exodus(20).backendLocator)
    }

    /// A second result in an open book showed the old place first, and moved when the new text came.
    func testAnotherPlaceInAnOpenBookDoesNotShowTheOldOneFirst() throws {
        let chapter = try XCTUnwrap(exodus(20).backendLocator)
        let contentID = try LegacyIdentityRegistry.shared.id(for: chapter)
        for isInsideTheReader in [false, true] {
            let manager = iOSNavigationManager()
            manager.temporaryLibrarySession = true
            defer { BackendCoordinator.shared.removeSwitchParticipant(manager) }
            manager.openBook(exodus(1))
            let reader = try XCTUnwrap(manager.activeTab?.viewModel)
            reader.backendLoadTask?.cancel()
            reader.contentText = "old place"
            reader.backendSection = LibraryTextSection(locator: try XCTUnwrap(exodus(1).backendLocator), displayRef: "Exodus 1",
                heRef: nil, segments: [], previous: nil, next: nil, versions: [], links: [], origin: .offline)
            reader.state = .loaded
            manager.isReaderOnScreen = isInsideTheReader

            manager.openBook(exodus(1), initialContentId: contentID)

            XCTAssertEqual(manager.openTabs.count, 1)
            XCTAssertEqual(reader.currentDestination?.sectionLocator, chapter)
            XCTAssertEqual(reader.contentText, isInsideTheReader ? "old place" : "")
            XCTAssertEqual(reader.backendSection == nil, !isInsideTheReader, "the bar must not name the old place")
            reader.backendLoadTask?.cancel()
        }
    }

    /// Loading a restored place is not a new reading; what follows it is, or
    /// the card would keep naming an old place.
    func testRestoredTabRecordsReadingAfterItsPlaceLoaded() {
        let reader = ReaderViewModel(book: exodus(1))
        reader.recordHistory = false
        reader.recordsHistoryOnceRestored = true

        reader.updateContentState(with: BookContent(id: 1, nash: ""))

        XCTAssertTrue(reader.recordHistory)
        XCTAssertFalse(reader.recordsHistoryOnceRestored)
    }

    private func exodus(_ chapter: Int) -> BooksData {
        BooksData(id: -21, title: "Exodus", backendLocator: TextLocator(
            backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus \(chapter)")))
    }
}
