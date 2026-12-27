#if canImport(PDFKit) && canImport(UIKit)
import PDFTextModel
import Foundation
import PDFKit

/// Live PDFKit objects never cross executors. Cache only a few detailed pages
/// for navigation, and reuse plain text across successive searches.
@MainActor
enum ReadrPDFPageGeometry {
    private final class Recent {
        weak var page: PDFPage?
        let model: ReadrPDFPageText

        init(_ page: PDFPage, _ model: ReadrPDFPageText) {
            self.page = page
            self.model = model
        }
    }

    private struct PageKey: Hashable {
        let document: ObjectIdentifier
        let index: Int
    }

    private final class Text {
        weak var document: PDFDocument?
        let source: String
        let content: ReadrPDFPageContent
        init(_ document: PDFDocument, model: ReadrPDFPageText) {
            self.document = document
            source = model.source
            content = .init(text: model.text, sectionBreaks: model.sectionBreaks)
        }
    }

    private static var recent = ReadrPDFByteCache<ObjectIdentifier, Recent>(limit: 12 * 1024 * 1024)
    private static var texts = ReadrPDFByteCache<PageKey, Text>(limit: 8 * 1024 * 1024)
    private static let worker = ReadrPDFPageScan()

    // Only PDFSelection uses the same offsets as PDFPage.string here.
    private static func advance(_ capture: inout ReadrPDFGlyphCapture, on page: PDFPage,
                                until deadline: ContinuousClock.Instant? = nil) -> Bool {
        capture.advance(until: deadline) { range in
            autoreleasepool {
                guard let selection = native(range, on: page), let text = selection.string else { return nil }
                return (text, selection.bounds(for: page))
            }
        }
    }

    static func cached(_ page: PDFPage) -> ReadrPDFPageText? {
        guard let item = recent.value(for: ObjectIdentifier(page)), item.page === page,
              item.model.source.utf16.elementsEqual((page.string ?? "").utf16) else { return nil }
        return item.model
    }

    private static func store(_ model: ReadrPDFPageText, on page: PDFPage, ordered: Bool) {
        recent.insert(Recent(page, model), key: ObjectIdentifier(page), bytes: model.estimatedBytes)
        if let document = page.document, ordered {
            let key = PageKey(document: ObjectIdentifier(document), index: document.index(for: page))
            let cost = 512 + 2 * (model.source.utf8.count + model.text.utf8.count)
            texts.insert(Text(document, model: model), key: key, bytes: cost + model.sectionBreaks.count * 8)
        }
    }

    static func searchInput(in document: PDFDocument, at index: Int, isCurrent: @MainActor () -> Bool)
        async throws -> (ReadrPDFPageContent, ReadrPDFPageText?) {
        try Task.checkCancellation()
        guard isCurrent(), !document.isLocked, document.allowsCopying || document.allowsContentAccessibility,
              index >= 0, index < document.pageCount, let page = document.page(at: index) else {
            throw CancellationError()
        }
        let source = page.string ?? ""
        guard await worker.needsOrdering(source) else {
            return (.init(text: source, sectionBreaks: []), nil)
        }
        let key = PageKey(document: ObjectIdentifier(document), index: index)
        if let stored = texts.value(for: key), stored.document === document,
           stored.source.utf16.elementsEqual(source.utf16) { return (stored.content, nil) }
        let model = try await prepare(page, isCurrent: isCurrent)
        return (.init(text: model.text, sectionBreaks: model.sectionBreaks), model)
    }

    static func prepare(_ page: PDFPage, isCurrent: @MainActor () -> Bool,
                        didSlice: @MainActor (Int) -> Void = { _ in }) async throws -> ReadrPDFPageText {
        try Task.checkCancellation()
        guard let document = page.document else { throw CancellationError() }
        let index = document.index(for: page)
        func validate() throws {
            try Task.checkCancellation()
            guard isCurrent(), !document.isLocked, document.allowsCopying || document.allowsContentAccessibility,
                  index >= 0, index < document.pageCount, page.document === document,
                  document.index(for: page) == index else { throw CancellationError() }
        }
        try validate()
        if let value = cached(page) { return value }
        let source = page.string ?? ""
        var capture = ReadrPDFGlyphCapture(source)
        while true {
            let before = capture.glyphs.count
            let done = advance(&capture, on: page, until: .now.advanced(by: .milliseconds(3)))
            didSlice(capture.glyphs.count - before)
            try validate()
            if done { break }
            try await Task.sleep(for: .milliseconds(1))
            try validate()
        }
        let value = await worker.assemble(source: source, glyphs: capture.glyphs)
        try validate()
        guard source.utf16.elementsEqual((page.string ?? "").utf16) else { throw CancellationError() }
        let ordered = await worker.needsOrdering(source)
        try validate()
        store(value, on: page, ordered: ordered)
        return value
    }

    private static func native(_ range: NSRange, on page: PDFPage) -> PDFSelection? {
        // PDFKit can raise an Objective-C exception for empty or invalid ranges.
        guard range.location >= 0, range.length > 0, range.location < page.numberOfCharacters,
              range.length <= page.numberOfCharacters - range.location else { return nil }
        return page.selection(for: range)
    }

    static func combine(_ span: ReadrPDFTextSpan, on page: PDFPage, source: String,
                        isCurrent: @MainActor () -> Bool) async throws -> PDFSelection? {
        guard let document = page.document, !document.isLocked, document.allowsCopying, isCurrent() else { return nil }
        let combined = PDFSelection(document: document)
        let nativeText = source as NSString
        var deadline = ContinuousClock.now.advanced(by: .milliseconds(3))
        for (i, fragment) in span.fragments.enumerated() {
            if i > 0 && (i.isMultiple(of: 64) || ContinuousClock.now >= deadline) {
                try await Task.sleep(for: .milliseconds(1))
                deadline = .now.advanced(by: .milliseconds(3))
            }
            try Task.checkCancellation()
            guard isCurrent(), !document.isLocked, document.allowsCopying, page.document === document,
                  let part = native(fragment.range, on: page),
                  part.string?.utf16.elementsEqual(nativeText.substring(with: fragment.range).utf16) == true,
                  ReadrPDFTextSpan.samePosition(fragment.bounds, part.bounds(for: page)) else { return nil }
            combined.add(part)
        }
        let expected = span.rectangles.reduce(CGRect.null) { $0.union($1) }
        return ReadrPDFTextSpan.samePosition(expected, combined.bounds(for: page)) ? combined : nil
    }

}
#endif
