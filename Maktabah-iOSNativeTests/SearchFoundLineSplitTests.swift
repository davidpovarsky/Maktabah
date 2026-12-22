import XCTest
import SwiftUI
@testable import Maktabah

/// The found line of a search result is the same text folded and open, so its
/// row never changes height (docs/FORK_DECISIONS.md, "Search cards open in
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

    func testAFoundWordBeyondTheBudgetIsStillShown() {
        let whole = line("", String(repeating: "א", count: 200), " סוף")
        let parts = SearchMatchStyle.split(whole, charactersBeforeMatch: 60, charactersShown: 120)
        XCTAssertTrue(String(parts.shown.characters).hasPrefix(String(repeating: "א", count: 200)))
    }
}
