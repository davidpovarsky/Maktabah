import XCTest
@testable import Maayanot

/// Item 6 of the 2026-12-21 round. The search engines give terms in base letters
/// ("לרעכ"); a highlight must still cover the whole word with its final letter
/// ("לרעך"), and a line without a reference of its own must not be named by its
/// raw line number ("סנהדרין 8625").
final class ZayitHighlightPlaceTests: XCTestCase {
    func testBaseLetterTermsHighlightWholeWordsWithFinalLetters() {
        let text = "ואהבת לרעך כמוך אני ה׳"
        let ranges = text.findHebrewMatchingRanges(keywords: [], matchedTerms: ["לרעכ", "כמוכ"])
        let words = ranges.map { (text as NSString).substring(with: $0) }
        XCTAssertEqual(words, ["לרעך", "כמוך"])
    }

    func testEveryFinalLetterMatchesItsPlainForm() {
        // ם/ן/ץ/ף/ך against מ/נ/צ/פ/כ.
        for (word, plain) in [("שלום", "שלומ"), ("אמן", "אמנ"), ("ארץ", "ארצ"), ("כסף", "כספ"), ("מלך", "מלכ")] {
            let text = "לפני \(word) אחרי"
            let ranges = text.findHebrewMatchingRanges(keywords: [], matchedTerms: [plain])
            XCTAssertEqual(ranges.map { (text as NSString).substring(with: $0) }, [word], "\(plain) should mark \(word)")
        }
    }

    /// An engine term marks whole words; "כמו" is not half of "כמוך".
    func testEngineTermDoesNotMarkPartOfALongerWord() {
        let text = "כמוך כמו"
        let ranges = text.findHebrewMatchingRanges(keywords: [], matchedTerms: ["כמו"])
        XCTAssertEqual(ranges.map { (text as NSString).substring(with: $0) }, ["כמו"])
    }

    func testRawLineNumberIsNeverShownAsAPlace() {
        // With no heading for the line (or no library), the book's name stands
        // for the place, not "title + line number".
        let place = OtzariaMaayanotBridge.shared.readableReference("סנהדרין 8625", title: "סנהדרין",
                                                                    bookID: 999_999, lineIndex: 8624)
        XCTAssertEqual(place, "סנהדרין")
        XCTAssertEqual(OtzariaMaayanotBridge.shared.readableReference("סנהדרין לב, א", title: "סנהדרין",
                                                                       bookID: 999_999, lineIndex: 8624),
                       "סנהדרין לב, א")
    }
}
