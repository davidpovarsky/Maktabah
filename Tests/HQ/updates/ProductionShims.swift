import Foundation

// Compiler-only adapter doubles. No production backend, defaults or DB is initialized.
nonisolated(unsafe) var fixturePersistedBackend: String?
nonisolated(unsafe) var fixturePathReads = 0
final class UserDefaults: @unchecked Sendable {
    static let standard = UserDefaults()
    @MainActor var enableAutoCoreVersionCheck = true
    func string(forKey: String) -> String? { fixturePersistedBackend }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    nonisolated static let selectionDefaultsKey = "HQ_UPDATES_COMPILER_ONLY"
    var activeBackendID = BackendID.otzaria
    var isTransitioning = false
    let generation: UInt64 = 0
}
enum AppConfig {
    static var mainDatabasePath: String? { fixturePathReads += 1; return nil }
    static var specialDatabasePath: String? { fixturePathReads += 1; return nil }
    static var archiveFilesPath: String? { fixturePathReads += 1; return nil }
    static var databaseFilesPath: String? { fixturePathReads += 1; return nil }
    static func archiveDatabasePath(archiveId: Int) -> String? { nil }
    static func archiveFtsDatabasePath(archiveId: Int) -> String? { nil }
}

// No I/O is permitted after the gate. These doubles make unexpected entry fail.
extension FileManager {
    func cleanupDirectory(at: URL) { fatalError("Unsupported backend reached cleanup") }
}
enum Logger {
    static let library = Log()
    struct Log: Sendable { func debug(_ message: Message) {} }
    struct Message: ExpressibleByStringInterpolation {
        init(stringLiteral value: String) {}
        init(stringInterpolation: StringInterpolation) {}
        struct StringInterpolation: StringInterpolationProtocol {
            enum Privacy { case `public` }
            init(literalCapacity: Int, interpolationCount: Int) {}
            mutating func appendLiteral(_ value: String) {}
            mutating func appendInterpolation<T>(_ value: T, privacy: Privacy) {}
        }
    }
}

// A stale core update would purge these disposable files before the failing download.
nonisolated(unsafe) var fixtureCorePath: String?
nonisolated(unsafe) var fixtureMarkedCurrent = false
extension AppConfig {
    static var coreDatabasePath: String? { fixtureCorePath }
    static let coreReleaseTagKey = "fixture"
    static let shouldCheckCoreVersion = true
    static func forceRefreshCoreVersion() { fixtureRefreshed = true }
    static func markCoreVersionCheckDone(newVersion: String?) { fixtureMarkedCurrent = true }
}
extension UserDefaults {
    func set(_ value: String, forKey: String) { fixtureMarkedCurrent = true }
}
nonisolated(unsafe) var fixtureRefreshed = false
nonisolated(unsafe) var fixtureVersionReads = 0
@MainActor final class SettingsViewModel {
    var enableAutoCoreVersionCheck = true
}
struct DatabaseManager {
    static let shared = Self()
    func getLocalVersionDisplay() -> String? { fixtureVersionReads += 1; return "v1" }
}
final class CoreDatabaseDownloader: Sendable {
    typealias ProgressHandler = @Sendable (Double, String) -> Void
    typealias CompletionHandler = @Sendable (Error?) -> Void
    static func fetchLatestCoreVersion() async throws -> String { "v1" }
    func downloadMissingCoreFiles(onProgress: ProgressHandler) async throws { throw CocoaError(.fileWriteOutOfSpace) }
    func fetchIndexJSON(forceRefresh: Bool, onProgress: ProgressHandler) async throws { fatalError() }
}
