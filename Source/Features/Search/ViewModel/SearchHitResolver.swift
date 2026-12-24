//
//  SearchHitResolver.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 27/09/26.
//

import Foundation
import Observation

@MainActor
@Observable
final class SearchHitResolver {
    static let shared = SearchHitResolver()

    /// SwiftUI uses the same identity as the cache so a query, version or
    /// database reset cannot leave a previous row's snippet on screen.
    struct RequestID: Hashable, Sendable {
        enum Position: Hashable, Sendable {
            case line(Int)
            case reference(Data)
        }

        let generation: UUID
        let resultFields: [Data?]
        let bookID: Int
        let page: Int
        let part: Int
        let position: Position?
        let highlightTerms: [Data]?
        let hasResolvedSnippet: Bool
        let keywords: [Data]
        let mode: Int
        let nearDistance: Int
    }

    private final class CacheKey: NSObject {
        let request: RequestID

        init(_ request: RequestID) {
            self.request = request
        }

        override var hash: Int { request.hashValue }

        override func isEqual(_ object: Any?) -> Bool {
            (object as? CacheKey)?.request == request
        }
    }

    private struct PendingHit {
        let id: UUID
        let task: Task<CachedSearchHit?, Never>
        var waiters: Int
    }

    private let cache = NSCache<CacheKey, CachedSearchHit>()
    private var cacheGeneration = UUID()
    /// One lookup per request, shared by every row or cell that asks for it.
    @ObservationIgnored
    private var pending: [RequestID: PendingHit] = [:]

    private init() {
        cache.countLimit = 1000
    }

    func clearCache() {
        cacheGeneration = UUID()
        cache.removeAllObjects()
        for hit in pending.values { hit.task.cancel() }
        pending.removeAll(keepingCapacity: true)
    }

    func requestID(
        for item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int
    ) -> RequestID {
        let position: RequestID.Position?
        switch item.backendLocator?.position {
        case .legacyLine(let line): position = .line(line)
        case .canonicalRef(let reference): position = .reference(Data(reference.utf8))
        case nil: position = nil
        }
        // Separate fields preserve nil/empty and delimiter/Unicode distinctions;
        // a provider hit ID alone is not a cross-source or version identity.
        let fields: [String?] = [
            item.archive, item.tableName, item.bookTitle,
            item.backendLocator?.backend.rawValue, item.backendLocator?.workKey,
            item.locationDisplayText, item.versionTitle, item.resultLanguage,
            item.backendHitID
        ]
        return RequestID(
            generation: cacheGeneration,
            resultFields: fields.map { $0.map { Data($0.utf8) } },
            bookID: item.bookId, page: item.page, part: item.part,
            position: position,
            highlightTerms: item.highlightTerms?.map { Data($0.utf8) },
            hasResolvedSnippet: item.hasResolvedSnippet,
            keywords: keywords.map { Data($0.utf8) },
            mode: mode.rawValue, nearDistance: nearDistance
        )
    }

    /// Reading the generation here also refreshes observing rows after a reset.
    func cachedHit(
        for item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int
    ) -> CachedSearchHit? {
        let request = requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
        return cache.object(forKey: CacheKey(request))
    }

    @discardableResult
    func resolveHit(
        for item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int
    ) async -> CachedSearchHit? {
        // Otzaria, Sefaria and Zayit hits arrive with their own snippet and
        // reference; the legacy archives know nothing about them.
        guard item.usesLegacyStore, !Task.isCancelled else { return nil }
        let request = requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
        let key = CacheKey(request)
        if let cached = cache.object(forKey: key) { return cached }

        let lookup: PendingHit
        if var shared = pending[request] {
            shared.waiters += 1
            pending[request] = shared
            lookup = shared
        } else {
            lookup = PendingHit(id: UUID(), task: Task.detached(priority: .userInitiated) {
                await Self.buildHit(item: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
            }, waiters: 1)
            pending[request] = lookup
        }

        let lookupID = lookup.id
        let hit = await withTaskCancellationHandler {
            await lookup.task.value
        } onCancel: {
            Task { @MainActor [weak self] in self?.abandon(request, lookupID: lookupID) }
        }
        if pending[request]?.id == lookupID { pending[request] = nil }
        guard request.generation == cacheGeneration, let hit else { return nil }
        cache.setObject(hit, forKey: key)
        return Task.isCancelled ? nil : hit
    }

    /// The lookup stops only once every row that asked for it has gone away.
    private func abandon(_ request: RequestID, lookupID: UUID) {
        guard var shared = pending[request], shared.id == lookupID else { return }
        shared.waiters -= 1
        if shared.waiters > 0 {
            pending[request] = shared
        } else {
            shared.task.cancel()
            pending[request] = nil
        }
    }

    nonisolated private static func buildHit(
        item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int
    ) async -> CachedSearchHit? {
        guard !Task.isCancelled else { return nil }
        let searchContent = await LibrarySearchCoordinator.shared.fetchSingleContentAndChapter(
            archive: item.archive,
            table: BookTableName.prefixedTableName(from: item.tableName),
            rowId: item.bookId
        )
        guard !Task.isCancelled, let content = searchContent.content else { return nil }

        let bookId = BookTableName.bookId(from: item.tableName) ?? 0
        let book = LibraryCatalogStore.shared.getBook([bookId]).first
        let isMultilingual = book?.isMultiLanguage ?? false
        let isImported = book?.isImported ?? false

        let cleaned = content.nash.cleaningLineBreaks()
        let stripped = isImported ? cleaned.stripSpanTags() : cleaned
        let normalized = stripped.convertToArabicDigits(isMultilingual: isMultilingual).normalizeArabic()
        let keywordsConverted = keywords.map { $0.convertToArabicDigits(asIn: stripped, isMultilingual: isMultilingual) }
        guard !Task.isCancelled else { return nil }

        let snippet: SnippetResult
        let attributed: NSAttributedString
        if mode == .near {
            snippet = normalized.snippetNear(
                keywords: keywordsConverted, nearDistance: nearDistance, contextLength: 60)
            attributed = snippet.text.highlightedAttributedText(
                keywords: keywordsConverted, nearDistance: nearDistance)
        } else {
            snippet = normalized.snippetAround(keywords: keywordsConverted, contextLength: 60)
            attributed = snippet.text.highlightedAttributedText(keywords: keywordsConverted)
        }
        guard !Task.isCancelled else { return nil }

        let payload = SearchContentPayload(
            snippet: snippet, keywords: keywordsConverted, chapterTitle: searchContent.chapterTitle)
        return CachedSearchHit(
            snippet: attributed,
            chapterTitle: payload.chapterTitle,
            remainingCount: payload.snippet.remainingCount
        )
    }
}
