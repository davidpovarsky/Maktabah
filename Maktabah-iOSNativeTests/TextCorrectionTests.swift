import UIKit
import XCTest
@testable import Maayanot

/// Corrections that learners send. The proposals themselves are tested in `Tests/HQ/text-corrections`.
@MainActor
final class TextCorrectionTests: XCTestCase {
    private func locator(_ backend: BackendID = .otzaria, _ key: String = "book:7") -> TextLocator {
        TextLocator(backend: backend, workKey: key, position: .legacyLine(0))
    }

    /// The service opens only when the owner approves it.
    func testNothingIsOfferedWithoutAnAddress() throws {
        try XCTSkipIf(TextCorrections.serverURL != nil, "This run was given a server")
        XCTAssertFalse(TextCorrections.shared.isAvailable)
        XCTAssertNil(TextCorrections.shared.target(at: locator(), reference: "א, א", text: "משה קבל תורה",
                                                   range: NSRange(location: 0, length: 3), version: nil))
        XCTAssertEqual(TextCorrections.shared.marks(in: "משה קבל תורה", at: locator(), reference: nil), [])
    }

    func testOnlyBooksOfOtzariaAreCorrected() {
        XCTAssertEqual(TextCorrections.book(of: locator()), 7)
        XCTAssertNil(TextCorrections.book(of: locator(.sefariaEmbedded)))
        XCTAssertNil(TextCorrections.book(of: locator(.otzaria, "Genesis")))
    }

    /// A mark draws dots under the words. The letters stay those of the book, and a note keeps its own tap.
    func testAMarkChangesNoLetterAndLeavesANotesTap() throws {
        let text = NSMutableAttributedString(string: "משה קבל תורה מסיני")
        let note = try XCTUnwrap(URL(string: "annotation://5"))
        text.addAttribute(.link, value: note, range: NSRange(location: 8, length: 4))
        let rendered = ArabicRenderResult(sourceText: text.string, attributedString: text, replacementEvents: [], footnoteRanges: [])
        CorrectionMark.apply([CorrectionMark(id: "abc", range: NSRange(location: 4, length: 3)),
                              CorrectionMark(id: "def", range: NSRange(location: 8, length: 4)),
                              CorrectionMark(id: "out", range: NSRange(location: 16, length: 9))], to: text, rendered)
        XCTAssertEqual(text.string, "משה קבל תורה מסיני")
        XCTAssertNotNil(text.attribute(.underlineStyle, at: 5, effectiveRange: nil))
        XCTAssertNil(text.attribute(.underlineStyle, at: 0, effectiveRange: nil))
        XCTAssertNil(text.attribute(.underlineStyle, at: 17, effectiveRange: nil))
        XCTAssertEqual((text.attribute(.link, at: 4, effectiveRange: nil) as? URL)?.absoluteString, "correction://abc")
        XCTAssertEqual(text.attribute(.link, at: 8, effectiveRange: nil) as? URL, note)
    }

    /// A correction of several words may begin before the word that has the note.
    func testAMarkAroundANoteLeavesTheNotesTap() throws {
        let text = NSMutableAttributedString(string: "משה קבל תורה מסיני")
        let note = try XCTUnwrap(URL(string: "annotation://5"))
        text.addAttribute(.link, value: note, range: NSRange(location: 4, length: 3))
        let rendered = ArabicRenderResult(sourceText: text.string, attributedString: text, replacementEvents: [], footnoteRanges: [])
        CorrectionMark.apply([CorrectionMark(id: "abc", range: NSRange(location: 0, length: 12))], to: text, rendered)
        let links = [0, 5, 9].map { (text.attribute(.link, at: $0, effectiveRange: nil) as? URL)?.scheme }
        XCTAssertEqual(links, ["correction", "annotation", "correction"])
    }

    /// Trying again in a moment can't help an account that the server does not admit, a book that it does not have, or a
    /// full storage, so it must not be offered.
    @MainActor func testARefusalThatWillNotPassIsExplained() {
        let general = TextCorrections.explanation(NotesSyncError.server(code: "", status: 500))
        for (code, status) in [("forbidden", 403), ("no_text", 404), ("temporarily_unavailable", 503)] {
            XCTAssertNotEqual(TextCorrections.explanation(NotesSyncError.server(code: code, status: status)), general, code)
        }
    }

    /// The server refuses more than two megabytes.
    func testAPhotoOfAPageIsMadeSmallEnoughToSend() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let page = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 4000), format: format).image { context in
            for x in stride(from: 0, to: 3000, by: 20) {
                for y in stride(from: 0, to: 4000, by: 20) {
                    UIColor(hue: CGFloat((x * 7 + y * 13) % 360) / 360, saturation: 1, brightness: 1, alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: y, width: 20, height: 20))
                }
            }
        }
        let small = try XCTUnwrap(CorrectionPhoto.prepare(XCTUnwrap(page.pngData())))
        XCTAssertLessThanOrEqual(small.count, 2_000_000)
        XCTAssertNil(CorrectionPhoto.prepare(Data("not a picture".utf8)))
    }
}
