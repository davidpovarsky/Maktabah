import Foundation
import OSLog

enum MigrationFixtureError: Error {
    case invalidPrivatePath, preferencesUnavailable, preferencesAlreadyExist
    case databaseUnavailable, unexpectedArguments, restartFailed
}

// Storage-boundary ports only. Both complete original product variants compile
// without token substitution. No migration, SQL or transaction algorithm lives
// here. Every preference operation forwards to a real, private Foundation suite.
final class UserDefaults: @unchecked Sendable {
    static let standard = UserDefaults()
    static let suitePrefix = "org.otzaria.avner.history-migration."
    private let lock = NSLock()
    private var foundation: Foundation.UserDefaults?
    private(set) var suiteName: String?
    private var oneReadHook: (key: String, action: () -> Void)?

    func selectSuite(_ name: String, requireEmpty: Bool) throws {
        guard name.hasPrefix(Self.suitePrefix),
              UUID(uuidString: String(name.dropFirst(Self.suitePrefix.count))) != nil,
              let store = Foundation.UserDefaults(suiteName: name) else {
            throw MigrationFixtureError.preferencesUnavailable
        }
        if requireEmpty, !(store.persistentDomain(forName: name) ?? [:]).isEmpty {
            throw MigrationFixtureError.preferencesAlreadyExist
        }
        lock.lock(); defer { lock.unlock() }
        foundation = store
        suiteName = name
        oneReadHook = nil
    }

    private func withStore<T>(_ body: (Foundation.UserDefaults) -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        guard let foundation else {
            preconditionFailure("No private Foundation suite; never fall back to standard preferences")
        }
        return body(foundation)
    }

    func bool(forKey key: String) -> Bool { withStore { $0.bool(forKey: key) } }
    func data(forKey key: String) -> Data? {
        let value = withStore { $0.data(forKey: key) }
        fireReadHook(key)
        return value
    }
    func object(forKey key: String) -> Any? {
        let value = withStore { $0.object(forKey: key) }
        fireReadHook(key)
        return value
    }
    func set(_ value: Any?, forKey key: String) { withStore { $0.set(value, forKey: key) } }
    func removeObject(forKey key: String) { withStore { $0.removeObject(forKey: key) } }
    func synchronizeFixture() -> Bool { withStore { $0.synchronize() } }

    // A one-shot scheduling boundary after a real preferences read. It neither
    // supplies data nor changes a decoder result, and runs outside this lock.
    func afterNextRead(of key: String, action: @escaping () -> Void) {
        lock.lock(); oneReadHook = (key, action); lock.unlock()
    }

    private func fireReadHook(_ key: String) {
        lock.lock()
        let action = oneReadHook?.key == key ? oneReadHook?.action : nil
        if action != nil { oneReadHook = nil }
        lock.unlock()
        action?()
    }

    func removeOwnedSuite() {
        guard let suiteName else { return }
        withStore { $0.removePersistentDomain(forName: suiteName); _ = $0.synchronize() }
    }
}

enum FixturePaths {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storedFolder: URL?

    static func select(_ folder: URL, below root: URL) throws {
        let expected = root.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        let candidate = folder.standardizedFileURL.resolvingSymlinksInPath()
        guard candidate.path.hasPrefix(expected), root.lastPathComponent.hasPrefix("migration-fixture-") else {
            throw MigrationFixtureError.invalidPrivatePath
        }
        lock.lock(); storedFolder = candidate; lock.unlock()
    }

    static var folder: URL? {
        lock.lock(); defer { lock.unlock() }
        return storedFolder
    }
}

enum AppConfig {
    static let annotationsAndResultsFolder = "private-migration-fixture"
    static func folder(for name: String) -> URL? {
        guard name == annotationsAndResultsFolder else { return nil }
        return FixturePaths.folder
    }
}

enum MaktabahUserDataStorageError: Error { case notPrepared }
enum MaktabahUserDataEnvironment {
    static func connectionLifetime(for url: URL) throws -> (any Sendable)? {
        guard let folder = FixturePaths.folder,
              url.deletingLastPathComponent().standardizedFileURL == folder else {
            throw MigrationFixtureError.invalidPrivatePath
        }
        // This private SQLite component does not claim shared-folder lease or
        // App Group lifetime acceptance. The original SQLite handle is real.
        return nil
    }
}

extension Logger {
    static let history = Logger(subsystem: "org.otzaria.avner.history-migration", category: "private-fixture")
}

enum ZstdDecompressor {
    static func decompressData(from value: UnsafeRawBufferPointer) -> String {
        preconditionFailure("Compressed book data is outside this migration fixture")
    }
}
