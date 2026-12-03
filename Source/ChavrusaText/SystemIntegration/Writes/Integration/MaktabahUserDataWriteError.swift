import Foundation

enum MaktabahUserDataWriteError: LocalizedError, Sendable {
    case missingSource, ambiguousSelection, changedSource, invalidNote, invalidStyle, conflictingRequest

    var errorDescription: String? {
        switch self {
        case .missingSource:
            String(localized: "Choose an available passage before saving a note.", table: "SystemIntegration")
        case .ambiguousSelection:
            String(localized: "This text occurs more than once. Select a longer passage and try again.", table: "SystemIntegration")
        case .changedSource:
            String(localized: "The passage changed. Reopen its preview before saving.", table: "SystemIntegration")
        case .invalidNote:
            String(localized: "Enter a note of up to 64 KB.", table: "SystemIntegration")
        case .invalidStyle:
            String(localized: "The note style or tags are not valid. Review them and try again.", table: "SystemIntegration")
        case .conflictingRequest:
            String(localized: "This request already saved different content. Start a new save.", table: "SystemIntegration")
        }
    }
}
