import Foundation

#if !MAKTABAH_EXTENSION
/// The root startup owner calls this before its normal data setup. A migration
/// error leaves recoverable files and is surfaced by that existing app owner.
enum MaktabahUserDataBootstrap {
    @discardableResult
    static func prepareMainApp() throws -> URL? {
        guard let storage = MaktabahUserDataEnvironment.storage else { return nil }
        guard let legacy = AppConfig.appSupportDir else { throw MaktabahUserDataStorageError.notPrepared }
        let custom = AppConfig.resolvedPath(for: AppConfig.annotationsAndResultsFolder)
        disconnectOriginalStores()
        do {
            return try storage.prepare(legacyFolder: legacy, customFolder: custom) { folder in
                try MaktabahUserDataEnvironment.activateOriginalSharedState(mayMigrate: true)
                try openOriginalStores(at: folder)
            }
        } catch {
            // Before any migration was begun, or while another process keeps
            // a ready location open, preserve the original normal app path.
            if let folder = MaktabahUserDataEnvironment.folderForOriginalOwner(legacy: { custom ?? legacy }) {
                try? openOriginalStores(at: folder)
            }
            throw error
        }
    }

    static func changeFolder(from source: URL, to destination: URL,
                             validate: () throws -> Void = {},
                             move: () throws -> Void) throws {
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
