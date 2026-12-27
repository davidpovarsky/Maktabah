#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import PDFTextModel
import UIKit

extension PDFSessionSurface {
    func go(toPage index: Int, outlineID: String? = nil, anchor: PDFTextAnchor? = nil, paint: Bool = false) {
        guard let document, (0..<document.pageCount).contains(index),
              let page = document.page(at: index) else { return }
        guard let view, view.document === document, !view.bounds.isEmpty else {
            queue(index: index)
            return
        }
        clearNavigation()
        cancelRestore()
        view.layoutIfNeeded()
        if let outlineID, let target = destinations[outlineID], target.page === page {
            show(target, on: page, in: view)
        } else if view.currentPage !== page {
            view.go(to: page)
        }
        view.layoutIfNeeded()
        pageChanged()
        guard let anchor, anchor.pageIndex == index, document.allowsCopying else { return }
        navigation = Task { [weak self, weak view] in
            guard let first = anchor.segments.first,
                  let native = try? await PDFPageProjection.nativeSelection(first, on: page) else { return }
            for segment in anchor.segments.dropFirst() {
                guard (0..<document.pageCount).contains(segment.pageIndex),
                      let next = document.page(at: segment.pageIndex),
                      (try? await PDFPageProjection.verify(segment, on: next)) == true else { return }
            }
            guard !Task.isCancelled, let view, view.document === document, view.currentPage === page else { return }
            let rect = native.bounds(for: page)
            if !view.bounds.insetBy(dx: -1, dy: -1).contains(view.convert(rect, from: page)) {
                view.go(to: rect, on: page)
                view.layoutIfNeeded()
            }
            guard paint, let selection = ReadrPDFSearchPaint.show(native, in: view) else { return }
            self?.paint = selection
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard self?.paint === selection else { return }
            ReadrPDFSearchPaint.clear(selection, from: view)
            self?.paint = nil
        }
    }

    private func show(_ target: PDFDestination, on page: PDFPage, in view: PDFView) {
        let destination = PDFDestination(page: page, at: target.point)
        // /Fit may encode unspecified zoom as the largest finite value.
        if target.zoom > 0, target.zoom != kPDFDestinationUnspecifiedValue {
            view.autoScales = false
            view.scaleFactor = target.zoom
        }
        destination.zoom = view.scaleFactor
        if target.point.x == kPDFDestinationUnspecifiedValue, target.point.y == kPDFDestinationUnspecifiedValue {
            view.go(to: page)
        } else { view.go(to: destination) }
    }

    func clearNavigation() {
        navigation?.cancel()
        navigation = nil
        if let paint, let view { ReadrPDFSearchPaint.clear(paint, from: view) }
        paint = nil
    }
}
#endif
