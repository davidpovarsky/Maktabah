import Foundation

enum LibraryBackendError: LocalizedError, Equatable, Sendable {
    case capabilityUnavailable
    case staleRequest
    case invalidLocator
    case unavailableOffline
    case unsupportedSchema(found: String, supported: [String])
    case invalidResponse(String)
    case httpStatus(Int)
    case corruptData(String)
    case insufficientDiskSpace(required: Int64, available: Int64)

    var errorDescription: String? {
        switch self {
        case .capabilityUnavailable:
            return NSLocalizedString("This library source does not provide that capability.", comment: "")
        case .staleRequest:
            return NSLocalizedString("The library source changed before the request completed.", comment: "")
        case .invalidLocator:
            return NSLocalizedString("The saved text location is invalid.", comment: "")
        case .unavailableOffline:
            return NSLocalizedString("This text is not downloaded and the network is unavailable.", comment: "")
        case .unsupportedSchema(let found, let supported):
            return String(format: NSLocalizedString(
                "Sefaria offline schema %@ requires an app update (supported: %@).", comment: ""
            ), found, supported.joined(separator: ", "))
        case .invalidResponse(let reason):
            return String(format: NSLocalizedString("Invalid server response: %@", comment: ""), reason)
        case .httpStatus(let status):
            return String(format: NSLocalizedString("The server returned HTTP %lld.", comment: ""), Int64(status))
        case .corruptData(let reason):
            return String(format: NSLocalizedString("Downloaded library data is corrupt: %@", comment: ""), reason)
        case .insufficientDiskSpace(let required, let available):
            return String(format: NSLocalizedString(
                "Not enough free space (requires %lld bytes; %lld available).", comment: ""
            ), required, available)
        }
    }
}
