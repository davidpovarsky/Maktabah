import Foundation

enum OtzariaSearchMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case exact
    case advanced
    case fuzzy

    var id: String { rawValue }

    var engineValue: String { rawValue }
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
