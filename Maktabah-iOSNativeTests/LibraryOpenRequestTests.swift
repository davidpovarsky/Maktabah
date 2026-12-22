import XCTest
@testable import Maktabah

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
}
