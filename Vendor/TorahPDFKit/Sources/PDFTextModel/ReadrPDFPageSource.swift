import Foundation

/// Keep prepared geometry alive for the entire projection, even on a cache miss.
package struct ReadrPDFPageSource: Sendable {
    package let pageIndex: Int
    package let geometry: ReadrPDFPageText
    package let textSHA256: String

    package init(pageIndex: Int, geometry: ReadrPDFPageText) {
        self.pageIndex = pageIndex
        self.geometry = geometry
        self.textSHA256 = ReadrPDFSourceDigest.sha256(geometry.text)
    }

    package func hits(_ query: String, label: String) throws -> [PDFSearchHit] {
        try Task.checkCancellation()
        let text = geometry.text
        let ranges = ReadrPDFSearchRanges.ranges(of: query, in: text, normalized: true,
                                                 sectionBreaks: geometry.sectionBreaks)
        return try hits(in: ranges, label: label)
    }

    package func hits(in ranges: [NSRange], label: String) throws -> [PDFSearchHit] {
        let text = geometry.text
        try Task.checkCancellation()
        return try ranges.compactMap { range in
            try Task.checkCancellation()
            guard let quote = ReadrPDFTextSlice.literal(in: text, range: range),
                  let snippet = ReadrPDFSearchRanges.snippetSlice(in: text, range: range,
                                                                   sectionBreaks: geometry.sectionBreaks)
            else { return nil }
            let offset = snippet.startIndex.utf16Offset(in: text)
            // A missing box still permits a text result and a page-only jump.
            let rects = geometry.selectionSpan(for: range)?.rectangles ?? []
            let segment = PDFTextAnchor.Segment(pageIndex: pageIndex, start: range.location,
                length: range.length, quote: quote, pageTextSHA256: textSHA256, rects: rects)
            return PDFSearchHit(id: "\(pageIndex):\(range.location):\(range.length):\(textSHA256)",
                pageIndex: pageIndex, pageLabel: label, snippet: String(snippet),
                matchRange: NSRange(location: range.location - offset, length: range.length),
                anchor: PDFTextAnchor(segments: [segment]))
        }
    }

    package func span(for segment: PDFTextAnchor.Segment) -> ReadrPDFTextSpan? {
        guard segment.pageIndex == pageIndex, segment.pageTextSHA256 == textSHA256,
              segment.start >= 0, segment.start < geometry.text.utf16.count,
              segment.length > 0, segment.length <= geometry.text.utf16.count - segment.start,
              let span = geometry.selectionSpan(for: .init(location: segment.start, length: segment.length)),
              span.text.utf16.elementsEqual(segment.quote.utf16),
              span.matches(rectangles: segment.rects), geometry.canVerifyDrag(span) else { return nil }
        return span
    }

    package func selection(native ranges: [NSRange]) -> (PDFTextAnchor.Segment, ReadrPDFTextSpan)? {
        let source = geometry.source as NSString
        var selected = IndexSet()
        for range in ranges {
            guard range.location >= 0, range.location < source.length, range.length > 0,
                  range.length <= source.length - range.location else { return nil }
            selected.insert(integersIn: range.location..<NSMaxRange(range))
        }
        let mapped = geometry.entries.filter { selected.intersects(integersIn:
            $0.glyph.range.location..<NSMaxRange($0.glyph.range)) }
        guard let first = mapped.first, let last = mapped.last else { return nil }
        var range = NSUnionRange(first.logical, last.logical)
        if !geometry.needsRangeMapping, let start = selected.first, let end = selected.last {
            range = NSRange(location: start, length: end - start + 1)
        }
        guard let span = geometry.selectionSpan(for: range), geometry.canVerifyDrag(span) else { return nil }

        // Native order may differ from logical order. Compare covered ink by
        // position, since duplicated words can have identical strings.
        var covered = IndexSet()
        for part in span.fragments {
            covered.insert(integersIn: part.range.location..<NSMaxRange(part.range))
        }
        for gap in selected.symmetricDifference(covered).rangeView {
            let units = source.substring(with: NSRange(gap))
            guard units.allSatisfy(\.isWhitespace) else { return nil }
        }
        let segment = PDFTextAnchor.Segment(pageIndex: pageIndex, start: range.location, length: range.length,
            quote: span.text, pageTextSHA256: textSHA256, rects: span.rectangles)
        return (segment, span)
    }
}
