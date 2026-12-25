import Foundation

/// Coordinates location only. AnnotationRepository, ResultsHandler and
/// HistoryDatabaseManager keep their original schemas and transactions.
final class MaktabahUserDataStorage: @unchecked Sendable {
    struct Location: Codable, Equatable, Sendable {
        var version = 1
        var revision: UUID
        var phase: Phase
        var folderPath: String
        var bookmark: Data?
        var migration: Migration?
        enum Phase: String, Codable, Sendable { case preparing, ready }
    }

    struct Migration: Codable, Equatable, Sendable {
        let sourcePath: String
        let stagingPath: String
        let filenames: [String]
        var direct = false
    }

    static let databaseNames = ["Annotations.sqlite", "SearchResults.sqlite", "History.sqlite"]
    static let databaseFiles = databaseNames.flatMap { name in [name, name + "-wal", name + "-shm"] }

    let root: URL
    private let lock = NSRecursiveLock()
    private var maintenanceLease: MaktabahUserDataFileLease?
    private var maintenanceFolders = Set<String>()
    var locationURL: URL { root.appendingPathComponent("location-v1.json") }
    var leaseURL: URL { root.appendingPathComponent("connections.lock") }
    var defaultFolder: URL { root.appendingPathComponent("Databases", isDirectory: true) }

    init(root: URL) { self.root = Self.canonical(root) }

    /// One spelling per folder, whether or not it exists yet. iOS reports the
    /// group container under /private/var, and Foundation drops "/private" only
    /// once the folder is there: on a first launch the same folder would have
    /// two spellings, before and after it is created.
    private static func canonical(_ url: URL) -> URL {
        let standardized = url.standardizedFileURL
        guard standardized.path.hasPrefix("/private/var/") else { return standardized }
        return URL(fileURLWithPath: String(standardized.path.dropFirst("/private".count)), isDirectory: true)
    }

    private static func sameFolder(_ a: URL, _ b: URL) -> Bool { canonical(a).path == canonical(b).path }

    /// A nil location means this installation has not started migration. A
    /// preparing receipt is an error: callers must not reopen a partial legacy
    /// directory or invent an empty extension-private database.
    func publishedLocation() throws -> Location? {
        lock.lock(); defer { lock.unlock() }
        let lease = try MaktabahUserDataFileLease(url: leaseURL, exclusive: false)
        defer { withExtendedLifetime(lease) {} }
        guard let location = try readLocation() else { return nil }
        guard location.phase == .ready else { throw MaayanotUserDataStorageError.notPrepared }
        return location
    }

    func publishedFolder() throws -> URL? {
        guard let location = try publishedLocation() else { return nil }
        return try resolve(location)
    }

    /// Original setup may resolve the folder while this same thread holds the
    /// maintenance lease. Other threads wait until publication is complete.
    func folderForOriginalOwner() throws -> URL? {
        lock.lock(); defer { lock.unlock() }
        if maintenanceLease != nil, let location = try readLocation() { return try resolve(location) }
        return try publishedFolder()
    }

    /// Use before opening SQLite, and retain the result on the real connection.
    /// The app can lease its legacy location before the first migration. An
    /// extension always requires a ready receipt and the exact published path.
    func connectionLease(for databaseURL: URL, extensionProcess: Bool) throws -> MaktabahUserDataFileLease {
        lock.lock(); defer { lock.unlock() }
        let folder = Self.canonical(databaseURL.deletingLastPathComponent())
        guard Self.databaseNames.contains(databaseURL.lastPathComponent) else {
            throw MaayanotUserDataStorageError.wrongLocation
        }
        if let lease = maintenanceLease {
            guard maintenanceFolders.contains(folder.path) else { throw MaayanotUserDataStorageError.wrongLocation }
            return lease
        }
        let lease = try MaktabahUserDataFileLease(url: leaseURL, exclusive: false)
        if let location = try readLocation() {
            guard location.phase == .ready else { throw MaayanotUserDataStorageError.notPrepared }
            let canonical = try resolve(location)
            guard Self.sameFolder(canonical, folder) else { throw MaayanotUserDataStorageError.wrongLocation }
            lease.retainSecurityScope(canonical)
        } else if extensionProcess {
            throw MaayanotUserDataStorageError.notPrepared
        }
        return lease
    }

    /// The caller closes all original stores first. An old captured connection
    /// or another process causes a recoverable busy error before any move.
    func withMaintenance<Value>(folders: [URL], _ operation: () throws -> Value) throws -> Value {
        lock.lock(); defer { lock.unlock() }
        guard maintenanceLease == nil else { throw MaayanotUserDataStorageError.busy }
        let lease = try MaktabahUserDataFileLease(url: leaseURL, exclusive: true)
        maintenanceLease = lease
        maintenanceFolders = Set(folders.map { Self.canonical($0).path })
        defer {
            // Connections opened during schema preparation retain this exact
            // descriptor; releasing the maintenance call cannot unlock them.
            try? lease.downgradeToReader()
            maintenanceLease = nil; maintenanceFolders.removeAll()
        }
        return try operation()
    }

    /// First launch migrates only the three original SQLite file families.
    /// AppSupport also contains unrelated data, so its directory is not moved.
    /// A durable plan precedes the first rename; interrupted plans are resumed.
    func prepare(legacyFolder: URL, customFolder: URL? = nil,
                 openOriginalStores: (URL) throws -> Void) throws -> URL {
        try withMaintenance(folders: [legacyFolder, customFolder ?? defaultFolder]) {
            var location = try readLocation()
            let previous = location
            if let saved = location {
                location = try rebound(saved, legacyFolder: legacyFolder)
            }
            if let existing = location, existing.phase == .ready {
                let folder = try resolve(existing)
                maintenanceFolders.insert(Self.canonical(folder).path)
                maintenanceLease?.retainSecurityScope(folder)
                try openOriginalStores(folder)
                if existing != previous {
                    try MaayanotUserDataAtomicFile.write(existing, to: locationURL)
                }
                return folder
            }
            if location == nil {
                let folder = Self.canonical(customFolder ?? defaultFolder)
                var bookmark: Data?
                var migration: Migration?
                if customFolder != nil {
                    bookmark = try Self.bookmark(for: folder)
                    maintenanceLease?.retainSecurityScope(folder)
                } else {
                    guard try !FileManager.default.fileExists(atPath: folder.path) ||
                            FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty else {
                        throw MaayanotUserDataStorageError.conflict
                    }
                    let files = Self.databaseFiles.filter {
                        FileManager.default.fileExists(atPath: legacyFolder.appendingPathComponent($0).path)
                    }
                    let staging = root.appendingPathComponent("Migration-\(UUID().uuidString)", isDirectory: true)
                    migration = .init(sourcePath: Self.canonical(legacyFolder).path,
                        stagingPath: staging.path, filenames: files)
                }
                location = .init(revision: UUID(), phase: .preparing, folderPath: folder.path,
                    bookmark: bookmark, migration: migration)
                try MaayanotUserDataAtomicFile.write(location!, to: locationURL)
            }
            guard var prepared = location, prepared.phase == .preparing else {
                throw MaayanotUserDataStorageError.invalidState
            }
            let folder = try resolve(prepared)
            maintenanceFolders.insert(Self.canonical(folder).path)
            maintenanceLease?.retainSecurityScope(folder)
            if let migration = prepared.migration { try resume(migration, destination: folder) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try openOriginalStores(folder)
            prepared.phase = .ready; prepared.migration = nil
            try MaayanotUserDataAtomicFile.write(prepared, to: locationURL)
            return folder
        }
    }

    /// Existing settings use their original conflict choices and move logic,
    /// inside this lease. Mark preparing before moving and publish only after
    /// the original stores successfully reconnect at the new location.
    func changeFolder(from source: URL, to destination: URL,
                      validate: () throws -> Void = {},
                      moveAndOpenOriginalStores: () throws -> Void) throws {
        try withMaintenance(folders: [source, destination]) {
            try validate()
            let canonical = Self.canonical(destination)
            let bookmark = canonical.path == defaultFolder.path ? nil : try Self.bookmark(for: canonical)
            let files = Self.databaseFiles.filter {
                FileManager.default.fileExists(atPath: source.appendingPathComponent($0).path)
            }
            let migration = Migration(sourcePath: Self.canonical(source).path,
                stagingPath: canonical.path, filenames: files, direct: true)
            let preparing = Location(revision: UUID(), phase: .preparing, folderPath: canonical.path,
                                     bookmark: bookmark, migration: migration)
            try MaayanotUserDataAtomicFile.write(preparing, to: locationURL)
            maintenanceLease?.retainSecurityScope(canonical)
            try moveAndOpenOriginalStores()
            var ready = preparing; ready.phase = .ready; ready.migration = nil
            try MaayanotUserDataAtomicFile.write(ready, to: locationURL)
        }
    }

    func requireCurrent(_ expected: Location) throws {
        lock.lock(); defer { lock.unlock() }
        guard let current = try readLocation(), current.phase == .ready,
              current.revision == expected.revision, current.folderPath == expected.folderPath else {
            throw MaayanotUserDataStorageError.wrongLocation
        }
    }

    private func readLocation() throws -> Location? {
        guard FileManager.default.fileExists(atPath: locationURL.path) else { return nil }
        let location = try JSONDecoder().decode(Location.self, from: Data(contentsOf: locationURL))
        guard location.version == 1, !location.folderPath.isEmpty,
              location.folderPath.hasPrefix("/") else { throw MaayanotUserDataStorageError.invalidState }
        return location
    }

    // A v1 default receipt was written with absolute iOS container paths.
    // Only the current entitlement-derived root can identify its destination.
    // A bookmark or explicit folder move is a different authorization contract.
    private func rebound(_ saved: Location, legacyFolder: URL) throws -> Location {
        guard saved.bookmark == nil, saved.migration?.direct != true else { return saved }
        let old = URL(fileURLWithPath: saved.folderPath, isDirectory: true)
        let manager = FileManager.default
        func sameContainerLayout(_ a: URL, _ b: URL, prefix: [String], suffix: [String]) -> Bool {
            func valid(_ url: URL) -> Bool {
                let parts = url.standardizedFileURL.pathComponents
                let index = parts.count - suffix.count - 1
                return index >= prefix.count && Array(parts.suffix(suffix.count)) == suffix &&
                    Array(parts[..<index].suffix(prefix.count)) == prefix &&
                    UUID(uuidString: parts[index]) != nil
            }
            return valid(a) && valid(b)
        }
        var result = saved
        if Self.sameFolder(old, defaultFolder) {
            result.folderPath = defaultFolder.path
        } else {
            guard sameContainerLayout(old, defaultFolder, prefix: ["Containers","Shared","AppGroup"],
                                      suffix: ["SystemUserData","v1","Databases"]),
                  !manager.fileExists(atPath: old.path) else { throw MaayanotUserDataStorageError.wrongLocation }
            if saved.phase == .ready {
                // Never populate a fresh empty folder in place of an absent migrated store.
                guard Self.databaseNames.contains(where: {
                    manager.fileExists(atPath: defaultFolder.appendingPathComponent($0).path)
                }) else { throw MaayanotUserDataStorageError.notPrepared }
            }
            result.folderPath = defaultFolder.path
            result.revision = UUID()
        }
        if let plan = saved.migration {
            let staging = URL(fileURLWithPath: plan.stagingPath, isDirectory: true)
            let name = staging.lastPathComponent
            guard Self.sameFolder(staging.deletingLastPathComponent(), old.deletingLastPathComponent()),
                  name.hasPrefix("Migration-") else { throw MaayanotUserDataStorageError.invalidState }
            var source = URL(fileURLWithPath: plan.sourcePath, isDirectory: true)
            if !Self.sameFolder(source, legacyFolder) {
                guard sameContainerLayout(source, legacyFolder, prefix: ["Containers","Data","Application"],
                    suffix: ["Library","Application Support",legacyFolder.lastPathComponent]),
                    !manager.fileExists(atPath: source.path) else { throw MaayanotUserDataStorageError.conflict }
                source = legacyFolder
            }
            result.migration = Migration(sourcePath: source.path,
                stagingPath: root.appendingPathComponent(name, isDirectory: true).path, filenames: plan.filenames)
        }
        return result
    }

    private func resolve(_ location: Location) throws -> URL {
        guard let bookmark = location.bookmark else {
            guard Self.sameFolder(URL(fileURLWithPath: location.folderPath, isDirectory: true), defaultFolder) else { throw MaayanotUserDataStorageError.wrongLocation }
            return defaultFolder
        }
        var stale = false
        #if os(macOS)
        let options: URL.BookmarkResolutionOptions = [.withSecurityScope]
        #else
        let options: URL.BookmarkResolutionOptions = []
        #endif
        let url = try URL(resolvingBookmarkData: bookmark, options: options, relativeTo: nil, bookmarkDataIsStale: &stale)
        // A stale bookmark can resolve to a renamed location. Do not silently
        // authorize a different folder during a prepared mutation.
        guard !stale, Self.sameFolder(url, URL(fileURLWithPath: location.folderPath, isDirectory: true)) else {
            throw MaayanotUserDataStorageError.wrongLocation
        }
        return url
    }

    private static func bookmark(for folder: URL) throws -> Data {
        #if os(macOS)
        let options: URL.BookmarkCreationOptions = [.withSecurityScope]
        #else
        let options: URL.BookmarkCreationOptions = []
        #endif
        return try folder.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    private func resume(_ migration: Migration, destination: URL) throws {
        let manager = FileManager.default
        let source = URL(fileURLWithPath: migration.sourcePath, isDirectory: true)
        let staging = URL(fileURLWithPath: migration.stagingPath, isDirectory: true)
        guard Set(migration.filenames).isSubset(of: Set(Self.databaseFiles)) else {
            throw MaayanotUserDataStorageError.invalidState
        }
        if migration.direct {
            guard Self.sameFolder(staging, destination), !Self.sameFolder(source, destination) else {
                throw MaayanotUserDataStorageError.invalidState
            }
            try manager.createDirectory(at: destination, withIntermediateDirectories: true)
            for name in migration.filenames {
                let from = source.appendingPathComponent(name), to = destination.appendingPathComponent(name)
                let sourceExists = manager.fileExists(atPath: from.path), moved = manager.fileExists(atPath: to.path)
                // Interrupted after an atomic install but before the source was removed.
                if sourceExists, moved, manager.contentsEqual(atPath: from.path, andPath: to.path) {
                    try manager.removeItem(at: from)
                    continue
                }
                guard sourceExists != moved else { throw MaayanotUserDataStorageError.conflict }
                if sourceExists { try MaayanotUserDataAtomicFile.rename(from, to: to) }
            }
            return
        }
        guard Self.sameFolder(staging.deletingLastPathComponent(), root),
              staging.lastPathComponent.hasPrefix("Migration-") else {
            throw MaayanotUserDataStorageError.invalidState
        }
        let stageExists = manager.fileExists(atPath: staging.path)
        let destinationExists = manager.fileExists(atPath: destination.path)
        if !stageExists, destinationExists,
           !(try manager.contentsOfDirectory(atPath: destination.path)).isEmpty {
            // A crash after the final directory rename, before schema/receipt.
            guard migration.filenames.allSatisfy({ name in
                !manager.fileExists(atPath: source.appendingPathComponent(name).path)
                    && manager.fileExists(atPath: destination.appendingPathComponent(name).path)
            }) else { throw MaayanotUserDataStorageError.conflict }
            return
        }
        if destinationExists {
            guard try manager.contentsOfDirectory(atPath: destination.path).isEmpty else {
                throw MaayanotUserDataStorageError.conflict
            }
            try manager.removeItem(at: destination)
        }
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        for filename in migration.filenames {
            let from = source.appendingPathComponent(filename), to = staging.appendingPathComponent(filename)
            let sourceExists = manager.fileExists(atPath: from.path), moved = manager.fileExists(atPath: to.path)
            guard sourceExists != moved else { throw MaayanotUserDataStorageError.conflict }
            if sourceExists { try MaayanotUserDataAtomicFile.rename(from, to: to) }
        }
        try MaayanotUserDataAtomicFile.rename(staging, to: destination)
    }
}
