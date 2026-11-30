import Foundation

/// The existing source adapters' category encodings, shared with native
/// navigation. These are source node IDs, never translated labels or UI UUIDs.
enum LibraryCatalogCategoryIdentity {
    static func otzariaNodeID(_ categoryID: Int) -> String {
        "otzaria-category|\(categoryID)"
    }

    static func genericLocator(nodeID: String, backend: BackendID) -> TextLocator {
        TextLocator(backend: backend, workKey: "category:\(nodeID)", position: .legacyLine(0))
    }

    static func nodeID(nativeCategoryID: Int, backend: BackendID,
                       registeredLocator: TextLocator?) -> String? {
        if backend == .otzaria { return otzariaNodeID(nativeCategoryID) }
        guard let locator = registeredLocator, locator.backend == backend,
              locator.position == .legacyLine(0), locator.workKey.hasPrefix("category:") else { return nil }
        let value = String(locator.workKey.dropFirst("category:".count))
        return value.isEmpty ? nil : value
    }

    static func samePath(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }
}
