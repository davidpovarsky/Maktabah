import Foundation

/// One provider-authored relationship. Source and target locators keep their
/// original backend/work identity; presentation never reconstructs them from titles.
struct LibraryStudyLink: Identifiable, Hashable, Sendable {
    let id: String
    let sourceLocators: [TextLocator]
    let targetLocators: [TextLocator]
    let source: LibraryRelatedSource

    var groupID: String { "\(source.locator.backend.rawValue)|\(source.locator.workKey)" }

    var isCommentary: Bool {
        let category = source.category.lowercased()
        let type = source.type.lowercased()
        return category == "commentary" || category == "targum" || category == "translation"
            || ["commentary", "targum", "translation", "פירוש", "תרגום"].contains(type)
    }
}

struct LibraryStudyGraph: Hashable, Sendable {
    let sectionLocator: TextLocator
    let links: [LibraryStudyLink]
    /// Available section relationships whose provider supplied no usable anchor.
    /// Keep these visible as section context; never attach them to an invented verse.
    let unanchoredSources: [LibraryRelatedSource]

    /// Reorder selected works without changing the provider's order inside a
    /// work. Relationship IDs are opaque identities, not textual positions.
    func orderedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        let selected = Set(groups)
        var byGroup: [String: [LibraryStudyLink]] = [:]
        for link in links where selected.contains(link.groupID) && link.sourceLocators.contains(locator) {
            byGroup[link.groupID, default: []].append(link)
        }
        var emitted = Set<String>()
        return groups.flatMap { group -> [LibraryStudyLink] in
            guard emitted.insert(group).inserted else { return [] }
            return byGroup[group] ?? []
        }
    }
}


/// Reader-owned lookup for presentation and one-way semantic following.
/// Build once for a published graph and the reader's actual visible block order.
/// Link offsets retain provider order and duplicate relationship identities.
struct LibraryStudyPresentationIndex: Sendable {
    private let links: [LibraryStudyLink]
    private let sourceLocators: [TextLocator]
    private let sourcePositions: [TextLocator: Int]
    private let displayedLinkIndices: [TextLocator: [String: [Int]]]
    private let firstCoveringRows: [TextLocator: [String: Int]]
    private let rowsByGroup: [String: [Int]]

    init(graph: LibraryStudyGraph, sourceLocators: [TextLocator]) {
        self.links = graph.links
        self.sourceLocators = sourceLocators
        var positions: [TextLocator: Int] = [:]
        for (offset, locator) in sourceLocators.enumerated() where positions[locator] == nil {
            positions[locator] = offset
        }

        var displayed: [TextLocator: [String: [Int]]] = [:]
        var covering: [TextLocator: [String: Int]] = [:]
        for (offset, link) in graph.links.enumerated() {
            guard let first = link.sourceLocators.compactMap({ positions[$0] }).min() else { continue }
            let displayLocator = sourceLocators[first]
            let group = link.groupID
            displayed[displayLocator, default: [:]][group, default: []].append(offset)
            for anchor in link.sourceLocators where positions[anchor] != nil {
                if let previous = covering[anchor]?[group], previous <= first { continue }
                covering[anchor, default: [:]][group] = first
            }
        }

        var rows: [String: [Int]] = [:]
        // Keep repeated visible locators too: the original fallback selects the
        // last displayed row before the first occurrence of the active locator.
        for (offset, locator) in sourceLocators.enumerated() {
            guard let groups = displayed[locator] else { continue }
            for group in groups.keys { rows[group, default: []].append(offset) }
        }
        sourcePositions = positions
        displayedLinkIndices = displayed
        firstCoveringRows = covering
        rowsByGroup = rows
    }

    func displayedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        guard let row = displayedLinkIndices[locator] else { return [] }
        var emitted = Set<String>()
        return groups.flatMap { group -> [LibraryStudyLink] in
            guard emitted.insert(group).inserted else { return [] }
            return (row[group] ?? []).map { links[$0] }
        }
    }

    func hasDisplayedLinks(for locator: TextLocator, groups: [String]) -> Bool {
        guard let row = displayedLinkIndices[locator] else { return false }
        return groups.contains { row[$0]?.isEmpty == false }
    }

    func coveringTarget(for locator: TextLocator?, groups: [String]) -> String? {
        guard let locator, let rows = firstCoveringRows[locator] else { return nil }
        return groups.compactMap { rows[$0] }.min().map { sourceLocators[$0].persistenceKey }
    }

    func paneTarget(for locator: TextLocator?, groups: [String]) -> String? {
        guard let locator, let position = sourcePositions[locator] else { return nil }
        var covering: Int?
        var preceding: Int?
        var first: Int?
        var visited = Set<String>()
        for group in groups where visited.insert(group).inserted {
            if let row = firstCoveringRows[locator]?[group] {
                covering = min(covering ?? row, row)
            }
            guard let rows = rowsByGroup[group], let firstRow = rows.first else { continue }
            first = min(first ?? firstRow, firstRow)
            var lower = 0
            var upper = rows.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if rows[middle] <= position { lower = middle + 1 }
                else { upper = middle }
            }
            if lower > 0 {
                let row = rows[lower - 1]
                preceding = max(preceding ?? row, row)
            }
        }
        guard let row = covering ?? preceding ?? first else { return nil }
        return sourceLocators[row].persistenceKey
    }
}

/// Opt-in batch path. A single section lookup retains every source anchor and
/// every target covered by a database relationship without N per-verse queries.
protocol LibraryStudyRelationshipsProviding: LibraryRelationshipsProviding {
    func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph
}

protocol LibraryStudyTextProviding: Sendable {
    func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment]
    /// The same texts in one read. Every requested link has an entry; an empty
    /// one means that the source has no text for it.
    func studyTexts(for links: [LibraryStudyLink]) async throws -> [String: [LibraryTextSegment]]
}

/// Comments of one work that a single read can answer.
struct LibraryStudyTextBatch: Sendable {
    let links: [LibraryStudyLink]
    /// The passage of the commentary to read. nil reads the first link's own place.
    let scope: TextLocator?
}

enum LibraryStudyTextBatches {
    /// Otzaria reads any lines of a book at once; the first screen comes first.
    private static let linesPerRead = 120

    /// The reads for these links, in the order of the links. A chapter of Rashi
    /// is one request to Sefaria, where its comments one by one are over fifty.
    static func plan(_ links: [LibraryStudyLink], section: TextLocator) -> [LibraryStudyTextBatch] {
        var order: [String] = []
        var members: [String: (links: [LibraryStudyLink], scope: TextLocator?)] = [:]
        for link in links {
            let place = place(of: link, section: section)
            if members[place.key] == nil { order.append(place.key) }
            members[place.key, default: ([], place.scope)].links.append(link)
        }
        return order.flatMap { key -> [LibraryStudyTextBatch] in
            guard let batch = members[key] else { return [] }
            guard section.backend == .otzaria else { return [.init(links: batch.links, scope: batch.scope)] }
            return stride(from: 0, to: batch.links.count, by: linesPerRead).map {
                .init(links: Array(batch.links[$0..<min($0 + linesPerRead, batch.links.count)]), scope: nil)
            }
        }
    }

    private static func place(of link: LibraryStudyLink, section: TextLocator) -> (key: String, scope: TextLocator?) {
        let alone = (key: "link|" + link.id, scope: TextLocator?.none)
        guard link.source.locator.backend == section.backend else { return alone }
        if section.backend == .otzaria { return (link.groupID, nil) }
        guard link.targetLocators == [link.source.locator],
              case .canonicalRef(let ref) = link.source.locator.position,
              let target = address(ref) else { return alone }
        // The commentary follows the book's own chapters ("Rashi on Genesis 1"
        // beside "Genesis 1"). Any other first number may be a whole volume.
        if section.backend == .sefaria, link.isCommentary, target.parts.count > 1,
           target.staysInFirstPart, case .canonicalRef(let sectionRef) = section.position,
           let chapter = address(sectionRef), chapter.parts.count == 1, !chapter.isRange,
           chapter.parts[0] == target.parts[0] {
            return passage(target.prefix + " " + target.parts[0], of: link)
        }
        guard !target.isRange, target.parts.count > 1 else { return alone }
        let parent = passage(target.prefix + " " + target.parts.dropLast().joined(separator: ":"), of: link)
        // The embedded engine opens a passage through one of its comments.
        return section.backend == .sefaria ? parent : (parent.key, nil)
    }

    private static func passage(_ ref: String, of link: LibraryStudyLink) -> (key: String, scope: TextLocator?) {
        let locator = TextLocator(backend: link.source.locator.backend, workKey: link.source.locator.workKey,
                                  position: .canonicalRef(ref))
        return (locator.persistenceKey, locator)
    }

    private static func address(_ ref: String) -> (prefix: String, parts: [String], isRange: Bool, staysInFirstPart: Bool)? {
        let ref = SefariaRef.canonicalInput(ref)
        guard let range = ref.range(of: #"\s+[0-9]+[ab]?(?::[0-9]+[ab]?)*(?:-[0-9]+[ab]?(?::[0-9]+[ab]?)*)?$"#,
                                    options: [.regularExpression, .caseInsensitive]) else { return nil }
        let ends = ref[range].trimmingCharacters(in: .whitespaces).lowercased().split(separator: "-")
        let parts = ends[0].split(separator: ":").map(String.init)
        let last = ends.count > 1 ? ends[1].split(separator: ":").map(String.init) : []
        return (String(ref[..<range.lowerBound]), parts, ends.count > 1,
                last.count < parts.count || last.first == parts.first)
    }
}

enum LibraryStudyReferenceCoverage {
    /// Ref comparison is restricted to an already proven work identity. Expanded
    /// provider refs are preferred; range support covers numeric and Talmud addresses,
    /// including cross-chapter spans and complex schema-node prefixes.
    static func contains(_ reference: String, segment: String) -> Bool {
        let reference = SefariaRef.canonicalInput(reference)
        let segment = SefariaRef.canonicalInput(segment)
        if reference == segment { return true }
        if segment.hasPrefix(reference + ":") { return true }
        guard let dash = reference.lastIndex(of: "-"),
              let start = Address(String(reference[..<dash])),
              let requested = Address(segment), start.prefix == requested.prefix else { return false }
        let tail = String(reference[reference.index(after: dash)...])
        let end: Address
        if let full = Address(tail), full.prefix == start.prefix {
            end = full
        } else {
            guard let components = Address.components(tail), components.count <= start.values.count else { return false }
            end = Address(prefix: start.prefix, values: Array(start.values.dropLast(components.count)) + components)
        }
        guard requested.values.count >= start.values.count,
              end.values.count == start.values.count,
              !end.values.lexicographicallyPrecedes(start.values) else { return false }
        // A chapter/verse range also covers its deeper canonical segments.
        // Compare at the range's depth without widening a shorter request into
        // a partially covered parent. Keep the complete segment locator intact.
        let requestedAtRangeDepth = requested.values.prefix(start.values.count)
        return !requestedAtRangeDepth.lexicographicallyPrecedes(start.values)
            && !end.values.lexicographicallyPrecedes(requestedAtRangeDepth)
    }

    private struct Address {
        let prefix: String
        let values: [Int]

        init(prefix: String, values: [Int]) { self.prefix = prefix; self.values = values }

        init?(_ value: String) {
            guard let range = value.range(of: #"\s+[0-9]+[ab]?(?::[0-9]+[ab]?)*$"#,
                                          options: [.regularExpression, .caseInsensitive]),
                  let values = Self.components(String(value[range]).trimmingCharacters(in: .whitespaces)) else { return nil }
            self.prefix = String(value[..<range.lowerBound])
            self.values = values
        }

        static func components(_ value: String) -> [Int]? {
            let pieces = value.lowercased().split(separator: ":", omittingEmptySubsequences: false)
            guard !pieces.isEmpty else { return nil }
            var result: [Int] = []
            for piece in pieces {
                let suffix = piece.last
                let side = suffix == "a" ? 1 : suffix == "b" ? 2 : 0
                let digits = side == 0 ? String(piece) : String(piece.dropLast())
                guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) }),
                      let number = Int(digits), number > 0, number <= (Int.max - 2) / 3 else { return nil }
                result.append(number * 3 + side)
            }
            return result
        }
    }
}

enum LibraryStudyGraphMapper {
    static func graph(for section: LibraryTextSection, sources: [LibraryRelatedSource]) -> LibraryStudyGraph {
        var links: [LibraryStudyLink] = []
        var unanchored: [LibraryRelatedSource] = []
        var seen = Set<String>()
        let candidates: [(offset: Int, reference: String)] = section.segments.enumerated().compactMap { offset, segment in
            guard segment.locator.backend == section.locator.backend,
                  segment.locator.workKey == section.locator.workKey,
                  case .canonicalRef(let ref) = segment.locator.position else { return nil }
            return (offset, ref)
        }
        // Many provider relationships repeat the same expanded source anchors.
        // Resolve each exact reference once within this graph, using the original
        // coverage rule. Offsets preserve source order and repeated locators.
        var offsetsByReference: [String: [Int]] = [:]
        for source in sources where seen.insert(source.id).inserted {
            guard source.locator.backend == section.locator.backend else { continue }
            var matchedOffsets = Set<Int>()
            for reference in source.anchorRefs {
                let offsets: [Int]
                if let cached = offsetsByReference[reference] { offsets = cached }
                else {
                    offsets = candidates.compactMap { candidate in
                        LibraryStudyReferenceCoverage.contains(reference, segment: candidate.reference)
                            ? candidate.offset : nil
                    }
                    offsetsByReference[reference] = offsets
                }
                matchedOffsets.formUnion(offsets)
            }
            let anchors = matchedOffsets.sorted().map { section.segments[$0].locator }
            guard !anchors.isEmpty else { unanchored.append(source); continue }
            links.append(LibraryStudyLink(id: source.id, sourceLocators: anchors,
                                          targetLocators: [source.locator], source: source))
        }
        return .init(sectionLocator: section.locator, links: links, unanchoredSources: unanchored)
    }

    /// The texts of many links from one passage. Most name exactly one comment,
    /// which is looked up; comparing every link with every comment is far slower.
    static func texts(in section: LibraryTextSection, for links: [LibraryStudyLink]) -> [String: [LibraryTextSegment]] {
        var offsets: [TextLocator: [Int]] = [:]
        for (offset, segment) in section.segments.enumerated() { offsets[segment.locator, default: []].append(offset) }
        var result: [String: [LibraryTextSegment]] = [:]
        for link in links {
            let exact = link.targetLocators.map { offsets[$0] ?? [] }
            result[link.id] = exact.contains(where: \.isEmpty) || exact.isEmpty ? targetSegments(in: section, for: link)
                : Set(exact.joined()).sorted().map { section.segments[$0] }
        }
        return result
    }

    static func targetSegments(in section: LibraryTextSection, for link: LibraryStudyLink) -> [LibraryTextSegment] {
        section.segments.filter { segment in
            link.targetLocators.contains { target in
                guard target.backend == segment.locator.backend, target.workKey == segment.locator.workKey else { return false }
                if target == segment.locator { return true }
                guard case .canonicalRef(let ref) = target.position,
                      case .canonicalRef(let segmentRef) = segment.locator.position else { return false }
                return LibraryStudyReferenceCoverage.contains(ref, segment: segmentRef)
            }
        }
    }
}
