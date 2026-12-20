import Foundation

/// App-specific user data belongs to the existing ChavrusaText group, not the
/// shared Torah corpus group. Both app and extensions use this exact owner.
enum MaktabahUserDataEnvironment {
    // During a retry only the synchronous bootstrap thread may acquire
    // database leases. Failed attempts must not expose partial connections.
    private final class Access: @unchecked Sendable {
        let lock = NSLock()
        var suspended = false
        var preparing: Thread?
        var storage: MaktabahUserDataStorage?
    }
    private static let access = Access()

    static var isSuspended: Bool {
        access.lock.withLock { access.suspended && access.preparing !== Thread.current }
    }

    static func setSuspended(_ suspended: Bool, preparing: Bool = false) {
        access.lock.withLock {
            access.suspended = suspended
            access.preparing = preparing ? Thread.current : nil
        }
    }

    static var storage: MaktabahUserDataStorage? {
        access.lock.withLock {
            if access.storage == nil { access.storage = createStorage() }
            return access.storage
        }
    }

    private static func createStorage() -> MaktabahUserDataStorage? {
        guard let group = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ITorahAppGroupIdentifiers.chavrusaTextAppGroupIdentifier) else { return nil }
        return MaktabahUserDataStorage(root: group.appendingPathComponent("SystemUserData/v1", isDirectory: true))
    }

    static var isExtension: Bool {
        #if MAKTABAH_EXTENSION
        true
        #else
        false
        #endif
    }

    static func folderForOriginalOwner(legacy: () -> URL?) -> URL? {
        guard !isSuspended else { return nil }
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
        guard !isSuspended else { throw MaktabahUserDataStorageError.notPrepared }
        guard let storage else {
            if isExtension { throw MaktabahUserDataStorageError.notPrepared }
            return nil
        }
        return try storage.connectionLease(for: databaseURL, extensionProcess: isExtension)
    }

    static func requiredStorage() throws -> MaktabahUserDataStorage {
        guard !isSuspended, let storage else { throw MaktabahUserDataStorageError.notPrepared }
        return storage
    }

    static func activateOriginalSharedState(mayMigrate: Bool) throws {
        let storage = try requiredStorage()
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
