import XCTest
import SwiftUI
@testable import Maktabah

/// The found line of a search result is the same words folded and open, so its
/// row keeps its height (docs/FORK_DECISIONS.md, "Search cards open in
/// rows"). An open place shows what the line leaves out in the rows above and
/// below it.
@MainActor
final class SearchFoundLineSplitTests: XCTestCase {
    private func line(_ before: String, _ word: String, _ after: String) -> AttributedString {
        AttributedString(before) + SearchMatchStyle.marked(word) + AttributedString(after)
    }

    func testTheThreePartsAreTheWholeLine() {
        let before = String(repeating: "מילה ", count: 40)
        let after = String(repeating: " עוד מילה", count: 60)
        let whole = line(before, "ואהבת", after)
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 60, charactersShown: 120)
        let joined = String(parts.start.characters) + String(parts.shown.characters) + " " + String(parts.rest.characters)
        XCTAssertEqual(joined.split(whereSeparator: \.isWhitespace), String(whole.characters).split(whereSeparator: \.isWhitespace))
        XCTAssertFalse(parts.start.characters.isEmpty)
        XCTAssertFalse(parts.rest.characters.isEmpty)
    }

    func testTheShownPartStartsShortlyBeforeTheFoundWordAndKeepsIt() {
        let whole = line(String(repeating: "מילה ", count: 40), "ואהבת", String(repeating: " עוד", count: 80))
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 60, charactersShown: 120)
        let shown = String(parts.shown.characters)
        XCTAssertTrue(shown.contains("ואהבת"))
        XCTAssertLessThanOrEqual(shown.components(separatedBy: "ואהבת")[0].count, 60)
        XCTAssertLessThanOrEqual(shown.count, 120)
        XCTAssertFalse(shown.hasSuffix(" "))
    }

    func testAShortLineIsShownWhole() {
        let whole = line("ר׳ עקיבא אומר: ", "ואהבת לרעך כמוך", ", זה כלל גדול בתורה.")
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 60, charactersShown: 120)
        XCTAssertTrue(parts.start.characters.isEmpty)
        XCTAssertTrue(parts.rest.characters.isEmpty)
        XCTAssertEqual(String(parts.shown.characters), String(whole.characters))
    }

    /// Pirkei Avot 2:16 in the Kaufmann edition is printed in short lines (seen in build 13).
    func testAVerseInShortLinesBecomesOneLineAndKeepsItsMark() {
        let whole = SearchMatchStyle.singleSpaced(line("הוא היה אומר: \nלא עליך מלאכה לגמר, \nאם למדת ", "תורה", " הרבה, \nנאמן.\n"))
        XCTAssertEqual(String(whole.characters), "הוא היה אומר: לא עליך מלאכה לגמר, אם למדת תורה הרבה, נאמן.")
        let marks = whole.runs.filter { $0.swiftUI.backgroundColor != nil }.map { String(whole.characters[$0.range]) }
        XCTAssertEqual(marks, ["תורה"])
    }

    func testSpacesBetweenPiecesStayOutsideTheMark() {
        XCTAssertEqual(SearchFoundLineText.singleSpaced(["\n א  ", "ב", "\n", " ג", " \n"]), ["א ", "ב", " ", "ג", ""])
        XCTAssertEqual(SearchFoundLineText.singleSpaced([" ", "\n"]), ["", ""])
    }

    // Bava Metzia 59b, as the search index and the book have it (seen in build 13).
    private let indexed = (before: "עמד רבי יהושע על רגליו ואמר לא בשמים היא מאי לא בשמים היא אמר רבי ירמיה שכבר נתנה ",
                           after: " מהר סיני אין אנו משגיחין בבת קול שכבר כתבת בהר סיני בתורה אחרי רבים להטות")
    private let book = (before: "עמד רבי יהושע על רגליו ואמר (דברים ל, יב) לא בשמים היא מאי לא בשמים היא אמר רבי ירמיה שכבר נתנה ",
                        after: " מהר סיני אין אנו משגיחין בבת קול שכבר כתבת בהר סיני בתורה (שמות כג, ב) אחרי רבים להטות")

    private func content(loaded: Bool, isExpanded: Bool, awaitsText: Bool = false) -> SearchResultCardContent {
        let snippet = MaktabahSearchSnippetFormatter.formatSnippet(indexed.before + "<b>תורה</b>" + indexed.after).attributedString
        let segment = SearchPreviewSegment(id: "line", primary: .init(
            text: line(book.before, "תורה", book.after), isRTL: true, hasMarks: true), translation: nil, isMatch: true)
        let item = SearchResultItem(archive: "Sefaria", tableName: "t", bookId: 1, bookTitle: "בבא מציעא", page: 0, part: 0,
                                    attributedText: snippet)
        return SearchResultCardContent(segments: loaded ? [segment] : [], readerMode: .source, item: item, snippet: snippet,
                                       isExpanded: isExpanded, awaitsText: awaitsText, charactersBeforeMatch: 60, charactersShown: 100)
    }

    private func string(_ line: SearchResultCardContent.Line?) -> String { line.map { String($0.text.characters) } ?? "" }

    func testTheFoldedTextIsTheSameBeforeAndAfterThePlaceWasOpened() {
        let before = content(loaded: false, isExpanded: false), after = content(loaded: true, isExpanded: false)
        XCTAssertEqual(before.found?.text, after.found?.text)
        XCTAssertTrue(string(after.found).hasPrefix("… "))
        // The opening itself changes nothing in the found row; the book's line comes when it has loaded.
        XCTAssertEqual(content(loaded: false, isExpanded: true, awaitsText: true).found?.text, before.found?.text)
    }

    func testTheOpenPiecesAreTheBooksLineAndKeepItsReferencesWhole() {
        let open = content(loaded: true, isExpanded: true)
        let pieces = [string(open.before.last), string(open.found), string(open.foundRest)]
        XCTAssertEqual(pieces.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " "),
                       book.before + "תורה" + book.after)
        for piece in pieces { XCTAssertEqual(piece.filter { $0 == "(" }.count, piece.filter { $0 == ")" }.count, piece) }
        XCTAssertFalse(pieces.joined().contains("…"))
    }

    func testASnippetDoesNotStartOrEndInsideAReference() {
        // 14 characters before the found word fall inside "(דברים ל, יב)", 24 characters end inside "(שמות כג, ב)".
        let whole = line("עמד ואמר (דברים ל, יב) לא בשמים ", "תורה", " מסיני (שמות כג, ב) אחרי רבים להטות")
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 14, charactersShown: 24)
        XCTAssertEqual(String(parts.shown.characters), "לא בשמים תורה מסיני")
        // The engine's own fragment can begin inside one.
        let cut = SearchMatchStyle.split(line("יב) לא בשמים ", "תורה", ""), charactersBeforeMatch: 60, charactersShown: 100)
        XCTAssertEqual(String(cut.shown.characters), "לא בשמים תורה")
    }

    func testAnotherWordingHasNoPlaceInTheBooksLine() {
        XCTAssertNil(SearchMatchStyle.split(line("אמר רבי ", "תורה", ""), around: AttributedString("דבר אחר")))
        // Vowel points and punctuation do not count.
        let parts = SearchMatchStyle.split(line("אָמַר: ", "תּוֹרָה", ", סוף"), around: AttributedString("אמר תורה"))
        XCTAssertEqual(parts.map { String($0.shown.characters) }, "אָמַר: תּוֹרָה,")
    }

    func testAFoundWordBeyondTheBudgetIsStillShown() {
        let whole = line("", String(repeating: "א", count: 200), " סוף")
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 60, charactersShown: 120)
        XCTAssertTrue(String(parts.shown.characters).hasPrefix(String(repeating: "א", count: 200)))
    }
}
