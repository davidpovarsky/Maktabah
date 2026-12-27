import Foundation
@_exported import PDFTextModel

/// API stub. Reject writes until persistence is available.
public actor PDFLibraryStore {
    public init(rootURL: URL) throws {}

    public func books() async throws -> [PDFBook] { [] }

    public func importBook(from url: URL) async throws -> PDFBook {
        throw CocoaError(.featureUnsupported)
    }

    public func rename(_ id: String, to title: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func delete(_ id: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func fileURL(for id: String) async throws -> URL {
        throw CocoaError(.featureUnsupported)
    }

    public func place(for id: String) async -> PDFReadingPlace? { nil }

    public func setPlace(_ place: PDFReadingPlace, for id: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func recordOpened(_ id: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func annotations(for id: String) async throws -> [PDFUserAnnotation] { [] }

    public func save(_ annotation: PDFUserAnnotation, for id: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public func deleteAnnotation(_ annotationID: UUID, for id: String) async throws {
        throw CocoaError(.featureUnsupported)
    }

    public nonisolated func changes() -> AsyncStream<PDFLibraryChange> {
        AsyncStream { $0.finish() }
    }
}
