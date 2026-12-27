#if canImport(UIKit)
import Foundation
import PDFKit
import CoreGraphics
import UIKit

/// Bridge for PDF highlight annotation operations.
/// All methods are static and pure — no PDFView dependency.
@MainActor
enum PDFAnnotationBridge {

    // MARK: - Highlight Creation

    /// Creates PDFAnnotation highlights on a page, one per rect.
    /// Filters out rects with non-finite or negative dimensions to prevent PDFKit crashes.
    /// Returns the created annotations (already added to the page).
    @discardableResult
    static func createHighlight(
        on page: PDFPage,
        rects: [CGRect],
        color: UIColor
    ) -> [PDFAnnotation] {
        let validRects = rects.filter { isValidRect($0) }
        guard !validRects.isEmpty else { return [] }

        var annotations: [PDFAnnotation] = []
        for rect in validRects {
            let annotation = PDFAnnotation(bounds: rect, forType: .highlight, withProperties: nil)
            annotation.color = color
            page.addAnnotation(annotation)
            annotations.append(annotation)
        }
        return annotations
    }

    // MARK: - Highlight Removal

    /// Removes the given annotations from the page.
    static func removeHighlight(annotations: [PDFAnnotation], from page: PDFPage) {
        for annotation in annotations {
            page.removeAnnotation(annotation)
        }
    }

    private static func isValidRect(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite
            && rect.size.width.isFinite && rect.size.height.isFinite
            && rect.size.width >= 0 && rect.size.height >= 0
    }

    static func color(_ hex: String) -> UIColor? {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : hex[...]
        guard [6, 8].contains(digits.count), let rgb = UInt32(digits.prefix(6), radix: 16) else { return nil }
        var alpha: CGFloat = 0.3
        if digits.count == 8 {
            guard let component = UInt8(digits.suffix(2), radix: 16) else { return nil }
            alpha = CGFloat(component) / 255
        }
        return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                       blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }
}
#endif
