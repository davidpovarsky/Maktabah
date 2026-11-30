import Foundation
import OtzariaActionCore

extension BackgroundActionFailure: LocalizedError {
    public var errorDescription: String? {
        let key: String
        switch self {
        case .invalidIdentity:
            key = "This saved item is invalid or belongs to another library."
        case .invalidArgument:
            key = "Check the action's parameters and try again."
        case .unsupportedAction:
            key = "This action cannot run in the background."
        case .missingPayload:
            key = "The library returned an incomplete result. Try again."
        case .actionFailed(let result):
            if result.error?.code == "not_found" {
                key = "This item is no longer available in the selected library."
            } else {
                switch result.status {
                case .cancelled: key = "The action was cancelled."
                case .staleState: key = "The library changed during the action. Try again."
                case .notSupported: key = "The selected library does not support these action options."
                case .unavailable: key = "This library is not available. Check its installed content or connection."
                default: key = "The library could not complete this action. Try again."
                }
            }
        }
        return NSLocalizedString(key, tableName: "SystemIntegration", bundle: .main, value: key, comment: "")
    }
}
