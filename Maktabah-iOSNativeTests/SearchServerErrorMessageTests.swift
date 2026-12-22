import XCTest
@testable import Maktabah

/// A failed online search tells the reader in plain words, without a status code, when Sefaria's server
/// fails (5xx, after the client's own retry). Other statuses keep their exact message.
final class SearchServerErrorMessageTests: XCTestCase {
    func testServerFaultsAreSaidInPlainWords() {
        for status in [500, 502, 503] {
            let message = LibraryBackendError.httpStatus(status).localizedDescription
            XCTAssertFalse(message.contains("HTTP"), message)
            XCTAssertFalse(message.contains(String(status)), message)
        }
        XCTAssertTrue(LibraryBackendError.httpStatus(404).localizedDescription.contains("404"))
    }
}
