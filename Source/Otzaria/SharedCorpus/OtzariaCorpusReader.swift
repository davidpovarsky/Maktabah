import Foundation
import TorahInspectorCore

public enum OtzariaCorpusReaderError: Error, Equatable, Sendable {
    case inactive
    case invalidRequest
    case foreignBook
    case staleGeneration
    case bookNotFound
    case ambiguousBook
    case lineNotFound
    case missingAttribution
}

/// An actual catalog result, bound to this reader and a validated generation.
/// It is not Codable and has no public initializer: a caller resolves a book
/// through catalog()/book(stableBookID:) instead of trusting a persisted row ID.
public struct OtzariaCorpusBook: Identifiable, Sendable {
    public let metadata: OtzariaBook
    public let generation: TorahCorpusGeneration
    public let edition: OtzariaCorpusEdition
    public let stableBookID: String
    fileprivate let readerID: UUID

    public var id: Int { metadata.id }

    fileprivate init(metadata: OtzariaBook, snapshot: TorahCorpusSnapshot, readerID: UUID) {
        self.metadata = metadata
        generation = snapshot.generation
        edition = .baseLineContent
        stableBookID = OtzariaCorpusIdentity.stableBookID(bookID: metadata.id, filePath: metadata.filePath)
        self.readerID = readerID
    }
}

public struct OtzariaCorpusCatalog: Sendable {
    public let generation: TorahCorpusGeneration
    public let nodes: [OtzariaLibraryNode]
    public let books: [OtzariaCorpusBook]
    public let attribution: [TorahSourceAttribution]
}

public struct OtzariaCorpusRead: Sendable {
    public let book: OtzariaCorpusBook
    public let lines: [OtzariaBookLine]
    public let source: TorahSourceReference
    public let attribution: [TorahSourceAttribution]

    /// Quote only the original repository's decoded text. Search snippets are
    /// never accepted here. Attribution comes from the validated host corpus.
    public func citation(attributionIndex: Int = 0) throws -> TorahCitation {
        guard attribution.indices.contains(attributionIndex) else {
            throw OtzariaCorpusReaderError.missingAttribution
        }
        return TorahCitation(
            source: source,
            originalReference: source.canonicalRef,
            segmentReferences: lines.map { Self.lineReference(bookID: book.id, lineIndex: $0.lineIndex) },
            text: lines.map(\.text).joined(separator: "\n"),
            attribution: attribution[attributionIndex]
        )
    }

    fileprivate static func lineReference(bookID: Int, lineIndex: Int) -> String {
        OtzariaCorpusIdentity.lineReference(bookID: bookID, lineIndex: lineIndex)
    }
}

public struct OtzariaCorpusTableOfContents: Sendable {
    public let book: OtzariaCorpusBook
    public let entries: [OtzariaTOCEntry]
}

public struct OtzariaCorpusLinks: Sendable {
    public let book: OtzariaCorpusBook
    public let sourceLine: OtzariaBookLine
    public let sources: [OtzariaLinkedSource]
    public let attribution: [TorahSourceAttribution]
}

/// Public access to the original Otzaria reader implementation. The host passes
/// its existing Core access object, including its original index validator and
/// installer-compatible lease provider. This product does not manufacture a
/// validator, install data, change backends, or advertise a search capability.
///
/// Every database handle is opened after Core acquires its shared lease and is
/// closed before that lease is released. No app bridge/installer is entered
/// inside the shared scope, so this path never nests the original exclusive
/// mutation lock. The actual checked-writer adoption remains a host requirement.
public actor OtzariaCorpusReader {
    private let access: TorahCorpusAccess
    private let readerID = UUID()
    private var active = true

    private struct Request: Sendable {
        let cancel: @Sendable () -> Void
        let drain: @Sendable () async -> Void
    }
    private var requests: [UUID: Request] = [:]

    public init(access: TorahCorpusAccess) {
        self.access = access
    }

    deinit {
        for request in requests.values { request.cancel() }
    }

    public func catalog() async throws -> OtzariaCorpusCatalog {
        let id = readerID
        return try await perform { snapshot in
            let database = try Self.open(snapshot)
            defer { database.close() }
            let library = try await OtzariaSQLiteLibraryRepository(database: database).loadLibrary()
            try Task.checkCancellation()
            return OtzariaCorpusCatalog(
                generation: snapshot.generation,
                nodes: library.nodes,
                books: library.books.map { OtzariaCorpusBook(metadata: $0, snapshot: snapshot, readerID: id) },
                attribution: snapshot.attribution
            )
        }
    }

    /// Resolve an exact stable key; do not use a numeric-ID fallback if a
    /// persisted book path no longer names the same work.
    public func book(stableBookID: String) async throws -> OtzariaCorpusBook {
        guard !stableBookID.isEmpty, stableBookID.utf8.count <= 4_096, !stableBookID.contains("\0") else {
            throw OtzariaCorpusReaderError.invalidRequest
        }
        let catalog = try await catalog()
        let matches = catalog.books.filter { $0.stableBookID.utf8.elementsEqual(stableBookID.utf8) }
        guard matches.count == 1, let book = matches.first else {
            throw matches.isEmpty ? OtzariaCorpusReaderError.bookNotFound : .ambiguousBook
        }
        return book
    }

    /// Exact source label in a reader-issued base edition. Preserve the
    /// original read's generation checks, provenance and content decoding.
    public func read(_ book: OtzariaCorpusBook, exactHebrewReference reference: String) async throws -> OtzariaCorpusRead {
        try validateReader(book)
        guard book.edition == .baseLineContent, !reference.isEmpty,
              reference.utf8.count <= 4096, !reference.contains("\0") else {
            throw OtzariaCorpusReaderError.invalidRequest
        }
        let id = readerID
        let index = try await perform { snapshot in
            try Self.validate(book, snapshot: snapshot, readerID: id)
            let database = try Self.open(snapshot)
            defer { database.close() }
            return try await OtzariaSQLiteBookTextRepository(database: database)
                .exactHebrewLine(bookId: book.id, reference: reference)
        }
        guard let index else { throw OtzariaCorpusReaderError.lineNotFound }
        let value = try await read(book, startingAtLineIndex: index, limit: 1)
        guard value.lines.first?.heRef?.utf8.elementsEqual(reference.utf8) == true else {
            throw OtzariaCorpusReaderError.lineNotFound
        }
        return value
    }

    /// The returned range consists solely of actual rows. A missing requested
    /// starting line is rejected instead of silently reading the next line.
    public func read(
        _ book: OtzariaCorpusBook,
        startingAtLineIndex: Int,
        endingAtLineIndex: Int? = nil,
        limit: Int = 100
    ) async throws -> OtzariaCorpusRead {
        guard startingAtLineIndex >= 0, (1...1_000).contains(limit) else {
            throw OtzariaCorpusReaderError.invalidRequest
        }
        if let end = endingAtLineIndex {
            _ = try OtzariaCorpusAddress(bookID: book.id, startLine: startingAtLineIndex, endLine: end)
        }
        try validateReader(book)
        let id = readerID
        return try await perform { snapshot in
            try Self.validate(book, snapshot: snapshot, readerID: id)
            let database = try Self.open(snapshot)
            defer { database.close() }
            let rows = try await OtzariaSQLiteBookTextRepository(database: database)
                .lines(bookId: book.id, startingAtLineIndex: startingAtLineIndex, limit: limit)
            try Task.checkCancellation()
            let lines = rows.filter { row in
                row.lineIndex >= startingAtLineIndex && row.lineIndex - startingAtLineIndex < 1_000
                    && (endingAtLineIndex.map { end in row.lineIndex <= end } ?? true)
            }
            guard let first = lines.first, first.lineIndex == startingAtLineIndex,
                  let last = lines.last,
                  endingAtLineIndex == nil || last.lineIndex == endingAtLineIndex,
                  lines.allSatisfy({ $0.bookId == book.id && $0.lineIndex >= startingAtLineIndex }),
                  zip(lines, lines.dropFirst()).allSatisfy({ pair in pair.0.lineIndex < pair.1.lineIndex }) else {
                throw OtzariaCorpusReaderError.lineNotFound
            }
            let address = try OtzariaCorpusAddress(bookID: book.id, startLine: first.lineIndex, endLine: last.lineIndex)
            let reference = address.canonicalRef
            let source = TorahSourceReference(
                providerID: OtzariaCorpusIdentity.providerID,
                stableBookID: book.stableBookID,
                editionID: book.edition.rawValue,
                profileID: snapshot.generation.profileID,
                generationID: snapshot.generation.id,
                canonicalRef: reference,
                sectionRef: lines.count == 1 ? nil : reference,
                startLine: first.lineIndex,
                endLine: last.lineIndex
            )
            try source.validate()
            return OtzariaCorpusRead(book: book, lines: lines, source: source, attribution: snapshot.attribution)
        }
    }

    public func tableOfContents(_ book: OtzariaCorpusBook) async throws -> OtzariaCorpusTableOfContents {
        try validateReader(book)
        let id = readerID
        return try await perform { snapshot in
            try Self.validate(book, snapshot: snapshot, readerID: id)
            let database = try Self.open(snapshot)
            defer { database.close() }
            let entries = try await OtzariaSQLiteBookTextRepository(database: database).tableOfContents(bookId: book.id)
            try Task.checkCancellation()
            guard entries.allSatisfy({ $0.bookId == book.id }) else {
                throw OtzariaCorpusReaderError.invalidRequest
            }
            return OtzariaCorpusTableOfContents(book: book, entries: entries)
        }
    }

    public func links(_ book: OtzariaCorpusBook, lineIndex: Int) async throws -> OtzariaCorpusLinks {
        guard lineIndex >= 0 else { throw OtzariaCorpusReaderError.invalidRequest }
        try validateReader(book)
        let id = readerID
        return try await perform { snapshot in
            try Self.validate(book, snapshot: snapshot, readerID: id)
            let database = try Self.open(snapshot)
            defer { database.close() }
            // Resolve the real line primary key before using the original link
            // query; no external caller can supply an arbitrary line ID.
            let lines = try await OtzariaSQLiteBookTextRepository(database: database)
                .lines(bookId: book.id, startingAtLineIndex: lineIndex, limit: 1)
            try Task.checkCancellation()
            guard let line = lines.first, line.bookId == book.id, line.lineIndex == lineIndex else {
                throw OtzariaCorpusReaderError.lineNotFound
            }
            let sources = try await OtzariaSQLiteSourceRepository(database: database).sources(for: line)
            try Task.checkCancellation()
            return OtzariaCorpusLinks(book: book, sourceLine: line, sources: sources, attribution: snapshot.attribution)
        }
    }

    /// Cancel new/results delivery and wait for every started operation to close
    /// its original database handle and release the Core lease. SQLite work
    /// already executing on its original serial queue is drained, not pretended
    /// to have been forcibly interrupted.
    public func retire() async {
        active = false
        let pending = Array(requests.values)
        for request in pending { request.cancel() }
        for request in pending { await request.drain() }
    }

    private func validateReader(_ book: OtzariaCorpusBook) throws {
        guard active else { throw OtzariaCorpusReaderError.inactive }
        guard book.readerID == readerID else { throw OtzariaCorpusReaderError.foreignBook }
    }

    private static func validate(
        _ book: OtzariaCorpusBook,
        snapshot: TorahCorpusSnapshot,
        readerID: UUID
    ) throws {
        guard book.readerID == readerID else { throw OtzariaCorpusReaderError.foreignBook }
        guard book.generation == snapshot.generation,
              book.generation.id.utf8.elementsEqual(snapshot.generation.id.utf8) else {
            throw OtzariaCorpusReaderError.staleGeneration
        }
    }

    private static func open(_ snapshot: TorahCorpusSnapshot) throws -> OtzariaSQLiteConnection {
        try Task.checkCancellation()
        return try OtzariaSQLiteConnection.openReadOnly(url: snapshot.paths.databaseURL)
    }

    private func perform<Value: Sendable>(
        _ operation: @escaping @Sendable (TorahCorpusSnapshot) async throws -> Value
    ) async throws -> Value {
        guard active else { throw OtzariaCorpusReaderError.inactive }
        try Task.checkCancellation()
        let id = UUID()
        let access = self.access
        let task = Task { try await access.withSnapshot(operation) }
        requests[id] = Request(cancel: { task.cancel() }, drain: { _ = await task.result })
        defer { requests.removeValue(forKey: id) }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            guard active else { throw OtzariaCorpusReaderError.inactive }
            return value
        } onCancel: {
            task.cancel()
        }
    }
}
