//
//  TOCReadingLocationTracker.swift
//  Maktabah
//
//  Downstream-owned TOC tracking coordinator that maps the current reading unit locator
//  to the deepest visible TOC leaf or ancestor, keeping the sidebar selection in sync.
//

import Foundation

struct FlattenedTOCItem: Identifiable, Sendable {
    let id: Int
    let title: String
    let level: Int
    let locator: TextLocator?

    init(id: Int, title: String, level: Int, locator: TextLocator?) {
        self.id = id
        self.title = title
        self.level = level
        self.locator = locator
    }
}

enum TOCReadingLocationTracker: Sendable {
    /// Finds the deepest matching TOC node for the given reading unit locator.
    static func findMatchingNodeID(
        for locator: TextLocator,
        in flattenedNodes: [FlattenedTOCItem]
    ) -> Int? {
        guard !flattenedNodes.isEmpty else { return nil }

        // 1. Direct exact match
        if let exact = flattenedNodes.first(where: { $0.locator == locator }) {
            return exact.id
        }

        switch locator.backend {
        case .otzaria:
            // In Otzaria, nodes are indexed by line anchors (.legacyLine)
            guard case .legacyLine(let currentLine) = locator.position else {
                return nil
            }
            // Find all nodes that start at or before currentLine within the same work
            let eligible = flattenedNodes.compactMap { item -> (line: Int, level: Int, id: Int)? in
                guard let nodeLoc = item.locator,
                      nodeLoc.backend == .otzaria,
                      nodeLoc.workKey == locator.workKey,
                      case .legacyLine(let nodeLine) = nodeLoc.position,
                      nodeLine <= currentLine else {
                    return nil
                }
                return (line: nodeLine, level: item.level, id: item.id)
            }
            // Sort by: largest line first (closest heading), then deepest level
            return eligible.max(by: {
                if $0.line != $1.line {
                    return $0.line < $1.line
                }
                return $0.level < $1.level
            })?.id

        case .sefaria, .sefariaEmbedded:
            // In Sefaria, nodes are canonical refs (.canonicalRef)
            guard case .canonicalRef(let currentRef) = locator.position else {
                return nil
            }
            let canonicalCurrent = SefariaRef.canonicalInput(currentRef)
            let ancestors = Set(SefariaRef.sectionAncestors(of: canonicalCurrent))

            // Find nodes whose locator ref structurally matches an ancestor
            // Eliminates unsafe loose prefix matching that conflates e.g. "Genesis 1" with "Genesis 10"
            let matchingAncestors = flattenedNodes.compactMap { item -> (level: Int, id: Int)? in
                guard let nodeLoc = item.locator,
                      nodeLoc.backend == locator.backend,
                      nodeLoc.workKey == locator.workKey,
                      case .canonicalRef(let nodeRef) = nodeLoc.position else {
                    return nil
                }
                let canonicalNode = SefariaRef.canonicalInput(nodeRef)
                let isStructuralMatch = ancestors.contains(canonicalNode)
                    || canonicalCurrent == canonicalNode
                    || canonicalCurrent.hasPrefix(canonicalNode + ":")
                    || canonicalCurrent.hasPrefix(canonicalNode + " ")
                if isStructuralMatch {
                    return (level: item.level, id: item.id)
                }
                return nil
            }
            // Return deepest matching ancestor
            if let ancestor = matchingAncestors.max(by: { $0.level < $1.level }) { return ancestor.id }
            return rangeNodeID(containing: canonicalCurrent, backend: locator.backend,
                               workKey: locator.workKey, in: flattenedNodes)
        }
    }

    /// A parasha is a range ("Exodus 18:1-20:23"), never an ancestor of the open chapter ("Exodus 20").
    /// The outermost range is the parasha itself, not one of its aliyot. Where one parasha ends and the next
    /// begins in the open chapter, the later one: choosing Vaera (6:2) opens "Exodus 6" and must show Vaera.
    private static func rangeNodeID(
        containing current: String, backend: BackendID, workKey: String, in nodes: [FlattenedTOCItem]
    ) -> Int? {
        guard let place = SefariaAddressRange(current) else { return nil }
        let containing = nodes.compactMap { item -> (level: Int, start: [Int], id: Int)? in
            guard let nodeLoc = item.locator, nodeLoc.backend == backend, nodeLoc.workKey == workKey,
                  case .canonicalRef(let nodeRef) = nodeLoc.position,
                  let range = SefariaAddressRange(SefariaRef.canonicalInput(nodeRef)),
                  range.isRange, range.overlaps(place) else { return nil }
            return (item.level, range.start, item.id)
        }
        guard let outermost = containing.map(\.level).min() else { return nil }
        return containing.filter { $0.level == outermost }
            .max(by: { $0.start.lexicographicallyPrecedes($1.start) })?.id
    }
}

/// The numbers of a canonical reference: "Exodus 18:1-20:23", "Exodus 6:2-9" or "Berakhot 2a:1-13a:15".
struct SefariaAddressRange: Equatable, Sendable {
    let title: String
    let start: [Int]
    let end: [Int]
    let isRange: Bool

    init?(_ canonicalRef: String) {
        guard let space = canonicalRef.lastIndex(of: " ") else { return nil }
        let parts = canonicalRef[canonicalRef.index(after: space)...]
            .split(separator: "-", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let first = Self.address(parts[0]) else { return nil }
        title = String(canonicalRef[..<space])
        start = first
        isRange = parts.count == 2
        if parts.count == 2 {
            guard let last = Self.address(parts[1]), last.count <= first.count else { return nil }
            // "6:2-9" ends at 6:9: the end leaves out what it shares with the start.
            end = Array(first.dropLast(last.count)) + last
        } else {
            end = first
        }
    }

    /// Compared at the depth both have, so a whole chapter overlaps a range that covers only part of it.
    func overlaps(_ other: SefariaAddressRange) -> Bool {
        guard title == other.title else { return false }
        func startsByEnd(_ start: [Int], _ end: [Int]) -> Bool {
            let depth = min(start.count, end.count)
            return !Array(end.prefix(depth)).lexicographicallyPrecedes(Array(start.prefix(depth)))
        }
        return startsByEnd(start, other.end) && startsByEnd(other.start, end)
    }

    /// Two steps to a number, so that page 2a comes before 2b and both before 3a.
    private static func address(_ text: Substring) -> [Int]? {
        var result: [Int] = []
        for part in text.split(separator: ":", omittingEmptySubsequences: false) {
            let isSecondSide = part.hasSuffix("b")
            let digits = isSecondSide || part.hasSuffix("a") ? part.dropLast() : part
            guard let number = Int(digits) else { return nil }
            result.append(number * 2 + (isSecondSide ? 1 : 0))
        }
        return result.isEmpty ? nil : result
    }
}
