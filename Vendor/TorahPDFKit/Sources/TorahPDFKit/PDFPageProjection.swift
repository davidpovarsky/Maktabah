#if canImport(PDFKit) && canImport(UIKit)
import Foundation
import CoreGraphics
import PDFKit
import PDFTextModel

extension PDFDocumentSource {
    // Inspect the original stream on the independent, unlocked thumbnail document.
    func containsText(at index: Int) -> Bool? {
        guard let previews, index >= 0, index < previews.pageCount,
              let page = previews.page(at: index)?.pageRef else { return nil }
        return ReadrPDFEmbeddedTextScan()?.containsText(on: page)
    }
}

private actor ProjectionWorker {
    func matches(_ query: String, in content: ReadrPDFPageContent) -> [NSRange] {
        ReadrPDFSearchRanges.ranges(of: query, in: content.text, normalized: true,
                                    sectionBreaks: content.sectionBreaks)
    }

    func hits(_ ranges: [NSRange], model: ReadrPDFPageText, index: Int, label: String) throws -> [PDFSearchHit] {
        try ReadrPDFPageSource(pageIndex: index, geometry: model).hits(in: ranges, label: label)
    }

    func selection(_ ranges: [NSRange], model: ReadrPDFPageText, index: Int)
        -> (PDFTextAnchor.Segment, ReadrPDFTextSpan)? {
        ReadrPDFPageSource(pageIndex: index, geometry: model).selection(native: ranges)
    }

    func span(_ segment: PDFTextAnchor.Segment, model: ReadrPDFPageText, index: Int) -> ReadrPDFTextSpan? {
        ReadrPDFPageSource(pageIndex: index, geometry: model).span(for: segment)
    }
}

@MainActor
enum PDFPageProjection {
    private static let worker = ProjectionWorker()
    private static let originals = NSMapTable<PDFDocument, PDFDocumentSource>.weakToWeakObjects()

    static func register(_ document: PDFDocument, source: PDFDocumentSource) {
        originals.setObject(source, forKey: document)
    }

    private static func embedded(_ page: PDFPage, index: Int) async throws -> Bool {
        try Task.checkCancellation()
        guard let document = page.document, !document.isLocked else { return false }
        if let original = originals.object(forKey: document),
           let found = await original.containsText(at: index) {
            try Task.checkCancellation()
            return found
        }
        // An in-memory document may have no second handle.
        guard let reference = page.pageRef else { return false }
        return ReadrPDFEmbeddedTextScan()?.containsText(on: reference) == true
    }

    static func readable(in document: PDFDocument) async throws -> Bool {
        guard !document.isLocked else { return false }
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            if let page = document.page(at: index), try await embedded(page, index: index) {
                if !document.allowsCopying && !document.allowsContentAccessibility { return true }
                if let text = page.string, text.contains(where: { !$0.isWhitespace }) { return true }
            }
            await Task.yield()
        }
        return false
    }

    static func hits(_ query: String, on page: PDFPage, index: Int, label: String) async throws -> [PDFSearchHit] {
        guard let document = page.document, document.allowsCopying, !document.isLocked,
              document.index(for: page) == index, try await embedded(page, index: index) else { return [] }
        @MainActor func current() -> Bool {
            !document.isLocked && document.allowsCopying && page.document === document
        }
        // Skip glyph capture for negative results on plain pages or a warm text cache.
        let (content, prepared) = try await ReadrPDFPageGeometry.searchInput(in: document, at: index, isCurrent: current)
        let ranges = await worker.matches(query, in: content)
        try Task.checkCancellation()
        guard !ranges.isEmpty else { return [] }
        let model: ReadrPDFPageText
        if let prepared { model = prepared }
        else { model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: current) }
        guard model.text.utf16.elementsEqual(content.text.utf16) else { throw CancellationError() }
        let result = try await worker.hits(ranges, model: model, index: index, label: label)
        try Task.checkCancellation()
        return current() ? result : []
    }

    static func selection(_ selection: PDFSelection, in document: PDFDocument) async throws -> PDFTextAnchor? {
        guard !document.isLocked, document.allowsCopying, let copy = selection.copy() as? PDFSelection else {
            return nil
        }
        let pages = copy.pages.sorted { document.index(for: $0) < document.index(for: $1) }
        var segments: [PDFTextAnchor.Segment] = []
        for page in pages {
            try Task.checkCancellation()
            let index = document.index(for: page)
            guard page.document === document, index >= 0, index < document.pageCount else { return nil }
            let count = copy.numberOfTextRanges(on: page)
            guard count > 0 else { continue }
            guard try await embedded(page, index: index) else { return nil }
            let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { document.allowsCopying })
            var ranges: [NSRange] = []
            for i in 0..<count {
                if i.isMultiple(of: 64) { try Task.checkCancellation(); await Task.yield() }
                ranges.append(copy.range(at: i, on: page))
            }
            guard let (segment, span) = await worker.selection(ranges, model: model, index: index),
                  let native = try await combine(span, model: model, page: page),
                  ReadrPDFTextSpan.samePosition(native.bounds(for: page), copy.bounds(for: page)) else {
                return nil
            }
            segments.append(segment)
        }
        guard !segments.isEmpty, !document.isLocked, document.allowsCopying else { return nil }
        return PDFTextAnchor(segments: segments)
    }

    static func verify(_ segment: PDFTextAnchor.Segment, on page: PDFPage) async throws -> Bool {
        try await nativeSelection(segment, on: page) != nil
    }

    static func nativeSelection(_ segment: PDFTextAnchor.Segment, on page: PDFPage) async throws -> PDFSelection? {
        guard let document = page.document, !document.isLocked, document.allowsCopying,
              segment.pageIndex >= 0, segment.pageIndex < document.pageCount,
              document.index(for: page) == segment.pageIndex,
              try await embedded(page, index: segment.pageIndex) else { return nil }
        let model = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { document.allowsCopying })
        guard let span = await worker.span(segment, model: model, index: segment.pageIndex) else { return nil }
        return try await combine(span, model: model, page: page)
    }

    private static func combine(_ span: ReadrPDFTextSpan, model: ReadrPDFPageText,
                                page: PDFPage) async throws -> PDFSelection? {
        let bounds = page.bounds(for: .mediaBox)
        guard !bounds.isEmpty, !bounds.isInfinite, span.rectangles.allSatisfy({ bounds.contains($0) }),
              let result = try await ReadrPDFPageGeometry.combine(span, on: page, source: model.source,
                  isCurrent: { page.document?.allowsCopying == true }),
              model.source.utf16.elementsEqual((page.string ?? "").utf16) else { return nil }
        return result
    }
}
#endif
