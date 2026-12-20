import Foundation

#if !MAKTABAH_EXTENSION
/// The root startup owner calls this before its normal data setup. A migration
/// error leaves recoverable files and is surfaced by that existing app owner.
enum MaktabahUserDataBootstrap {
    static func suspend() {
        MaktabahUserDataEnvironment.setSuspended(true)
        disconnectOriginalStores()
    }

    @discardableResult
    static func prepareMainApp() throws -> URL? {
        MaktabahUserDataEnvironment.setSuspended(true, preparing: true)
        do {
            guard let storage = MaktabahUserDataEnvironment.storage else {
                #if os(iOS)
                throw MaktabahUserDataStorageError.notPrepared
                #else
                MaktabahUserDataEnvironment.setSuspended(false)
                return nil
                #endif
            }
            guard let legacy = AppConfig.appSupportDir else { throw MaktabahUserDataStorageError.notPrepared }
            let custom = AppConfig.resolvedPath(for: AppConfig.annotationsAndResultsFolder)
            disconnectOriginalStores()
            let ready = try storage.prepare(legacyFolder: legacy, customFolder: custom) { folder in
                try MaktabahUserDataEnvironment.activateOriginalSharedState(mayMigrate: true)
                try openOriginalStores(at: folder)
            }
            MaktabahUserDataEnvironment.setSuspended(false)
            return ready
        } catch {
            suspend()
            throw error
        }
    }

    static func changeFolder(from source: URL, to destination: URL,
                             validate: () throws -> Void = {},
                             move: () throws -> Void) throws {
        guard !MaktabahUserDataEnvironment.isSuspended else { throw MaktabahUserDataStorageError.notPrepared }
        disconnectOriginalStores()
        do {
            if let storage = MaktabahUserDataEnvironment.storage {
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
            if let folder = MaktabahUserDataEnvironment.folderForOriginalOwner(legacy: { source }) {
                try? openOriginalStores(at: folder)
            }
            throw error
        }
    }

    static var defaultFolder: URL? {
        MaktabahUserDataEnvironment.storage?.defaultFolder ?? AppConfig.appSupportDir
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
