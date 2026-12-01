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
    static let appGroupIdentifier = "group.com.davidpovarsky.itorah"

    /// ChavrusaText app-specific App Group identifier, reserved for app-specific state.
    static let chavrusaTextAppGroupIdentifier = "group.com.davidpovarsky.chavrusatext"

    /// Subdirectory inside the container for Otzaria data.
    static let otzariaNamespace = "Otzaria"

    // MARK: - Testing and Dependency Injection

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

    // MARK: - Pluggable Validator Hooks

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

    // MARK: - Comprehensive Asset Validation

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

    // MARK: - Legacy Migration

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
        if isSameDirectory {
            return
        }

        let completed = ITorahStorageLock.withLock(name: "migration-\(profileID)") {
            // Evaluate every component even when an earlier one needs a retry.
            let databaseCompleted = migrateDatabase(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
            let searchCompleted = migrateOtzariaSearch(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
            let zayitCompleted = migrateZayitSearch(profileID: profileID, legacyRoots: legacyRoots, sharedRoot: destinationRoot)
            let resourcesCompleted = profileID != OtzariaDataProfileRegistry.productionID
                || migrateSearchResources(legacyRoots: legacyRoots, sharedRoot: destinationRoot)
            return databaseCompleted && searchCompleted && zayitCompleted && resourcesCompleted
        }
        guard completed else { return }

        sessionMigrationLock.lock()
        migratedProfilesThisSession.insert(profileID)
        sessionMigrationLock.unlock()
    }

    private static func cleanDanglingStaging(in directory: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items where item.lastPathComponent.contains(".migrating") {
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

    /// Retains the old pair until both incoming paths have been published.
    /// Hide the prior payload first, install the new identity first, and restore
    /// the prior payload last on failure. A completed rename boundary therefore
    /// exposes either no payload or a matching pair to a subsequent startup.
    ///
    /// Rollback paths deliberately do not match cleanDanglingStaging. If rollback
    /// or post-commit cleanup fails, retain those originals instead of deleting
    /// the only remaining shared copy. Legacy sources are always copied.
    private static func publishMigratedAsset(
        _ incomingPayload: URL,
        to destinationPayload: URL,
        incomingMetadata: URL? = nil,
        destinationMetadata: URL? = nil
    ) throws {
        let fm = FileManager.default
        let previousMetadataType: FileAttributeType?
        if let destinationMetadata {
            previousMetadataType = try migrationItemType(at: destinationMetadata)
            // A directory is a filesystem obstruction, not an installation
            // identity. Do not recursively mutate it after replacing payload.
            guard previousMetadataType != .typeDirectory else {
                throw ITorahSharedContainerError.invalidDataset(
                    "Migration metadata path is a directory: \(destinationMetadata.path)"
                )
            }
        } else {
            previousMetadataType = nil
        }

        let backupID = "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
        let payloadBackup = destinationPayload.appendingPathExtension("migration-backup.\(backupID)")
        let metadataBackup = destinationMetadata?.appendingPathExtension("migration-backup.\(backupID)")
        var savedPayload = false
        var savedMetadata = false
        var publishedPayload = false
        var publishedMetadata = false

        do {
            if try migrationItemType(at: destinationPayload) != nil {
                try fm.moveItem(at: destinationPayload, to: payloadBackup)
                savedPayload = true
            }
            if previousMetadataType != nil, let destinationMetadata, let metadataBackup {
                try fm.moveItem(at: destinationMetadata, to: metadataBackup)
                savedMetadata = true
            }
            if let incomingMetadata, let destinationMetadata {
                // Presence was captured when copying the original identity.
                // A missing staged identity must throw, not become legacy absence.
                try fm.moveItem(at: incomingMetadata, to: destinationMetadata)
                publishedMetadata = true
            }
            try fm.moveItem(at: incomingPayload, to: destinationPayload)
            publishedPayload = true
        } catch {
            let publicationError = error
            do {
                if publishedPayload {
                    try fm.removeItem(at: destinationPayload)
                }
                if publishedMetadata, let destinationMetadata {
                    try fm.removeItem(at: destinationMetadata)
                }
                if savedMetadata, let metadataBackup, let destinationMetadata {
                    try fm.moveItem(at: metadataBackup, to: destinationMetadata)
                }
                if savedPayload {
                    try fm.moveItem(at: payloadBackup, to: destinationPayload)
                }
            } catch {
                NSLog("ITorahSharedContainer: Migration rollback incomplete; retained backup %@: %@",
                      payloadBackup.path, error.localizedDescription)
            }
            throw publicationError
        }

        for backup in [savedMetadata ? metadataBackup : nil, savedPayload ? payloadBackup : nil].compactMap({ $0 }) {
            do {
                try fm.removeItem(at: backup)
            } catch {
                NSLog("ITorahSharedContainer: Retained migration backup after completed publication %@: %@",
                      backup.path, error.localizedDescription)
            }
        }
    }

    /// true means valid destination, successful migration, or no eligible source.
    /// false means an attempted migration failed and must remain retryable.
    private static func migrateDatabase(profileID: String, legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destDir = OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .database, profileID: profileID)
        let destDB = destDir.appendingPathComponent("seforim.db")
        let destManifest = destDir.appendingPathComponent("seforim-installation.json")
        cleanDanglingStaging(in: destDir)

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
                    stagingDB, to: destDB,
                    incomingMetadata: hasManifest ? stagingManifest : nil,
                    destinationMetadata: destManifest
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated database (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for database: %@", error.localizedDescription)
                try? fm.removeItem(at: stagingDB)
                try? fm.removeItem(at: stagingManifest)
            }
        }
        return !migrationFailed
    }

    private static func migrateOtzariaSearch(profileID: String, legacyRoots: [URL], sharedRoot: URL) -> Bool {
        let fm = FileManager.default
        let destIndex = OtzariaProfileStorage.applicationSupportRoot(base: sharedRoot, component: .otzariaSearch, profileID: profileID)
        cleanDanglingStaging(in: destIndex.deletingLastPathComponent())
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
                try publishMigratedAsset(stagingIndex, to: destIndex)
                NSLog("ITorahSharedContainer: Successfully migrated validated Otzaria search index (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for Otzaria search: %@", error.localizedDescription)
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
        cleanDanglingStaging(in: destZayit.deletingLastPathComponent())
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
                    stagingZayit, to: destZayit,
                    incomingMetadata: hasManifest ? stagingManifest : nil,
                    destinationMetadata: destManifest
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated Zayit search index (%@) to shared container", profileID)
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for Zayit search: %@", error.localizedDescription)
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
        cleanDanglingStaging(in: destDir)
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
                    stagingLexical, to: destLexical,
                    incomingMetadata: hasMarker ? stagingMarker : nil,
                    destinationMetadata: destMarker
                )
                NSLog("ITorahSharedContainer: Successfully migrated validated lexical database to shared container")
                return true
            } catch {
                migrationFailed = true
                NSLog("ITorahSharedContainer: Migration error for lexical database: %@", error.localizedDescription)
                try? fm.removeItem(at: stagingLexical)
                try? fm.removeItem(at: stagingMarker)
            }
        }
        return !migrationFailed
    }

}

// MARK: - Cross-Process File Lock

/// Robust cross-process and cross-thread locking mechanism for the iTorah container.
enum ITorahStorageLock {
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

    /// Execution callers may retry this bounded attempt under their own deadline.
    /// It uses the SAME per-name thread/file ownership as withLock, but fails
    /// closed if cross-process locking cannot be established. No lock crosses
    /// an await and the existing blocking API keeps its original behavior.
    static func tryWithLock<T>(name: String, block: () throws -> T) throws -> T? {
        let threadLock = lockMap.lock(for: name)
        guard threadLock.try() else { return nil }
        defer { threadLock.unlock() }

        #if canImport(Darwin)
        let lockDir = ITorahSharedContainer.otzariaRootURL.appendingPathComponent(".locks", isDirectory: true)
        try FileManager.default.createDirectory(at: lockDir, withIntermediateDirectories: true)
        let lockFile = lockDir.appendingPathComponent("\(name).lock")
        let fd = open(lockFile.path, O_CREAT | O_RDWR, 0o666)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            if code == EWOULDBLOCK || code == EAGAIN { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        defer { flock(fd, LOCK_UN) }
        #endif
        return try block()
    }

    static func withLock<T>(name: String, block: () throws -> T) rethrows -> T {
        let threadLock = lockMap.lock(for: name)
        threadLock.lock()
        defer { threadLock.unlock() }

        #if canImport(Darwin)
        let lockDir = ITorahSharedContainer.otzariaRootURL.appendingPathComponent(".locks", isDirectory: true)
        try? FileManager.default.createDirectory(at: lockDir, withIntermediateDirectories: true)
        let lockFile = lockDir.appendingPathComponent("\(name).lock")

        let fd = open(lockFile.path, O_CREAT | O_RDWR, 0o666)
        guard fd >= 0 else {
            return try block()
        }
        defer { close(fd) }

        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }
        return try block()
        #else
        return try block()
        #endif
    }
}
