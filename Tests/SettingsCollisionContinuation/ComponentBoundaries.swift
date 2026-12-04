import Foundation

// Explicit memory-only boundaries for the unmounted original SettingsViewModel.
// No folder dialog, migration, database, CloudKit or application lifecycle is invoked.
@MainActor enum AppConfig {
    // ORIGINAL_MIGRATION_RESOLUTION
    static var isUsingBundleMode = false
    static var useICloud = true
    static var useCrossPlatformSync = false
    static var customWorkerURL = ""
    static let annotationsAndResultsFolder = "annotations_FolderPath"
    static let databaseFilesPath: String? = "/component/database"
    static let archiveFilesPath: String? = "/component/archive"
    static let archiveCachePath: String? = nil
    static var selectedFolder = URL(fileURLWithPath: "/component/original")
    static var folderReads = 0
    static func folder(for key: String) -> URL? {
        precondition(key == annotationsAndResultsFolder)
        folderReads += 1
        return selectedFolder
    }
    struct CloudRequest {
        let enabled: Bool
        let resolution: MigrationResolution
        var completion: (@Sendable (Error?) -> Void)?
    }
    static var cloudRequests: [CloudRequest] = []
    static func setUseICloud(_ enabled: Bool, resolution: MigrationResolution = .ask,
                            completion: @escaping @Sendable (Error?) -> Void) {
        cloudRequests.append(.init(enabled: enabled, resolution: resolution, completion: completion))
    }
    @discardableResult static func finishCloud(_ index: Int, error: Error?) -> Bool {
        guard cloudRequests.indices.contains(index),
              let callback = cloudRequests[index].completion else { return false }
        cloudRequests[index].completion = nil
        if error == nil { useICloud = cloudRequests[index].enabled }
        callback(error)
        return true
    }
    static func forceRefreshCoreVersion() { preconditionFailure("unused metadata action") }
    static func markCoreVersionCheckDone(newVersion: String) { preconditionFailure("unused metadata action") }
}

@MainActor enum SettingsActions {
    struct Request {
        let resolution: AppConfig.MigrationResolution
        let retryURL: URL?
        var completion: ((Result<URL, Error>?) -> Void)?
    }
    static var requests: [Request] = []
    static func chooseAnnotationsAndResultsFolder(
        resolution: AppConfig.MigrationResolution = .ask, retryURL: URL? = nil,
        onCompletion: @escaping (Result<URL, Error>?) -> Void
    ) {
        requests.append(.init(resolution: resolution, retryURL: retryURL, completion: onCompletion))
    }
    // Original helper's completion boundary is once per invocation, with success/failure/nil.
    // Successful migration's selected path is supplied as metadata; migration is not executed.
    @discardableResult static func finish(_ index: Int, _ result: Result<URL, Error>?) -> Bool {
        guard requests.indices.contains(index), let callback = requests[index].completion else { return false }
        requests[index].completion = nil
        if case .success(let url) = result { AppConfig.selectedFolder = url }
        callback(result)
        return true
    }
    static func switchToBundleMode(onCompletion: (() -> Void)? = nil) { preconditionFailure("unused library action") }
    static func selectLibraryFolder(showSuccessAlert: Bool, shouldTerminateOnCancel: Bool,
                                    validate: ((URL) -> Error?)? = nil,
                                    onCompletion: ((Bool) -> Void)? = nil) -> Bool {
        preconditionFailure("unused library action")
    }
    static func openFullLibraryDownloadURL() { preconditionFailure("unused library action") }
    static func downloadSelectiveLibrary() { preconditionFailure("unused library action") }
    static func setUseCrossPlatformSync(_ enabled: Bool) { preconditionFailure("unused sync action") }
}

@MainActor enum ReusableFunc {
    struct Alert { let title: String; let message: String }
    static var alerts: [Alert] = []
    static func showAlert(title: String, message: String) {
        alerts.append(.init(title: title, message: message))
    }
}

final class BookArchiveIntegrator: @unchecked Sendable {
    static let shared = BookArchiveIntegrator()
    var hasPendingVacuum: Bool { false }
    func vacuumPendingArchives() { preconditionFailure("unused archive action") }
}
@MainActor final class DatabaseManager {
    static let shared = DatabaseManager()
    static func validateDatabaseFolder(_ url: URL) -> Error? { preconditionFailure("unused database action") }
    func getLocalVersionDisplay() -> String { preconditionFailure("unused database metadata") }
}
@MainActor final class CloudKitSyncManager {
    static let shared = CloudKitSyncManager()
    func resetChangeToken() { preconditionFailure("unused CloudKit action") }
}

// Unrelated preference extensions are inert read-only metadata for this component.
// The original class's own theme Bool read is unchanged. No preference mutation is invoked.
extension UserDefaults {
    var hideMissingBookAnnotations: Bool {
        get { false }
        set { preconditionFailure("unused preference setter") }
    }
    var recordSearchHistory: Bool {
        get { true }
        set { preconditionFailure("unused preference setter") }
    }
    var enableAutoCoreVersionCheck: Bool {
        get { true }
        set { preconditionFailure("unused preference setter") }
    }
}

// Symbol names are only a localization boundary for the three existing alert titles.
// This component does not qualify string catalogs, localized rendering or mounted UI.
extension String.LocalizationValue {
    enum Setting {
        static let errorFolderAnnotations: String.LocalizationValue = "errorFolderAnnotations"
        static let errorICloud: String.LocalizationValue = "errorICloud"
        static let cloudKitTokenResetMessage: String.LocalizationValue = "cloudKitTokenResetMessage"
    }
}
