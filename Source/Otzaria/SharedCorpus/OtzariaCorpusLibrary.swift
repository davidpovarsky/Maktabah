import Foundation
import TorahInspectorCore

/// The library services of the shared reader: the shelves, the table of
/// contents and the details of a book, all from the installed corpus.
extension OtzariaCorpusReader {
    static let libraryCapabilities: TorahProviderCapabilities = [.catalog, .workMetadata, .navigation]

    nonisolated var libraryAdapters: TorahLibraryAdapters {
        .init(
            catalog: { [weak self] _ in
                try await Self.live(self).catalogNodes()
            },
            workMetadata: { [weak self] work in
                try await Self.live(self).workMetadata(work)
            },
            navigation: { [weak self] work in
                try await Self.live(self).navigation(work)
            }
        )
    }

    private static func live(_ reader: OtzariaCorpusReader?) throws -> OtzariaCorpusReader {
        guard let reader else { throw TorahProviderError.unavailable(OtzariaCorpusIdentity.providerID) }
        return reader
    }

    private func catalogNodes() async throws -> [TorahCatalogNode] {
        func node(_ original: OtzariaLibraryNode) -> TorahCatalogNode {
            .init(
                id: original.id, title: original.title, hebrewTitle: original.title,
                work: original.book.map {
                    .init(providerID: OtzariaCorpusIdentity.providerID,
                          workID: OtzariaCorpusIdentity.stableBookID(bookID: $0.id, filePath: $0.filePath))
                },
                children: (original.children ?? []).map(node)
            )
        }
        return try await catalog().nodes.map(node)
    }

    private func workMetadata(_ work: TorahWorkReference) async throws -> TorahWorkMetadata? {
        let catalog = try await catalog()
        let matches = catalog.books.filter { $0.stableBookID.utf8.elementsEqual(work.workID.utf8) }
        guard matches.count == 1, let book = matches.first else { return nil }
        let summary = book.metadata.shortDescription.flatMap { $0.isEmpty ? nil : $0 }
        return .init(work: work, title: book.metadata.title, hebrewTitle: book.metadata.title,
                     summary: summary, categories: Self.shelves(of: book.id, in: catalog.nodes) ?? [])
    }

    private static func shelves(of bookID: Int, in nodes: [OtzariaLibraryNode]) -> [String]? {
        for node in nodes {
            if node.book?.id == bookID { return [] }
            if let inner = shelves(of: bookID, in: node.children ?? []) { return [node.title] + inner }
        }
        return nil
    }

    private func navigation(_ work: TorahWorkReference) async throws -> [TorahNavigationStructure] {
        let book = try await book(stableBookID: work.workID)
        let entries = try await tableOfContents(book).entries
        let lines = try await lineIndexes(book)
        let nodes = try OtzariaCorpusContents(book: book.metadata, entries: entries, lines: lines).nodes()
        return nodes.isEmpty ? [] : [.init(id: "toc", title: book.metadata.title, nodes: nodes)]
    }
}

/// Turns the original headings, which name only a first line, into addresses
/// that can be read. A heading covers the lines up to the next heading of its
/// level. Every address starts and ends on a line that exists, and none is
/// longer than one read allows; a longer passage is given in parts.
struct OtzariaCorpusContents {
    static let maximumLines = 1_000

    private final class Heading {
        let entry: OtzariaTOCEntry
        let start: Int
        var children: [Heading] = []
        init(entry: OtzariaTOCEntry, start: Int) { self.entry = entry; self.start = start }
    }

    let book: OtzariaBook
    let entries: [OtzariaTOCEntry]
    /// The existing line indexes, in ascending order.
    let lines: [Int]

    func nodes() throws -> [TorahTableNode] {
        guard !lines.isEmpty else { return [] }
        let ids = Set(entries.map(\.id))
        var headings: [Int: Heading] = [:]
        var roots: [Heading] = []
        // The repository orders the entries by line and then by level.
        for entry in entries {
            guard let line = entry.lineIndex else { continue }
            let start = position(ofLine: line)
            guard start < lines.count else { continue }
            headings[entry.id] = Heading(entry: entry, start: start)
        }
        for entry in entries {
            guard let heading = headings[entry.id] else { continue }
            if let parent = entry.parentId, parent != entry.id, ids.contains(parent), let owner = headings[parent],
               owner.start <= heading.start {
                owner.children.append(heading)
            } else {
                roots.append(heading)
            }
        }
        var result: [TorahTableNode] = []
        // Text before the first heading would otherwise be unreachable.
        let opening = roots.first?.start ?? lines.count
        if opening > 0 { result = try leaves(title: book.title, 0..<opening) }
        return result + (try nodes(roots, end: lines.count))
    }

    private func nodes(_ headings: [Heading], end: Int) throws -> [TorahTableNode] {
        try headings.enumerated().flatMap { index, heading -> [TorahTableNode] in
            let next = headings.dropFirst(index + 1).first { $0.start > heading.start }?.start ?? end
            let range = heading.start..<max(next, heading.start + 1)
            guard let firstChild = heading.children.first else {
                return try leaves(title: heading.entry.title, range)
            }
            var children: [TorahTableNode] = []
            // The heading's own words, when the first inner heading comes later.
            if firstChild.start > heading.start {
                children = try leaves(title: heading.entry.title, heading.start..<firstChild.start)
            }
            children += try nodes(heading.children, end: range.upperBound)
            let readable = heading.start..<min(range.upperBound, limit(from: heading.start))
            return [.init(reference: try reference(readable), title: heading.entry.title, children: children)]
        }
    }

    private func leaves(title: String, _ range: Range<Int>) throws -> [TorahTableNode] {
        var parts: [Range<Int>] = []
        var start = range.lowerBound
        while start < range.upperBound {
            let end = min(range.upperBound, limit(from: start))
            parts.append(start..<end)
            start = end
        }
        if parts.count <= 1 { return try parts.map { .init(reference: try reference($0), title: title) } }
        let children = try parts.enumerated().map { index, part in
            TorahTableNode(reference: try reference(part), title: "\(title) (\(index + 1)/\(parts.count))")
        }
        return [.init(reference: children[0].reference, title: title, children: children)]
    }

    /// The first position that no longer fits in one read starting here.
    private func limit(from start: Int) -> Int {
        max(position(ofLine: lines[start] + Self.maximumLines), start + 1)
    }

    private func reference(_ range: Range<Int>) throws -> String {
        try OtzariaCorpusAddress(bookID: book.id, startLine: lines[range.lowerBound],
                                 endLine: lines[range.upperBound - 1]).canonicalRef
    }

    /// The position of this line, or of the next existing one.
    private func position(ofLine line: Int) -> Int {
        var low = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle] < line { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
