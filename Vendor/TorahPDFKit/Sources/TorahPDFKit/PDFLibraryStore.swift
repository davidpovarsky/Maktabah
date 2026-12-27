import Foundation
@_exported import PDFTextModel
import Synchronization

public actor PDFLibraryStore {
    private let files: PDFLibraryFiles
    private let events = ChangeStreams()

    public init(rootURL: URL) throws {
        files = try PDFLibraryFiles(root: rootURL)
    }

    public func books() async throws -> [PDFBook] {
        try files.books()
    }

    public func importBook(from url: URL) async throws -> PDFBook {
        do {
            let staged = try await PDFImportStaging.prepare(
                from: url, under: files.root, inspect: PDFImportMetadata.inspect
            )
            defer { staged.discard() }
            try Task.checkCancellation()
            let (book, added) = try files.publish(staged)
            if added { events.send(.books) }
            return book
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PDFImportStaging.failure(error)
        }
    }

    public func rename(_ id: String, to title: String) async throws {
        try files.updateBook(id) { $0.title = title }
        events.send(.books)
    }

    public func delete(_ id: String) async throws {
        try files.delete(id)
        events.send(.books)
        events.send(.annotations(bookID: id))
    }

    public func fileURL(for id: String) async throws -> URL {
        try files.fileURL(id)
    }

    public func place(for id: String) async -> PDFReadingPlace? {
        try? files.place(id)
    }

    public func setPlace(_ place: PDFReadingPlace, for id: String) async throws {
        try files.setPlace(place, for: id)
    }

    public func recordOpened(_ id: String) async throws {
        try files.updateBook(id) { $0.lastOpenedAt = .now }
        events.send(.books)
    }

    func unlocked(_ id: String, pageCount: Int) async throws {
        try files.updateBook(id) { $0.pageCount = pageCount }
        events.send(.books)
    }

    public func annotations(for id: String) async throws -> [PDFUserAnnotation] {
        try files.annotations(id)
    }

    public func save(_ annotation: PDFUserAnnotation, for id: String) async throws {
        try files.save(annotation, for: id)
        events.send(.annotations(bookID: id))
    }

    public func deleteAnnotation(_ annotationID: UUID, for id: String) async throws {
        try files.deleteAnnotation(annotationID, for: id)
        events.send(.annotations(bookID: id))
    }

    public nonisolated func changes() -> AsyncStream<PDFLibraryChange> {
        events.subscribe()
    }
}

// Register synchronously so that an immediate import cannot beat a new listener.
private final class ChangeStreams: Sendable {
    typealias Stream = AsyncStream<PDFLibraryChange>
    private let listeners = Mutex<[UUID: Stream.Continuation]>([:])

    func subscribe() -> Stream {
        let id = UUID()
        let (stream, continuation) = Stream.makeStream()
        continuation.onTermination = { [weak self] _ in
            self?.listeners.withLock { $0[id] = nil }
        }
        listeners.withLock { $0[id] = continuation }
        return stream
    }

    func send(_ event: PDFLibraryChange) {
        let current = listeners.withLock { Array($0.values) }
        for listener in current { listener.yield(event) }
    }

    deinit {
        let current = listeners.withLock { Array($0.values) }
        for listener in current { listener.finish() }
    }
}
