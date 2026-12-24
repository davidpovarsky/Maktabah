import XCTest
@testable import Maktabah

/// The original Maktabah writes numbers in Arabic digits. Peninei Halakhah, Prayer 15:11 ends "ט, 10" in the
/// source and read "ט, ١٠" in the reader.
final class BookTextDigitsTests: XCTestCase {
    func testHebrewAndEnglishKeepTheDigitsOfTheSource() {
        for text in ["עיין לעיל יב, ט, 10).", "See above 12:9, 10.", "כרך 2 (Vilna 1880)", "10. דין הקורא",
                     // One quoted Arabic word does not make the page Arabic.
                     "בערבית כתאב (كتاب), עמוד 10", "The word كتاب is on page 10"] {
            XCTAssertEqual(text.convertToArabicDigits(), text)
            XCTAssertEqual(text.convertToArabicDigits(isMultilingual: true), text)
        }
    }

    func testAnArabicBookKeepsItsArabicDigits() {
        XCTAssertEqual("الصفحة 10".convertToArabicDigits(), "الصفحة ١٠")
        XCTAssertEqual("<span data-type=\"title\">باب 7</span>".convertToArabicDigits(),
                       "<span data-type=\"title\">باب ٧</span>")
    }

    func testANumberAloneFollowsTheAppLanguage() {
        XCTAssertFalse("10".takesArabicDigits(appLanguage: "he"))
        XCTAssertFalse("10".takesArabicDigits(appLanguage: "en"))
        XCTAssertFalse("10".takesArabicDigits(appLanguage: nil))
        XCTAssertTrue("10".takesArabicDigits(appLanguage: "ar"))
    }

    func testASearchedNumberIsWrittenAsInTheTextItIsLookedForIn() {
        XCTAssertEqual("10".convertToArabicDigits(asIn: "ט, 10"), "10")
        XCTAssertEqual("10".convertToArabicDigits(asIn: "الصفحة 10"), "١٠")
    }
}
