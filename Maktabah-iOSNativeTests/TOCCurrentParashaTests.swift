import XCTest
@testable import Maayanot

/// With the Parashot structure chosen, the contents open at the parasha of the open chapter. A parasha is a
/// range of verses, so it is not an ancestor of the chapter's reference and used not to be found at all.
final class TOCCurrentParashaTests: XCTestCase {
    private func node(_ id: Int, _ level: Int, _ address: String) -> FlattenedTOCItem {
        .init(id: id, title: "", level: level, locator: place(address))
    }

    private func place(_ address: String) -> TextLocator {
        .init(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus \(address)"))
    }

    func testAChapterFindsItsParasha() {
        let nodes = [node(1, 1, "1:1-6:1"), node(11, 2, "1:1-17"), node(2, 1, "6:2-9:35"),
                     node(5, 1, "18:1-20:23"), node(57, 2, "20:15-23"), node(6, 1, "21:1-24:18")]
        // Chapter 6 holds the end of Shemot and the start of Vaera: the one that begins there, so that
        // choosing Vaera shows Vaera. The parasha is found, not one of its aliyot.
        let expected: [(String, Int?)] = [("20", 5), ("6", 2), ("6:1", 1), ("5", 1), ("1", 1), ("9", 2), ("24", 6), ("30", nil)]
        for (address, id) in expected {
            XCTAssertEqual(TOCReadingLocationTracker.findMatchingNodeID(for: place(address), in: nodes), id, "Exodus \(address)")
        }
    }

    func testChaptersAreStillFoundByTheirReference() {
        let nodes = (1...40).map { node($0, 1, "\($0)") }
        XCTAssertEqual(TOCReadingLocationTracker.findMatchingNodeID(for: place("20"), in: nodes), 20)
        XCTAssertEqual(TOCReadingLocationTracker.findMatchingNodeID(for: place("2:5"), in: nodes), 2)
    }

    func testTalmudPagesAreOrderedByTheirSides() throws {
        let chapter = try XCTUnwrap(SefariaAddressRange("Berakhot 2a:1-13a:15"))
        XCTAssertTrue(chapter.overlaps(try XCTUnwrap(SefariaAddressRange("Berakhot 12b"))))
        XCTAssertFalse(chapter.overlaps(try XCTUnwrap(SefariaAddressRange("Berakhot 13b"))))
    }
}
