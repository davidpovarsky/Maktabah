import Foundation

#if !MAKTABAH_EXTENSION
/// The root startup owner calls this before its normal data setup. A migration
/// error leaves recoverable files and is surfaced by that existing app owner.
enum MaayanotUserDataBootstrap {
    static func suspend() {
        MaayanotUserDataEnvironment.setSuspended(true)
        disconnectOriginalStores()
    }

    @discardableResult
    static func prepareMainApp() throws -> URL? {
        MaayanotUserDataEnvironment.setSuspended(true, preparing: true)
        do {
            guard let storage = MaayanotUserDataEnvironment.storage else {
                #if os(iOS)
                throw MaayanotUserDataStorageError.notPrepared
                #else
                MaayanotUserDataEnvironment.setSuspended(false)
                return nil
                #endif
            }
            guard let legacy = AppConfig.appSupportDir else { throw MaayanotUserDataStorageError.notPrepared }
            let custom = AppConfig.resolvedPath(for: AppConfig.annotationsAndResultsFolder)
            disconnectOriginalStores()
            let ready = try storage.prepare(legacyFolder: legacy, customFolder: custom) { folder in
                try MaayanotUserDataEnvironment.activateOriginalSharedState(mayMigrate: true)
                try openOriginalStores(at: folder)
            }
            MaayanotUserDataEnvironment.setSuspended(false)
            return ready
        } catch {
            suspend()
            throw error
        }
    }

    static func changeFolder(from source: URL, to destination: URL,
                             validate: () throws -> Void = {},
                             move: () throws -> Void) throws {
        guard !MaayanotUserDataEnvironment.isSuspended else { throw MaayanotUserDataStorageError.notPrepared }
        disconnectOriginalStores()
        do {
            if let storage = MaayanotUserDataEnvironment.storage {
                try storage.changeFolder(from: source, to: destination, validate: validate) {
                    try move()
                    try openOriginalStores(at: destination)
                }
            } else {
                try validate()
                try move()
                try openOriginalStores(at: destination)
            }
        } catch {
            if let folder = MaayanotUserDataEnvironment.folderForOriginalOwner(legacy: { source }) {
                try? openOriginalStores(at: folder)
            }
            throw error
        }
    }

    static var defaultFolder: URL? {
        MaayanotUserDataEnvironment.storage?.defaultFolder ?? AppConfig.appSupportDir
    }

    static func disconnectOriginalStores() {
        AnnotationStore.shared.disconnect()
        ResultsHandler.shared.disconnect()
        HistoryDatabaseManager.shared.disconnect()
    }

    private static func openOriginalStores(at folder: URL) throws {
        try AnnotationStore.shared.setup(at: folder)
        try ResultsHandler.shared.setupResultDatabase(at: folder)
        try HistoryDatabaseManager.shared.setupDatabaseThrowing(at: folder)
    }
}
#endif
