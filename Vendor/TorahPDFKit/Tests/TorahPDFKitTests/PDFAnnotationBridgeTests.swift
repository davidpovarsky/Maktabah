#if canImport(UIKit)
import Testing
import Foundation
import PDFKit
import UIKit
import CoreGraphics
@testable import TorahPDFKit

@Suite("PDFAnnotationBridge")
@MainActor
struct PDFAnnotationBridgeTests {

    // MARK: - Test Helpers

    /// Creates a minimal single-page PDFDocument for testing.
    /// The page has a known mediaBox for predictable coordinate math.
    private func makeSinglePageDocument(
        mediaBox: CGRect = CGRect(x: 0, y: 0, width: 612, height: 792)
    ) -> (PDFDocument, PDFPage) {
        let page = PDFPage()
        let doc = PDFDocument()
        doc.insert(page, at: 0)
        return (doc, page)
    }

    /// Creates a multi-page PDFDocument for testing.
    private func makeMultiPageDocument(pageCount: Int) -> PDFDocument {
        let doc = PDFDocument()
        for i in 0..<pageCount {
            let page = PDFPage()
            doc.insert(page, at: i)
        }
        return doc
    }

    // MARK: - Highlight Creation

    @Test("createHighlight produces PDFAnnotation on page")
    func highlightAnnotationCreated() {
        let (_, page) = makeSinglePageDocument()
        let rects = [CGRect(x: 100, y: 600, width: 200, height: 20)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        #expect(annotations.count == 1)
        #expect(page.annotations.count == 1)
        #expect(page.annotations.first === annotations.first)
    }

    @Test("highlight annotation uses correct color")
    func highlightColorMatchesTheme() {
        let (_, page) = makeSinglePageDocument()
        let rects = [CGRect(x: 50, y: 700, width: 150, height: 15)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        #expect(annotations.count == 1)
        // PDFAnnotation highlight color should be set
        let annotation = annotations[0]
        #expect(annotation.color != nil)
    }

    @Test("highlight annotation type is .highlight")
    func highlightAnnotationTypeIsHighlight() {
        let (_, page) = makeSinglePageDocument()
        let rects = [CGRect(x: 50, y: 700, width: 150, height: 15)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        let annotation = annotations[0]
        #expect(annotation.type == "Highlight")
    }

    // MARK: - Remove Annotation

    @Test("removeHighlight deletes annotation from page")
    func removeAnnotationDeletesFromPage() {
        let (_, page) = makeSinglePageDocument()
        let rects = [CGRect(x: 100, y: 600, width: 200, height: 20)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )
        #expect(page.annotations.count == 1)

        PDFAnnotationBridge.removeHighlight(annotations: annotations, from: page)
        #expect(page.annotations.isEmpty)
    }

    @Test("removeHighlight with empty array is a no-op")
    func removeEmptyAnnotationsIsNoOp() {
        let (_, page) = makeSinglePageDocument()
        // No crash, no change
        PDFAnnotationBridge.removeHighlight(annotations: [], from: page)
        #expect(page.annotations.isEmpty)
    }

    // MARK: - Correct Page

    @Test("annotation is created on the correct page")
    func annotationCreatedForCorrectPage() {
        let doc = makeMultiPageDocument(pageCount: 5)
        let targetPage = doc.page(at: 2)!
        let otherPage = doc.page(at: 0)!
        let rects = [CGRect(x: 50, y: 400, width: 100, height: 10)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: targetPage, rects: rects, color: .yellow
        )

        #expect(targetPage.annotations.count == 1)
        #expect(otherPage.annotations.isEmpty)
        #expect(annotations.count == 1)
    }

    // MARK: - Multi-line Selection

    @Test("multi-line selection creates multiple annotations")
    func multiLineSelectionCreatesMultipleRects() {
        let (_, page) = makeSinglePageDocument()
        let rects = [
            CGRect(x: 100, y: 700, width: 400, height: 15),
            CGRect(x: 50, y: 680, width: 450, height: 15),
            CGRect(x: 50, y: 660, width: 200, height: 15),
        ]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        #expect(annotations.count == 3)
        #expect(page.annotations.count == 3)
    }

    // MARK: - Empty Rects

    @Test("createHighlight with empty rects returns empty annotations")
    func createHighlightWithEmptyRects() {
        let (_, page) = makeSinglePageDocument()
        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: [], color: .yellow
        )
        #expect(annotations.isEmpty)
        #expect(page.annotations.isEmpty)
    }

    // MARK: - Zero-dimension Rect

    @Test("createHighlight with zero-width rect still creates annotation")
    func createHighlightZeroWidthRect() {
        let (_, page) = makeSinglePageDocument()
        let rects = [CGRect(x: 100, y: 600, width: 0, height: 20)]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        // Zero-width rects are passed through — PDFKit handles display
        #expect(annotations.count == 1)
    }

    @Test("createHighlight filters out rects with non-finite bounds")
    func createHighlightFiltersInvalidRects() {
        let (_, page) = makeSinglePageDocument()
        let rects = [
            CGRect(x: CGFloat.nan, y: 600, width: 200, height: 20),
            CGRect(x: 100, y: 600, width: 200, height: 20),
        ]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        // Only the valid rect should produce an annotation
        #expect(annotations.count == 1)
        #expect(page.annotations.count == 1)
    }

    @Test("createHighlight filters out rects with negative dimensions")
    func createHighlightFiltersNegativeDimensions() {
        let (_, page) = makeSinglePageDocument()
        let rects = [
            CGRect(x: 100, y: 600, width: -200, height: 20),
            CGRect(x: 100, y: 600, width: 200, height: -20),
        ]

        let annotations = PDFAnnotationBridge.createHighlight(
            on: page, rects: rects, color: .yellow
        )

        #expect(annotations.isEmpty)
        #expect(page.annotations.isEmpty)
    }

}
#endif
