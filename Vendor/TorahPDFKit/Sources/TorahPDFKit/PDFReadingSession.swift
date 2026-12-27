import Foundation
import Observation
import PDFTextModel
#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import UIKit
#endif

/// API stub for clients while document handling is being implemented.
@MainActor @Observable
public final class PDFReadingSession {
    public enum State: Equatable {
        case opening
        case needsPassword(wrong: Bool)
        case ready
        case failed(PDFOpenFailure)
    }

    public enum PDFOpenFailure: Error, Equatable {
        case missingFile, damaged
    }

    public private(set) var state: State = .opening
    public private(set) var pageCount: Int
    public private(set) var currentPageIndex: Int = 0
    public private(set) var outline: [PDFOutlineItem] = []
    public private(set) var hasReadableText: Bool?
    public private(set) var capabilities: ReadrPDFCapabilities = .unavailable
    public private(set) var selection: PDFSelectionInfo?
    public private(set) var annotations: [PDFUserAnnotation] = []

    public init(book: PDFBook, store: PDFLibraryStore) {
        pageCount = book.pageCount
    }

    public func open() async {}
    public func unlock(password: String) async {}
    public func close() async {}

    #if canImport(PDFKit) && canImport(UIKit)
    public func attach(_ view: PDFView) {}
    public func thumbnail(page: Int, size: CGSize) async -> CGImage? { nil }
    #endif

    public func detach() {}
    public func pageLabel(at index: Int) -> String { "" }
    public func clearSelection() {}

    public func addHighlight(colorHex: String, note: String?) async throws -> PDFUserAnnotation {
        throw CocoaError(.featureUnsupported)
    }

    public func update(_ annotation: PDFUserAnnotation) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func remove(_ id: UUID) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func annotation(at pointInView: CGPoint) -> PDFUserAnnotation? { nil }

    public func go(toPage index: Int) {}
    public func go(to item: PDFOutlineItem) {}
    public func go(to hit: PDFSearchHit) {}
    public func go(to annotation: PDFUserAnnotation) {}

    public func search(_ query: String) -> AsyncThrowingStream<PDFSearchHit, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}
