import Foundation

// Unmounted type declarations only; no UIKit controller is created or presented.
protocol UIDocumentPickerDelegate: AnyObject {}
final class UIDocumentPickerViewController: NSObject {}

enum ReusableFunc {
    static var alerts: [(String, String)] = []
    static func showAlert(title: String, message: String) { alerts.append((title, message)) }
}

enum FixtureFailure: Error { case bootstrap, migration }

@MainActor
enum Ports {
    static var oldURL: URL?
    static var bootstrapCalls = 0
    static var migrationCalls = 0
    static var bookmarkCalls = 0
    static var treeCalls = 0
    static var panelCalls = 0
    static var bootstrapFailure = false
    static var migrationFailure = false
    static var collision = false
    static var observed: [(String, URL, Int)] = []
    static var migrations: [(URL, URL, AppConfig.MigrationResolution)] = []
    static func observe(_ name: String, _ url: URL) {
        observed.append((name, url, Int(url.absoluteString.withCString { FPCount($0, "active") })))
        url.absoluteString.withCString { u in name.withCString { FPMark($0, u) } }
    }
}

@MainActor
enum AppConfig {
    // ORIGINAL_MIGRATION_RESOLUTION
    static let annotationsAndResultsFolder = "fixture-annotations-and-results"
    static func folder(for key: String) -> URL? {
        precondition(key == annotationsAndResultsFolder)
        return Ports.oldURL
    }
    static func saveBookmark(url: URL, key: String) {
        precondition(key == annotationsAndResultsFolder)
        Ports.bookmarkCalls += 1
        Ports.observe("bookmark-port", url)
    }
}

enum MaktabahUserDataStorage {
    // ORIGINAL_DATABASE_NAME_DECLARATIONS
}

@MainActor
enum MaktabahUserDataBootstrap {
    // Explicit memory-only transaction boundary. Original callback closures execute;
    // the store, lease, migration, database and provider implementation do not.
    static func changeFolder(from oldURL: URL, to newURL: URL,
                             validate: () throws -> Void, operation: () throws -> Void) throws {
        Ports.bootstrapCalls += 1
        Ports.observe("bootstrap-port", newURL)
        try validate()
        if Ports.collision { throw StorageError.collision(newURL) }
        if Ports.bootstrapFailure { throw FixtureFailure.bootstrap }
        try operation()
    }
}

@MainActor
final class AnnotationTreeBuilder {
    static let shared = AnnotationTreeBuilder()
    func buildAnnotationTree() { Ports.treeCalls += 1 }
}
