import Foundation
import CryptoKit
import OtzariaSharedCorpus
import TorahInspectorCore
#if os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE
import OriginalZayitC
#endif

public enum OtzariaSharedZayitError: Error, Equatable, Sendable {
    case nativeArtifactUnavailable
    case inactive
    case invalidAttribution
    case invalidRequest
    case invalidCursor
    case staleGeneration
    case invalidOriginalResult
}

/// One original Zayit repository and one Core access object for a consumer app.
/// Maktabah itself keeps its existing scene repository; it does not instantiate
/// this runtime alongside that repository. Notebook/Anytype retain this owner
/// for their session and use its reader plus concrete registrations.
public actor OtzariaSharedZayitRuntime {
    public nonisolated static var isNativeArtifactAvailable: Bool {
        #if os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE
        true
        #else
        false
        #endif
    }

    public nonisolated let reader: OtzariaCorpusReader
    private let access: TorahCorpusAccess
    private nonisolated let lifetime: OriginalZayitLifetime
    private nonisolated let attribution: TorahSourceAttribution
    private let mode: ZayitSearchMatchMode
    private let identity = UUID()
    #if os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE
    private let repository: ZayitSearchRepository
    #endif
    private struct Work: Sendable {
        let cancel: @Sendable () -> Void
        let drain: @Sendable () async -> Void
    }
    private var work: [UUID: Work] = [:]

    /// Performs actual Core manifest/checksum validation and opens the original
    /// Tantivy/lexical/database engine before returning a usable owner. No
    /// existence-only validator or replacement index is supplied.
    public init(
        paths: TorahCorpusPaths,
        attribution: [TorahSourceAttribution],
        mode: ZayitSearchMatchMode = .exact
    ) async throws {
        #if os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE
        guard let primary = attribution.first, attribution.count <= 8,
              attribution.allSatisfy({ !$0.title.isEmpty && $0.title.utf8.count <= 512 }) else {
            throw OtzariaSharedZayitError.invalidAttribution
        }
        let lifetime = OriginalZayitLifetime()
        let repository = ZayitSearchRepository()
        let access = TorahCorpusAccess(
            paths: paths,
            leaseProvider: TorahCorpusFileLeaseProvider(),
            attribution: attribution,
            indexValidator: { snapshot in
                try lifetime.validate()
                let paths = try ZayitSearchDataValidator.managedPaths(
                    seforimDB: snapshot.paths.databaseURL,
                    lexicalDB: snapshot.paths.lexicalDatabaseURL,
                    indexDirectory: snapshot.paths.zayitIndexURL
                )
                // Unlike managedPaths, this opens the actual original index,
                // reader, lexical dictionary and source decoder. All handles
                // close before this callback returns to Core's shared lease.
                try await repository.validateReadOnly(paths: paths)
                try lifetime.validate()
            }
        )
        self.lifetime = lifetime
        self.repository = repository
        self.access = access
        self.reader = OtzariaCorpusReader(access: access)
        self.attribution = primary
        self.mode = mode
        _ = try await access.withSnapshot { $0.generation }
        #else
        throw OtzariaSharedZayitError.nativeArtifactUnavailable
        #endif
    }

    deinit {
        lifetime.revoke()
        for item in work.values { item.cancel() }
    }

    /// Registration itself performs no I/O. Initialization above already
    /// required the true native artifact and successful original engine open.
    public nonisolated func providerRegistrations() throws -> [TorahProviderRegistration] {
        try lifetime.validate()
        return [
            reader.providerRegistration(attribution: attribution),
            TorahProviderRegistration(
                descriptor: .init(
                    id: "zayit", displayName: "זית", connectivity: .local,
                    capabilities: [.search],
                    attribution: .init(title: "Zayit", license: "AGPL-3.0-or-later"),
                    corpusID: OtzariaCorpusIdentity.corpusID
                ),
                search: { [weak self] request in
                    guard let self else { throw TorahProviderError.unavailable("zayit") }
                    return try await self.search(request)
                }
            ),
        ]
    }

    public func availability() async throws -> TorahCorpusAvailability {
        let access = access
        return try await run { try await access.availability() }
    }

    public func search(_ request: TorahProviderSearchRequest) async throws -> TorahProviderSearchPage {
        try lifetime.validate()
        guard !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              request.query.utf8.count <= 4_096, !request.query.contains("\0"),
              (1...100).contains(request.limit) else { throw OtzariaSharedZayitError.invalidRequest }
        #if os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE
        let repository = repository
        let access = access
        let reader = reader
        let identity = identity
        let mode = mode
        let queryDigest = SHA256.hash(data: Data(request.query.utf8)).map { String(format: "%02x", $0) }.joined()
        let cursor = try Cursor.decode(request.cursor, identity: identity, query: queryDigest,
                                       mode: mode.rawValue, limit: request.limit)
        return try await run {
            let queried = try await access.withSnapshot { snapshot in
                if let cursor, !cursor.generation.utf8.elementsEqual(snapshot.generation.id.utf8) {
                    throw OtzariaSharedZayitError.staleGeneration
                }
                let paths = try ZayitSearchDataValidator.managedPaths(
                    seforimDB: snapshot.paths.databaseURL,
                    lexicalDB: snapshot.paths.lexicalDatabaseURL,
                    indexDirectory: snapshot.paths.zayitIndexURL
                )
                let page = try await repository.searchReadOnly(
                    paths: paths, query: request.query, near: mode.nearValue,
                    offset: cursor?.offset ?? 0, limit: request.limit, filters: .init()
                )
                guard page.hits.count <= request.limit else {
                    throw OtzariaSharedZayitError.invalidOriginalResult
                }
                return (page, snapshot.generation)
            }
            let (page, generation) = queried
            // Resolve one original catalog per page; each hit then reads only its
            // exact original line, under the same canonical generation fence.
            let catalog = try await reader.catalog()
            guard catalog.generation == generation,
                  catalog.generation.id.utf8.elementsEqual(generation.id.utf8) else {
                throw OtzariaSharedZayitError.staleGeneration
            }
            var hits: [TorahSearchHit] = []
            for hit in page.hits {
                try Task.checkCancellation()
                guard let bookID = Int(exactly: hit.bookId), bookID >= 0, hit.lineIndex >= 0 else {
                    throw OtzariaSharedZayitError.invalidOriginalResult
                }
                let matching = catalog.books.filter {
                    $0.id == bookID && $0.stableBookID.utf8.elementsEqual(hit.stableBookKey.utf8)
                }
                guard matching.count == 1, let book = matching.first else {
                    throw OtzariaSharedZayitError.invalidOriginalResult
                }
                let read = try await reader.read(
                    book, startingAtLineIndex: hit.lineIndex, endingAtLineIndex: hit.lineIndex, limit: 1
                )
                guard let line = read.lines.first, Int64(exactly: line.id) == hit.lineId,
                      read.source.generationID?.utf8.elementsEqual(generation.id.utf8) == true else {
                    throw OtzariaSharedZayitError.staleGeneration
                }
                hits.append(.init(
                    searchProviderID: "zayit", source: read.source,
                    title: line.heRef ?? book.metadata.title,
                    snippet: SearchInlineMarkupSanitizer.plainText(from: hit.snippetHtml)
                ))
            }
            _ = try await access.withSnapshot { snapshot in
                guard snapshot.generation == generation,
                      snapshot.generation.id.utf8.elementsEqual(generation.id.utf8) else {
                    throw OtzariaSharedZayitError.staleGeneration
                }
                return snapshot.generation
            }
            let next: String?
            if page.isLastPage {
                next = nil
            } else {
                let value = (cursor?.offset ?? 0).addingReportingOverflow(request.limit)
                guard !value.overflow, value.partialValue <= 10_000 else {
                    throw OtzariaSharedZayitError.invalidCursor
                }
                next = try Cursor(identity: identity, query: queryDigest, mode: mode.rawValue,
                                  limit: request.limit, offset: value.partialValue,
                                  generation: generation.id).encoded()
            }
            return TorahProviderSearchPage(hits: hits, nextCursor: next)
        }
        #else
        throw OtzariaSharedZayitError.nativeArtifactUnavailable
        #endif
    }

    /// Revoke first and drain all original reader/query work. C/SQLite work
    /// already in progress is awaited; no forced-interrupt or rollback is claimed.
    public func retire() async {
        lifetime.revoke()
        let pending = Array(work.values)
        for item in pending { item.cancel() }
        await reader.retire()
        for item in pending { await item.drain() }
    }

    private func run<Value: Sendable>(
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try lifetime.validate()
        try Task.checkCancellation()
        let id = UUID()
        let task = Task { try await operation() }
        work[id] = Work(cancel: { task.cancel() }, drain: { _ = await task.result })
        defer { work.removeValue(forKey: id) }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            try lifetime.validate()
            return value
        } onCancel: {
            task.cancel()
        }
    }

    private struct Cursor: Codable, Sendable {
        let identity: UUID
        let query: String
        let mode: String
        let limit: Int
        let offset: Int
        let generation: String

        static func decode(_ value: String?, identity: UUID, query: String,
                           mode: String, limit: Int) throws -> Cursor? {
            guard let value else { return nil }
            guard value.utf8.count <= 2_048, let data = Data(base64Encoded: value),
                  let cursor = try? JSONDecoder().decode(Cursor.self, from: data),
                  cursor.identity == identity, cursor.query.utf8.elementsEqual(query.utf8),
                  cursor.mode.utf8.elementsEqual(mode.utf8), cursor.limit == limit,
                  cursor.offset > 0, cursor.offset <= 10_000,
                  !cursor.generation.isEmpty, cursor.generation.utf8.count <= 1_024 else {
                throw OtzariaSharedZayitError.invalidCursor
            }
            return cursor
        }

        func encoded() throws -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            return try encoder.encode(self).base64EncodedString()
        }
    }
}

private final class OriginalZayitLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true

    func validate() throws {
        lock.lock()
        defer { lock.unlock() }
        guard active else { throw OtzariaSharedZayitError.inactive }
    }

    func revoke() {
        lock.lock()
        active = false
        lock.unlock()
    }
}
