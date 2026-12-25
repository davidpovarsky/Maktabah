import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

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

    /// The page gives every line with these marks; without them here, the number
    /// was found in the tests and never in the app.
    func testTheReadersDirectionMarksHideNothingAndAreNotCopied() throws {
        let line = "\u{202B}\(verse)\u{202C}"
        let range = try XCTUnwrap(ReaderPassageText.openingNumber(in: line))
        XCTAssertEqual((line as NSString).substring(with: range), "(א)")
        XCTAssertEqual(ReaderPassageText.quotation(ReaderPassageText.withoutOpeningNumber("\u{202B}(א) ברא\u{202C}"), source: "בראשית א, א"),
                       "ברא\n(בראשית א, א)")
        XCTAssertEqual(ReaderPassageText.composerText("\u{202B}ברא\u{202C}", source: ""), "> ברא")
        XCTAssertEqual(ReaderPassageText.searchQuery(from: line), ReaderPassageText.searchQuery(from: verse))
    }

    func testACopiedVerseNamesItsSourceOnce() {
        let text = ReaderPassageText.withoutOpeningNumber("(א) בראשית ברא ")
        XCTAssertEqual(ReaderPassageText.quotation(text, source: "בראשית א, א"), "בראשית ברא\n(בראשית א, א)")
        XCTAssertEqual(ReaderPassageText.quotation("ברא", source: ""), "ברא")
        XCTAssertEqual(ReaderPassageText.sourceName(citation: "— בראשית, א"), "בראשית, א")
    }

    /// Copying from verse 2 used to name verse 1, where the page had opened.
    func testWordsNameTheVerseTheyWereChosenFrom() throws {
        func model(_ names: [String?]) -> LibraryReaderRenderModel {
            let first = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(1))
            let segments = names.enumerated().map { index, name in
                LibraryTextSegment(locator: .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(index + 1)),
                                   heRef: name, primaryText: "מילים \(index)", translation: nil)
            }
            return LibraryReaderRenderModel(section: .init(locator: first, displayRef: "בראשית, א, א", heRef: "בראשית, א, א",
                segments: segments, previous: nil, next: nil, versions: [], links: [], origin: .offline), preferredMode: .source)
        }
        let page = model([nil, "בראשית, א, א", "בראשית, א, ב", "בראשית, ב, א"])
        let lines = page.renderedSegments.map(\.range)
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(page.sourceName(of: NSRange(location: lines[2].location + 1, length: 2), hebrew: true), "בראשית, א, ב")
        XCTAssertEqual(page.sourceName(of: NSUnionRange(lines[1], lines[2]), hebrew: true), "בראשית, א, א–ב")
        XCTAssertEqual(page.sourceName(of: NSUnionRange(lines[2], lines[3]), hebrew: true), "בראשית, א, ב – בראשית, ב, א")
        // A heading has no reference of its own; the caller falls back to the section's.
        XCTAssertNil(page.sourceName(of: lines[0], hebrew: true))
    }
}

/// The number inside Otzaria's text is the only place its verse menu opens from.
@MainActor
final class StudyVerseNumberMenuTests: XCTestCase {
    func testOnlyTheNumberIsAnItemThatOpensTheMenu() throws {
        let text = "\u{202B}(א) בראשית ברא\u{202C}"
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
