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

/// Opt-in batch path. A single section lookup retains every source anchor and
/// every target covered by a database relationship without N per-verse queries.
protocol LibraryStudyRelationshipsProviding: LibraryRelationshipsProviding {
    func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph
}

protocol LibraryStudyTextProviding: Sendable {
    func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment]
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
        guard requested.values.count == start.values.count,
              end.values.count == start.values.count,
              !end.values.lexicographicallyPrecedes(start.values) else { return false }
        return !requested.values.lexicographicallyPrecedes(start.values)
            && !end.values.lexicographicallyPrecedes(requested.values)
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
        for source in sources where seen.insert(source.id).inserted {
            guard source.locator.backend == section.locator.backend else { continue }
            let anchors = section.segments.compactMap { segment -> TextLocator? in
                guard segment.locator.backend == section.locator.backend,
                      segment.locator.workKey == section.locator.workKey,
                      case .canonicalRef(let ref) = segment.locator.position,
                      source.anchorRefs.contains(where: { LibraryStudyReferenceCoverage.contains($0, segment: ref) }) else { return nil }
                return segment.locator
            }
            guard !anchors.isEmpty else { unanchored.append(source); continue }
            links.append(LibraryStudyLink(id: source.id, sourceLocators: anchors,
                                          targetLocators: [source.locator], source: source))
        }
        return .init(sectionLocator: section.locator, links: links, unanchoredSources: unanchored)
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
