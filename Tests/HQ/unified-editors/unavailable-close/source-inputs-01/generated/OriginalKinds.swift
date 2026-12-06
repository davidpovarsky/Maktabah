import Foundation
enum AnnotationEditorKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case local, notebook, pinkha
    var id: String { rawValue }
}
enum AnnotationEditorPresentationMode: String, CaseIterable, Codable, Hashable, Sendable {
    case sidebar, window, fullScreen
}
enum AnnotationEditorSwitchError: Error, Equatable {
    case busy, unavailable, wrongIdentity, invalidCheckpoint, staleCheckpoint, cancelled
}
enum BackendID: String, Codable, CaseIterable, Identifiable, Sendable {
    case otzaria
    case sefaria
    case sefariaEmbedded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .otzaria: return "אוצריא"
        case .sefaria: return "ספריא (ישן)"
        case .sefariaEmbedded: return "ספריא"
        }
    }

    var englishDisplayName: String {
        switch self {
        case .otzaria: return "Otzaria"
        case .sefaria: return "Sefaria (Legacy)"
        case .sefariaEmbedded: return "Sefaria"
        }
    }
}
