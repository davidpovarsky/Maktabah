import Foundation
import Testing
@testable import PDFTextModel

extension ReadrPDFLayoutReviewTests {
    @Test func nativeBreaksSurviveWithoutChangingTheString() {
        var layout = Layout()
        _ = Case.columns.build(&layout)
        let model = layout.page
        #expect(model.sectionBreaks == [15])
        #expect(!model.isRepaired)
        #expect(!ReadrPDFSearchRanges.isWithinSection(model.text, start: 10, end: 19,
                                                      sectionBreaks: model.sectionBreaks))
        #expect(!ReadrPDFSearchRanges.snippet(in: model.text, range: NSRange(location: 10, length: 4),
                                              sectionBreaks: model.sectionBreaks).contains("שמאל"))
    }

    @Test func freshDragNearOldHandleDoesNotExtendThePreviousSelection() async {
        var layout = Layout()
        _ = Case.handles.build(&layout)
        let worker = ReadrPDFPageScan()
        let original = [NSRange(location: 3, length: 2)]
        let start = CGPoint(x: 41, y: 85), end = CGPoint(x: 23, y: 65)
        let fresh = await worker.drag(layout.page, previous: original, current: [NSRange(location: 6, length: 2)],
                                      point: start, end: end, tolerance: 12)
        #expect(fresh?.text == "ב גד\nהו זח")
        let adjusted = await worker.drag(layout.page, previous: original,
            current: original + [NSRange(location: 6, length: 2)], point: start, end: end, tolerance: 12)
        #expect(adjusted?.text == "אב גד\nהו זח")
    }

    @Test func missingGlyphInOneFragmentRejectsTheEntireSavedAnchor() {
        var layout = Layout()
        _ = Case.partialAnchor.build(&layout)
        let ranges = [NSRange(location: 0, length: 2), NSRange(location: 6, length: 5)]
        #expect(layout.page.savedRanges(forNativeRanges: ranges).isEmpty)
    }
}

extension ReadrPDFLayoutReviewTests {
    @Test func reversalKeepsExplicitWhitespaceAndUnrelatedTracking() {
        for gap in ["  ", "\t", "\u{a0}"] {
            var p = Layout()
            p.add("אחרון", 10, 80)
            p.add("שיר", 60, 80, gap, step: 10)
            p.add("ראשון", 100, 80, gap)
            #expect(p.page.text.utf8.elementsEqual(("ראשון" + gap + "שיר" + gap + "אחרון").utf8))
        }
    }

    @Test func damagedMiddleOfAColumnCannotDetachFromItsNeighbours() throws {
        var p = Layout()
        for y: CGFloat in [100, 84, 68, 52] {
            p.add("הו", 105, y, "\n")
            p.add("זח", 84, y)
            p.add("גד", 12, y, "\n")
            p.add("אב", 32, y, "\n")
        }
        p.glyphs.remove(at: 9)
        let model = p.page
        let drag = try #require(model.selection(from: CGPoint(x: 114, y: 105), to: CGPoint(x: 86, y: 57)))
        #expect(drag.text == Array(repeating: "הו זח", count: 4).joined(separator: "\n"))
        #expect(drag.rectangles.count == 4)
        #expect(drag.fragments.contains { NSLocationInRange(13, $0.range) })
        #expect(model.savedRanges(forNative: NSRange(location: 12, length: 5)).isEmpty)
        #expect(model.span(for: drag.range) == nil)
        #expect(model.canVerifyDrag(drag))
    }

    @Test func repeatedAdvancesInUnalignedHeadingsCannotJustifyEachOther() {
        var p = Layout()
        for y: CGFloat in [110, 80, 50] {
            p.add("ברא", y + 40, y, "\n")
            p.add("שית", y + 20, y, "")
            p.add("יכם", y, y, "")
        }
        #expect(p.page.text.utf8.elementsEqual(p.source.utf8))
    }

    @Test func boundariesOfRepeatedVisualWordsCanUseNativeSpacesAsEvidence() {
        var p = Layout()
        for y: CGFloat in [110, 94, 78, 62] {
            p.add("מילים", 100, y, "\n")
            p.add("ללא", 79, y)
            p.add("רווח", 52, y, "")
            p.add("כאן", 31, y)
        }
        #expect(p.page.text == Array(repeating: "מילים ללא רווח כאן", count: 4).joined(separator: "\n"))
    }
}

extension ReadrPDFLayoutReviewTests {
    @Test func independentlyPlacedRunsWithGluedPairsStillReadDownEachColumn() throws {
        for gap: CGFloat in [-0.4, 0, 0.3, 2.5, 6] {
            var p = Layout()
            for y: CGFloat in [100, 84, 68, 52] {
                for x: CGFloat in [10, 180] {
                    p.add(x > 100 ? "נקרא" : "רבינו", x, y, "\n")
                    p.add(x > 100 ? "הוא" : "דברי", x + (x > 100 ? 24 : 30) + gap, y, "")
                    p.add(x > 100 ? "כי" : "ומקור", x + (x > 100 ? 42 : 54) + 2 * gap, y, "\n")
                }
            }
            let model = p.page
            let words = model.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            #expect(words == (Array(repeating: "כי הוא נקרא", count: 4)
                              + Array(repeating: "ומקור דברי רבינו", count: 4)).joined(separator: " "))
            let match = try #require(model.span(for: (model.text as NSString).range(of: "דברי")))
            #expect(match.rectangles.first?.minX == 40 + gap)
            #expect(model.sectionBreaks.count == 1)
        }
    }
}
