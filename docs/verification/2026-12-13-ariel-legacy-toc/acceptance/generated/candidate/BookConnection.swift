import Foundation

final class BookConnection: Sendable {
    nonisolated(unsafe) static let tocTreeCache: NSCache<NSNumber, NSArray> = {
        let cache = NSCache<NSNumber, NSArray>()
        cache.countLimit = 50
        cache.name = "BookTOCTreeCache"
        return cache
    }()

    func buildTOCTree(from flatTOCs: [TOC], bookId: Int) async -> [TOCNode] {
        guard !flatTOCs.isEmpty else { return [] }

        let key = NSNumber(value: bookId)

        if let cached = Self.tocTreeCache.object(forKey: key) as? [TOCNode] {
            return cached
        }

        var allNodes: [TOCNode] = []
        var levelStacks: [Int: [TOCNode]] = [:]
        var nodesByEntryId: [Int: TOCNode] = [:]
        var hasParentLinks = false

        for toc in flatTOCs {
            if Task.isCancelled { return [] }

            let node = TOCNode(from: toc)
            allNodes.append(node)
            nodesByEntryId[toc.entryId] = node
            if toc.parentId != nil { hasParentLinks = true }

            levelStacks[node.level, default: []].append(node)
        }

        var rootNodes: [TOCNode] = []

        if hasParentLinks {
            for toc in flatTOCs {
                if Task.isCancelled { return [] }
                let node = nodesByEntryId[toc.entryId]
                guard let node else { continue }
                if let parentId = toc.parentId, let parent = nodesByEntryId[parentId] {
                    parent.children.append(node)
                } else {
                    rootNodes.append(node)
                }
            }
        } else {
            // The attachment pass starts above level1; preserve the legacy roots
            // before it attaches their descendants and adds any higher orphans.
            rootNodes = levelStacks[1] ?? []
            let success = attachTOCNodesToParents(levelStacks: levelStacks, rootNodes: &rootNodes)
            guard success else { return [] }
        }

        #if os(iOS)
        // Pass 4: Hitung endID berdasarkan urutan flat list
        calculateTOCEndIDs(allNodes: allNodes)
        #endif

        Self.tocTreeCache.setObject(rootNodes as NSArray, forKey: key)
        return rootNodes
    }

    private func attachTOCNodesToParents(levelStacks: [Int: [TOCNode]], rootNodes: inout [TOCNode]) -> Bool {
        let sortedLevels = levelStacks.keys.sorted()

        for currentLevel in sortedLevels where currentLevel > 1 {
            if Task.isCancelled { return false }
            guard let nodesAtCurrentLevel = levelStacks[currentLevel] else { continue }

            for node in nodesAtCurrentLevel {
                if Task.isCancelled { return false }
                var selectedParent: TOCNode?

                for parentLevel in stride(from: currentLevel - 1, through: 1, by: -1) {
                    if Task.isCancelled { return false }
                    guard let candidateParents = levelStacks[parentLevel] else { continue }

                    if let parent = candidateParents.last(where: { $0.id <= node.id }) {
                        // Legacy rows arrive in id order. A newer lower-level
                        // heading closes an older branch, even if it is shallower.
                        if let currentParent = selectedParent {
                            if parent.id > currentParent.id { selectedParent = parent }
                        } else {
                            selectedParent = parent
                        }
                    }
                }

                if let selectedParent {
                    selectedParent.children.append(node)
                } else {
                    rootNodes.append(node)
                }
            }
        }
        return true
    }

    #if os(iOS)
    private func calculateTOCEndIDs(allNodes: [TOCNode]) {
        for (i, node) in allNodes.enumerated() {
            if i < allNodes.count - 1 {
                node.endID = allNodes[i + 1].id - 1
            } else {
                node.endID = Int.max
            }
        }
    }
    #endif

    static func invalidateTOC(for bookId: Int) {
        tocTreeCache.removeObject(forKey: NSNumber(value: bookId))
    }
}
