#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import PDFTextModel
import UIKit

@MainActor
final class PDFSessionSurface: NSObject {
    weak var view: PDFView?
    weak var document: PDFDocument?
    let renderer = PDFHighlightRenderer()
    var onPage: ((Int) -> Void)?
    var onSelection: ((PDFSelectionInfo?) -> Void)?
    var onSave: (@MainActor (PDFReadingPlace) async -> Void)?
    private(set) var saved: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var capture: Task<Void, Never>?
    private var layout: NSKeyValueObservation?
    private var restoring = false
    private var previousFindSetting: Bool?
    private var place: PDFReadingPlace?
    var destinations: [String: PDFDestination] = [:]
    var navigation: Task<Void, Never>?
    var paint: PDFSelection?

    func load(_ document: PDFDocument, place: PDFReadingPlace?, records: [PDFUserAnnotation]) {
        self.document = document
        self.place = place
        renderer.restore(records, in: document)
        if let view { mount(view, document: document) }
    }

    func close() {
        detach()
        renderer.reset()
        document = nil
        destinations = [:]
        place = nil
    }

    func attach(_ newView: PDFView, document: PDFDocument?) {
        if newView === view, newView.document === document { return }
        detach()
        view = newView
        if let document { mount(newView, document: document) }
        else { newView.document = nil }
    }

    private func mount(_ view: PDFView, document: PDFDocument) {
        restoring = true
        let center = NotificationCenter.default
        for name in [Notification.Name.PDFViewPageChanged, .PDFViewScaleChanged] {
            center.addObserver(self, selector: #selector(viewportChanged(_:)), name: name, object: view)
        }
        center.addObserver(self, selector: #selector(selectionChanged(_:)), name: .PDFViewSelectionChanged, object: view)
        if !document.allowsCopying {
            previousFindSetting = view.isFindInteractionEnabled
            view.isFindInteractionEnabled = false
        }
        view.document = document
        // PDFKit may attach with a zero-sized frame. Wait for usable bounds
        // without overwriting the saved place with the initial page notification.
        layout = view.layer.observe(\.bounds, options: [.initial, .new]) { [weak self, weak view] _, _ in
            Task { @MainActor [weak self, weak view] in
                guard let self, let view, self.view === view, self.restoring, !view.bounds.isEmpty else { return }
                self.restore(in: view)
            }
        }
    }

    private func restore(in view: PDFView) {
        guard let document, view.document === document else { return }
        layout = nil
        view.layoutIfNeeded()
        if let place, (0..<document.pageCount).contains(place.pageIndex),
           let page = document.page(at: place.pageIndex) {
            if let scale = place.scale, scale.isFinite, scale > 0 {
                view.autoScales = false
                view.scaleFactor = scale
            }
            if let x = place.pointX, let y = place.pointY, x.isFinite, y.isFinite {
                let target = PDFDestination(page: page, at: CGPoint(x: x, y: y))
                target.zoom = view.scaleFactor
                view.go(to: target)
            } else { view.go(to: page) }
            view.layoutIfNeeded()
        }
        restoring = false
        pageChanged()
    }

    func queue(index: Int) {
        save(PDFReadingPlace(pageIndex: index))
        onPage?(index)
    }

    func cancelRestore() {
        layout = nil
        restoring = false
    }

    func detach() {
        NotificationCenter.default.removeObserver(self)
        debounce?.cancel()
        capture?.cancel()
        clearNavigation()
        if let view, let document, view.document === document {
            if !restoring, let latest = snapshot() { save(latest) }
            view.document = nil
            if let previousFindSetting { view.isFindInteractionEnabled = previousFindSetting }
        }
        previousFindSetting = nil
        onSelection?(nil)
        cancelRestore()
        view = nil
    }

    private func snapshot() -> PDFReadingPlace? {
        guard let view, let document, view.document === document, !view.bounds.isEmpty,
              let page = view.currentPage else { return nil }
        let index = document.index(for: page)
        guard (0..<document.pageCount).contains(index) else { return nil }
        let native = view.currentDestination
        let point = native?.page === page ? native?.point : nil
        let zoom = view.scaleFactor
        return PDFReadingPlace(pageIndex: index, pointX: point.map { Double($0.x) }, pointY: point.map { Double($0.y) },
                               scale: zoom > 0 && zoom.isFinite && !view.autoScales ? zoom : nil)
    }

    private func save(_ latest: PDFReadingPlace) {
        place = latest
        let previous = saved
        saved = Task { [onSave] in
            await previous?.value
            await onSave?(latest)
        }
    }

    @objc private func viewportChanged(_ notification: Notification) { pageChanged() }

    func pageChanged() {
        guard !restoring, let latest = snapshot() else { return }
        onPage?(latest.pageIndex)
        debounce?.cancel()
        debounce = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            if let latest = self?.snapshot() { self?.save(latest) }
        }
    }

    func clearSelection() {
        capture?.cancel()
        onSelection?(nil)
        if let view, view.document === document, view.currentSelection != nil { view.clearSelection() }
    }

    @objc private func selectionChanged(_ notification: Notification) {
        capture?.cancel()
        onSelection?(nil)
        guard let view, let document, view.document === document else { return }
        guard document.allowsCopying, !document.isLocked else { clearSelection(); return }
        guard let original = view.currentSelection, let copy = original.copy() as? PDFSelection else { return }
        capture = Task { [weak self, weak view] in
            guard let anchor = try? await PDFPageProjection.selection(copy, in: document),
                  !Task.isCancelled, let view, view.document === document,
                  view.currentSelection === original, let first = anchor.segments.first,
                  let page = document.page(at: first.pageIndex), let rect = first.rects.first else { return }
            self?.onSelection?(PDFSelectionInfo(text: anchor.quote, anchor: anchor,
                viewRect: view.convert(rect, from: page), canHighlight: document.allowsCommenting))
        }
    }

    func hit(at point: CGPoint) -> UUID? {
        guard let view, let document, view.document === document, document.allowsCopying,
              let page = view.page(for: point, nearest: false) else { return nil }
        return PDFHighlightTapResolver.resolveHighlightIDWithTolerance(atPagePoint: view.convert(point, to: page),
            onPage: page, annotationMap: renderer.annotationMap)
    }
}
#endif
