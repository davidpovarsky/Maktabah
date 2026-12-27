import Foundation

enum OtzariaSearchMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case exact
    case advanced
    case fuzzy

    var id: String { rawValue }

    var engineValue: String { rawValue }

    // The bridge uses the same field for word gaps and fuzzy edits. Allow one typo
    // without applying a previous advanced gap to short Hebrew words.
    func unifiedDistance(advancedGap: Int) -> Int {
        switch self {
        case .exact: 0
        case .advanced: advancedGap
        case .fuzzy: 1
        }
    }
}

enum OtzariaSearchOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case catalogue
    case relevance

    var id: String { rawValue }

    var label: String {
        switch self {
        case .catalogue: return LibraryPresentationPolicy.prefersHebrew() ? "סדר קטלוגי" : "Catalogue order"
        case .relevance: return LibraryPresentationPolicy.prefersHebrew() ? "רלוונטיות" : "Relevance"
        }
    }
}
