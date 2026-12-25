import XCTest
@testable import Maayanot

/// FORK_DECISIONS, "One colour for each searched word in the reader".
final class SearchMarkColorTests: XCTestCase {
    private func colours(_ found: [String], _ searched: [String]) -> [Int] {
        SearchMarkColorOrder.indexes(of: found, searched: searched)
    }

    func testEveryFindOfAWordHasItsColour() {
        XCTAssertEqual(colours(["תפילין", "תפילין", "מצוות", "תפילין", "מצוות"], ["תפילין", "מצוות"]), [0, 0, 1, 0, 1])
    }

    func testTheFirstTypedWordIsFirstWhereverItIsFound() {
        XCTAssertEqual(colours(["מצוות", "תפילין"], ["תפילין", "מצוות"]), [1, 0])
    }

    func testAnotherFormHasTheColourOfItsWord() {
        // Vowel points, prefixes, endings, and a final letter written plain by the engine.
        XCTAssertEqual(colours(["תפיליו", "וּבְמִצְווֹת", "התפילין", "מצוה"], ["תפילינ", "מצוות"]), [0, 1, 0, 1])
    }

    func testOneSearchedWordIsAlwaysTheFirstColour() {
        XCTAssertEqual(colours(["הולכים", "הלך", ""], ["הלך"]), [0, 0, 0])
        XCTAssertEqual(colours(["שמע"], []), [0])
    }

    func testEnglishIgnoresCase() {
        XCTAssertEqual(colours(["Prayer", "prayers", "SHEMA"], ["shema", "prayer"]), [1, 1, 0])
    }

    #if canImport(UIKit)
    func testTheReaderMarksAWordInOneColour() {
        let text = NSMutableAttributedString(string: "מצוות תפילין, ובלא תפילין אין מצוות")
        let ranges = text.highlightSearchText(searchText: "", mode: nil, baseColor: .highlightText,
                                              highlightTerms: ["מצוות", "תפילינ"], colorsFollow: "תפילין מצוות")
        let marks = ranges.map { text.attribute(.backgroundColor, at: $0.location, effectiveRange: nil) as? UIColor }
        XCTAssertEqual(marks.count, 4)
        XCTAssertEqual(marks[1], .highlightText)
        XCTAssertEqual(marks[1], marks[2])
        XCTAssertEqual(marks[0], marks[3])
        XCTAssertNotEqual(marks[0], marks[1])
    }
    #endif
}
