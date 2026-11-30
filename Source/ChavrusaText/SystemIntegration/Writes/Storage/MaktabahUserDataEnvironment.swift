import Foundation

/// App-specific user data belongs to the existing ChavrusaText group, not the
/// shared Torah corpus group. Both app and extensions use this exact owner.
enum MaktabahUserDataEnvironment {
    static let storage: MaktabahUserDataStorage? = {
        guard let group = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ITorahSharedContainer.chavrusaTextAppGroupIdentifier) else { return nil }
        return MaktabahUserDataStorage(root: group.appendingPathComponent("SystemUserData/v1", isDirectory: true))
    }()

    static var isExtension: Bool {
        #if MAKTABAH_EXTENSION
        true
        #else
        false
        #endif
    }

    static func folderForOriginalOwner(legacy: () -> URL?) -> URL? {
        guard let storage else { return isExtension ? nil : legacy() }
        do {
            if let shared = try storage.folderForOriginalOwner() { return shared }
            return isExtension ? nil : legacy()
        } catch {
            // A pending migration, unavailable security scope or busy folder
            // must never cause creation of a second empty original database.
            return nil
        }
    }

    static func connectionLifetime(for databaseURL: URL) throws -> (any Sendable)? {
        guard let storage else {
            if isExtension { throw MaktabahUserDataStorageError.notPrepared }
            return nil
        }
        return try storage.connectionLease(for: databaseURL, extensionProcess: isExtension)
    }

    static func requiredStorage() throws -> MaktabahUserDataStorage {
        guard let storage else { throw MaktabahUserDataStorageError.notPrepared }
        return storage
    }

    static func activateOriginalSharedState(mayMigrate: Bool) throws {
        let storage = try requiredStorage()
        // A retained process must still observe the current publication. The
        // app calls this inside its preparing transaction; extensions only
        // consume a completed publication and never initiate migration.
        if !mayMigrate, try storage.publishedLocation() == nil {
            throw MaktabahUserDataStorageError.notPrepared
        }
        let state = storage.root.appendingPathComponent("State", isDirectory: true)
        try LegacyIdentityRegistry.shared.activateSharedStorage(
            at: state.appendingPathComponent("qualified-identities-v1.sqlite"), mayMigrate: mayMigrate)
        try QualifiedLocatorStore.shared.activateSharedStorage(
            at: state.appendingPathComponent("qualified-locators-v1.json"), mayMigrate: mayMigrate)
    }
}
