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

    private let cache = NSCache<CacheKey, NSAttributedString>()
    private var cacheGeneration = UUID()
    @ObservationIgnored
    private var pending: [UUID: Task<(snippet: String, keywords: [String])?, Never>] = [:]

    private init() {
        cache.countLimit = 1000
    }

    func clearCache() {
        cacheGeneration = UUID()
        cache.removeAllObjects()
        for task in pending.values { task.cancel() }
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

    func cachedSnippet(
        for item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int
    ) -> NSAttributedString? {
        let request = requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
        return cache.object(forKey: CacheKey(request))
    }

    func resolveSnippet(
        for item: SearchResultItem,
        keywords: [String],
        mode: SearchMode,
        nearDistance: Int,
    ) async -> NSAttributedString? {
        guard !Task.isCancelled else { return nil }
        let request = requestID(for: item, keywords: keywords, mode: mode, nearDistance: nearDistance)
        let key = CacheKey(request)
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let task = Task.detached(priority: .userInitiated) { () -> (snippet: String, keywords: [String])? in
            guard !Task.isCancelled,
                  let content = await LibraryDataManager.shared.fetchSingleContent(
                    archive: item.archive,
                    table: item.tableName,
                    rowId: item.bookId
                  ),
                  !Task.isCancelled else {
                return nil
            }

            let bookId = Int(item.tableName.dropFirst()) ?? 0
            let book = LibraryDataManager.shared.getBook([bookId]).first
            let isMultilingual = book?.isMultiLanguage ?? false
            let isImported = book?.isImported ?? false

            let cleaned = content.nash.cleaningLineBreaks()
            let stripped = isImported ? cleaned.stripSpanTags() : cleaned
            let normalized = stripped.convertToArabicDigits(isMultilingual: isMultilingual)
            let keywordsConverted = keywords.map { $0.convertToArabicDigits(isMultilingual: isMultilingual) }
            guard !Task.isCancelled else { return nil }

            let snippet: String
            if mode == .near {
                snippet = normalized
                    .normalizeArabic()
                    .snippetNear(keywords: keywordsConverted, nearDistance: nearDistance, contextLength: 60)
            } else {
                snippet = normalized
                    .normalizeArabic()
                    .snippetAround(keywords: keywordsConverted, contextLength: 60)
            }

            guard !Task.isCancelled else { return nil }
            return (snippet, keywordsConverted)
        }
        let taskID = UUID()
        pending[taskID] = task
        defer { pending.removeValue(forKey: taskID) }
        let payload = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, request.generation == cacheGeneration, let payload else {
            return nil
        }

        let attributed: NSAttributedString
        if mode == .near {
            attributed = payload.snippet.highlightedAttributedText(keywords: payload.keywords, nearDistance: nearDistance)
        } else {
            attributed = payload.snippet.highlightedAttributedText(keywords: payload.keywords)
        }

        cache.setObject(attributed, forKey: key)
        return attributed
    }
}
