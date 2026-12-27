#if canImport(UIKit)
import CoreText
import PDFKit
import Testing
import UIKit
import PDFTextModel
@testable import TorahPDFKit

@Suite("Hebrew PDF page text, hit positions and drag geometry", .serialized)
@MainActor
struct ReadrPDFGeometryIntegrationTests {
    private typealias Columns = ReadrPDFTestColumns

    @Test(arguments: ["words", "visual"])
    func justifiedColumnsReadRightFirstWithWordBoundaries(mode: String) async throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true })
        let expected = (Columns.right + Columns.left).joined(separator: " ")
        #expect(model.text.split(whereSeparator: \.isWhitespace).joined(separator: " ") == expected)
    }

    @Test(arguments: ["words", "visual"])
    func dragIncludesWholeInterveningLineAndNeverCrossesTheGutter(mode: String) async throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true })
        // Probe coordinates are on baselines 552 and 520 (rows four and six).
        let start = CGPoint(x: 427, y: 555)
        let end = CGPoint(x: 427, y: 523)
        let span = try #require(model.selection(from: start, to: end))
        let reversed = try #require(model.selection(from: end, to: start))
        let text = span.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(text.hasPrefix(Columns.right[3] + " " + Columns.right[4] + " ב"))
        #expect(reversed.range == span.range)
        #expect(reversed.rectangles == span.rectangles)
        #expect((model.text as NSString).substring(with: span.range) == span.text)
        #expect(span.rectangles.allSatisfy { $0.minX > 240 && $0.minY > 510 && $0.maxY < 568 })
        let middle = span.rectangles.filter { $0.minY <= 539 && $0.maxY >= 539 }
        let bounds = middle.reduce(CGRect.null) { $0.union($1) }
        #expect(bounds.minX < 255 && bounds.maxX > 423)
    }

    @Test(arguments: ["words", "visual"])
    func repeatedSubstringUsesAuthoredWordPositionAndLogicalContext(mode: String) async throws {
        let fixture = try Columns(mode: mode)
        let page = try #require(fixture.document.page(at: 0))
        let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true })
        let hits = try await PDFPageProjection.hits("דברי", on: page, index: 0, label: "1")
        try #require(hits.count == 2)
        #expect(hits[0].snippet.contains("ואין דבריו"))
        #expect(hits[1].snippet.contains("ומקור דברי רבינו"))
        for (hit, word) in zip(hits, ["דבריו", "דברי"]) {
            let segment = try #require(hit.anchor.segments.first)
            #expect(segment.quote == "דברי")
            #expect(segment.length == 4)
            let result = try await PDFPageProjection.nativeSelection(segment, on: page)
            let selection = try #require(result)
            let placed = try #require(fixture.wordBounds[word])
            let expected = placed.insetBy(dx: -2, dy: -4)
            for box in [segment.rects.reduce(CGRect.null) { $0.union($1) }, selection.bounds(for: page)] {
                #expect(expected.contains(box))
                #expect(box.width > placed.width * 0.6)
                #expect(abs(box.maxX - placed.maxX) < 2)
            }
            let captured = try await PDFPageProjection.selection(selection, in: fixture.document)
            #expect(captured == hit.anchor)
            #expect(segment.pageTextSHA256 == ReadrPDFSourceDigest.sha256(model.text))
        }
        let phrase = try await PDFPageProjection.hits("ומקור דברי רבינו", on: page, index: 0, label: "1")
        #expect(phrase.map(\.anchor.quote) == ["ומקור דברי רבינו"])
    }

    @Test func multiPageSelectionRestoresEveryRangeInOrder() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["first page", "second page"])
        let native = try ReadrPDFSelectionFixture.selection(in: document, pages: [0, 1])
        let result = try await PDFPageProjection.selection(native, in: document)
        let anchor = try #require(result)
        #expect(anchor.segments.map(\.pageIndex) == [0, 1])
        #expect(anchor.quote == "first page\nsecond page")
        for segment in anchor.segments {
            let page = try #require(document.page(at: segment.pageIndex))
            let verified = try await PDFPageProjection.verify(segment, on: page)
            #expect(verified)
        }
    }

    @Test func bitmapOnlyHasNoTextOrMatches() async throws {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 140, height: 140)).pdfData { context in
            context.beginPage()
            context.cgContext.fill(CGRect(x: 20, y: 20, width: 100, height: 100))
        }
        let document = try #require(PDFDocument(data: data))
        let page = try #require(document.page(at: 0))
        let readable = try await PDFPageProjection.readable(in: document)
        let hits = try await PDFPageProjection.hits("test", on: page, index: 0, label: "1")
        #expect(!readable)
        #expect(hits.isEmpty)
    }

    @Test func oneMissingGlyphNeedsTheEntireVerifiedNativeRun() async throws {
        let document = try ReadrPDFSelectionFixture.document(texts: ["abcdef"])
        let page = try #require(document.page(at: 0))
        let original = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true })
        let model = ReadrPDFPageText(source: original.source, glyphs: original.entries
            .map(\.glyph).filter { $0.range.location != 2 })
        let source = ReadrPDFPageSource(pageIndex: 0, geometry: model)
        let (segment, span) = try #require(source.selection(native: [.init(location: 0, length: 6)]))
        let native = try await ReadrPDFPageGeometry.combine(span, on: page, source: model.source, isCurrent: { true })
        #expect(native?.string == "abcdef")
        #expect(source.span(for: segment)?.range == NSRange(location: 0, length: 6))
    }
}
#endif
