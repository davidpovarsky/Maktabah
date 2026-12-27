import Foundation
@testable import TextCorrectionsCore
import XCTest

/// The same cases as `tests/web/edits.test.mjs` of the corrections server: the two must give the same proposals.
final class CorrectionProposalTests: XCTestCase {
    private let line = "משה קבל תורה מסיני ומסרה ליהשוע, ויהושע לזקנים, וזקנים לנביאים, ונביאים מסרוה"

    private func one(_ text: String, _ edited: String, file: StaticString = #filePath, at row: UInt = #line) throws -> CorrectionProposal {
        let found = CorrectionEdits.proposals(from: text, to: edited)
        XCTAssertEqual(found.count, 1, file: file, line: row)
        return try XCTUnwrap(found.first, file: file, line: row)
    }

    private func place(_ text: String, _ word: String, last: Bool = false) throws -> CorrectionPlace {
        let range = (text as NSString).range(of: word, options: last ? .backwards : [])
        return try XCTUnwrap(CorrectionPlace(reference: "א", lineNumber: 1, text: text, selection: range))
    }

    func testOneWrongWordWithoutItsComma() throws {
        let expected = CorrectionProposal(old: "ליהשוע", new: "ליהושע", before: "משה קבל תורה מסיני ומסרה",
                                          after: "ויהושע לזקנים, וזקנים לנביאים, ונביאים")
        XCTAssertEqual(try one(line, line.replacingOccurrences(of: "ליהשוע", with: "ליהושע")), expected)
        XCTAssertEqual(try place(line, "ליהשוע").proposals(replacingWith: " ליהושע "), [expected])
        XCTAssertEqual(expected.kind, .typo)
    }

    func testAnAddedWordHoldsOnToTheWordBeforeIt() throws {
        let expected = CorrectionProposal(old: "על", new: "על מנת", before: "שלא", after: "לקבל פרס")
        XCTAssertEqual(try one("שלא על לקבל פרס", "שלא על מנת לקבל פרס"), expected)
        // The website edits the line, and here a word is held. Either neighbour gives the same.
        XCTAssertEqual(try place("שלא על לקבל פרס", "על").proposals(replacingWith: "על מנת"), [expected])
        XCTAssertEqual(try place("שלא על לקבל פרס", "לקבל").proposals(replacingWith: "מנת לקבל"), [expected])
        XCTAssertEqual(expected.kind, .missingWord)
    }

    func testAWordAddedAtTheStartHoldsOnToTheWordAfterIt() throws {
        XCTAssertEqual(try one("קבל תורה", "משה קבל תורה"),
                       CorrectionProposal(old: "קבל", new: "משה קבל", before: "", after: "תורה"))
    }

    func testARepeatedWordIsAlwaysReportedAsTheLaterOne() throws {
        let text = "מתאבק בעפר בעפר רגליהם"
        let expected = CorrectionProposal(old: "בעפר", new: "", before: "מתאבק בעפר", after: "רגליהם")
        XCTAssertEqual(try one(text, "מתאבק בעפר רגליהם"), expected)
        for last in [false, true] {
            let place = try place(text, "בעפר", last: last)
            XCTAssertTrue(place.isRepeatedWord)
            XCTAssertEqual(place.proposals(replacingWith: ""), [expected])
        }
        XCTAssertFalse(try place(text, "רגליהם").isRepeatedWord)
        XCTAssertFalse(try place("כך אמר. אמר רבי יוסי", "אמר").isRepeatedWord, "A new sentence may begin with the same word")
        XCTAssertEqual(expected.kind, .extraWord)
    }

    /// Both additions hold on to the same word, and the second one used to disappear.
    func testWordsAddedOnBothSidesOfOneWordAreOneProposal() throws {
        XCTAssertEqual(try one("אחד שנים שלש", "חדש אחד אחר שנים שלש"),
                       CorrectionProposal(old: "אחד", new: "חדש אחד אחר", before: "", after: "שנים שלש"))
    }

    func testTakingAllTheProposalsTogetherGivesTheEditedLine() {
        let pool = ["א", "ב", "ג", "ד,", "-", "ה"]
        var seed = 7
        func pick(_ count: Int) -> Int { seed = seed * 48271 % 2_147_483_647; return seed % count }
        for _ in 0..<2000 {
            let line = (0...pick(6)).map { _ in pool[pick(6)] }
            var edited = line.filter { _ in pick(4) > 0 }
            for _ in 0..<pick(4) { edited.insert(pool[pick(6)], at: pick(edited.count + 1)) }
            guard line.contains(where: { $0 != "-" }) else { continue }
            let before = line.joined(separator: " ")
            var made = before
            for change in CorrectionEdits.changes(from: before, to: edited.joined(separator: " ")).reversed() {
                made = (made as NSString).replacingCharacters(in: change.range, with: change.new)
            }
            XCTAssertEqual(made.split(separator: " ").map(String.init), edited, before)
        }
    }

    func testTwoSeparateMistakesAreTwoProposals() {
        XCTAssertEqual(CorrectionEdits.changes(from: "אחד שנים שלש ארבע חמש", to: "אחת שנים שלש ארבעה חמש").map(\.new), ["אחת", "ארבעה"])
    }

    func testPointingAloneIsAChange() throws {
        let found = try one("אָב גדול", "אֵב גדול")
        XCTAssertEqual(found.new, "אֵב")
        XCTAssertTrue(found.isOnlyPointing)
    }

    func testSpacesAloneAreNotAChange() {
        XCTAssertEqual(CorrectionEdits.changes(from: "אחד שנים", to: " אחד   שנים "), [])
    }

    func testTheWordsAroundGrowOnlyWhenThePlaceRepeats() throws {
        let text = "א ב ג ד ה טעות ו ז ח ט י כ א ב ג ד ה טעות ו ז ח ט י ל"
        XCTAssertEqual(try place(text, "טעות", last: true).proposals(replacingWith: "נכון").map(\.after), ["ו ז ח ט י ל"])
    }

    func testAPlaceIsMarkedOnlyWhenItIsCertain() {
        XCTAssertNil(CorrectionEdits.range(of: .init(old: "ב", new: "ג", before: "א", after: ""), in: "א ב א ב"))
        XCTAssertEqual(CorrectionEdits.range(of: .init(old: "ב", new: "ג", before: "א", after: "ד"), in: "א ב א, בְּ ד"),
                       NSRange(location: 7, length: 3))
    }

    func testAWordKeyHasNoVowelsAndNoFinalLetters() {
        XCTAssertEqual(CorrectionWords.key("גַּן"), "גנ")
    }

    // MARK: The chosen words

    func testPartOfAWordIsTheWholeWord() throws {
        let place = try XCTUnwrap(CorrectionPlace(reference: "", lineNumber: 1, text: line,
                                                 selection: (line as NSString).range(of: "השו")))
        XCTAssertEqual(place.selected, "ליהשוע")
        XCTAssertEqual(place.surroundings.before, "מסיני ומסרה ")
        XCTAssertEqual(place.surroundings.after, ", ויהושע לזקנים")
    }

    /// The reader draws every line between two invisible marks. In a proposal they would hide the place from the server.
    func testTheReadersDirectionMarksAreNotSent() throws {
        let shown = "\u{202B}" + line + "\u{202C}"
        for word in ["משה", "ליהשוע", "מסרוה"] {
            let place = try place(shown, word)
            XCTAssertEqual(place.selected, word)
            XCTAssertEqual(place.text, line)
        }
    }

    /// The menu had no "suggest a correction" when the last word of a line, or a whole line, was chosen.
    func testASelectionUpToTheEdgeOfALineIsInThatLine() throws {
        let page = try page(["בראשית ברא:", "והארץ היתה"], mode: .source)
        let text = page.text as NSString
        func chosen(_ start: Int, _ end: Int) -> String? {
            page.sourceLine(of: NSRange(location: start, length: end - start)).map { ($0.text as NSString).substring(with: $0.range) }
        }
        let word = text.range(of: "ברא:"), second = text.range(of: "והארץ")
        XCTAssertEqual(chosen(word.location, NSMaxRange(word)), "ברא:")
        XCTAssertEqual(chosen(word.location, NSMaxRange(word) + 1), "ברא:", "with the mark at the end")
        XCTAssertEqual(chosen(word.location, NSMaxRange(word) + 3), "ברא:", "with the line break too")
        XCTAssertEqual(chosen(0, NSMaxRange(word) + 2), "בראשית ברא:", "the whole line")
        XCTAssertEqual(chosen(second.location - 2, NSMaxRange(second)), "והארץ", "from the line break before")
        XCTAssertEqual(page.sourceLine(of: second)?.line.locator.position, .legacyLine(1))
        XCTAssertNil(chosen(word.location, NSMaxRange(second)), "two lines")
        XCTAssertNil(chosen(NSMaxRange(word), NSMaxRange(word) + 3), "no words")
        XCTAssertNil(chosen(word.location, text.length + 1))
    }

    func testTheTranslationBelowTheSourceIsNotCorrected() throws {
        let page = try page(["בראשית ברא:"], translation: "In the beginning", mode: .both)
        let text = page.text as NSString
        XCTAssertNotNil(page.sourceLine(of: text.range(of: "ברא:")))
        XCTAssertNil(page.sourceLine(of: text.range(of: "beginning")))
        let word = text.range(of: "ברא:")
        XCTAssertNil(page.sourceLine(of: NSRange(location: word.location, length: NSMaxRange(text.range(of: "In")) - word.location)))
    }

    private func page(_ lines: [String], translation: String? = nil, mode: LibraryReaderTextMode) throws -> LibraryReaderRenderModel {
        func at(_ line: Int) -> TextLocator { TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(line)) }
        let segments = lines.enumerated().map {
            LibraryTextSegment(locator: at($0.offset), heRef: nil, primaryText: $0.element, translation: translation)
        }
        return LibraryReaderRenderModel(section: LibraryTextSection(
            locator: at(0), displayRef: "", heRef: nil, segments: segments, previous: nil, next: nil,
            versions: ["he", "en"].map {
                TextVersionMetadata(title: $0, language: $0, actualLanguage: nil, sourceURL: nil, license: nil, notes: nil, isPrimary: $0 == "he")
            },
            links: [], origin: .offline), preferredMode: mode)
    }

    func testTheTitleIsNotSaidTwice() {
        XCTAssertEqual(CorrectionPlace.reference("בראשית, א, ב", in: "בראשית"), "א, ב")
        XCTAssertEqual(CorrectionPlace.reference("ברכותיך, א", in: "ברכות"), "ברכותיך, א")
        XCTAssertEqual(CorrectionPlace.reference("ברכות", in: "ברכות"), "")
        XCTAssertEqual(CorrectionPlace.reference(nil, in: "ברכות"), "")
    }

    func testOnlyPunctuationOrTooMuchIsNotAPlace() {
        XCTAssertNil(CorrectionPlace(reference: "", lineNumber: 1, text: "אבג, דהו", selection: NSRange(location: 3, length: 2)))
        let long = String(repeating: "מילה ", count: 200)
        XCTAssertNil(CorrectionPlace(reference: "", lineNumber: 1, text: long, selection: NSRange(location: 0, length: 900)))
    }
}
