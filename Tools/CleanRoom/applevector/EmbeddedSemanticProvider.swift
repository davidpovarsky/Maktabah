// App-target boundary. The optional native module has no dependency on app models.
import Foundation

#if canImport(MaktabahVector)
import MaktabahVector
import CryptoKit

enum PrivateSemanticInstall {
    static let baseFiles = ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite",
                            "model.onnx", "tokenizer.json"]
    static let extraFiles = ["addons/manifest.json", "addons/mobile09/semantic-config.json",
                             "addons/mobile09/semantic-content.sqlite", "addons/mobile09/e5-fp16.sqlite"]

    private struct Catalog: Decodable {
        struct Book: Decodable { let size: Int; let sha256: String }
        let format: Int
        let scope: String
        let books: [String: Book]
    }

    struct Stamp: Codable, Equatable {
        let inode: UInt64
        let size: UInt64
        let modified: Date

        init(_ file: URL) throws {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let number = attributes[.systemFileNumber] as? NSNumber,
                  let length = attributes[.size] as? NSNumber,
                  let date = attributes[.modificationDate] as? Date else { throw Failure.invalid }
            inode = number.uint64Value
            size = length.uint64Value
            modified = date
        }
    }

    struct Active {
        let directory: URL
        let trusted: TrustedSemanticPackage
    }

    private struct Receipt: Codable {
        let trusted: TrustedSemanticPackage
        let generation: UUID
        let books: [String: Stamp]
    }

    private struct Head: Codable {
        let current: Receipt
        let previous: Receipt?
    }

    private struct Snapshot: Equatable {
        let directory: URL
        let trusted: TrustedSemanticPackage
        let files: [Stamp]
        let books: [String: Stamp]
    }

    // Rehash all books and reopen the model on the first read in each process.
    // The cache is valid only while every book, asset and receipt matches.
    private final class ValidationCache: @unchecked Sendable {
        let lock = NSLock()
        var snapshot: Snapshot?
    }
    private static let validation = ValidationCache()

    static func additionalFiles(_ profile: String) -> [String] {
        ["addons/manifest.json"] + baseFiles.prefix(3).map { "addons/" + profile + "/" + $0 }
    }

    enum Failure: Error { case invalid, stale }

    private static func checkDirectory(_ url: URL) throws {
        let files = FileManager.default
        guard url.isFileURL, (url.host ?? "").isEmpty,
              try files.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeDirectory
        else { throw Failure.invalid }
    }

    private static func store(_ library: URL) throws -> URL {
        let namespace = library.deletingLastPathComponent()
        guard library.lastPathComponent == "Library", namespace.lastPathComponent == "SefariaMobile" else {
            throw Failure.invalid
        }
        try checkDirectory(namespace)
        try checkDirectory(library)
        return namespace.appendingPathComponent("SemanticGenerations", isDirectory: true)
    }

    private static func inventory(_ library: URL) throws -> [String: Stamp] {
        let files = FileManager.default
        let names = try files.contentsOfDirectory(atPath: library.path).filter { $0.hasSuffix(".zip") }
        var result: [String: Stamp] = [:]
        for name in names {
            guard result[name] == nil else { throw Failure.invalid }
            result[name] = try Stamp(library.appendingPathComponent(name))
        }
        return result
    }

    private static func pinnedJSON<T: Decodable>(_ url: URL, digest: String) throws -> T {
        guard try Stamp(url).size <= 32 * 1024 * 1024 else { throw Failure.invalid }
        let bytes = try Data(contentsOf: url)
        guard SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == digest else {
            throw Failure.invalid
        }
        return try JSONDecoder().decode(T.self, from: bytes)
    }

    private static func verifyBooks(_ library: URL, catalog: URL, trusted: TrustedSemanticPackage) throws -> [String: Stamp] {
        let expected: Catalog = try pinnedJSON(catalog, digest: trusted.catalogSHA256)
        let books = try inventory(library)
        guard expected.format == 1, !trusted.scope.isEmpty, expected.scope == trusted.scope, !books.isEmpty,
              Set(books.keys) == Set(expected.books.keys) else { throw Failure.stale }
        for (name, book) in expected.books {
            try Task.checkCancellation()
            guard book.size > 0, books[name]?.size == UInt64(book.size) else { throw Failure.stale }
            let handle = try FileHandle(forReadingFrom: library.appendingPathComponent(name))
            defer { try? handle.close() }
            var hash = SHA256()
            while try autoreleasepool(invoking: {
                guard let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty else { return false }
                hash.update(data: chunk)
                return true
            }) {}
            guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == book.sha256 else {
                throw Failure.stale
            }
        }
        return books
    }

    private static func load(_ receipt: Receipt, from root: URL, library: URL) throws -> Active {
        let trusted = receipt.trusted
        try trusted.validate()
        let generation = root.appendingPathComponent(receipt.generation.uuidString)
        try checkDirectory(generation)
        let directory = generation.appendingPathComponent("semantic")
        try checkLayout(directory, profile: trusted.profile)
        let catalog = generation.appendingPathComponent("catalog.json")
        let names = baseFiles + additionalFiles(trusted.profile)
        let stamps = try names.map { try Stamp(directory.appendingPathComponent($0)) }
        let books = try inventory(library)
        guard !books.isEmpty, books == receipt.books else { throw Failure.stale }
        let snapshot = Snapshot(directory: directory, trusted: trusted,
                                files: stamps + [try Stamp(catalog)], books: books)
        validation.lock.lock()
        defer { validation.lock.unlock() }
        if validation.snapshot != snapshot {
            guard try verifyBooks(library, catalog: catalog, trusted: trusted) == books else { throw Failure.stale }
            _ = try SemanticLibrary(directory: directory, trusted: trusted)
            validation.snapshot = snapshot
        }
        return Active(directory: directory, trusted: trusted)
    }

    static func current(in library: URL) throws -> Active? {
        let files = FileManager.default
        guard library.lastPathComponent == "Library",
              library.deletingLastPathComponent().lastPathComponent == "SefariaMobile" else { return nil }
        let root = try store(library)
        guard files.fileExists(atPath: root.path) else { return nil }
        try checkDirectory(root)
        let marker = root.appendingPathComponent("active.json")
        guard files.fileExists(atPath: marker.path) else { return nil }
        _ = try Stamp(marker)
        let head = try JSONDecoder().decode(Head.self, from: Data(contentsOf: marker))
        do {
            return try load(head.current, from: root, library: library)
        } catch {
            try Task.checkCancellation()
            guard let previous = head.previous else { throw error }
            return try load(previous, from: root, library: library)
        }
    }

    private static func checkLayout(_ directory: URL, profile: String) throws {
        let files = FileManager.default
        for path in ["", "addons", "addons/" + profile] {
            let folder = path.isEmpty ? directory : directory.appendingPathComponent(path)
            try checkDirectory(folder)
            let expected: Set<String>
            switch path {
            case "": expected = Set(baseFiles + ["addons"])
            case "addons": expected = ["manifest.json", profile]
            default: expected = ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite"]
            }
            guard Set(try files.contentsOfDirectory(atPath: folder.path)) == expected else { throw Failure.invalid }
        }
    }

    // Only the marker is replaced. Existing readers and failed imports retain the previous generation.
    static func publish(_ source: URL, in library: URL, trusted: TrustedSemanticPackage) throws {
        let files = FileManager.default
        try trusted.validate()
        try checkDirectory(source)
        let root = try store(library)
        let semantic = source.appendingPathComponent("semantic")
        try checkLayout(semantic, profile: trusted.profile)
        if !files.fileExists(atPath: root.path) {
            try files.createDirectory(at: root, withIntermediateDirectories: false)
        }
        try checkDirectory(root)
        let marker = root.appendingPathComponent("active.json")
        let generation = UUID()
        let stage = root.appendingPathComponent(generation.uuidString)
        try files.createDirectory(at: stage, withIntermediateDirectories: false)
        do {
            let inputCatalog = source.appendingPathComponent("catalog.json")
            let catalog = stage.appendingPathComponent("catalog.json")
            _ = try Stamp(inputCatalog)
            try files.copyItem(at: inputCatalog, to: catalog)
            let books = try verifyBooks(library, catalog: catalog, trusted: trusted)
            let destination = stage.appendingPathComponent("semantic")
            try files.createDirectory(at: destination.appendingPathComponent("addons/" + trusted.profile),
                                      withIntermediateDirectories: true)
            for name in baseFiles + additionalFiles(trusted.profile) {
                try Task.checkCancellation()
                let input = semantic.appendingPathComponent(name)
                _ = try Stamp(input)
                let output = destination.appendingPathComponent(name)
                try files.copyItem(at: input, to: output)
                _ = try Stamp(output)
            }
            try checkLayout(destination, profile: trusted.profile)
            _ = try SemanticLibrary(directory: destination, trusted: trusted)
            try checkLayout(destination, profile: trusted.profile)
            var previous: Receipt?
            if files.fileExists(atPath: marker.path) {
                _ = try Stamp(marker)
                let old = try JSONDecoder().decode(Head.self, from: Data(contentsOf: marker))
                for candidate in [old.current, old.previous].compactMap({ $0 }) {
                    if (try? load(candidate, from: root, library: library)) != nil {
                        previous = candidate
                        break
                    }
                }
            }
            guard try inventory(library) == books else { throw Failure.stale }
            try Task.checkCancellation()
            let receipt = Receipt(trusted: trusted, generation: generation, books: books)
            try JSONEncoder().encode(Head(current: receipt, previous: previous)).write(to: marker, options: .atomic)
        } catch {
            try? files.removeItem(at: stage)
            throw error
        }
    }
}

private struct SemanticRevision: Equatable {
    let url: URL
    let files: [PrivateSemanticInstall.Stamp]
    let manifest: String?
    let catalog: String?
    let base: URL
    let trusted: TrustedSemanticPackage?

    init(_ url: URL) throws {
        let request = url.standardizedFileURL
        var pin: String?
        var mobile: String?
        #if targetEnvironment(simulator)
        if let expected = ProcessInfo.processInfo.environment["MAKTABAH_INTERNAL_SEMANTIC_MANIFEST_SHA256"] {
            let library = request.deletingLastPathComponent()
            let storage = SefariaEmbeddedSharedStorage.bridgeConstants["originalLibraryStorage"] as? [String:Any]
            guard let digest = storage?["catalogSHA256"] as? String,
                  let path = storage?["libraryDirectory"] as? String,
                  URL(string:path)?.standardizedFileURL.path == library.path,
                  library.lastPathComponent == "Library", library.deletingLastPathComponent().lastPathComponent == digest,
                  digest == ProcessInfo.processInfo.environment["MAKTABAH_INTERNAL_CATALOG_SHA256"] else {
                throw LibraryBackendError.unavailableOffline
            }
            pin = expected
            mobile = digest
        }
        #endif
        self.url = request
        // The verified book inventory admits ZIPs only. Keep optional semantic
        // files adjacent to Library, never inside that verified directory.
        var policy: TrustedSemanticPackage?
        if pin != nil {
            base = request.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("semantic")
        } else if let installation = try PrivateSemanticInstall.current(in: request.deletingLastPathComponent()) {
            base = installation.directory
            policy = installation.trusted
        } else {
            base = request
        }
        self.trusted = policy
        self.manifest = pin
        self.catalog = mobile
        let extras = policy.map { PrivateSemanticInstall.additionalFiles($0.profile) }
        let names = PrivateSemanticInstall.baseFiles + (extras ?? (pin == nil ? [] : PrivateSemanticInstall.extraFiles))
        let folder = base
        do {
            files = try names.map { try PrivateSemanticInstall.Stamp(folder.appendingPathComponent($0)) }
        } catch {
            throw LibraryBackendError.unavailableOffline
        }
    }

    func open() throws -> SemanticLibrary {
        if let trusted { return try SemanticLibrary(directory: base, trusted: trusted) }
        guard let manifest, let catalog else { return try SemanticLibrary(directory:url) }
        return try SemanticLibrary(directory:base,addons:base.appendingPathComponent("addons"),
                                   manifestSHA256:manifest,mobileCatalogSHA256:catalog)
    }
}

private actor EmbeddedSemanticProvider: LibrarySearchProviding {
    let revision: SemanticRevision
    private var library: SemanticLibrary?
    init(_ revision: SemanticRevision) { self.revision = revision }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        guard request.offset >= 0, request.limit > 0, request.offset <= Int.max-request.limit else {
            throw LibraryBackendError.invalidResponse("Invalid semantic page")
        }
        try Task.checkCancellation()
        guard try SemanticRevision(revision.url) == revision else { throw LibraryBackendError.staleRequest }
        do {
            let engine: SemanticLibrary
            if let library { engine = library }
            else { engine = try revision.open(); library = engine }
            let page = try await engine.search(query:request.query,offset:request.offset,limit:request.limit,
                scopes:request.scopeWorkKeys,filters:request.filters,
                order:request.options.sortOrder == .relevance ? .relevance : .canonical,reverse:request.options.reverseSort)
            try Task.checkCancellation()
            guard try SemanticRevision(revision.url) == revision else { throw LibraryBackendError.staleRequest }
            let hits = page.hits.map(LibrarySearchHit.init(semantic:))
            return LibrarySearchPage(hits:hits,total:page.total,nextOffset:page.nextOffset,
                sourceEvidence:.init(backend:.sefariaEmbedded,rawHitCount:hits.count,allRowsMapped:true,totalRelation:"eq"))
        } catch is CancellationError { throw CancellationError() }
        catch let error as LibraryBackendError { throw error }
        catch { throw LibraryBackendError.corruptData("Invalid local semantic assets: \(error)") }
    }
}

private final class ProviderCache: @unchecked Sendable {
    static let shared = ProviderCache()
    private let lock = NSLock()
    private var cached: (SemanticRevision, EmbeddedSemanticProvider)?
    func get(_ url: URL) throws -> any LibrarySearchProviding {
        lock.lock()
        defer { lock.unlock() }
        let revision = try SemanticRevision(url)
        if let cached, cached.0 == revision { return cached.1 }
        let provider = EmbeddedSemanticProvider(revision)
        cached = (revision, provider)
        return provider
    }
}
#endif

enum EmbeddedSemanticRegistration {
    #if canImport(MaktabahVector)
    static func importPrivatePackage(from source: URL, library: URL, trusted: TrustedSemanticPackage) throws {
        try PrivateSemanticInstall.publish(source, in: library, trusted: trusted)
    }
    #endif

    static func make(directory: URL) throws -> any LibrarySearchProviding {
        #if canImport(MaktabahVector)
        return try ProviderCache.shared.get(directory)
        #else
        throw LibraryBackendError.unavailableOffline
        #endif
    }
}

#if canImport(MaktabahVector) || EDITION_SEARCH_CHECKS
extension LibrarySearchHit {
    init(semantic row: SemanticPassage) {
        let source = row.archive.map {
            ArchiveSource(catalogSHA256: $0.catalogSHA256, editionID: row.editionID,
                          segmentsSHA256: $0.segmentsSHA256, revision: $0.revision,
                          title: $0.title, ordinal: $0.ordinal)
        }
        self.init(archiveSource: source, locator: .init(backend: .sefariaEmbedded, workKey: row.workKey,
                  position: .canonicalRef(row.reference)), displayRef: row.reference, heRef: nil,
                  snippet: row.snippet, score: row.score, versionTitle: row.versionTitle, language: row.language)
    }
}

/// One reader and one independently pinned semantic generation. Neither
/// credentials nor a title-to-work inference are accepted from search results.
struct EmbeddedEditionSearch: LibrarySearchProviding {
    private let reader: SefariaEmbeddedTextAdapter
    private let engine: SemanticLibrary

    #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
    init(reader: SefariaEmbeddedTextAdapter, directory: URL, admission: Data, signature: Data,
         authority: SemanticImportAuthority) throws {
        let trusted = try authority.verify(payload: admission, signature: signature)
        guard reader.mountedCatalogSHA256 == trusted.catalogSHA256 else { throw LibraryBackendError.invalidLocator }
        try self.init(reader: reader, verified: SemanticLibrary(directory: directory, trusted: trusted))
    }
    #endif

    #if os(Linux) && EDITION_SEARCH_CHECKS
    init(fixture reader: SefariaEmbeddedTextAdapter, engine: SemanticLibrary) throws {
        try self.init(reader: reader, verified: engine)
    }
    #endif

    private init(reader: SefariaEmbeddedTextAdapter, verified engine: SemanticLibrary) throws {
        guard let pin = engine.archiveCatalog, reader.mountedCatalogSHA256 == pin,
              try SemanticLibrary.inventoryDigest(reader.mountedEditionProofs) == engine.archiveInventory else {
            throw LibraryBackendError.invalidLocator
        }
        self.reader = reader
        self.engine = engine
    }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        let page = try await engine.search(query: request.query, offset: request.offset, limit: request.limit,
            scopes: request.scopeWorkKeys, filters: request.filters,
            order: request.options.sortOrder == .relevance ? .relevance : .canonical, reverse: request.options.reverseSort)
        let hits = page.hits.map(LibrarySearchHit.init(semantic:))
        for hit in hits { _ = try await reader.section(for: hit) }
        return .init(hits: hits, total: page.total, nextOffset: page.nextOffset)
    }

    func literal(_ request: LibrarySearchRequest) throws -> LibrarySearchPage {
        try reader.literalArchiveSearch(request)
    }

    /// Merge already paged results, retaining the first ranking and each edition.
    func merge(literal: [LibrarySearchHit], semantic: [LibrarySearchHit]) async throws -> [LibrarySearchHit] {
        var seen = Set<String>(), merged = [LibrarySearchHit]()
        for hit in literal + semantic {
            _ = try await reader.section(for: hit)
            if seen.insert(hit.id).inserted { merged.append(hit) }
        }
        return merged
    }
}
#endif
