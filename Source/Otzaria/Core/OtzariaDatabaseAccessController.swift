import Foundation
import SQLite3

final class OtzariaDatabaseAccessController: @unchecked Sendable {
    static let shared = OtzariaDatabaseAccessController()

    enum Source: Equatable, Sendable {
        case externalBookmark
        case managedInternal
    }

    enum AccessError: LocalizedError {
        case applicationSupportUnavailable
        case databaseMissing
        case databaseUnreadable
        case invalidDatabase
        case missingRequiredTables([String])

        var errorDescription: String? {
            switch self {
            case .applicationSupportUnavailable:
                return "The Application Support folder is not available."
            case .databaseMissing:
                return "The saved Otzaria database could not be found. Choose the database again."
            case .databaseUnreadable:
                return "The saved Otzaria database is not readable. Choose the database again."
            case .invalidDatabase:
                return "The selected file is not a valid SQLite database."
            case .missingRequiredTables(let tables):
                return "The selected Otzaria database is missing required tables: \(tables.joined(separator: ", "))."
            }
        }
    }

    struct SelectionObservation: Equatable, Sendable {
        let url: URL?
        let source: Source?
        let revision: UInt64
        var sharedSelectionRevision: UUID? = nil
    }

    // All selection publications use this owner. Readers never observe a URL
    // from one selection paired with the source kind from another, and a
    // supported A -> B -> A transition still changes the revision.
    private let selectionLock = NSLock()
    private var selectedURL: URL?
    private var selectedSource: Source?
    private var selectionRevision: UInt64 = 0
    private var selectedBookmarkRevision: UUID?

    var currentURL: URL? { selectionObservation().url }
    var source: Source? { selectionObservation().source }

    func selectionObservation() -> SelectionObservation {
        let sharedRevision = bookmarkStore.observedSelectionRevision()
        selectionLock.lock(); defer { selectionLock.unlock() }
        let isCurrent = selectedBookmarkRevision == sharedRevision
        return .init(url: isCurrent ? selectedURL : nil, source: isCurrent ? selectedSource : nil,
                     revision: selectionRevision, sharedSelectionRevision: sharedRevision)
    }

    private func publishSelection(url: URL?, source: Source?) {
        let sharedRevision = bookmarkStore.observedSelectionRevision()
        selectionLock.lock(); defer { selectionLock.unlock() }
        selectedBookmarkRevision = sharedRevision
        selectedURL = url
        selectedSource = source
        selectionRevision &+= 1
    }

    private let bookmarkStore = OtzariaSecurityScopedBookmarkStore()
    private let legacyPathKey = "otzaria_seforim_database_path"
    private let legacySelectionKey = "goldcreative.otzaria.legacyInternalCopySelected.v2"
    private let legacyMigrationCompletedKey = "goldcreative.otzaria.legacyInternalCopyMigrationCompleted.v2"
    private let managedSelectionKey = "goldcreative.otzaria.managedInternalSelected.v3"
    private var scopedAccess: OtzariaSecurityScopedAccess?

    private init() {
        ITorahSharedContainer.databaseValidator = { [weak self] url, _ in
            guard let self else { return true }
            do {
                let database = try SQLiteDatabase(
                    path: url.path,
                    flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
                )
                try self.validateRequiredSchema(in: database)
                return true
            } catch {
                return false
            }
        }
    }

    var hasPersistedSelection: Bool {
        ITorahSharedContainer.migrateLegacyDataIfNeeded()
        if OtzariaDataProfileRegistry.activeProfileID == OtzariaDataProfileRegistry.productionID,
           bookmarkStore.hasBookmark { return true }
        guard let managedURL = try? managedInternalDatabaseURL() else { return false }
        return FileManager.default.fileExists(atPath: managedURL.path)
    }

    func restoreIfNeeded() throws -> URL? {
        // Import the original owner selection once; extensions require its
        // shared record. A changed cross-process revision invalidates a lease.
        _ = try bookmarkStore.currentSelectionRevision()
        let selected = selectionObservation()
        if let currentURL = selected.url {
            if selected.source == .managedInternal {
                try ITorahSharedContainer.validateCorpusReadAdmission(
                    profileID: OtzariaDataProfileRegistry.activeProfileID, databaseURL: currentURL
                )
            }
            return currentURL
        }
        scopedAccess?.stop()
        scopedAccess = nil

        ITorahSharedContainer.migrateLegacyDataIfNeeded()

        if OtzariaDataProfileRegistry.activeProfileID == OtzariaDataProfileRegistry.productionID,
           let restored = try bookmarkStore.restore() {
            let access = try OtzariaSecurityScopedAccess.start(for: restored.url)
            do {
                try verifyExistsAndIsReadable(restored.url)
                if restored.isStale {
                    try bookmarkStore.save(url: restored.url)
                }
                scopedAccess = access
                publishSelection(url: restored.url, source: .externalBookmark)
                markExternalSelection()
                return restored.url
            } catch {
                access.stop()
                throw error
            }
        }

        let defaults = UserDefaults.standard
        let managedURL = try managedInternalDatabaseURL()
        // This path was used by the legacy internal-copy flow and is also the
        // stable destination for managed downloads. Its presence is sufficient
        // for crash recovery even if the selection marker was not yet persisted.
        if FileManager.default.fileExists(atPath: managedURL.path) {
            try verifyExistsAndIsReadable(managedURL)
            try validateManagedDatabaseForRestore(at: managedURL)
            defaults.setIfChanged(true, forKey: managedSelectionKey)
            defaults.setIfChanged(false, forKey: legacySelectionKey)
            defaults.setIfChanged(true, forKey: legacyMigrationCompletedKey)
            defaults.removeIfPresent(forKey: legacyPathKey)
            publishSelection(url: managedURL, source: .managedInternal)
            return managedURL
        }

        defaults.setIfChanged(false, forKey: legacySelectionKey)
        defaults.setIfChanged(false, forKey: managedSelectionKey)
        defaults.setIfChanged(true, forKey: legacyMigrationCompletedKey)
        defaults.removeIfPresent(forKey: legacyPathKey)
        return nil
    }

    func selectExternalDatabase(_ url: URL) throws -> URL {
        let access = try OtzariaSecurityScopedAccess.start(for: url)
        do {
            try verifyExistsAndIsReadable(url)
            try validateDatabase(at: url)
            try bookmarkStore.save(url: url)

            scopedAccess?.stop()
            scopedAccess = access
            publishSelection(url: url, source: .externalBookmark)
            markExternalSelection()
            return url
        } catch {
            access.stop()
            throw error
        }
    }

    func activateManagedDatabase(
        at url: URL, publication: ITorahSharedContainer.CorpusPublicationAdmission? = nil,
        selectionAdmission: OtzariaSecurityScopedBookmarkStore.ManagedSelectionAdmission? = nil
    ) throws -> URL {
        let expectedURL = try managedInternalDatabaseURL().standardizedFileURL
        guard url.standardizedFileURL == expectedURL else {
            throw AccessError.invalidDatabase
        }
        try verifyExistsAndIsReadable(url)
        try validateManagedDatabaseForRestore(at: url, publication: publication)

        if let publication {
            guard let selectionAdmission else { throw AccessError.invalidDatabase }
            let selected = selectionObservation()
            guard selected.source == .managedInternal, selected.url?.standardizedFileURL == expectedURL else {
                throw AccessError.invalidDatabase
            }
            try publication.validate(databaseURL: url)
            try selectionAdmission.validate(expectedRevision: selected.sharedSelectionRevision)
            // It is already the selected managed source. Rewriting its durable
            // tombstone would reacquire the same original selection lock.
        } else {
            guard selectionAdmission == nil else { throw AccessError.invalidDatabase }
            try bookmarkStore.forget()
        }
        scopedAccess?.stop()
        scopedAccess = nil
        publishSelection(url: url, source: .managedInternal)

        let defaults = UserDefaults.standard
        defaults.setIfChanged(true, forKey: managedSelectionKey)
        defaults.setIfChanged(false, forKey: legacySelectionKey)
        defaults.setIfChanged(true, forKey: legacyMigrationCompletedKey)
        defaults.removeIfPresent(forKey: legacyPathKey)
        return url
    }

    func withManagedCorpusSelection<T>(
        expected: SelectionObservation,
        _ operation: (OtzariaSecurityScopedBookmarkStore.ManagedSelectionAdmission) throws -> T
    ) throws -> T {
        guard expected.source == .managedInternal, let revision = expected.sharedSelectionRevision else {
            throw AccessError.invalidDatabase
        }
        return try bookmarkStore.withManagedSelectionAdmission(expectedRevision: revision) { admission in
            guard selectionObservation() == expected else { throw AccessError.invalidDatabase }
            return try operation(admission)
        }
    }

    @discardableResult
    func clearSelection(deleteManagedInternalDatabase: Bool = false) -> Bool {
        do {
            if deleteManagedInternalDatabase {
                let profileID = OtzariaDataProfileRegistry.activeProfileID
                let managedURL = try OtzariaDatabaseStorage(profileID: profileID).finalDatabaseURL
                try ITorahStorageLock.withLock(name: "database-mutation-\(profileID)") {
                    try ITorahSharedContainer.requireNoCorpusGenerationTransaction(profileID: profileID)
                    guard profileID == OtzariaDataProfileRegistry.activeProfileID else {
                        throw CancellationError()
                    }
                    // Acquire ownership before the durable tombstone or local
                    // discard, so failure can still preserve the selected source.
                    try clearSelectionState()
                    try? FileManager.default.removeItem(at: managedURL)
                }
            } else {
                try clearSelectionState()
            }
            return true
        } catch {
            NSLog("OtzariaDatabaseAccessController: Selection clear was not admitted; source retained: %@",
                  error as NSError)
            return false
        }
    }

    private func clearSelectionState() throws {
        // Keep the original selected source if the shared tombstone cannot be
        // committed; a cleared UI must not resurrect a stale external bookmark.
        try bookmarkStore.forget()
        scopedAccess?.stop()
        scopedAccess = nil
        publishSelection(url: nil, source: nil)
        let defaults = UserDefaults.standard
        defaults.setIfChanged(false, forKey: legacySelectionKey)
        defaults.setIfChanged(false, forKey: managedSelectionKey)
        defaults.setIfChanged(true, forKey: legacyMigrationCompletedKey)
        defaults.removeIfPresent(forKey: legacyPathKey)
    }

    private func markExternalSelection() {
        let defaults = UserDefaults.standard
        defaults.setIfChanged(false, forKey: legacySelectionKey)
        defaults.setIfChanged(false, forKey: managedSelectionKey)
        defaults.setIfChanged(true, forKey: legacyMigrationCompletedKey)
        defaults.removeIfPresent(forKey: legacyPathKey)
    }

    func managedInternalDatabaseURL() throws -> URL {
        try OtzariaDatabaseStorage().finalDatabaseURL
    }

    private func verifyExistsAndIsReadable(_ url: URL) throws {
        let path = url.path
        guard FileManager.default.fileExists(atPath: path) else {
            throw AccessError.databaseMissing
        }
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw AccessError.databaseUnreadable
        }
    }

    func validateDatabase(at url: URL) throws {
        try Task.checkCancellation()
        let database = try SQLiteDatabase(
            path: url.path,
            flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        )
        // This connection belongs exclusively to validation. SQLite invokes the
        // callback on the same thread as quick_check, so no shared reader is interrupted.
        sqlite3_progress_handler(database.dbPointer, 4_096, { _ in Task.isCancelled ? 1 : 0 }, nil)
        let integrity: [String]
        do {
            integrity = try database.fetch(query: "PRAGMA quick_check(1)") { row in
                row.string(at: 0) ?? ""
            }
        } catch {
            try Task.checkCancellation()
            throw error
        }
        try Task.checkCancellation()
        guard integrity.first?.lowercased() == "ok" else {
            throw AccessError.invalidDatabase
        }

        try validateRequiredSchema(in: database)
    }

    /// Managed databases have already passed the full SQLite integrity scan
    /// before atomic promotion. Cold launch must not repeat that multi-gigabyte
    /// scan on the scene-creation path.
    private func validateManagedDatabaseForRestore(
        at url: URL, publication: ITorahSharedContainer.CorpusPublicationAdmission? = nil
    ) throws {
        try ITorahSharedContainer.validateCorpusReadAdmission(
            profileID: OtzariaDataProfileRegistry.activeProfileID, databaseURL: url, publication: publication
        )
        try verifyManagedInstallIdentityIfPresent(at: url)

        let database = try SQLiteDatabase(
            path: url.path,
            flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        )
        try validateRequiredSchema(in: database)
    }

    private func verifyManagedInstallIdentityIfPresent(at databaseURL: URL) throws {
        let root = databaseURL.deletingLastPathComponent()
        let pendingManifestURL = root.appendingPathComponent(
            "seforim-installation.json.installing"
        )
        let previousDatabaseURL = root.appendingPathComponent("seforim.db.previous")
        let manifestURLs = [
            pendingManifestURL,
            root.appendingPathComponent("seforim-installation.json"),
        ]
        // If promotion stopped before pending metadata was written, recovery
        // has already performed the full integrity scan off the main actor.
        // The stable manifest may still describe the rollback database.
        if FileManager.default.fileExists(atPath: previousDatabaseURL.path),
           !FileManager.default.fileExists(atPath: pendingManifestURL.path) {
            return
        }
        guard let manifestURL = manifestURLs.first(where: {
            FileManager.default.fileExists(atPath: $0.path)
        }) else {
            // Preserve compatibility with managed databases installed before
            // installation manifests were introduced. Their schema is still
            // checked below, without a full integrity scan during launch.
            return
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let manifest = try decoder.decode(
                OtzariaDatabaseInstallationManifest.self,
                from: Data(contentsOf: manifestURL)
            )
            let attributes = try FileManager.default.attributesOfItem(atPath: databaseURL.path)
            let actualSize = (attributes[.size] as? NSNumber)?.int64Value ?? -1
            let active = OtzariaDataProfileRegistry.activeIdentity
            let profileAsset = OtzariaDataProfileRegistry.activeProfile?.databaseAssetName
            let assetMatches = profileAsset.map { manifest.multipart == nil && manifest.assetName == $0 }
                ?? manifest.hasValidProductionArchiveIdentity
            guard manifest.repository == OtzariaLibraryRelease.repository,
                  assetMatches,
                  manifest.effectiveProfileID == active.id,
                  manifest.effectiveProfileVersion == active.version,
                  manifest.databaseFileSize > 0,
                  manifest.databaseFileSize == actualSize else {
                throw AccessError.invalidDatabase
            }
        } catch let error as AccessError {
            throw error
        } catch {
            throw AccessError.invalidDatabase
        }
    }

    private func validateRequiredSchema(in database: SQLiteDatabase) throws {
        let requiredTables = Set(["book", "line", "category"])
        let availableTables = Set(try database.fetch(
            query: "SELECT name FROM sqlite_master WHERE type = 'table'"
        ) { row in
            row.string(at: 0) ?? ""
        })
        let missingTables = requiredTables.subtracting(availableTables).sorted()
        guard missingTables.isEmpty else {
            throw AccessError.missingRequiredTables(missingTables)
        }
    }
}
