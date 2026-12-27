#if canImport(PDFKit) && canImport(UIKit)
import PDFKit
import PDFTextModel

/// Consumer demand drives page preparation. A slow or abandoned stream
/// holds at most one page of hits and never starts a background scan.
@MainActor
final class PDFSearchCursor {
    private weak var document: PDFDocument?
    private let query: String
    private let pageAt: (PDFDocument, Int) -> PDFPage?
    private let label: (Int) -> String?
    private var page = 0
    private var buffered: ArraySlice<PDFSearchHit> = []

    init(query: String, document: PDFDocument,
         pageAt: @escaping (PDFDocument, Int) -> PDFPage? = { $0.page(at: $1) },
         label: @escaping (Int) -> String?) {
        self.pageAt = pageAt
        self.query = query
        self.document = document
        self.label = label
    }

    func next() async throws -> PDFSearchHit? {
        try Task.checkCancellation()
        guard let document else { return nil }
        while buffered.isEmpty {
            guard page < document.pageCount, let name = label(page) else { return nil }
            let index = page
            page += 1
            if let pdfPage = pageAt(document, index) {
                let matches = try await PDFPageProjection.hits(query, on: pdfPage, index: index, label: name)
                buffered = matches[...]
            }
            await Task.yield()
            try Task.checkCancellation()
        }
        guard label(page - 1) != nil else { return nil }
        return buffered.popFirst()
    }
}
#endif
