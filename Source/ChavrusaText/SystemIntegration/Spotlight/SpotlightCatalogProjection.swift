import CryptoKit
import Foundation

/// Derived catalog metadata only. No annotations, reading history, downloaded
/// text, user query, or source database is copied into the Spotlight cache.
struct SpotlightLibraryItem: Codable, Hashable, Sendable, Identifiable {
    struct Child: Codable, Hashable, Sendable, Identifiable {
        let identity: SpotlightLibraryIdentity
        let title: String
        var id: String { identity.searchableIdentifier }
    }

    let identity: SpotlightLibraryIdentity
    let title: String
    let alternateTitle: String?
    let summary: String?
    let locator: TextLocator?
    let categoryTitles: [[String]]
    let keywords: [String]
    /// A bounded preview of the category, not a second navigation model.
    let children: [Child]
    let childCount: Int
    /// Stored in the derived payload so changing source-language metadata also
    /// changes its fingerprint. Optional decoding preserves older preview rows.
    let sourceName: String?

    var id: String { identity.searchableIdentifier }
    var domain: String { "com.davidpovarsky.chavrusatext.library.\(identity.backend.rawValue)" }
    var sourceDisplayName: String {
        sourceName ?? (LibraryPresentationPolicy.prefersHebrew()
            ? identity.backend.displayName : identity.backend.englishDisplayName)
    }
    var sourceQualifiedTitle: String { "\(title) · \(sourceDisplayName)" }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    func fingerprint() throws -> String {
        SHA256.hash(data: try encoded()).map { String(format: "%02x", $0) }.joined()
    }
}

struct SpotlightCatalogSnapshot: Sendable {
    let backend: BackendID
    let items: [SpotlightLibraryItem]
}

enum SpotlightCatalogProjection {
    /// Limit violations fail the complete projection. Never silently truncate a
    /// snapshot, since an incomplete snapshot must not authorize deletions.
    static func make(
        backend: BackendID,
        roots: [LibraryCatalogNode],
        localeIdentifier: String = Locale.preferredLanguages.first ?? "en",
        maximumNodes: Int = 250_000,
        maximumDepth: Int = 128
    ) throws -> SpotlightCatalogSnapshot {
        struct WorkEntry {
            let work: LibraryWork
            var paths: Set<[String]>
            var keywords: Set<String>
        }
        var works: [SpotlightLibraryIdentity: WorkEntry] = [:]
        var categories: [SpotlightLibraryIdentity: SpotlightLibraryItem] = [:]
        var visited = 0
        let sourceName = LibraryPresentationPolicy.prefersHebrew(localeIdentifier: localeIdentifier)
            ? backend.displayName : backend.englishDisplayName
        let sourceKeywords = [backend.displayName, backend.englishDisplayName, backend.rawValue]

        func title(_ node: LibraryCatalogNode) -> String {
            LibraryPresentationPolicy.categoryTitle(title: node.title, heTitle: node.heTitle, localeIdentifier: localeIdentifier)
        }
        func visit(_ nodes: [LibraryCatalogNode], ids: [String], titles: [String]) throws {
            try Task.checkCancellation()
            guard ids.count <= maximumDepth else { throw SpotlightLibraryError.catalogLimitExceeded }
            for node in nodes {
                visited += 1
                if visited.isMultiple(of: 128) { try Task.checkCancellation() }
                guard visited <= maximumNodes else { throw SpotlightLibraryError.catalogLimitExceeded }
                if let work = node.work {
                    guard node.kind == .work, work.locator.backend == backend,
                          !work.locator.workKey.isEmpty else { throw SpotlightLibraryError.inconsistentSource }
                    let identity = SpotlightLibraryIdentity.work(work.locator)
                    var entry = works[identity] ?? WorkEntry(work: work, paths: [], keywords: [])
                    // A repeated work in another category is the same item. Its
                    // extra paths improve discovery without duplicate results.
                    entry.paths.insert(titles)
                    entry.keywords.formUnion(titles + work.categories + [work.title, work.heTitle ?? ""])
                    works[identity] = entry
                } else {
                    guard node.kind == .category, !node.id.isEmpty else { throw SpotlightLibraryError.invalidIdentity }
                    let path = ids + [node.id]
                    let names = titles + [title(node)]
                    let identity = SpotlightLibraryIdentity.category(backend: backend, path: path)
                    var seen: Set<SpotlightLibraryIdentity> = []
                    var children: [SpotlightLibraryItem.Child] = []
                    for child in node.children {
                        let childIdentity = child.work.map { SpotlightLibraryIdentity.work($0.locator) }
                            ?? .category(backend: backend, path: path + [child.id])
                        if seen.insert(childIdentity).inserted, children.count < 24 {
                            children.append(.init(identity: childIdentity, title: title(child)))
                        }
                    }
                    let item = SpotlightLibraryItem(identity: identity, title: title(node),
                        alternateTitle: alternate(node.title, node.heTitle, displayed: title(node)),
                        summary: nil, locator: nil, categoryTitles: [titles],
                        keywords: keywords(names + [node.title, node.heTitle ?? ""], preserving: sourceKeywords),
                        children: children, childCount: seen.count, sourceName: sourceName)
                    // Two nodes with exactly the same canonical path must not
                    // silently overwrite different category contents.
                    if let previous = categories[identity], previous != item {
                        throw SpotlightLibraryError.invalidIdentity
                    }
                    categories[identity] = item
                    try visit(node.children, ids: path, titles: names)
                }
            }
        }
        try visit(roots, ids: [], titles: [])
        let workItems = try works.map { identity, entry in
            try Task.checkCancellation()
            let work = entry.work
            let displayed = LibraryPresentationPolicy.workTitle(title: work.title,
                heTitle: work.heTitle, localeIdentifier: localeIdentifier)
            return SpotlightLibraryItem(identity: identity, title: displayed,
                alternateTitle: alternate(work.title, work.heTitle, displayed: displayed),
                summary: work.description.map { String($0.readerPlainText.prefix(4_000)) },
                locator: work.locator,
                categoryTitles: entry.paths.sorted { $0.lexicographicallyPrecedes($1) },
                keywords: keywords(Array(entry.keywords), preserving: sourceKeywords),
                children: [], childCount: 0, sourceName: sourceName)
        }
        // searchableIdentifier hashes encoded metadata. Derive it once per
        // row and allow suspension to cancel even during a large sort.
        var keyed = try (Array(categories.values) + workItems).map { item in
            try Task.checkCancellation()
            return (item.id, item)
        }
        try keyed.sort { left, right in
            try Task.checkCancellation()
            return left.0 < right.0
        }
        return .init(backend: backend, items: keyed.map { $0.1 })
    }

    private static func alternate(_ title: String, _ heTitle: String?, displayed: String) -> String? {
        [title, heTitle].compactMap { $0 }.first { !$0.isEmpty && $0 != displayed }
    }

    private static func keywords(_ values: [String], preserving sourceNames: [String]) -> [String] {
        func normalized(_ strings: [String]) -> Set<String> {
            Set(strings.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(256)) }
                .filter { !$0.isEmpty })
        }
        let sources = normalized(sourceNames)
        return Array((sources.sorted() + normalized(values).subtracting(sources).sorted()).prefix(64))
    }
}
