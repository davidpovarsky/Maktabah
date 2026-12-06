import Foundation
import SwiftUI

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

struct CoreDownloadErrorPresentation: Equatable {
    let title: String
    let detail: String
    let guidance: String?
}

@Observable @MainActor
final class CoreDownloadProgressState {
    var errorPresentation: CoreDownloadErrorPresentation?
    enum Phase: Equatable {
        case confirmation
        case downloading
        case error(String)
    }

    var phase: Phase = .confirmation
    var progress: Double = 0
    var detail: String = ""
    var totalSizeString: String = ""
}
