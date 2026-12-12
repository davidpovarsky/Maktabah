import Foundation

// Only the app's configured folder and global connection owner are fixture
// boundaries. The runner supplies the original AppConfig path methods and FTS
// constant verbatim, and compiles the entire original migration manager.
extension AppConfig {
    static var archiveFilesPath: String? { CommandLine.arguments[1] }
}

@MainActor
final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var closeCalls = 0
    var cancelAtCloseBoundary = false

    func closeAllArchiveConnections() {
        closeCalls += 1
        if cancelAtCloseBoundary {
            cancelAtCloseBoundary = false
            // The actual public cancel action is exercised at a documented
            // connection-owner boundary, without replacing migration code.
            FtsMigrationManager.shared.cancelMigration()
        }
    }
}

extension LocalizedStringResource {
    static func ftsMigrationOptimize(archive: Int) -> LocalizedStringResource {
        "Fixture optimization for archive \(archive)"
    }

    static func ftsMigrationStatusArchiveBook(_ archive: Int, _ book: Int, _ total: Int) -> LocalizedStringResource {
        "Fixture archive \(archive), book \(book) of \(total)"
    }
}
