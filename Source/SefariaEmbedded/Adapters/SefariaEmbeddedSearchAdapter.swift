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

    private init() {}

    // MARK: - LibrarySearchProviding

    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await executeSearch(request)
    }

    func search(request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        try await executeSearch(request)
    }

    private func searchWithOptions(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        let filters = request.scopeWorkKeys.isEmpty
            ? request.filters
            : try await SefariaEmbeddedCatalogAdapter.shared.searchPaths(for: request.scopeWorkKeys)
        let remote = await SefariaBackend.shared.remote
        let page = try await remote.search(LibrarySearchRequest(
            query: request.query, offset: request.offset, limit: request.limit,
            // Many single books are divided there into several requests.
            filters: filters, scopeWorkKeys: filters.count > 60 ? request.scopeWorkKeys : [], options: request.options
        ))
        return LibrarySearchPage(
            hits: page.hits.map { hit in
                LibrarySearchHit(
                    locator: TextLocator(backend: .sefariaEmbedded, workKey: hit.locator.workKey,
                                         position: hit.locator.position),
                    displayRef: hit.displayRef, heRef: hit.heRef, snippet: hit.snippet,
                    score: hit.score, versionTitle: hit.versionTitle, language: hit.language,
                    isTranslation: hit.isTranslation
                )
            },
            total: page.total,
            nextOffset: page.nextOffset
        )
    }

    static func workKey(ref: String, title: String?) -> String {
        // Without a title the JS facade can send the whole ref as its work key.
        if title == nil || title == ref {
            let key = SefariaRef.inferredWorkKey(from: ref)
            if MishnahEditionPolicy.preferred(for: key) != nil { return key }
        }
        return title ?? ref.components(separatedBy: " ").first ?? ref
    }

    private func executeSearch(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        let options = request.options
        // Sefaria-Mobile's engine offers one way to search. Everything else goes
        // to the same Sefaria search service through the app's own client.
        // It also sends each chosen book by itself, and the server fails on
        // several hundred of them (all the books of the Mishnah).
        guard options.searchMode == .phrase, options.matchMode == .exact,
              options.sortOrder == .relevance, !options.reverseSort,
              request.scopeWorkKeys.count <= 60 else {
            return try await searchWithOptions(request)
        }

        try await SefariaRuntimeManager.shared.ensureSearchReady()

        let params: [String: Any] = [
            "query": request.query,
            "offset": request.offset,
            "limit": request.limit > 0 ? request.limit : 20,
            "type": "text",
            "field": "exact",
            // Without this the engine accepts words up to ten apart.
            "exact": true,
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

            let workKey = Self.workKey(ref: ref, title: (hitDict["workKey"] as? String) ?? (hitDict["title"] as? String))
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

        // The engine joins the editions of one passage, so fewer rows come back
        // than were read. Counting the joined rows asked for the same ones again.
        let read = ((json["fidelity"] as? [String: Any])?["rawHitCount"] as? Int) ?? rawHits.count
        let nextOffset: Int? = (read > 0 && start + read < total) ? (start + read) : nil

        return LibrarySearchPage(
            hits: hits,
            total: total,
            nextOffset: nextOffset
        )
    }
}
