import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(SQLite3)
import SQLite3
#endif

/// Error types for the iTorah shared storage container.
enum ITorahSharedContainerError: LocalizedError, Sendable {
    case appGroupUnavailable(String)
    case invalidDataset(String)

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable(let group):
            return "CRITICAL CONFIGURATION ERROR: The shared App Group container '\(group)' could not be resolved on a physical device. Ensure the App ID has the App Groups capability and the active provisioning profile includes '\(group)'. Refusing fallback to private storage to prevent corpus divergence."
        case .invalidDataset(let reason):
            return "Dataset validation failed: \(reason)"
        }
    }
}

/// Canonical shared storage container abstraction for the iTorah ecosystem.
///
/// Multi-application and multi-process architecture:
/// - The shared App Group container (`group.com.davidpovarsky.itorah`) is the canonical storage root
///   for Otzaria and Zayit Torah corpora, search indexes, manifests, and search resources.
/// - Database files (`seforim.db`) and search indexes are immutable distributions opened by readers
///   in read-only mode (`SQLITE_OPEN_READONLY`). Concurrent readers operate simultaneously without conflict.
/// - Installers, migrators, and index builders acquire an exclusive cross-process lock via `ITorahStorageLock`
///   on the container, write into staging files, validate the payload, and atomically promote into place.
///   Readers never see incomplete or half-written assets.
enum ITorahSharedContainer: Sendable {
    /// Ecosystem-wide shared App Group identifier for the Torah corpus and search engine.
    static let appGroupIdentifier = ITorahAppGroupIdentifiers.appGroupIdentifier

    /// ChavrusaText app-specific App Group identifier, reserved for app-specific state.
    static let chavrusaTextAppGroupIdentifier = ITorahAppGroupIdentifiers.chavrusaTextAppGroupIdentifier

    /// Subdirectory inside the container for Otzaria data.
    static let otzariaNamespace = "Otzaria"

    // MARK: - Canonical Roots

    /// Resolves the canonical shared root URL for the iTorah container.
    ///
    /// On a real physical iOS device:
    /// If `containerURL(forSecurityApplicationGroupIdentifier: "group.com.davidpovarsky.itorah")` cannot
    /// be resolved, this method throws `ITorahSharedContainerError.appGroupUnavailable`.
    /// SILENT PRIVATE-STORAGE FALLBACK IS EXPLICITLY FORBIDDEN on physical devices.
    ///
    /// On Simulator / macOS / test harness:
    /// Falls back to test root or Application Support.
    static func resolveSharedRootURL() throws -> URL {
        if simulateRealDeviceMissingContainerForTesting {
            NSLog("CRITICAL: iTorah App Group container '%@' is unavailable (simulated real-device check).", appGroupIdentifier)
            throw ITorahSharedContainerError.appGroupUnavailable(appGroupIdentifier)
        }

        if let overridden = sharedRootOverride {
            return overridden
        }

        if let envPath = ProcessInfo.processInfo.environment["OTZARIA_SHARED_ROOT_OVERRIDE"],
           !envPath.isEmpty {
            return URL(fileURLWithPath: envPath, isDirectory: true)
        }

        #if os(iOS)
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            return container
        }

        #if targetEnvironment(simulator)
        // In simulator / development environments without active entitlements, allow App Support fallback
        if let fallback = AppConfig.appSupportDir ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return fallback
        }
        throw ITorahSharedContainerError.appGroupUnavailable(appGroupIdentifier)
        #else
        // On real physical iOS device: DO NOT fall back to private storage. Fail explicitly.
        NSLog("CRITICAL: iTorah App Group container '%@' is unavailable on physical iOS device. Halting to prevent private storage divergence.", appGroupIdentifier)
        throw ITorahSharedContainerError.appGroupUnavailable(appGroupIdentifier)
        #endif

        #else
        // macOS runtime uses Application Support directly
        if let fallback = AppConfig.appSupportDir ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return fallback
        }
        throw ITorahSharedContainerError.appGroupUnavailable("macOS Application Support")
        #endif
    }

    /// The canonical shared root URL for the iTorah container.
    ///
    /// On a real physical iOS device where the App Group container cannot resolve,
    /// this property halts execution with `fatalError` rather than silently creating
    /// an unshared private corpus.
    static var sharedRootURL: URL {
        do {
            return try resolveSharedRootURL()
        } catch {
            fatalError(error.localizedDescription)
        }
    }

    /// Canonical shared directory for Otzaria data inside the container.
    static var otzariaRootURL: URL {
        sharedRootURL.appendingPathComponent(otzariaNamespace, isDirectory: true)
    }

    /// Canonical shared downloads and staging directory inside the container.
    /// Placing downloads inside the same container ensures atomic moves on promotion.
    static var downloadsRootURL: URL {
        otzariaRootURL.appendingPathComponent("Downloads", isDirectory: true)
    }

    /// Shared search resources directory (e.g. lexical database).
    static var searchResourcesRootURL: URL {
        otzariaRootURL.appendingPathComponent("SearchResources", isDirectory: true)
    }

    // MARK: - Component Paths

    /// Resolves the storage root for a given component and data profile.
    static func componentURL(
        component: OtzariaDataComponent,
        profileID: String = OtzariaDataProfileRegistry.activeProfileID
    ) -> URL {
        OtzariaProfileStorage.applicationSupportRoot(
            base: sharedRootURL,
            component: component,
            profileID: profileID
        )
    }

    /// Resolves the canonical database file URL (`seforim.db`) for a profile.
    static func databaseURL(
        profileID: String = OtzariaDataProfileRegistry.activeProfileID
    ) -> URL {
        componentURL(component: .database, profileID: profileID)
            .appendingPathComponent("seforim.db")
    }

    /// Resolves the canonical installation manifest URL for a profile.
    static func databaseManifestURL(
        profileID: String = OtzariaDataProfileRegistry.activeProfileID
    ) -> URL {
        componentURL(component: .database, profileID: profileID)
            .appendingPathComponent("seforim-installation.json")
    }
}

// MARK: - Container overrides

extension ITorahSharedContainer {
    private final class StorageOverrideBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _override: URL?

        var value: URL? {
            get {
                lock.lock()
                defer { lock.unlock() }
                return _override
            }
            set {
                lock.lock()
                defer { lock.unlock() }
                _override = newValue
            }
        }
    }

    private static let overrideBox = StorageOverrideBox()

    /// Thread-safe storage root override for tests and previews.
    static var sharedRootOverride: URL? {
        get { overrideBox.value }
        set { overrideBox.value = newValue }
    }

    private final class LegacyRootsOverrideBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _override: [URL]?

        var value: [URL]? {
            get {
                lock.lock()
                defer { lock.unlock() }
                return _override
            }
            set {
                lock.lock()
                defer { lock.unlock() }
                _override = newValue
            }
        }
    }

    private static let legacyRootsBox = LegacyRootsOverrideBox()

    /// Thread-safe legacy roots override for tests and previews.
    static var legacyRootsOverride: [URL]? {
        get { legacyRootsBox.value }
        set { legacyRootsBox.value = newValue }
    }

    private final class TestingFlagBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _flag = false

        var value: Bool {
            get {
                lock.lock()
                defer { lock.unlock() }
                return _flag
            }
            set {
                lock.lock()
                defer { lock.unlock() }
                _flag = newValue
            }
        }
    }

    private static let realDeviceSimulationBox = TestingFlagBox()

    /// Testing hook: simulates a physical iOS device where the App Group container is unavailable.
    static var simulateRealDeviceMissingContainerForTesting: Bool {
        get { realDeviceSimulationBox.value }
        set { realDeviceSimulationBox.value = newValue }
    }
}

// MARK: - Pluggable validator hooks

extension ITorahSharedContainer {
    private final class ValidatorHooksBox: @unchecked Sendable {
        fileprivate let lock = NSLock()
        var databaseValidator: (@Sendable (URL, String) throws -> Bool)?
        var searchIndexValidator: (@Sendable (URL, String) throws -> Bool)?
        var zayitIndexValidator: (@Sendable (URL, String) throws -> Bool)?
        var lexicalValidator: (@Sendable (URL) throws -> Bool)?
    }

    private static let hooksBox = ValidatorHooksBox()

    static var databaseValidator: (@Sendable (URL, String) throws -> Bool)? {
        get {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            return hooksBox.databaseValidator
        }
        set {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            hooksBox.databaseValidator = newValue
        }
    }

    static var searchIndexValidator: (@Sendable (URL, String) throws -> Bool)? {
        get {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            return hooksBox.searchIndexValidator
        }
        set {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            hooksBox.searchIndexValidator = newValue
        }
    }

    static var zayitIndexValidator: (@Sendable (URL, String) throws -> Bool)? {
        get {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            return hooksBox.zayitIndexValidator
        }
        set {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            hooksBox.zayitIndexValidator = newValue
        }
    }

    static var lexicalValidator: (@Sendable (URL) throws -> Bool)? {
        get {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            return hooksBox.lexicalValidator
        }
        set {
            hooksBox.lock.lock()
            defer { hooksBox.lock.unlock() }
            hooksBox.lexicalValidator = newValue
        }
    }
}

// MARK: - Asset validation

extension ITorahSharedContainer {
    /// A missing legacy manifest is allowed; an existing unreadable or
    /// malformed manifest must never be treated as if it were absent.
    private static func optionalManifestData(at url: URL) throws -> Data? {
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain
                && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
            return nil
        }
        // Keep this read outside the missing-path catch: a dangling symlink or
        // a file removed after the existence check is invalid metadata.
        return try Data(contentsOf: url)
    }

    private struct ManifestProfile: Decodable {
        let profileID: String?
        let effectiveProfileID: String?
    }

    private struct DatabaseManifestSize: Decodable {
        let databaseFileSize: Int64?
    }

    private struct LexicalManifestSize: Decodable {
        let size: Int64?
    }

    private static func manifestMatchesProfile(
        at url: URL,
        profileID: String,
        databaseFileSize: Int64? = nil
    ) -> Bool {
        do {
            guard let data = try optionalManifestData(at: url) else { return true }
            let decoder = JSONDecoder()
            let profile = try decoder.decode(ManifestProfile.self, from: data)
            let declaredProfile = profile.profileID ?? profile.effectiveProfileID
                ?? OtzariaDataProfileRegistry.productionID
            if profileID == OtzariaDataProfileRegistry.productionID
                || profileID == OtzariaDataProfileRegistry.miniTest10ID {
                guard declaredProfile == profileID else { return false }
            }
            if let databaseFileSize,
               let expectedSize = try decoder.decode(DatabaseManifestSize.self, from: data).databaseFileSize,
               expectedSize > 0 {
                guard expectedSize == databaseFileSize else { return false }
            }
            return true
        } catch {
            return false
        }
    }

    private static func lexicalManifestMatches(at url: URL, fileSize: Int64) -> Bool {
        do {
            guard let data = try optionalManifestData(at: url) else { return true }
            if let expectedSize = try JSONDecoder().decode(LexicalManifestSize.self, from: data).size {
                guard expectedSize == fileSize else { return false }
            }
            return true
        } catch {
            return false
        }
    }


    /// Validates an SQLite database file (`seforim.db`).
    ///
    /// Asserts:
    /// 1. File exists and is non-empty (> 100 bytes).
    /// 2. Has valid SQLite 3 magic header ("SQLite format 3\0").
    /// 3. If SQLite3 runtime is available: runs PRAGMA quick_check(1) == "ok"
    ///    and verifies required tables exist: book, line, category.
    /// 4. If adjacent `seforim-installation.json` manifest exists:
    ///    verifies manifest's effectiveProfileID matches `profileID`, and file size matches.
    /// 5. If `databaseValidator` hook is registered, executes it.
    static func isDatabaseValid(at url: URL, profileID: String) -> Bool {
        isDatabaseValid(
            at: url,
            profileID: profileID,
            manifestURL: url.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        )
    }

    private static func isDatabaseValid(at url: URL, profileID: String, manifestURL: URL) -> Bool {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              size > 100 else {
            return false
        }

        // Check SQLite magic header (first 16 bytes: "SQLite format 3\000")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let headerData = try? handle.read(upToCount: 16),
              headerData.count == 16,
              let headerString = String(data: headerData, encoding: .ascii),
              headerString.hasPrefix("SQLite format 3") else {
            return false
        }

        #if canImport(SQLite3)
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return false
        }
        defer { sqlite3_close(db) }

        // PRAGMA quick_check(1)
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check(1);", -1, &stmt, nil) == SQLITE_OK,
              let stmt else {
            return false
        }
        var quickCheckOK = false
        if sqlite3_step(stmt) == SQLITE_ROW {
            if let text = sqlite3_column_text(stmt, 0) {
                let result = String(cString: text)
                quickCheckOK = result.lowercased() == "ok"
            }
        }
        sqlite3_finalize(stmt)
        guard quickCheckOK else { return false }

        // Check required tables: book, line, category
        var tableStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM sqlite_master WHERE type='table';", -1, &tableStmt, nil) == SQLITE_OK,
              let tableStmt else {
            return false
        }
        var tables = Set<String>()
        while sqlite3_step(tableStmt) == SQLITE_ROW {
            if let text = sqlite3_column_text(tableStmt, 0) {
                tables.insert(String(cString: text))
            }
        }
        sqlite3_finalize(tableStmt)
        guard tables.contains("book") && tables.contains("line") && tables.contains("category") else {
            return false
        }
        #endif

        guard manifestMatchesProfile(at: manifestURL, profileID: profileID, databaseFileSize: size) else {
            return false
        }

        // Custom validator hook if present
        if let customValidator = databaseValidator {
            guard (try? customValidator(url, profileID)) == true else { return false }
        }

        return true
    }

    /// Fast startup validation for an already installed, trusted database file.
    /// Checks existence, minimum size, SQLite magic header, manifest (if present),
    /// and required tables without running expensive integrity PRAGMAs.
    static func validateTrustedInstalledDatabaseForStartup(at url: URL, profileID: String) -> Bool {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              size > 100 else {
            return false
        }

        // Check SQLite magic header (first 16 bytes: "SQLite format 3\000")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let headerData = try? handle.read(upToCount: 16),
              headerData.count == 16,
              let headerString = String(data: headerData, encoding: .ascii),
              headerString.hasPrefix("SQLite format 3") else {
            return false
        }

        let manifestURL = url.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        guard manifestMatchesProfile(at: manifestURL, profileID: profileID, databaseFileSize: size) else {
            return false
        }

        #if canImport(SQLite3)
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return false
        }
        defer { sqlite3_close(db) }

        // Fast table check without quick_check
        var tableStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master WHERE type='table' AND name IN ('book', 'line', 'category');", -1, &tableStmt, nil) == SQLITE_OK,
              let tableStmt else {
            return false
        }
        var foundCount = 0
        while sqlite3_step(tableStmt) == SQLITE_ROW {
            foundCount += 1
        }
        sqlite3_finalize(tableStmt)
        guard foundCount >= 3 else { return false }
        #endif

        return true
    }

    /// Validates an Otzaria Tantivy search index directory.
    ///
    /// Asserts:
    /// 1. Directory exists and contains at least 2 files.
    /// 2. Contains `meta.json` with valid JSON containing `"segments"` or `"schema"`.
    /// 3. If `otzaria_prebuilt_installation.json` exists, verifies profile compatibility.
    /// 4. If `searchIndexValidator` hook is registered, executes it.
    static func isOtzariaSearchValid(at url: URL, profileID: String) -> Bool {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return false
        }
        guard let children = try? fileManager.contentsOfDirectory(atPath: url.path),
              children.count >= 2 else {
            return false
        }

        let metaURL = url.appendingPathComponent("meta.json")
        guard fileManager.fileExists(atPath: metaURL.path),
              let data = try? Data(contentsOf: metaURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json["segments"] != nil || json["schema"] != nil else {
            return false
        }

        let manifestURL = url.appendingPathComponent("otzaria_prebuilt_installation.json")
        guard manifestMatchesProfile(at: manifestURL, profileID: profileID) else { return false }

        if let customValidator = searchIndexValidator {
            guard (try? customValidator(url, profileID)) == true else { return false }
        }

        return true
    }

    /// Validates a Zayit search index directory.
    ///
    /// Asserts:
    /// 1. Directory exists and contains at least 2 files.
    /// 2. Contains `meta.json` and `zayit-index-metadata.json`.
    /// 3. `zayit-index-metadata.json` is valid JSON containing `"schema_version"`.
    /// 4. If `zayit-installation.json` exists in parent directory, verifies profile compatibility.
    /// 5. If `zayitIndexValidator` hook is registered, executes it.
    static func isZayitSearchValid(at url: URL, profileID: String) -> Bool {
        isZayitSearchValid(
            at: url,
            profileID: profileID,
            manifestURL: url.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
        )
    }

    private static func isZayitSearchValid(at url: URL, profileID: String, manifestURL: URL) -> Bool {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return false
        }
        guard let children = try? fileManager.contentsOfDirectory(atPath: url.path),
              children.count >= 2 else {
            return false
        }

        let metaURL = url.appendingPathComponent("meta.json")
        let metadataURL = url.appendingPathComponent("zayit-index-metadata.json")
        guard fileManager.fileExists(atPath: metaURL.path),
              fileManager.fileExists(atPath: metadataURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json["schema_version"] != nil else {
            return false
        }

        guard manifestMatchesProfile(at: manifestURL, profileID: profileID) else { return false }

        if let customValidator = zayitIndexValidator {
            guard (try? customValidator(url, profileID)) == true else { return false }
        }

        return true
    }

    /// Validates the shared lexical database (`lexical.db`).
    ///
    /// Asserts:
    /// 1. File exists and size > 100 bytes.
    /// 2. Valid SQLite header and PRAGMA quick_check(1) == "ok".
    /// 3. If `lexical.db.release.json` marker is present, verifies size / sha256.
    /// 4. If `lexicalValidator` hook is registered, executes it.
    static func isLexicalDatabaseValid(at url: URL) -> Bool {
        isLexicalDatabaseValid(at: url, markerURL: url.appendingPathExtension("release.json"))
    }

    private static func isLexicalDatabaseValid(at url: URL, markerURL: URL) -> Bool {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              size > 100 else {
            return false
        }

        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let headerData = try? handle.read(upToCount: 16),
              headerData.count == 16,
              let headerString = String(data: headerData, encoding: .ascii),
              headerString.hasPrefix("SQLite format 3") else {
            return false
        }

        #if canImport(SQLite3)
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return false
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check(1);", -1, &stmt, nil) == SQLITE_OK,
              let stmt else {
            return false
        }
        var quickCheckOK = false
        if sqlite3_step(stmt) == SQLITE_ROW {
            if let text = sqlite3_column_text(stmt, 0) {
                let result = String(cString: text)
                quickCheckOK = result.lowercased() == "ok"
            }
        }
        sqlite3_finalize(stmt)
        guard quickCheckOK else { return false }
        #endif

        guard lexicalManifestMatches(at: markerURL, fileSize: size) else { return false }

        if let customValidator = lexicalValidator {
            guard (try? customValidator(url)) == true else { return false }
        }

        return true
    }
}

// MARK: - Legacy migration

extension ITorahSharedContainer {
    /// Copies validated legacy distributions into the canonical shared container.
    /// Valid destinations remain untouched. A failed component can be retried in
    /// the same process; only a completed pass is memoized for the profile.
    /// Publication retains prior assets for exception rollback and installs
    /// identity before payload. It does not add interprocess or power-loss guarantees.
    private static let sessionMigrationLock = NSLock()
    nonisolated(unsafe) private static var migratedProfilesThisSession = Set<String>()

    static func migrateLegacyDataIfNeeded(
        profileID: String = OtzariaDataProfileRegistry.activeProfileID,
        customLegacyRoots: [URL]? = nil
    ) {
        sessionMigrationLock.lock()
        if migratedProfilesThisSession.contains(profileID) {
            sessionMigrationLock.unlock()
            return
        }
        sessionMigrationLock.unlock()
        let destinationRoot = sharedRootURL
        let fileManager = FileManager.default

        var legacyRoots: [URL] = []
        if let custom = customLegacyRoots ?? legacyRootsOverride {
            legacyRoots = custom
        } else {
            if let appSupport = AppConfig.appSupportDir {
                legacyRoots.append(appSupport)
            }
            if let userAppSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                if !legacyRoots.contains(userAppSupport) {
                    legacyRoots.append(userAppSupport)
                }
            }
        }

        let isSameDirectory = legacyRoots.contains { $0.standardizedFileURL.path == destinationRoot.standardizedFileURL.path }
        if isSameDirectory && !hasPendingMigration(profileID: profileID, sharedRoot: destinationRoot) {
            return
        }
        // A matching legacy root must not bypass source-independent recovery.
        // Keep the no-record fast return, and never use the destination as a source.
        legacyRoots.removeAll { $0.standardizedFileURL.path == destinationRoot.standardizedFileURL.path }

        let completed: Bool
        do {
            completed = try ITorahStorageLock.withLock(name: "migration-\(profileID)") {
                try requireNoCorpusGenerationTransaction(profileID: profileID)
                // Evaluate every component even when an earlier one needs a retry.
                // Own the same mutation name as its installer before recovery or cleanup.
                let databaseCompleted = withMigrationComponentLock(name: "database-mutation-\(profileID)") {
                    migrateDatabase(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
                }
                let searchCompleted = withMigrationComponentLock(name: "otzaria-search-mutation-\(profileID)") {
                    migrateOtzariaSearch(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
                }
                let zayitCompleted = withMigrationComponentLock(name: "zayit-search-mutation-\(profileID)") {
                    migrateZayitSearch(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
                }
                let resourcesCompleted = profileID != OtzariaDataProfileRegistry.productionID
                    || withMigrationComponentLock(name: "lexical-db-mutation") {
                        migrateSearchResources(legacyRoots: legacyRoots, sharedRoot: destinationRoot)
                    }
                return databaseCompleted && searchCompleted && zayitCompleted && resourcesCompleted
            }
        } catch {
            NSLog("ITorahSharedContainer: Migration ownership unavailable for %@: %@",
                  profileID, String(describing: error as NSError))
            return
        }
        guard completed else { return }

        sessionMigrationLock.lock()
        migratedProfilesThisSession.insert(profileID)
        sessionMigrationLock.unlock()
    }

    private static func withMigrationComponentLock(name: String, block: () -> Bool) -> Bool {
        do {
            return try ITorahStorageLock.withLock(name: name, block: block)
        } catch {
            NSLog("ITorahSharedContainer: Component migration ownership unavailable for %@: %@",
                  name, String(describing: error as NSError))
            return false
        }
    }
}

// MARK: - Legacy component migrations

extension ITorahSharedContainer {
    /// true means valid destination, successful migration, or no eligible source.
    /// false means an attempted migration failed and must remain retryable.
    private static func migrateDatabase(profileID: String, legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destDir = OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .database, profileID: profileID)
        let destDB = destDir.appendingPathComponent("seforim.db")
        let destManifest = destDir.appendingPathComponent("seforim-installation.json")
        switch recoverPendingMigration(kind: .database, profileID: profileID,
                                      destinationPayload: destDB, destinationMetadata: destManifest) {
        case .noTransaction: break
        case .recovered: return true
        case .incomplete: return false
        }
        cleanDanglingStaging(for: destDB, metadata: destManifest)

        if validateTrustedInstalledDatabaseForStartup(at: destDB, profileID: profileID) {
            return true
        }

        var migrationFailed = false
        for legacyBase in legacyRoots {
            let legacyDir = OtzariaProfileStorage.applicationSupportRoot(base: legacyBase, component: .database, profileID: profileID)
            let legacyDB = legacyDir.appendingPathComponent("seforim.db")
            let legacyManifest = legacyDir.appendingPathComponent("seforim-installation.json")
            guard isDatabaseValid(at: legacyDB, profileID: profileID) else { continue }

            let stagingID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
            let stagingDB = destDir.appendingPathComponent("seforim.db.migrating.\(stagingID)")
            let stagingManifest = destDir.appendingPathComponent("seforim-installation.json.migrating.\(stagingID)")
            do {
                try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                try? fm.removeItem(at: stagingDB)
                try? fm.removeItem(at: stagingManifest)
                try fm.copyItem(at: legacyDB, to: stagingDB)
                let hasManifest = try migrationItemType(at: legacyManifest) != nil
                if hasManifest {
                    try fm.copyItem(at: legacyManifest, to: stagingManifest)
                }

                guard isDatabaseValid(at: stagingDB, profileID: profileID, manifestURL: stagingManifest) else {
                    migrationFailed = true
                    try? fm.removeItem(at: stagingDB)
                    try? fm.removeItem(at: stagingManifest)
                    continue
                }

                try publishMigratedAsset(
                    stagingDB, to: destDB, kind: .database, profileID: profileID,
                    incomingMetadata: hasManifest ? stagingManifest : nil,
                    destinationMetadata: destManifest
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated database (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for database: %@", error.localizedDescription)
                guard !migrationMayHavePendingRecord(for: destDB) else { return false }
                try? fm.removeItem(at: stagingDB)
                try? fm.removeItem(at: stagingManifest)
            }
        }
        return !migrationFailed
    }

    private static func migrateOtzariaSearch(profileID: String, legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destIndex = OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .otzariaSearch, profileID: profileID)
        switch recoverPendingMigration(kind: .otzariaSearch, profileID: profileID,
                                      destinationPayload: destIndex) {
        case .noTransaction: break
        case .recovered: return true
        case .incomplete: return false
        }
        cleanDanglingStaging(for: destIndex)
        if isOtzariaSearchValid(at: destIndex, profileID: profileID) {
            return true
        }

        var migrationFailed = false
        for legacyBase in legacyRoots {
            let legacyIndex = OtzariaProfileStorage.applicationSupportRoot(base: legacyBase, component: .otzariaSearch, profileID: profileID)
            guard isOtzariaSearchValid(at: legacyIndex, profileID: profileID) else { continue }
            let stagingID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
            let stagingIndex = destIndex.deletingLastPathComponent().appendingPathComponent(destIndex.lastPathComponent + ".migrating.\(stagingID)")
            do {
                try fm.createDirectory(at: destIndex.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.removeItem(at: stagingIndex)
                try fm.copyItem(at: legacyIndex, to: stagingIndex)
                guard isOtzariaSearchValid(at: stagingIndex, profileID: profileID) else {
                    migrationFailed = true
                    try? fm.removeItem(at: stagingIndex)
                    continue
                }

                // Its identity is contained within the same directory.
                try publishMigratedAsset(stagingIndex, to: destIndex, kind: .otzariaSearch, profileID: profileID)
                NSLog("ITorahSharedContainer: Successfully migrated validated Otzaria search index (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for Otzaria search: %@", error.localizedDescription)
                guard !migrationMayHavePendingRecord(for: destIndex) else { return false }
                try? fm.removeItem(at: stagingIndex)
            }
        }
        return !migrationFailed
    }

    private static func migrateZayitSearch(profileID: String, legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destZayit = OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .zayitSearch, profileID: profileID)
            .appendingPathComponent("zayit-search-index", isDirectory: true)
        let destManifest = destZayit.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
        switch recoverPendingMigration(kind: .zayitSearch, profileID: profileID,
                                      destinationPayload: destZayit, destinationMetadata: destManifest) {
        case .noTransaction: break
        case .recovered: return true
        case .incomplete: return false
        }
        cleanDanglingStaging(for: destZayit, metadata: destManifest)
        if isZayitSearchValid(at: destZayit, profileID: profileID) {
            return true
        }

        var migrationFailed = false
        for legacyBase in legacyRoots {
            let legacyZayit = OtzariaProfileStorage.applicationSupportRoot(base: legacyBase, component: .zayitSearch, profileID: profileID)
                .appendingPathComponent("zayit-search-index", isDirectory: true)
            let legacyManifest = legacyZayit.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
            guard isZayitSearchValid(at: legacyZayit, profileID: profileID) else { continue }
            let stagingID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
            let stagingZayit = destZayit.deletingLastPathComponent().appendingPathComponent(destZayit.lastPathComponent + ".migrating.\(stagingID)")
            let stagingManifest = destManifest.appendingPathExtension("migrating.\(stagingID)")
            do {
                try fm.createDirectory(at: destZayit.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.removeItem(at: stagingZayit)
                try fm.copyItem(at: legacyZayit, to: stagingZayit)
                let hasManifest = try migrationItemType(at: legacyManifest) != nil
                if hasManifest {
                    try fm.copyItem(at: legacyManifest, to: stagingManifest)
                }
                guard isZayitSearchValid(at: stagingZayit, profileID: profileID, manifestURL: stagingManifest) else {
                    migrationFailed = true
                    try? fm.removeItem(at: stagingZayit)
                    try? fm.removeItem(at: stagingManifest)
                    continue
                }

                try publishMigratedAsset(
                    stagingZayit, to: destZayit, kind: .zayitSearch, profileID: profileID,
                    incomingMetadata: hasManifest ? stagingManifest : nil,
                    destinationMetadata: destManifest
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated Zayit search index (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for Zayit search: %@", error.localizedDescription)
                guard !migrationMayHavePendingRecord(for: destZayit) else { return false }
                try? fm.removeItem(at: stagingZayit)
                try? fm.removeItem(at: stagingManifest)
            }
        }
        return !migrationFailed
    }

    private static func migrateSearchResources(legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destDir = sharedRoot.appendingPathComponent(otzariaNamespace, isDirectory: true)
            .appendingPathComponent("SearchResources", isDirectory: true)
        let destLexical = destDir.appendingPathComponent("lexical.db")
        let destMarker = destDir.appendingPathComponent("lexical.db.release.json")
        switch recoverPendingMigration(kind: .lexical, profileID: OtzariaDataProfileRegistry.productionID,
                                      destinationPayload: destLexical, destinationMetadata: destMarker) {
        case .noTransaction: break
        case .recovered: return true
        case .incomplete: return false
        }
        cleanDanglingStaging(for: destLexical, metadata: destMarker)
        if isLexicalDatabaseValid(at: destLexical) {
            return true
        }

        var migrationFailed = false
        for legacyBase in legacyRoots {
            let legacyLexical = legacyBase.appendingPathComponent("Otzaria/SearchResources/lexical.db")
            let legacyMarker = legacyBase.appendingPathComponent("Otzaria/SearchResources/lexical.db.release.json")
            guard isLexicalDatabaseValid(at: legacyLexical) else { continue }
            let stagingID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
            let stagingLexical = destDir.appendingPathComponent("lexical.db.migrating.\(stagingID)")
            let stagingMarker = destDir.appendingPathComponent("lexical.db.release.json.migrating.\(stagingID)")
            do {
                try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                try? fm.removeItem(at: stagingLexical)
                try? fm.removeItem(at: stagingMarker)
                try fm.copyItem(at: legacyLexical, to: stagingLexical)
                let hasMarker = try migrationItemType(at: legacyMarker) != nil
                if hasMarker {
                    try fm.copyItem(at: legacyMarker, to: stagingMarker)
                }
                guard isLexicalDatabaseValid(at: stagingLexical, markerURL: stagingMarker) else {
                    migrationFailed = true
                    try? fm.removeItem(at: stagingLexical)
                    try? fm.removeItem(at: stagingMarker)
                    continue
                }

                try publishMigratedAsset(
                    stagingLexical, to: destLexical, kind: .lexical,
                    profileID: OtzariaDataProfileRegistry.productionID,
                    incomingMetadata: hasMarker ? stagingMarker : nil,
                    destinationMetadata: destMarker
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated lexical database to shared container")
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for lexical database: %@", error.localizedDescription)
                guard !migrationMayHavePendingRecord(for: destLexical) else { return false }
                try? fm.removeItem(at: stagingLexical)
                try? fm.removeItem(at: stagingMarker)
            }
        }
        return !migrationFailed
    }
}

// MARK: - Migration journal and file identity

extension ITorahSharedContainer {
    private static func cleanDanglingStaging(for payload: URL, metadata: URL? = nil) {
        let fm = FileManager.default
        let directory = payload.deletingLastPathComponent()
        let prefixes = [payload.lastPathComponent, metadata?.lastPathComponent].compactMap { $0 }
            .map { $0 + ".migrating" }
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items where prefixes.contains(where: {
            item.lastPathComponent == $0 || item.lastPathComponent.hasPrefix($0 + ".")
        }) {
            try? fm.removeItem(at: item)
        }
    }

    /// Unlike fileExists, attributes also identify a dangling symlink so a
    /// rejected identity cannot be silently inherited during migration.
    private static func migrationItemType(at url: URL) throws -> FileAttributeType? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard let type = attributes[.type] as? FileAttributeType else {
                throw ITorahSharedContainerError.invalidDataset("Unknown migration item type at \(url.path)")
            }
            return type
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain
                && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
            return nil
        }
    }

    private enum MigrationAssetKind: String, Codable {
        case database, otzariaSearch, zayitSearch, lexical
        // The original installer must supply its full package validator when
        // resuming this record. Legacy migration cannot silently weaken it.
        case zayitInstallation
    }

    /// Local rename identity, not a content hash or a cross-volume restore token.
    private struct MigrationFileIdentity: Codable, Equatable {
        let device: UInt64
        let inode: UInt64
        let type: String
        let size: UInt64
    }

    /// The retained staged sidecar carries its original bytes. A nil identity
    /// records genuine absence without adding limits to installed manifest data.
    private struct MigrationPendingRecord: Codable, Equatable {
        let version: Int
        let kind: MigrationAssetKind
        let profileID: String
        let transactionID: String
        let destinationPayloadName: String
        let destinationMetadataName: String?
        let stagedPayloadName: String
        let stagedMetadataName: String?
        let payloadBackupName: String
        let metadataBackupName: String?
        let incomingPayload: MigrationFileIdentity
        let incomingMetadata: MigrationFileIdentity?
        let previousPayload: MigrationFileIdentity?
        let previousMetadata: MigrationFileIdentity?
    }

    private struct MigrationPendingPaths {
        let record: URL
        let destinationPayload: URL
        let destinationMetadata: URL?
        let stagedPayload: URL
        let stagedMetadata: URL?
        let payloadBackup: URL
        let metadataBackup: URL?
    }

    private struct MigrationPublicationState {
        let stagedPayload: MigrationFileIdentity?
        let destinationPayload: MigrationFileIdentity?
        let payloadBackup: MigrationFileIdentity?
        let destinationMetadata: MigrationFileIdentity?
        let metadataBackup: MigrationFileIdentity?
        let metadataMatchesIncoming: Bool
    }

    private static func migrationFailure(_ reason: String) -> ITorahSharedContainerError {
        .invalidDataset("Pending migration: \(reason)")
    }

    private static func migrationFileIdentity(at url: URL) throws -> MigrationFileIdentity? {
        guard try migrationItemType(at: url) != nil else { return nil }
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let type = values[.type] as? FileAttributeType,
              [.typeRegular, .typeDirectory, .typeSymbolicLink].contains(type),
              let device = values[.systemNumber] as? NSNumber,
              let inode = values[.systemFileNumber] as? NSNumber,
              let size = values[.size] as? NSNumber else {
            throw migrationFailure("Cannot identify filesystem object \(url.lastPathComponent)")
        }
        return MigrationFileIdentity(device: device.uint64Value, inode: inode.uint64Value,
                                     type: type.rawValue, size: size.uint64Value)
    }

    private static func migrationPendingURL(for payload: URL) -> URL {
        payload.appendingPathExtension("migration-pending.json")
    }

    private static func migrationMayHavePendingRecord(for payload: URL) -> Bool {
        do { return try migrationItemType(at: migrationPendingURL(for: payload)) != nil }
        catch { return true } // An unreadable record must not authorize cleanup.
    }

    /// Only inspect known private record paths; the same-root no-record path
    /// must not perform corpus validation or staging cleanup.
    private static func hasPendingMigration(profileID: String, sharedRoot: URL) -> Bool {
        var payloads = [
            OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .database, profileID: profileID)
                .appendingPathComponent("seforim.db"),
            OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .otzariaSearch, profileID: profileID),
            OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .zayitSearch, profileID: profileID)
                .appendingPathComponent("zayit-search-index", isDirectory: true)
        ]
        if profileID == OtzariaDataProfileRegistry.productionID {
            payloads.append(sharedRoot.appendingPathComponent(otzariaNamespace, isDirectory: true)
                .appendingPathComponent("SearchResources", isDirectory: true).appendingPathComponent("lexical.db"))
        }
        return payloads.contains { migrationMayHavePendingRecord(for: $0) }
    }

    private static func migrationPaths(
        for record: MigrationPendingRecord, kind: MigrationAssetKind,
        profileID: String, destinationPayload: URL, destinationMetadata: URL?
    ) throws -> MigrationPendingPaths {
        func safeName(_ name: String) -> Bool {
            !name.isEmpty && name != "." && name != ".."
                && !name.contains("/") && !name.contains("\\") && !name.contains("\0")
        }
        let names = [record.destinationPayloadName, record.stagedPayloadName, record.payloadBackupName]
            + [record.destinationMetadataName, record.stagedMetadataName, record.metadataBackupName].compactMap { $0 }
        let prefix = destinationPayload.lastPathComponent + ".migrating."
        guard record.version == 1, record.kind == kind, record.profileID == profileID,
              names.allSatisfy(safeName),
              record.destinationPayloadName == destinationPayload.lastPathComponent,
              record.destinationMetadataName == destinationMetadata?.lastPathComponent,
              UUID(uuidString: record.transactionID)?.uuidString == record.transactionID,
              record.stagedPayloadName.hasPrefix(prefix) else {
            throw migrationFailure("Unknown record authority or unsafe member name")
        }
        let suffix = String(record.stagedPayloadName.dropFirst(prefix.count))
        let parts = suffix.split(separator: "-", maxSplits: 1).map(String.init)
        guard parts.count == 2, UInt64(parts[0]).map({ $0 > 0 }) == true,
              UUID(uuidString: parts[1])?.uuidString == parts[1],
              record.payloadBackupName == destinationPayload.lastPathComponent + ".migration-backup." + record.transactionID,
              record.stagedMetadataName == destinationMetadata.map({ $0.lastPathComponent + ".migrating." + suffix }),
              record.metadataBackupName == destinationMetadata.map({ $0.lastPathComponent + ".migration-backup." + record.transactionID }),
              destinationMetadata == nil || destinationMetadata?.deletingLastPathComponent().standardizedFileURL
                == destinationPayload.deletingLastPathComponent().standardizedFileURL else {
            throw migrationFailure("Record members do not belong to the expected transaction")
        }
        let identities = [record.incomingPayload]
            + [record.incomingMetadata, record.previousPayload, record.previousMetadata].compactMap { $0 }
        let allowedTypes = [FileAttributeType.typeRegular.rawValue, FileAttributeType.typeDirectory.rawValue,
                            FileAttributeType.typeSymbolicLink.rawValue]
        guard identities.allSatisfy({ $0.inode > 0 && allowedTypes.contains($0.type) }),
              record.incomingPayload != record.previousPayload,
              record.incomingMetadata?.type != FileAttributeType.typeDirectory.rawValue,
              record.previousMetadata?.type != FileAttributeType.typeDirectory.rawValue,
              destinationMetadata != nil || (record.incomingMetadata == nil && record.previousMetadata == nil) else {
            throw migrationFailure("Invalid recorded filesystem identity")
        }
        let directory = destinationPayload.deletingLastPathComponent()
        return MigrationPendingPaths(
            record: migrationPendingURL(for: destinationPayload),
            destinationPayload: destinationPayload, destinationMetadata: destinationMetadata,
            stagedPayload: directory.appendingPathComponent(record.stagedPayloadName),
            stagedMetadata: record.stagedMetadataName.map { directory.appendingPathComponent($0) },
            payloadBackup: directory.appendingPathComponent(record.payloadBackupName),
            metadataBackup: record.metadataBackupName.map { directory.appendingPathComponent($0) }
        )
    }

    private static func readMigrationRecord(at url: URL) throws -> MigrationPendingRecord {
        guard try migrationItemType(at: url) == .typeRegular else {
            throw migrationFailure("Record is not a regular file")
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: 65_537) ?? Data()
        guard !data.isEmpty, data.count <= 65_536 else {
            throw migrationFailure("Record has invalid size")
        }
        return try JSONDecoder().decode(MigrationPendingRecord.self, from: data)
    }

    private static func retainedMigrationMetadata(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths
    ) throws -> Data? {
        guard let stagedMetadata = paths.stagedMetadata else { return nil }
        guard try migrationFileIdentity(at: stagedMetadata) == record.incomingMetadata else {
            throw migrationFailure("Retained incoming identity is unavailable or changed")
        }
        guard record.incomingMetadata != nil else { return nil }
        return try Data(contentsOf: stagedMetadata)
    }

    private static func migrationMetadataMatches(
        at url: URL?, identity: MigrationFileIdentity?, bytes: Data?
    ) throws -> Bool {
        guard let bytes else { return identity == nil }
        guard let url, identity?.type == FileAttributeType.typeRegular.rawValue,
              identity?.size == UInt64(bytes.count) else { return false }
        return try Data(contentsOf: url) == bytes
    }
}

// MARK: - Publication state, rollback and retirement

extension ITorahSharedContainer {
    /// Reject unknown members before any recovery mutation. In a completed
    /// publication, missing previous members can be interrupted cleanup. The
    /// optional directory-size relaxation is read-only admission for recovery;
    /// it grants no retirement authority before canonical candidate validation.
    private static func migrationPublicationState(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths, metadata: Data?,
        allowPublishedDirectoryRetirement: Bool = false
    ) throws -> MigrationPublicationState {
        let staged = try migrationFileIdentity(at: paths.stagedPayload)
        let destination = try migrationFileIdentity(at: paths.destinationPayload)
        let backup = try migrationFileIdentity(at: paths.payloadBackup)
        let destinationMetadata = try paths.destinationMetadata.flatMap { try migrationFileIdentity(at: $0) }
        let metadataBackup = try paths.metadataBackup.flatMap { try migrationFileIdentity(at: $0) }
        let metadataMatches = try migrationMetadataMatches(at: paths.destinationMetadata,
                                                           identity: destinationMetadata, bytes: metadata)
        let published = destination == record.incomingPayload
        let knownPublishedDirectoryBackup: Bool
        if allowPublishedDirectoryRetirement, published, metadataMatches, staged == nil,
           let backup, let previous = record.previousPayload,
           backup.type == FileAttributeType.typeDirectory.rawValue,
           previous.type == FileAttributeType.typeDirectory.rawValue,
           backup.device == previous.device, backup.inode == previous.inode {
            // Recursive retirement can change a directory's size without
            // changing the recorded local object. Never use this for rollback.
            knownPublishedDirectoryBackup = true
        } else {
            knownPublishedDirectoryBackup = false
        }
        guard staged == nil || staged == record.incomingPayload,
              destination == nil || destination == record.incomingPayload || destination == record.previousPayload,
              backup == nil || (record.previousPayload != nil
                && (backup == record.previousPayload || knownPublishedDirectoryBackup)),
              metadataBackup == nil || (record.previousMetadata != nil && metadataBackup == record.previousMetadata),
              !(staged != nil && destination == record.incomingPayload),
              !(record.previousPayload != nil && destination == record.previousPayload && backup == record.previousPayload),
              !(record.previousMetadata != nil && destinationMetadata == record.previousMetadata
                && metadataBackup == record.previousMetadata),
              destinationMetadata == nil || destinationMetadata == record.previousMetadata || metadataMatches else {
            throw migrationFailure("Conflicting transaction member; all files retained")
        }
        if published {
            guard metadataMatches else { throw migrationFailure("Published payload has conflicting identity") }
        } else {
            if let previous = record.previousPayload {
                guard destination == previous || backup == previous else {
                    throw migrationFailure("Previous payload is unavailable")
                }
            }
            if let previous = record.previousMetadata {
                guard destinationMetadata == previous || metadataBackup == previous else {
                    throw migrationFailure("Previous metadata is unavailable")
                }
            }
            if record.previousPayload != nil && destination == record.previousPayload {
                guard destinationMetadata == record.previousMetadata, metadataBackup == nil else {
                    throw migrationFailure("Previous canonical payload has conflicting metadata")
                }
            }
        }
        return MigrationPublicationState(stagedPayload: staged, destinationPayload: destination,
            payloadBackup: backup, destinationMetadata: destinationMetadata,
            metadataBackup: metadataBackup, metadataMatchesIncoming: metadataMatches)
    }

    private static func continueMigrationPublication(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths, metadata: Data?
    ) throws {
        let fm = FileManager.default
        let state = try migrationPublicationState(record, paths: paths, metadata: metadata)
        if state.destinationPayload == record.incomingPayload { return }
        guard state.stagedPayload == record.incomingPayload else {
            throw migrationFailure("Validated incoming payload is unavailable")
        }
        // Hide previous payload first. Never expose old payload with new metadata.
        if record.previousPayload != nil && state.destinationPayload == record.previousPayload {
            try fm.moveItem(at: paths.destinationPayload, to: paths.payloadBackup)
        }
        if record.previousMetadata != nil && state.destinationMetadata == record.previousMetadata,
           let destinationMetadata = paths.destinationMetadata, let backup = paths.metadataBackup {
            try fm.moveItem(at: destinationMetadata, to: backup)
        }
        if let metadata, let destinationMetadata = paths.destinationMetadata {
            let current = try migrationFileIdentity(at: destinationMetadata)
            if current == nil {
                // Retain the original staged sidecar until the record retires.
                try metadata.write(to: destinationMetadata, options: .atomic)
            } else if try !migrationMetadataMatches(at: destinationMetadata, identity: current, bytes: metadata) {
                throw migrationFailure("Incoming metadata cannot be published over an unknown object")
            }
        } else if let destinationMetadata = paths.destinationMetadata,
                  try migrationItemType(at: destinationMetadata) != nil {
            throw migrationFailure("Legacy metadata absence was not preserved")
        }
        try fm.moveItem(at: paths.stagedPayload, to: paths.destinationPayload)
        let completed = try migrationPublicationState(record, paths: paths, metadata: metadata)
        guard completed.destinationPayload == record.incomingPayload, completed.metadataMatchesIncoming else {
            throw migrationFailure("Publication did not preserve the validated pair")
        }
    }

    private static func restorePreviousMigrationPair(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths, metadata: Data?
    ) throws {
        let fm = FileManager.default
        let state = try migrationPublicationState(record, paths: paths, metadata: metadata)
        // Completed publication cleanup may already have retired one previous
        // member. Never restore its remaining payload without its original identity.
        guard record.previousPayload == nil || state.destinationPayload == record.previousPayload
                || state.payloadBackup == record.previousPayload,
              record.previousMetadata == nil || state.destinationMetadata == record.previousMetadata
                || state.metadataBackup == record.previousMetadata else {
            throw migrationFailure("Previous pair is incomplete; no rollback mutation is safe")
        }
        // Preserve a new canonical candidate by moving it back, never deleting it.
        if state.destinationPayload == record.incomingPayload {
            try fm.moveItem(at: paths.destinationPayload, to: paths.stagedPayload)
        }
        if state.destinationMetadata != nil && state.destinationMetadata != record.previousMetadata,
           let destinationMetadata = paths.destinationMetadata {
            guard state.metadataMatchesIncoming else { throw migrationFailure("Unknown metadata during rollback") }
            try fm.removeItem(at: destinationMetadata)
        }
        if record.previousMetadata != nil && state.metadataBackup == record.previousMetadata,
           let backup = paths.metadataBackup, let destinationMetadata = paths.destinationMetadata {
            try fm.moveItem(at: backup, to: destinationMetadata)
        }
        // Restore the old identity before exposing its payload.
        if record.previousPayload != nil && state.payloadBackup == record.previousPayload {
            try fm.moveItem(at: paths.payloadBackup, to: paths.destinationPayload)
        }
        guard try migrationFileIdentity(at: paths.destinationPayload) == record.previousPayload,
              try paths.destinationMetadata.flatMap({ try migrationFileIdentity(at: $0) }) == record.previousMetadata else {
            throw migrationFailure("Rollback remains incomplete")
        }
    }

    private static func retireCompletedMigration(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths, metadata: Data?,
        allowPublishedDirectoryRetirement: Bool = false
    ) throws {
        let fm = FileManager.default
        let state = try migrationPublicationState(record, paths: paths, metadata: metadata,
                                                 allowPublishedDirectoryRetirement: allowPublishedDirectoryRetirement)
        guard state.destinationPayload == record.incomingPayload, state.metadataMatchesIncoming,
              try readMigrationRecord(at: paths.record) == record else {
            throw migrationFailure("Cannot retire an unverified transaction")
        }
        // If any removal fails, keep the record and retained identity for retry.
        if state.metadataBackup != nil, let backup = paths.metadataBackup { try fm.removeItem(at: backup) }
        if state.payloadBackup != nil { try fm.removeItem(at: paths.payloadBackup) }
        try fm.removeItem(at: paths.record)
        // The canonical pair is now verified and no longer needs this sidecar.
        // Failure here leaves an owned orphan for the next narrow staging cleanup.
        if let stagedMetadata = paths.stagedMetadata, record.incomingMetadata != nil {
            do {
                guard try migrationFileIdentity(at: stagedMetadata) == record.incomingMetadata else {
                    throw migrationFailure("Retained metadata changed during final cleanup")
                }
                try fm.removeItem(at: stagedMetadata)
            } catch {
                NSLog("ITorahSharedContainer: Retained sidecar after completed migration %@: %@",
                      stagedMetadata.path, error.localizedDescription)
            }
        }
    }
}

// MARK: - Pending publication recovery

extension ITorahSharedContainer {
    private static func validatePendingMigrationCandidate(
        _ candidate: URL, record: MigrationPendingRecord, paths: MigrationPendingPaths,
        installationValidator: ((URL, Data) throws -> Void)? = nil
    ) throws -> Bool {
        switch record.kind {
        case .database:
            guard let manifest = paths.stagedMetadata else { return false }
            return isDatabaseValid(at: candidate, profileID: record.profileID, manifestURL: manifest)
        case .otzariaSearch:
            return isOtzariaSearchValid(at: candidate, profileID: record.profileID)
        case .zayitSearch:
            guard let manifest = paths.stagedMetadata else { return false }
            return isZayitSearchValid(at: candidate, profileID: record.profileID, manifestURL: manifest)
        case .zayitInstallation:
            guard let manifest = paths.stagedMetadata, let installationValidator else { return false }
            try installationValidator(candidate, Data(contentsOf: manifest))
            return true
        case .lexical:
            guard let marker = paths.stagedMetadata else { return false }
            return isLexicalDatabaseValid(at: candidate, markerURL: marker)
        }
    }

    private enum MigrationRecoveryOutcome { case noTransaction, recovered, incomplete }

    /// The no-record path performs no new corpus validation. Recovery runs the
    /// original validator once on the exact retained candidate before publication.
    private static func recoverPendingMigration(
        kind: MigrationAssetKind, profileID: String,
        destinationPayload: URL, destinationMetadata: URL? = nil
    ) -> MigrationRecoveryOutcome {
        do {
            return try recoverPendingPublication(
                kind: kind, profileID: profileID,
                destinationPayload: destinationPayload, destinationMetadata: destinationMetadata
            )
        } catch {
            NSLog("ITorahSharedContainer: Pending migration retained for %@: %@",
                  destinationPayload.path, error.localizedDescription)
            return .incomplete
        }
    }

    /// Shared journal implementation. Installers preserve the original error;
    /// migration keeps its existing retryable Bool boundary above.
    private static func recoverPendingPublication(
        kind: MigrationAssetKind, profileID: String,
        destinationPayload: URL, destinationMetadata: URL? = nil,
        installationValidator: ((URL, Data) throws -> Void)? = nil
    ) throws -> MigrationRecoveryOutcome {
        let recordURL = migrationPendingURL(for: destinationPayload)
        guard try migrationItemType(at: recordURL) != nil else { return .noTransaction }
        let record = try readMigrationRecord(at: recordURL)
        let paths = try migrationPaths(for: record, kind: kind, profileID: profileID,
                                      destinationPayload: destinationPayload, destinationMetadata: destinationMetadata)
        let metadata = try retainedMigrationMetadata(record, paths: paths)
        let state = try migrationPublicationState(record, paths: paths, metadata: metadata,
                                                 allowPublishedDirectoryRetirement: true)
        let candidate = state.stagedPayload == record.incomingPayload ? paths.stagedPayload
            : (state.destinationPayload == record.incomingPayload ? paths.destinationPayload : nil)
        do {
            guard let candidate, try validatePendingMigrationCandidate(
                candidate, record: record, paths: paths, installationValidator: installationValidator
            ) else {
                throw migrationFailure("Incoming candidate failed recovery validation; record retained")
            }
        } catch {
            let validationError = error
            try restorePreviousMigrationPair(record, paths: paths, metadata: metadata)
            throw validationError
        }
        if state.destinationPayload == record.incomingPayload {
            // Only the successfully validated canonical pair authorizes
            // resuming retirement of its same-object directory backup.
            try retireCompletedMigration(record, paths: paths, metadata: metadata,
                                         allowPublishedDirectoryRetirement: true)
        } else {
            try continueMigrationPublication(record, paths: paths, metadata: metadata)
            try retireCompletedMigration(record, paths: paths, metadata: metadata)
        }
        return .recovered
    }
}

// MARK: - Zayit installation

extension ITorahSharedContainer {
    /// Resume only the original Zayit payload/manifest journal. The caller owns
    /// zayit-search-mutation for this exact profile; no lock crosses an await.
    /// An installer record cannot be resumed by the weaker legacy migration path.
    static func recoverZayitPublicationUnderLock(
        profileID: String, destinationPayload: URL, destinationMetadata: URL,
        validateInstallation: @escaping (URL, Data) throws -> Void
    ) throws {
        let pending = migrationPendingURL(for: destinationPayload)
        guard try migrationItemType(at: pending) != nil else { return }
        let record = try readMigrationRecord(at: pending)
        guard record.kind == .zayitSearch || record.kind == .zayitInstallation else {
            throw migrationFailure("Unrelated publication owns the Zayit destination")
        }
        _ = try recoverPendingPublication(
            kind: record.kind, profileID: profileID,
            destinationPayload: destinationPayload, destinationMetadata: destinationMetadata,
            installationValidator: validateInstallation
        )
    }

    /// Adapt the original installer's validated directory to its existing
    /// payload/metadata publication journal without copying corpus bytes.
    /// This commits one Zayit component, not a database/index generation pair.
    static func publishZayitInstallationUnderLock(
        _ incomingPayload: URL, to destinationPayload: URL,
        manifestData: Data, destinationMetadata: URL, profileID: String,
        validateInstallation: @escaping (URL, Data) throws -> Void
    ) throws {
        let fm = FileManager.default
        let directory = destinationPayload.deletingLastPathComponent().standardizedFileURL
        guard destinationPayload.lastPathComponent == "zayit-search-index",
              destinationMetadata.lastPathComponent == "zayit-installation.json",
              destinationMetadata.deletingLastPathComponent().standardizedFileURL == directory,
              incomingPayload.deletingLastPathComponent().standardizedFileURL == directory,
              incomingPayload.lastPathComponent == destinationPayload.lastPathComponent + ".installing",
              try migrationItemType(at: incomingPayload) == .typeDirectory else {
            throw migrationFailure("Installer candidate is not the original local Zayit staging directory")
        }
        try recoverZayitPublicationUnderLock(
            profileID: profileID, destinationPayload: destinationPayload,
            destinationMetadata: destinationMetadata, validateInstallation: validateInstallation
        )
        // Recovery must finish before any orphan cleanup or successor publication.
        cleanDanglingStaging(for: destinationPayload, metadata: destinationMetadata)
        try validateInstallation(incomingPayload, manifestData)
        let stagingID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
        let stagedPayload = destinationPayload.appendingPathExtension("migrating.\(stagingID)")
        let stagedMetadata = destinationMetadata.appendingPathExtension("migrating.\(stagingID)")
        do {
            try manifestData.write(to: stagedMetadata, options: .atomic)
            try fm.moveItem(at: incomingPayload, to: stagedPayload)
            try publishMigratedAsset(
                stagedPayload, to: destinationPayload, kind: .zayitInstallation, profileID: profileID,
                incomingMetadata: stagedMetadata, destinationMetadata: destinationMetadata
            )
        } catch {
            let publicationError = error
            // Once a journal exists, only its recorded identities may authorize
            // recovery. In particular, a cleanup error cannot roll back a commit.
            if !migrationMayHavePendingRecord(for: destinationPayload) {
                do {
                    if try migrationItemType(at: stagedPayload) != nil {
                        try fm.moveItem(at: stagedPayload, to: incomingPayload)
                    }
                    if try migrationItemType(at: stagedMetadata) != nil {
                        try fm.removeItem(at: stagedMetadata)
                    }
                } catch {
                    NSLog("ITorahSharedContainer: Installer staging retained after publication error: %@",
                          error.localizedDescription)
                }
            }
            throw publicationError
        }
    }
}

// MARK: - Asset publication

extension ITorahSharedContainer {
    /// Persist the validated candidate's authority before the first destructive
    /// rename. Neither installation metadata nor corpus bytes are reconstructed.
    private static func publishMigratedAsset(
        _ incomingPayload: URL, to destinationPayload: URL,
        kind: MigrationAssetKind, profileID: String,
        incomingMetadata: URL? = nil, destinationMetadata: URL? = nil
    ) throws {
        let fm = FileManager.default
        let pending = migrationPendingURL(for: destinationPayload)
        guard try migrationItemType(at: pending) == nil,
              let incomingIdentity = try migrationFileIdentity(at: incomingPayload) else {
            throw migrationFailure("Existing transaction or missing validated candidate")
        }
        let previousMetadata = try destinationMetadata.flatMap { try migrationFileIdentity(at: $0) }
        guard previousMetadata?.type != FileAttributeType.typeDirectory.rawValue else {
            throw migrationFailure("Destination metadata path is a directory")
        }
        let incomingMetadataIdentity = try incomingMetadata.flatMap { try migrationFileIdentity(at: $0) }
        guard incomingMetadata == nil || incomingMetadataIdentity != nil else {
            throw migrationFailure("Validated incoming metadata disappeared")
        }
        let transactionID = UUID().uuidString
        let prefix = destinationPayload.lastPathComponent + ".migrating."
        guard incomingPayload.lastPathComponent.hasPrefix(prefix),
              incomingPayload.deletingLastPathComponent().standardizedFileURL
                == destinationPayload.deletingLastPathComponent().standardizedFileURL else {
            throw migrationFailure("Incoming payload is not a local staging sibling")
        }
        let suffix = String(incomingPayload.lastPathComponent.dropFirst(prefix.count))
        let record = MigrationPendingRecord(
            version: 1, kind: kind, profileID: profileID, transactionID: transactionID,
            destinationPayloadName: destinationPayload.lastPathComponent,
            destinationMetadataName: destinationMetadata?.lastPathComponent,
            stagedPayloadName: incomingPayload.lastPathComponent,
            stagedMetadataName: destinationMetadata.map { $0.lastPathComponent + ".migrating." + suffix },
            payloadBackupName: destinationPayload.lastPathComponent + ".migration-backup." + transactionID,
            metadataBackupName: destinationMetadata.map { $0.lastPathComponent + ".migration-backup." + transactionID },
            incomingPayload: incomingIdentity, incomingMetadata: incomingMetadataIdentity,
            previousPayload: try migrationFileIdentity(at: destinationPayload), previousMetadata: previousMetadata
        )
        let paths = try migrationPaths(for: record, kind: kind, profileID: profileID,
                                       destinationPayload: destinationPayload, destinationMetadata: destinationMetadata)
        guard incomingMetadata == nil || incomingMetadata?.standardizedFileURL == paths.stagedMetadata?.standardizedFileURL else {
            throw migrationFailure("Incoming metadata is not the expected staging sibling")
        }
        let metadata = try retainedMigrationMetadata(record, paths: paths)
        _ = try migrationPublicationState(record, paths: paths, metadata: metadata)
        let encoded = try JSONEncoder().encode(record)
        guard encoded.count <= 65_536 else { throw migrationFailure("Record exceeds its private format bound") }
        try encoded.write(to: pending, options: .atomic)

        do {
            try continueMigrationPublication(record, paths: paths, metadata: metadata)
        } catch {
            let publicationError = error
            do {
                try restorePreviousMigrationPair(record, paths: paths, metadata: metadata)
                try fm.removeItem(at: pending)
            } catch {
                NSLog("ITorahSharedContainer: Migration rollback incomplete; pending record retained %@: %@",
                      pending.path, error.localizedDescription)
            }
            throw publicationError
        }
        // Cleanup failure must not roll back an already committed matching pair.
        try retireCompletedMigration(record, paths: paths, metadata: metadata)
    }
}

// MARK: - Original database + Zayit publication

extension ITorahSharedContainer {
    /// The two original installers prepare these local siblings. This value is
    /// input, not an admission: the supplied original validator runs under the
    /// original compound writer scope before any canonical member is moved.
    struct CorpusGenerationCandidate: Sendable {
        let profileID: String
        let profileVersion: Int
        let database: URL
        let databaseManifest: Data
        let index: URL
        let indexManifest: Data
        let sourceAssetSHA256: String
        let archiveSHA256: String
        let databaseSHA256: String
    }

    /// Exists only during a synchronous original publication callback. It
    /// admits the exact current managed file while the group journal is pending;
    /// it cannot be manufactured by a caller or reused after that callback.
    final class CorpusPublicationAdmission {
        private let database: URL
        private var active = true
        private let validateBody: () throws -> Void

        fileprivate init(database: URL, validate: @escaping () throws -> Void) {
            self.database = database.standardizedFileURL
            validateBody = validate
        }

        func validate(databaseURL: URL) throws {
            guard active, databaseURL.standardizedFileURL == database else {
                throw ITorahSharedContainer.migrationFailure("Expired or foreign corpus publication admission")
            }
            try validateBody()
        }

        fileprivate func retire() { active = false }
    }

    private struct CorpusGenerationRecord: Codable, Equatable {
        enum Phase: String, Codable { case publishing, committed }
        let schemaVersion: Int
        let transactionID: String
        let profileID: String
        let profileVersion: Int
        var phase: Phase
        let sourceAssetSHA256: String
        let archiveSHA256: String
        let databaseSHA256: String
        let database: MigrationPendingRecord
        let zayit: MigrationPendingRecord
    }

    static func corpusGenerationRecordURL(profileID: String) -> URL {
        // Lexical bytes are shared between profiles. One original producer
        // transaction therefore fences mutations of that shared resource too.
        otzariaRootURL.appendingPathComponent("corpus-generation-pending.json")
    }

    /// Independent installers never consume or clean a grouped transaction.
    /// Explicit grouped recovery owns both original members together.
    static func requireNoCorpusGenerationTransaction(profileID: String) throws {
        guard try migrationItemType(at: corpusGenerationRecordURL(profileID: profileID)) == nil else {
            throw migrationFailure("The database and Zayit generation must finish grouped recovery first")
        }
    }

    /// Read-only admission. A committed record may remain after failed backup
    /// retirement; its exact canonical members are still readable. A publishing,
    /// corrupt or unknown record never authorizes a mixed generation.
    static func validateCorpusReadAdmission(
        profileID: String, databaseURL: URL,
        publication: CorpusPublicationAdmission? = nil
    ) throws {
        if let publication {
            try publication.validate(databaseURL: databaseURL)
            return
        }
        let url = corpusGenerationRecordURL(profileID: profileID)
        guard try migrationItemType(at: url) != nil else { return }
        let record = try readCorpusGenerationRecord(at: url, profileID: profileID)
        guard record.phase == .committed else {
            throw migrationFailure("A database and Zayit publication is awaiting recovery")
        }
        try validateCommittedCorpusMembers(record)
    }

    /// Callers acquire the original bridge transition BEFORE entering this
    /// scope. Never call openIfNeeded, an independent installer, or await here.
    static func withCorpusGenerationMutation<T>(
        profileID: String, _ body: () throws -> T
    ) throws -> T {
        try ITorahStorageLock.withLock(name: "migration-\(profileID)") {
            try ITorahStorageLock.withLock(name: "database-mutation-\(profileID)") {
                try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(profileID)") {
                    try ITorahStorageLock.withLock(name: "lexical-db-mutation", block: body)
                }
            }
        }
    }

    /// Recovery chooses the old complete pair for every uncommitted group.
    /// Once the group commit exists, it can only validate/retire the new pair.
    /// It does not select a database or manufacture a native activation receipt.
    static func recoverCorpusGenerationUnderLock(
        profileID: String,
        validate: (URL, Data, URL, Data) throws -> Void,
        validatePrevious: (URL, Data?, URL, Data?) throws -> Void
    ) throws {
        let url = corpusGenerationRecordURL(profileID: profileID)
        guard try migrationItemType(at: url) != nil else { return }
        let record = try readCorpusGenerationRecord(at: url, profileID: profileID)
        let members = try corpusMembers(record)
        if record.phase == .committed {
            try validateCommittedCorpusMembers(record)
            try validate(members.database.destinationPayload, members.databaseData,
                         members.zayit.destinationPayload, members.zayitData)
            try retireCommittedCorpus(record, members: members)
        } else {
            try restoreCorpusMembers(record, members: members)
            try validatePrevious(
                members.database.destinationPayload,
                try members.database.destinationMetadata.flatMap { try optionalManifestData(at: $0) },
                members.zayit.destinationPayload,
                try members.zayit.destinationMetadata.flatMap { try optionalManifestData(at: $0) }
            )
            // Both previous members are authoritative before removing the
            // admission fence. Rejected candidates remain exact owned siblings.
            try FileManager.default.removeItem(at: url)
            retireRejectedCorpus(record, members: members)
        }
    }

    static func publishCorpusGenerationUnderLock(
        _ candidate: CorpusGenerationCandidate,
        validate: (URL, Data, URL, Data) throws -> Void,
        validatePrevious: (URL, Data?, URL, Data?) throws -> Void,
        activate: (CorpusPublicationAdmission) throws -> Void
    ) throws {
        let profileID = candidate.profileID
        try requireNoCorpusGenerationTransaction(profileID: profileID)
        guard candidate.profileVersion > 0,
              [candidate.sourceAssetSHA256, candidate.archiveSHA256, candidate.databaseSHA256]
                .allSatisfy(isCorpusDigest),
              candidate.databaseManifest.count <= 1_048_576,
              candidate.indexManifest.count <= 1_048_576 else {
            throw migrationFailure("Invalid corpus generation identity")
        }
        let database = databaseURL(profileID: profileID)
        let index = componentURL(component: .zayitSearch, profileID: profileID)
            .appendingPathComponent("zayit-search-index", isDirectory: true)
        guard candidate.database.deletingLastPathComponent().standardizedFileURL
                == database.deletingLastPathComponent().standardizedFileURL,
              candidate.database.lastPathComponent.hasPrefix("seforim.db.installing-"),
              candidate.index.deletingLastPathComponent().standardizedFileURL
                == index.deletingLastPathComponent().standardizedFileURL,
              candidate.index.lastPathComponent.hasPrefix("zayit-search-index.installing-"),
              try migrationItemType(at: candidate.database) == .typeRegular,
              try migrationItemType(at: candidate.index) == .typeDirectory else {
            throw migrationFailure("Corpus candidates are not the original local prepared siblings")
        }
        try validate(candidate.database, candidate.databaseManifest, candidate.index, candidate.indexManifest)
        let id = UUID().uuidString
        let pending = corpusGenerationRecordURL(profileID: profileID)
        var preparedMembers: [(MigrationPendingRecord, URL, URL, URL)] = []
        var record: CorpusGenerationRecord
        let members: CorpusMembers
        do {
            let databaseMetadata = databaseManifestURL(profileID: profileID)
            let databaseRecord = try prepareCorpusMember(
                candidate.database, metadata: candidate.databaseManifest,
                destination: database, destinationMetadata: databaseMetadata,
                kind: .database, profileID: profileID, transactionID: id
            )
            preparedMembers.append((databaseRecord, candidate.database, database, databaseMetadata))
            let indexMetadata = index.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
            let zayitRecord = try prepareCorpusMember(
                candidate.index, metadata: candidate.indexManifest,
                destination: index, destinationMetadata: indexMetadata,
                kind: .zayitInstallation, profileID: profileID, transactionID: id
            )
            preparedMembers.append((zayitRecord, candidate.index, index, indexMetadata))
            record = CorpusGenerationRecord(schemaVersion: 1, transactionID: id,
                profileID: profileID, profileVersion: candidate.profileVersion, phase: .publishing,
                sourceAssetSHA256: candidate.sourceAssetSHA256, archiveSHA256: candidate.archiveSHA256,
                databaseSHA256: candidate.databaseSHA256, database: databaseRecord, zayit: zayitRecord)
            members = try corpusMembers(record)
            try writeCorpusGenerationRecord(record, to: pending)
        } catch {
            // No canonical object has moved. If an atomic write left any
            // record, keep its witnesses for explicit recovery; otherwise put
            // our exact candidates back under their original installer names.
            if (try? migrationItemType(at: pending) == nil) == true {
                for (member, candidate, destination, metadata) in preparedMembers.reversed() {
                    do {
                        let paths = try migrationPaths(for: member, kind: member.kind, profileID: profileID,
                            destinationPayload: destination, destinationMetadata: metadata)
                        try returnUnpublishedCorpusCandidate(member, paths: paths, candidate: candidate)
                    } catch {
                        NSLog("ITorahSharedContainer: Unpublished corpus candidate retained: %@", error.localizedDescription)
                    }
                }
            }
            throw error
        }
        let publishingRecord = record
        var committedRecord = publishingRecord
        committedRecord.phase = .committed
        do {
            // Preserve both backups; neither single-component completer runs.
            try continueMigrationPublication(record.zayit, paths: members.zayit, metadata: members.zayitData)
            try continueMigrationPublication(record.database, paths: members.database, metadata: members.databaseData)
            try validateCommittedCorpusMembers(record)
            try withCorpusAdmission(record: record, members: members, incoming: true, body: activate)
            try writeCorpusGenerationRecord(committedRecord, to: pending)
            record = committedRecord
        } catch {
            let publicationError = error
            // An atomic metadata write can report an error after its on-disk
            // replacement. The on-disk commit, never a local Boolean, decides.
            let observed: CorpusGenerationRecord
            do {
                observed = try readCorpusGenerationRecord(at: pending, profileID: profileID)
            } catch {
                throw migrationFailure("Grouped publication failed (\(publicationError.localizedDescription)); "
                    + "commit outcome is unreadable; all generation members retained")
            }
            if observed == committedRecord {
                record = observed
            } else if observed == publishingRecord {
                do {
                    try restoreCorpusMembers(record, members: members)
                    try validatePrevious(
                        members.database.destinationPayload,
                        try members.database.destinationMetadata.flatMap { try optionalManifestData(at: $0) },
                        members.zayit.destinationPayload,
                        try members.zayit.destinationMetadata.flatMap { try optionalManifestData(at: $0) }
                    )
                    try withCorpusAdmission(record: record, members: members, incoming: false, body: activate)
                    try FileManager.default.removeItem(at: pending)
                    retireRejectedCorpus(record, members: members)
                } catch {
                    throw migrationFailure("Grouped publication failed (\(publicationError.localizedDescription)); "
                        + "previous generation recovery remains pending (\(error.localizedDescription))")
                }
                throw publicationError
            } else {
                throw migrationFailure("Grouped publication failed (\(publicationError.localizedDescription)); "
                    + "commit outcome conflicts with the admitted transaction; all generation members retained")
            }
        }
        // The group is committed. A cleanup failure cannot authorize rollback.
        do { try retireCommittedCorpus(record, members: members) }
        catch {
            NSLog("ITorahSharedContainer: Committed corpus backups retained for recovery: %@",
                  error.localizedDescription)
        }
    }
}

// MARK: - Corpus generation members and recovery

extension ITorahSharedContainer {
    private struct CorpusMembers {
        let database: MigrationPendingPaths
        let zayit: MigrationPendingPaths
        let databaseData: Data
        let zayitData: Data
    }

    private static func isCorpusDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func readCorpusGenerationRecord(at url: URL, profileID: String) throws -> CorpusGenerationRecord {
        guard try migrationItemType(at: url) == .typeRegular,
              let size = try migrationFileIdentity(at: url)?.size, size > 0, size <= 65_536 else {
            throw migrationFailure("Invalid grouped publication record")
        }
        let data = try Data(contentsOf: url)
        guard data.count == Int(size) else { throw migrationFailure("Incomplete grouped publication record") }
        let record = try JSONDecoder().decode(CorpusGenerationRecord.self, from: data)
        guard record.schemaVersion == 1, record.profileID == profileID, record.profileVersion > 0,
              UUID(uuidString: record.transactionID)?.uuidString == record.transactionID,
              record.database.transactionID == record.transactionID,
              record.zayit.transactionID == record.transactionID,
              [record.sourceAssetSHA256, record.archiveSHA256, record.databaseSHA256].allSatisfy(isCorpusDigest),
              record.database.incomingPayload.type == FileAttributeType.typeRegular.rawValue,
              record.zayit.incomingPayload.type == FileAttributeType.typeDirectory.rawValue,
              [record.database.incomingMetadata, record.zayit.incomingMetadata].allSatisfy({
                  guard let value = $0 else { return false }
                  return value.type == FileAttributeType.typeRegular.rawValue && (1...1_048_576).contains(value.size)
              }) else {
            throw migrationFailure("Unknown grouped publication identity")
        }
        _ = try corpusMembers(record)
        return record
    }

    private static func writeCorpusGenerationRecord(_ record: CorpusGenerationRecord, to url: URL) throws {
        let data = try JSONEncoder().encode(record)
        guard data.count <= 65_536 else { throw migrationFailure("Grouped record exceeds its format bound") }
        try data.write(to: url, options: .atomic)
    }

    private static func corpusMembers(_ record: CorpusGenerationRecord) throws -> CorpusMembers {
        let database = databaseURL(profileID: record.profileID)
        let index = componentURL(component: .zayitSearch, profileID: record.profileID)
            .appendingPathComponent("zayit-search-index", isDirectory: true)
        let dbPaths = try migrationPaths(for: record.database, kind: .database, profileID: record.profileID,
            destinationPayload: database, destinationMetadata: databaseManifestURL(profileID: record.profileID))
        let indexPaths = try migrationPaths(for: record.zayit, kind: .zayitInstallation, profileID: record.profileID,
            destinationPayload: index, destinationMetadata: index.deletingLastPathComponent()
                .appendingPathComponent("zayit-installation.json"))
        guard let dbData = try retainedMigrationMetadata(record.database, paths: dbPaths),
              let indexData = try retainedMigrationMetadata(record.zayit, paths: indexPaths) else {
            throw migrationFailure("Grouped publication lost its retained manifests")
        }
        try validateCorpusManifestBinding(record, databaseData: dbData, indexData: indexData)
        return CorpusMembers(database: dbPaths, zayit: indexPaths, databaseData: dbData, zayitData: indexData)
    }

    /// Decode only the identity fields already carried by the original two
    /// manifests. This is a journal/read admission check, not another installer
    /// model, package validator, or checksum implementation.
    private static func validateCorpusManifestBinding(
        _ record: CorpusGenerationRecord, databaseData: Data, indexData: Data
    ) throws {
        struct DatabaseIdentity: Decodable {
            let profileID: String?
            let profileVersion: Int?
            let digest: String?
            let multipart: Multipart?
            struct Multipart: Decodable { let digest: String }
        }
        struct IndexIdentity: Decodable {
            let profileID: String?
            let profileVersion: Int?
            let requiredDatabase: Database
            struct Database: Decodable {
                let compressedAssetSHA256: String
                let canonicalSHA256: String
            }
        }
        func releaseDigest(_ value: String?) -> String? {
            guard let value, value.lowercased().hasPrefix("sha256:") else { return nil }
            let digest = String(value.dropFirst(7)).lowercased()
            return isCorpusDigest(digest) ? digest : nil
        }
        let database = try JSONDecoder().decode(DatabaseIdentity.self, from: databaseData)
        let index = try JSONDecoder().decode(IndexIdentity.self, from: indexData)
        guard (database.profileID ?? OtzariaDataProfileRegistry.productionID) == record.profileID,
              (index.profileID ?? OtzariaDataProfileRegistry.productionID) == record.profileID,
              (database.profileVersion ?? 1) == record.profileVersion,
              (index.profileVersion ?? 1) == record.profileVersion,
              releaseDigest(database.digest) == record.sourceAssetSHA256,
              releaseDigest(database.multipart?.digest ?? database.digest) == record.archiveSHA256,
              index.requiredDatabase.compressedAssetSHA256.lowercased() == record.sourceAssetSHA256,
              index.requiredDatabase.canonicalSHA256.lowercased() == record.databaseSHA256 else {
            throw migrationFailure("Grouped publication identity differs from its original manifests")
        }
    }

    private static func prepareCorpusMember(
        _ candidate: URL, metadata: Data, destination: URL, destinationMetadata: URL,
        kind: MigrationAssetKind, profileID: String, transactionID: String
    ) throws -> MigrationPendingRecord {
        guard try migrationItemType(at: migrationPendingURL(for: destination)) == nil,
              let incoming = try migrationFileIdentity(at: candidate) else {
            throw migrationFailure("Independent transaction or missing prepared corpus member")
        }
        let suffix = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
        let staged = destination.appendingPathExtension("migrating.\(suffix)")
        let stagedMetadata = destinationMetadata.appendingPathExtension("migrating.\(suffix)")
        let previousPayload = try migrationFileIdentity(at: destination)
        let previousMetadata = try migrationFileIdentity(at: destinationMetadata)
        do {
            try metadata.write(to: stagedMetadata, options: .atomic)
            try FileManager.default.moveItem(at: candidate, to: staged)
            let record = MigrationPendingRecord(version: 1, kind: kind, profileID: profileID,
                transactionID: transactionID, destinationPayloadName: destination.lastPathComponent,
                destinationMetadataName: destinationMetadata.lastPathComponent, stagedPayloadName: staged.lastPathComponent,
                stagedMetadataName: stagedMetadata.lastPathComponent,
                payloadBackupName: destination.lastPathComponent + ".migration-backup." + transactionID,
                metadataBackupName: destinationMetadata.lastPathComponent + ".migration-backup." + transactionID,
                incomingPayload: incoming, incomingMetadata: try migrationFileIdentity(at: stagedMetadata),
                previousPayload: previousPayload, previousMetadata: previousMetadata)
            let paths = try migrationPaths(for: record, kind: kind, profileID: profileID,
                                          destinationPayload: destination, destinationMetadata: destinationMetadata)
            _ = try migrationPublicationState(record, paths: paths, metadata: metadata)
            return record
        } catch {
            if (try? migrationFileIdentity(at: staged)) == incoming,
               (try? migrationItemType(at: candidate) == nil) == true {
                try? FileManager.default.moveItem(at: staged, to: candidate)
            }
            if (try? Data(contentsOf: stagedMetadata)) == metadata {
                try? FileManager.default.removeItem(at: stagedMetadata)
            }
            throw error
        }
    }

    private static func returnUnpublishedCorpusCandidate(
        _ record: MigrationPendingRecord, paths: MigrationPendingPaths, candidate: URL
    ) throws {
        guard try migrationFileIdentity(at: paths.stagedPayload) == record.incomingPayload,
              try migrationItemType(at: candidate) == nil,
              try migrationFileIdentity(at: paths.destinationPayload) == record.previousPayload,
              try paths.destinationMetadata.flatMap({ try migrationFileIdentity(at: $0) }) == record.previousMetadata else {
            throw migrationFailure("Unpublished corpus candidate no longer matches its preparation")
        }
        try FileManager.default.moveItem(at: paths.stagedPayload, to: candidate)
        if let metadata = paths.stagedMetadata,
           try migrationFileIdentity(at: metadata) == record.incomingMetadata {
            try FileManager.default.removeItem(at: metadata)
        }
    }

    private static func validateCommittedCorpusMembers(_ record: CorpusGenerationRecord) throws {
        let members = try corpusMembers(record)
        for (member, paths, data) in [(record.database, members.database, members.databaseData),
                                     (record.zayit, members.zayit, members.zayitData)] {
            let state = try migrationPublicationState(member, paths: paths, metadata: data,
                                                      allowPublishedDirectoryRetirement: record.phase == .committed)
            guard state.destinationPayload == member.incomingPayload, state.metadataMatchesIncoming else {
                throw migrationFailure("Canonical corpus members do not match one published generation")
            }
        }
    }

    private static func restoreCorpusMembers(_ record: CorpusGenerationRecord, members: CorpusMembers) throws {
        // Preflight BOTH rollback authorities before changing either member.
        for (member, paths, data) in [(record.database, members.database, members.databaseData),
                                     (record.zayit, members.zayit, members.zayitData)] {
            let state = try migrationPublicationState(member, paths: paths, metadata: data)
            guard member.previousPayload == nil || state.destinationPayload == member.previousPayload
                    || state.payloadBackup == member.previousPayload,
                  member.previousMetadata == nil || state.destinationMetadata == member.previousMetadata
                    || state.metadataBackup == member.previousMetadata else {
                throw migrationFailure("A complete previous corpus generation is unavailable; all members retained")
            }
        }
        try restorePreviousMigrationPair(record.zayit, paths: members.zayit, metadata: members.zayitData)
        try restorePreviousMigrationPair(record.database, paths: members.database, metadata: members.databaseData)
    }

    private static func withCorpusAdmission(
        record: CorpusGenerationRecord, members: CorpusMembers, incoming: Bool,
        body: (CorpusPublicationAdmission) throws -> Void
    ) throws {
        let admission = CorpusPublicationAdmission(database: members.database.destinationPayload) {
            guard try readCorpusGenerationRecord(at: corpusGenerationRecordURL(profileID: record.profileID),
                                                 profileID: record.profileID) == record else {
                throw migrationFailure("Corpus admission no longer belongs to this transaction")
            }
            for (member, paths, data) in [(record.database, members.database, members.databaseData),
                                         (record.zayit, members.zayit, members.zayitData)] {
                let state = try migrationPublicationState(member, paths: paths, metadata: data)
                let expected = incoming ? member.incomingPayload : member.previousPayload
                guard state.destinationPayload == expected,
                      (incoming ? state.metadataMatchesIncoming : state.destinationMetadata == member.previousMetadata) else {
                    throw migrationFailure("Corpus admission does not identify the current complete pair")
                }
            }
        }
        defer { admission.retire() }
        try body(admission)
        try admission.validate(databaseURL: members.database.destinationPayload)
    }

    private static func retireCommittedCorpus(_ record: CorpusGenerationRecord, members: CorpusMembers) throws {
        let pending = corpusGenerationRecordURL(profileID: record.profileID)
        guard record.phase == .committed,
              try readCorpusGenerationRecord(at: pending, profileID: record.profileID) == record else {
            throw migrationFailure("An uncommitted group cannot retire rollback members")
        }
        try validateCommittedCorpusMembers(record)
        let fm = FileManager.default
        for (member, paths, data) in [(record.database, members.database, members.databaseData),
                                     (record.zayit, members.zayit, members.zayitData)] {
            let state = try migrationPublicationState(member, paths: paths, metadata: data,
                                                      allowPublishedDirectoryRetirement: true)
            if state.metadataBackup != nil, let backup = paths.metadataBackup { try fm.removeItem(at: backup) }
            if state.payloadBackup != nil { try fm.removeItem(at: paths.payloadBackup) }
        }
        try fm.removeItem(at: pending)
        for paths in [members.database, members.zayit] {
            if let metadata = paths.stagedMetadata { try? fm.removeItem(at: metadata) }
        }
    }

    private static func retireRejectedCorpus(_ record: CorpusGenerationRecord, members: CorpusMembers) {
        // The old pair is already restored/validated and the fence removed.
        // Remove only this exact rejected candidate; unknown objects are kept.
        for (member, paths) in [(record.database, members.database), (record.zayit, members.zayit)] {
            do {
                if try migrationFileIdentity(at: paths.stagedPayload) == member.incomingPayload {
                    try FileManager.default.removeItem(at: paths.stagedPayload)
                }
                if let metadata = paths.stagedMetadata,
                   try migrationFileIdentity(at: metadata) == member.incomingMetadata {
                    try FileManager.default.removeItem(at: metadata)
                }
            } catch {
                NSLog("ITorahSharedContainer: Rejected corpus candidate retained: %@", error.localizedDescription)
            }
        }
    }
}

// MARK: - Cross-Process File Lock

/// Per-name thread ownership, plus checked advisory file ownership on Darwin.
/// Non-Darwin builds retain local-thread-only exclusion.
enum ITorahStorageLock {
    struct AcquisitionError: LocalizedError, CustomNSError {
        let lockName: String
        let operation: String
        let path: String
        let underlyingError: NSError

        static var errorDomain: String { "ITorahStorageLock.AcquisitionError" }
        var errorCode: Int { underlyingError.code }
        var errorDescription: String? {
            "Unable to acquire storage lock '\(lockName)' during \(operation): \(underlyingError.localizedDescription)"
        }
        var errorUserInfo: [String: Any] {
            [NSLocalizedDescriptionKey: errorDescription ?? underlyingError.localizedDescription,
             NSUnderlyingErrorKey: underlyingError,
             NSFilePathErrorKey: path,
             "lockName": lockName,
             "operation": operation]
        }
    }

    private final class LockMapBox: @unchecked Sendable {
        private let mutex = NSLock()
        private var locks: [String: NSLock] = [:]

        func lock(for name: String) -> NSLock {
            mutex.lock()
            defer { mutex.unlock() }
            if let existing = locks[name] {
                return existing
            }
            let created = NSLock()
            locks[name] = created
            return created
        }
    }

    private static let lockMap = LockMapBox()

    /// Nil means contention only. Acquisition errors and body errors propagate.
    /// Every synchronous scope releases ownership before its caller can await.
    static func tryWithLock<T>(name: String, block: () throws -> T) throws -> T? {
        let threadLock = lockMap.lock(for: name)
        guard threadLock.try() else { return nil }
        defer { threadLock.unlock() }

        #if canImport(Darwin)
        return try withLockFile(name: name) { descriptor, path -> T? in
            do {
                try acquireFileLock(descriptor, name: name, path: path, nonblocking: true)
            } catch let error as AcquisitionError
                where error.operation == "flock"
                    && error.underlyingError.domain == NSPOSIXErrorDomain
                    && (error.underlyingError.code == Int(EWOULDBLOCK)
                        || error.underlyingError.code == Int(EAGAIN)) {
                return nil
            }
            defer { releaseFileLock(descriptor, name: name, path: path) }
            return try block()
        }
        #else
        return try block()
        #endif
    }

    static func withLock<T>(name: String, block: () throws -> T) throws -> T {
        let threadLock = lockMap.lock(for: name)
        threadLock.lock()
        defer { threadLock.unlock() }

        #if canImport(Darwin)
        return try withLockFile(name: name) { descriptor, path in
            try acquireFileLock(descriptor, name: name, path: path, nonblocking: false)
            defer { releaseFileLock(descriptor, name: name, path: path) }
            return try block()
        }
        #else
        return try block()
        #endif
    }

    #if canImport(Darwin)
    /// Own the descriptor before flock can fail; close it on every return/throw.
    /// Acquired-file release is nested inside this scope and runs before close.
    private static func withLockFile<T>(
        name: String, block: (Int32, String) throws -> T
    ) throws -> T {
        let directory = ITorahSharedContainer.otzariaRootURL.appendingPathComponent(".locks", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw AcquisitionError(lockName: name, operation: "create-directory", path: directory.path,
                                   underlyingError: error as NSError)
        }
        let path = directory.appendingPathComponent("\(name).lock").path
        func openDescriptor() throws -> Int32 {
            while true {
                let descriptor = Darwin.open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o666)
                let code = errno
                if descriptor >= 0 { return descriptor }
                if code == EINTR { continue }
                throw AcquisitionError(lockName: name, operation: "open", path: path,
                                       underlyingError: NSError(domain: NSPOSIXErrorDomain, code: Int(code)))
            }
        }
        let descriptor = try openDescriptor()
        defer {
            let result = Darwin.close(descriptor)
            let code = errno
            if result != 0 {
                // Never retry close: this descriptor number may already be reused.
                logCleanupFailure(name: name, operation: "close", path: path, code: code)
            }
        }
        return try block(descriptor, path)
    }

    private static func acquireFileLock(
        _ descriptor: Int32, name: String, path: String, nonblocking: Bool
    ) throws {
        let operation = LOCK_EX | (nonblocking ? LOCK_NB : 0)
        while true {
            let result = flock(descriptor, operation)
            let code = errno
            if result == 0 { return }
            if code == EINTR { continue }
            throw AcquisitionError(lockName: name, operation: "flock", path: path,
                                   underlyingError: NSError(domain: NSPOSIXErrorDomain, code: Int(code)))
        }
    }

    private static func releaseFileLock(_ descriptor: Int32, name: String, path: String) {
        while true {
            let result = flock(descriptor, LOCK_UN)
            let code = errno
            if result == 0 { return }
            if code == EINTR { continue }
            logCleanupFailure(name: name, operation: "unlock", path: path, code: code)
            return
        }
    }

    /// Cleanup diagnostics must not replace the body's error or make a completed
    /// publication look like an acquisition failure that could trigger rollback.
    private static func logCleanupFailure(name: String, operation: String, path: String, code: Int32) {
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        NSLog("ITorahStorageLock: %@ failed for %@ at %@: %@",
              operation, name, path, String(describing: error))
    }
    #endif
}
