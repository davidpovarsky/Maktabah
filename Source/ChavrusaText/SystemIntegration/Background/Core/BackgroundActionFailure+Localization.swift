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

extension BackgroundSharedStorageError: LocalizedError {
    public var errorDescription: String? {
        let key: String
        switch self {
        case .ownerPreparationRequired:
            key = "Open the app once to finish preparing shared library access."
        case .conflictingDirectories:
            key = "The library files exist in two locations. Open the app to choose the original data."
        case .unsafePath:
            key = "The library folder could not be verified. Open the app and try again."
        case .differentVolume:
            key = "The library could not be moved to shared storage. Its original files were preserved."
        case .invalidRecord:
            key = "The shared library state could not be read. Open the app and try again."
        case .operationFailed:
            key = "Shared library preparation did not finish. Open the app and try again."
        }
        return NSLocalizedString(key, tableName: "SystemIntegration", bundle: .main, value: key, comment: "")
    }
}
