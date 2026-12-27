#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import UIKit

/// Transfer an unopened view's document exactly once. Thumbnails have an
/// independent document so drawing never races selection or annotation paint.
actor PDFDocumentSource {
    private(set) var previews: PDFDocument?

    func load(url: URL, password: String?) -> sending PDFDocument? {
        guard let document = PDFDocument(url: url) else { return nil }
        if document.isLocked, let password { _ = document.unlock(withPassword: password) }
        if !document.isLocked, let copy = PDFDocument(url: url) {
            if copy.isLocked, let password { _ = copy.unlock(withPassword: password) }
            if !copy.isLocked { previews = copy }
        }
        return document
    }

    func thumbnail(page index: Int, size: CGSize) -> CGImage? {
        guard let previews, !Task.isCancelled, (0..<previews.pageCount).contains(index),
              size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite,
              let page = previews.page(at: index) else { return nil }
        return page.thumbnail(of: size, for: .cropBox).cgImage
    }
}
#endif
