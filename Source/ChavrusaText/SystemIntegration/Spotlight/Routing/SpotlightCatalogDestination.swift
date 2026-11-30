import Foundation

/// Revalidate a system identity against a COMPLETE live original catalog.
/// The projection is discovery metadata; it is never a navigation authority.
enum SpotlightCatalogDestination: Sendable {
    case work(LibraryWork)
    case category(path: [String])

    static func resolve(_ identity: SpotlightLibraryIdentity, in roots: [LibraryCatalogNode],
                        maximumNodes: Int = 250_000, maximumDepth: Int = 128) throws -> Self {
        guard identity.isValid, maximumNodes > 0, maximumDepth > 0 else {
            throw SpotlightLibraryError.invalidIdentity
        }
        switch identity.kind {
        case .category:
            guard identity.categoryIDs.count <= maximumDepth else { throw SpotlightLibraryError.catalogLimitExceeded }
            var siblings = roots, visited = 0
            for nodeID in identity.categoryIDs {
                try Task.checkCancellation()
                visited += siblings.count
                guard visited <= maximumNodes else { throw SpotlightLibraryError.catalogLimitExceeded }
                let matches = siblings.filter { $0.id.utf8.elementsEqual(nodeID.utf8) }
                guard matches.count == 1, let node = matches.first,
                      node.kind == .category, node.work == nil else { throw SpotlightLibraryError.missingItem }
                siblings = node.children
            }
            return .category(path: identity.categoryIDs)
        case .work:
            guard let key = identity.workKey else { throw SpotlightLibraryError.invalidIdentity }
            var found: LibraryWork?, visited = 0
            func visit(_ nodes: [LibraryCatalogNode], depth: Int) throws {
                guard depth <= maximumDepth else { throw SpotlightLibraryError.catalogLimitExceeded }
                for node in nodes {
                    visited += 1
                    if visited.isMultiple(of: 128) { try Task.checkCancellation() }
                    guard visited <= maximumNodes else { throw SpotlightLibraryError.catalogLimitExceeded }
                    if let work = node.work {
                        guard node.kind == .work else { throw SpotlightLibraryError.inconsistentSource }
                        guard work.locator.backend == identity.backend,
                              work.locator.workKey.utf8.elementsEqual(key.utf8) else { continue }
                        if let prior = found {
                            guard prior.locator.persistenceKey.utf8.elementsEqual(work.locator.persistenceKey.utf8) else {
                                throw SpotlightLibraryError.inconsistentSource
                            }
                        } else { found = work }
                    } else {
                        guard node.kind == .category else { throw SpotlightLibraryError.inconsistentSource }
                        try visit(node.children, depth: depth + 1)
                    }
                }
            }
            try Task.checkCancellation()
            try visit(roots, depth: 0)
            guard let found else { throw SpotlightLibraryError.missingItem }
            return .work(found)
        }
    }
}
