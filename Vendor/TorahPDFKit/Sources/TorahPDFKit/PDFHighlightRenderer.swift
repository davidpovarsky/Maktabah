#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import PDFTextModel
import UIKit

@MainActor
final class PDFHighlightRenderer {
    private(set) var annotationMap: [UUID: [PDFAnnotation]] = [:]
    private var painted: [UUID: PDFUserAnnotation] = [:]
    private var pending: Task<Void, Never>?

    func reset() {
        pending?.cancel()
        pending = nil
        for annotations in annotationMap.values {
            for annotation in annotations { annotation.page?.removeAnnotation(annotation) }
        }
        annotationMap.removeAll()
        painted.removeAll()
    }

    func restore(_ records: [PDFUserAnnotation], in document: PDFDocument?) {
        pending?.cancel()
        guard let document, document.allowsCopying, document.allowsCommenting, !document.isLocked
        else { reset(); return }
        pending = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            var current: [UUID: PDFUserAnnotation] = [:]
            for (offset, record) in records.enumerated() {
                if offset.isMultiple(of: 64) { await Task.yield() }
                if Task.isCancelled { return }
                current[record.id] = record
            }
            for (id, record) in painted where current[id] != record {
                for annotation in annotationMap.removeValue(forKey: id) ?? [] {
                    annotation.page?.removeAnnotation(annotation)
                }
                painted[id] = nil
                await Task.yield()
                if Task.isCancelled { return }
            }
            for record in records where painted[record.id] == nil {
                if Task.isCancelled { return }
                await apply(record, in: document)
                await Task.yield()
            }
        }
    }

    private func apply(_ record: PDFUserAnnotation, in document: PDFDocument) async {
        guard let color = PDFAnnotationBridge.color(record.colorHex) else { return }
        var pages: [(PDFPage, [CGRect])] = []
        // Verify the entire anchor before adding any part of a multi-page mark.
        for segment in record.anchor.segments {
            guard (0..<document.pageCount).contains(segment.pageIndex),
                  let page = document.page(at: segment.pageIndex),
                  (try? await PDFPageProjection.verify(segment, on: page)) == true else { return }
            pages.append((page, segment.rects))
        }
        guard !Task.isCancelled else { return }
        var created: [PDFAnnotation] = []
        var slice = ContinuousClock.now
        for (page, rects) in pages {
            for rect in rects {
                created += PDFAnnotationBridge.createHighlight(on: page, rects: [rect], color: color)
                if slice.duration(to: .now) >= .milliseconds(2) {
                    await Task.yield()
                    if Task.isCancelled {
                        for mark in created { mark.page?.removeAnnotation(mark) }
                        return
                    }
                    slice = .now
                }
            }
        }
        annotationMap[record.id] = created
        painted[record.id] = record
    }
}
#endif
