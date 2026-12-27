import Foundation
import Synchronization
import TorahPDFKit

enum MaayanotPDFLibrary {
    private static let shared = Mutex<PDFLibraryStore?>(nil)

    static func store() throws -> PDFLibraryStore {
        try shared.withLock { cached in
            if let cached { return cached }
            guard let support = AppConfig.appSupportDir else { throw CocoaError(.fileWriteUnknown) }
            let store = try PDFLibraryStore(rootURL: support.appendingPathComponent("PDFBooks", isDirectory: true))
            cached = store
            return store
        }
    }

    static func importBooks(from urls: [URL]) async -> [(url: URL, result: Result<PDFBook, any Error>)] {
        var results: [(url: URL, result: Result<PDFBook, any Error>)] = []
        for url in urls {
            do {
                let book = try await store().importBook(from: url)
                results.append((url, .success(book)))
            } catch {
                results.append((url, .failure(error)))
            }
        }
        return results
    }
}
