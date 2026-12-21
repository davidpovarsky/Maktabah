//
//  SefariaEmbeddedSearchAdapter.swift
//  Maktabah
//
//  Downstream-owned adapter providing full-text search via original Sefaria-Mobile
//  @sefaria/search engine with exact queryProps (start, size, type).
//

import Foundation

final class SefariaEmbeddedSearchAdapter: LibrarySearchProviding, Sendable {
    static let shared = SefariaEmbeddedSearchAdapter()

    private let router: any LibrarySearchProviding

    #if canImport(MaktabahVector) || EDITION_SEARCH_CHECKS
    enum ArchiveMode { case literal, semantic }
    private struct Literal: LibrarySearchProviding {
        let pair: EmbeddedEditionSearch
        func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
            try pair.literal(request)
        }
    }

    /// The caller retains the paired reader for section(for:). No remote or
    /// title-based fallback is allowed for an explicitly selected generation.
    init(editions: EmbeddedEditionSearch, mode: ArchiveMode) {
        switch mode {
        case .literal: router = Literal(pair: editions)
        case .semantic: router = editions
        }
    }
    #endif

    private init() {
        let network = SefariaNetworkState()
        let start = Task { await network.start() }
        router = SefariaHybridSearchStore(
            local: EmbeddedArchiveSearch(directory: { try SefariaEmbeddedSharedStorage.searchDirectory() }),
            remote: EmbeddedOriginalSearch(),
            isOffline: {
                await start.value
                return await network.isOffline()
            },
            semantic: { request in
                #if canImport(MaktabahVector)
                let folder = try SefariaEmbeddedSharedStorage.searchDirectory()
                    .appendingPathComponent("semantic", isDirectory: true)
                let provider = try EmbeddedSemanticRegistration.make(directory: folder)
                return try await provider.search(request)
                #else
                throw LibraryBackendError.unavailableOffline
                #endif
            })
    }

    // MARK: - LibrarySearchProviding

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await router.search(request)
    }

    func search(request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await router.search(request)
    }

}

struct EmbeddedArchiveSearch: LocalSefariaSearch, Sendable {
    let directory: @Sendable () throws -> URL

    private static func inventory(_ folder: URL) throws -> [String: URL] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        guard FileManager.default.fileExists(atPath: folder.path) else {
            throw LibraryBackendError.unavailableOffline
        }
        var result: [String: URL] = [:]
        for url in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys),
                                                               options: [.skipsHiddenFiles]) where url.pathExtension == "zip" {
            let values = try url.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true, values.isRegularFile == true else { continue }
            let key = url.deletingPathExtension().lastPathComponent
            guard result.updateValue(url, forKey: key) == nil else { throw LibraryBackendError.staleRequest }
        }
        return result
    }

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await search(request, mode: .standard)
    }

    func search(_ request: LibrarySearchRequest, mode: SefariaOfflineMatchMode) async throws -> LibrarySearchPage {
        let folder = try directory()
        let archives = try Self.inventory(folder)
        func revision(_ files: [String: URL]) throws -> [String: String] {
            try files.mapValues { try SefariaOfflineStore.fileRevision($0) }
        }
        let before = try revision(archives)
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Maktabah/SefariaEmbedded/Search", isDirectory: true)
        let engine = SefariaOfflineSearchStore(archiveSource: { archives }, cache: cache)
        let page = try await engine.search(request, mode: mode)
        try Task.checkCancellation()
        guard try revision(Self.inventory(folder)) == before else { throw LibraryBackendError.staleRequest }
        let hits = page.hits.map { row in
            LibrarySearchHit(locator: TextLocator(backend: .sefariaEmbedded, workKey: row.locator.workKey,
                                                  position: row.locator.position),
                displayRef: row.displayRef, heRef: row.heRef, snippet: row.snippet, score: row.score,
                versionTitle: row.versionTitle, language: row.language)
        }
        return LibrarySearchPage(hits: hits, total: page.total, nextOffset: page.nextOffset)
    }
}

private struct EmbeddedOriginalSearch: LibrarySearchProviding, Sendable {
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await SefariaRuntimeManager.shared.ensureSearchReady()

        let params: [String: Any] = [
            "query": request.query,
            "offset": request.offset,
            "limit": request.limit > 0 ? request.limit : 20,
            "type": "text",
            "field": "exact",
            "appliedFilters": request.filters,
            "scopeWorkKeys": request.scopeWorkKeys,
            "sortType": "relevance",
        ]

        let paramsData = try JSONSerialization.data(withJSONObject: params)
        let paramsJson = String(data: paramsData, encoding: .utf8)

        let response = try await SefariaJSRPCBridge.shared.call(
            method: "search.query",
            paramsJson: paramsJson,
            timeoutMs: 15000
        )

        guard response.isSuccess,
              let resultJson = response.resultJson,
              let data = resultJson.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw response.error ?? SefariaRPCError(code: "SEARCH_FAILED", message: "Search query execution failed")
        }

        let rawHits = (json["hits"] as? [[String: Any]]) ?? []
        let total: Int
        if let totalInt = json["total"] as? Int {
            total = totalInt
        } else if let totalDict = json["total"] as? [String: Any], let val = totalDict["value"] as? Int {
            total = val
        } else {
            total = rawHits.count
        }
        let start = (json["start"] as? Int) ?? request.offset

        let hits: [LibrarySearchHit] = rawHits.compactMap { hitDict in
            guard let ref = hitDict["ref"] as? String else { return nil }
            let heRef = hitDict["heRef"] as? String
            let snippet = (hitDict["snippet"] as? String) ?? ""
            let score = hitDict["score"] as? Double
            let version = hitDict["version"] as? String
            let language = hitDict["language"] as? String

            let workKey = (hitDict["workKey"] as? String) ?? (hitDict["title"] as? String) ?? (ref.components(separatedBy: " ").first ?? ref)
            let locator = TextLocator(
                backend: .sefariaEmbedded,
                workKey: workKey,
                position: .canonicalRef(ref)
            )

            return LibrarySearchHit(
                locator: locator,
                displayRef: ref,
                heRef: heRef,
                snippet: snippet,
                score: score,
                versionTitle: version,
                language: language
            )
        }

        let nextOffset: Int? = (start + hits.count < total) ? (start + hits.count) : nil

        return LibrarySearchPage(
            hits: hits,
            total: total,
            nextOffset: nextOffset
        )
    }
}
