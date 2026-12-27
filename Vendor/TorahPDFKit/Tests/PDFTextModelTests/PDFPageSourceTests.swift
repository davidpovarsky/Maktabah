import Foundation
import Testing
@testable import PDFTextModel

struct PDFPageSourceTests {
    private func source(_ text: String) -> ReadrPDFPageSource {
        var offset = 0
        let glyphs = text.compactMap { character -> ReadrPDFGlyph? in
            let range = NSRange(location: offset, length: character.utf16.count)
            defer { offset += range.length }
            guard !character.isWhitespace else { return nil }
            let rect = CGRect(x: offset * 10, y: 0, width: 9, height: 14)
            return ReadrPDFGlyph(text: String(character), range: range, bounds: rect)
        }
        return .init(pageIndex: 2, geometry: .init(source: text, glyphs: glyphs))
    }

    // Correcting only the bracket shapes moves no offset, so the selected
    // spaces at the edges stay in the copy and in the saved place.
    @Test func bracketCorrectionKeepsTheSelectedEdgeSpaces() throws {
        var layout = ReadrPDFLayoutReviewTests.Layout()
        layout.add("אליעזר )פרק מו( וכו", 10, 80)
        let page = ReadrPDFPageSource(pageIndex: 0, geometry: layout.page)
        let (segment, _) = try #require(page.selection(native: [NSRange(location: 6, length: 10)]))
        #expect(segment.quote == " (פרק מו) ")
        #expect(segment.start == 6)
        #expect(segment.length == segment.quote.utf16.count)
        #expect(page.span(for: segment)?.text == segment.quote)
    }

    @Test func digestOfChunkedOriginal() {
        var digest = PDFDigest()
        digest.update(Data("a".utf8))
        digest.update(Data("bc".utf8))
        #expect(digest.finalize() == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func niqqudCantillationAndMaqafRetainOriginalUTF16() throws {
        let text = "😀 שָׁל֖וֹם־עוֹלָם"
        let page = ReadrPDFPageSource(pageIndex: 1, geometry: .init(source: text, glyphs: []))
        let hits = try page.hits("שלום עולם", label: "ב")
        let hit = try #require(hits.first)
        #expect(hit.anchor.quote == "שָׁל֖וֹם־עוֹלָם")
        #expect(hit.matchRange == NSRange(location: 3, length: text.utf16.count - 3))
        #expect((hit.snippet as NSString).substring(with: hit.matchRange) == hit.anchor.quote)
        #expect(try page.hits("שלומ עולם", label: "ב").isEmpty)
        #expect(try page.hits("שלום־עולם", label: "ב") == hits)
        #expect(page.span(for: hit.anchor.segments[0]) == nil)
    }

    @Test func maqafAtQueryEdgesBehavesLikeWhitespace() throws {
        let page = ReadrPDFPageSource(pageIndex: 0, geometry: .init(source: "שלום עולם", glyphs: []))
        #expect(try page.hits("־", label: "").isEmpty)
        #expect(try page.hits("־שלום־", label: "").map(\.anchor.quote) == ["שלום"])
        #expect(try page.hits("שלום־עולם", label: "").map(\.anchor.quote) == ["שלום עולם"])
    }

    @Test func eachRepeatedMatchHasItsOwnSnippetOffsetAndAnchor() throws {
        let text = "😀 needle and needle again"
        let model = source(text)
        let hits = try model.hits("needle", label: "iii")
        #expect(hits.count == 2)
        #expect(hits.map(\.matchRange.location) == [3, 14])
        #expect(Set(hits.map(\.id)).count == 2)
        for hit in hits {
            let segment = try #require(hit.anchor.segments.first)
            #expect(model.span(for: segment)?.range == hit.matchRange)
            #expect(hit.pageLabel == "iii")
            #expect(hit.pageIndex == 2)
        }
    }

    @Test func staleDigestDifferentOccurrenceAndOverflowCannotVerify() throws {
        let model = source("repeat repeat")
        let first = try #require(model.hits("repeat", label: "").first?.anchor.segments.first)
        func check(_ start: Int = 0, _ length: Int = 6, quote: String = "repeat", sha: String? = nil) -> Bool {
            model.span(for: .init(pageIndex: 2, start: start, length: length, quote: quote,
                                  pageTextSHA256: sha ?? first.pageTextSHA256, rects: first.rects)) != nil
        }
        #expect(check())
        #expect(!check(7))
        #expect(!check(Int.max, Int.max))
        #expect(!check(0, Int.max))
        #expect(!check(quote: "Repeat"))
        #expect(!check(sha: "different"))
    }

    @Test func selectionRequiresEveryInterveningGlyphAndPreservesEdgeWhitespace() throws {
        let page = source(" abc ")
        let selection = try #require(page.selection(native: [.init(location: 0, length: 5)]))
        #expect(selection.0.quote == " abc ")
        #expect(page.span(for: selection.0)?.text == " abc ")
        #expect(page.selection(native: [.init(location: 1, length: 1), .init(location: 3, length: 1)]) == nil)
        #expect(page.selection(native: [.init(location: NSNotFound, length: Int.max)]) == nil)
    }

    @Test func uncappedAndCancellable() async throws {
        let model = ReadrPDFPageSource(pageIndex: 3,
            geometry: .init(source: String(repeating: "needle ", count: 241), glyphs: []))
        #expect(try model.hits("needle", label: "iv").count == 241)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try model.hits("needle", label: "iv")
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
