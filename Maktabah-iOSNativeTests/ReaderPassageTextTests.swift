import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// The long-press actions on a passage (docs/FORK_DECISIONS.md, "Four long-press actions").
final class ReaderPassageTextTests: XCTestCase {
    private let verse = "(א) בְּרֵאשִׁ֖ית בָּרָ֣א אֱלֹהִ֑ים אֵ֥ת הַשָּׁמַ֖יִם וְאֵ֥ת הָאָֽרֶץ׃"

    func testSearchDropsVowelsNumbersAndPunctuation() {
        XCTAssertEqual(ReaderPassageText.searchQuery(from: verse), "בראשית ברא אלהים את השמים ואת הארץ")
        XCTAssertEqual(ReaderPassageText.searchQuery(from: "ברא,\n(ב) והארץ {פ}"), "ברא והארץ")
    }

    /// Maqaf sits among the vowels; removing it with them would join two words.
    func testMaqafDividesWords() {
        XCTAssertEqual(ReaderPassageText.searchQuery(from: "עַל־פְּנֵ֣י ׀ תְה֑וֹם"), "על פני תהום")
    }

    func testAbbreviationsStayAndQuotationMarksGo() {
        XCTAssertEqual(ReaderPassageText.searchQuery(from: "\"אמר ר' יוחנן\""), "אמר ר' יוחנן")
        XCTAssertEqual(ReaderPassageText.searchQuery(from: "כתב רמב״ם"), "כתב רמב״ם")
        // A short word in parentheses inside the passage is text, not a number.
        XCTAssertEqual(ReaderPassageText.searchQuery(from: "ואמר (כי) טוב"), "ואמר כי טוב")
    }

    func testNothingToSearchInMarksOrAWholePassage() {
        XCTAssertNil(ReaderPassageText.searchQuery(from: " ׃ — "))
        let limit = ReaderPassageText.maximumSearchWords
        XCTAssertNotNil(ReaderPassageText.searchQuery(from: Array(repeating: "מילה", count: limit).joined(separator: " ")))
        XCTAssertNil(ReaderPassageText.searchQuery(from: Array(repeating: "מילה", count: limit + 1).joined(separator: " ")))
    }

    func testOnlyANumberThatOpensTheVerseIsOne() throws {
        let range = try XCTUnwrap(ReaderPassageText.openingNumber(in: verse))
        XCTAssertEqual((verse as NSString).substring(with: range), "(א)")
        for number in ["(טו) ויאמר", "(קי״ט) ויאמר", "(ב׳) ויאמר"] {
            XCTAssertNotNil(ReaderPassageText.openingNumber(in: number), number)
        }
        for text in ["בראשית (א) ברא", "(בראשית) ברא", "ברא", ""] {
            XCTAssertNil(ReaderPassageText.openingNumber(in: text), text)
        }
    }

    func testACopiedVerseNamesItsSourceOnce() {
        let text = ReaderPassageText.withoutOpeningNumber("(א) בראשית ברא ")
        XCTAssertEqual(ReaderPassageText.quotation(text, source: "בראשית א, א"), "בראשית ברא\n(בראשית א, א)")
        XCTAssertEqual(ReaderPassageText.quotation("ברא", source: ""), "ברא")
        XCTAssertEqual(ReaderPassageText.sourceName(citation: "— בראשית, א"), "בראשית, א")
    }
}

/// The number inside Otzaria's text is the only place its verse menu opens from.
@MainActor
final class StudyVerseNumberMenuTests: XCTestCase {
    func testOnlyTheNumberIsAnItemThatOpensTheMenu() throws {
        let text = "(א) בראשית ברא"
        let number = try XCTUnwrap(ReaderPassageText.openingNumber(in: text))
        let locator = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(1))
        let block = LibraryStudyTextBlock(text: text, locator: locator, numberRange: number,
                                          numberMenu: { UIMenu(children: [UIAction(title: "x") { _ in }]) })
        let host = UIHostingControllerProbe(block)
        let view = try XCTUnwrap(host.textView)
        var tagged: [String] = []
        view.textStorage.enumerateAttribute(.textItemTag, in: NSRange(location: 0, length: view.textStorage.length)) { value, range, _ in
            if value != nil { tagged.append((view.textStorage.string as NSString).substring(with: range)) }
        }
        XCTAssertEqual(tagged, ["(א)"])
    }
}

@MainActor
private struct UIHostingControllerProbe {
    private let window: UIWindow
    init(_ view: LibraryStudyTextBlock) {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 300))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()
    }
    var textView: UITextView? { Self.find(in: window) }
    private static func find(in view: UIView) -> UITextView? {
        (view as? UITextView) ?? view.subviews.lazy.compactMap { find(in: $0) }.first
    }
}
