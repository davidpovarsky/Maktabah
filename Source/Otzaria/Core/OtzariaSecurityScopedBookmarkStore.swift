import Foundation
import MaayanotBackgroundCore

struct OtzariaSecurityScopedBookmarkStore {
    struct RestoredBookmark {
        let url: URL
        let isStale: Bool
    }

    private let key = "goldcreative.otzaria.databaseBookmark.v2"
    private let legacyKey = "goldcreative.otsaria.databaseBookmark"

    private var bookmarkResolutionOptions: URL.BookmarkResolutionOptions {
        #if os(macOS)
        [.withSecurityScope]
        #else
        []
        #endif
    }

    private var bookmarkCreationOptions: URL.BookmarkCreationOptions {
        #if os(macOS)
        [.withSecurityScope]
        #else
        []
        #endif
    }

    var hasBookmark: Bool { (try? record().bookmark) != nil }

    /// Observation never imports legacy state or writes a record.
    func observedSelectionRevision() -> UUID? {
        try? file().read(mayMigrate: false).revision
    }

    func currentSelectionRevision() throws -> UUID { try record().revision }

    /// The exact existing managed tombstone remains selected while an original
    /// grouped publication performs its synchronous native activation. This is
    /// the original nonblocking cross-process selection lock, not another store.
    final class ManagedSelectionAdmission {
        private let revision: UUID
        private let validateBody: () throws -> Void
        private var active = true

        fileprivate init(revision: UUID, validate: @escaping () throws -> Void) {
            self.revision = revision
            validateBody = validate
        }

        func validate(expectedRevision: UUID?) throws {
            guard active, expectedRevision == revision else {
                throw BackgroundSharedStorageError.operationFailed
            }
            try validateBody()
        }

        fileprivate func retire() { active = false }
    }

    func withManagedSelectionAdmission<T>(
        expectedRevision: UUID, _ operation: (ManagedSelectionAdmission) throws -> T
    ) throws -> T {
        try withSelectionLock {
            let selectionFile = try file()
            let validate = {
                let current = try selectionFile.read(mayMigrate: false)
                guard current.revision == expectedRevision, current.bookmark == nil else {
                    throw BackgroundSharedStorageError.operationFailed
                }
            }
            try validate()
            let admission = ManagedSelectionAdmission(revision: expectedRevision, validate: validate)
            defer { admission.retire() }
            let result = try operation(admission)
            try admission.validate(expectedRevision: expectedRevision)
            return result
        }
    }

    func save(url: URL) throws {
        let data = try url.bookmarkData(options: bookmarkCreationOptions,
            includingResourceValuesForKeys: nil, relativeTo: nil)
        try withSelectionLock {
            _ = try file().write(data)
            removeLegacyDefaults()
        }
    }

    func restore() throws -> RestoredBookmark? {
        guard let data = try record().bookmark else { return nil }
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: bookmarkResolutionOptions,
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        return RestoredBookmark(url: url, isStale: stale)
    }

    /// The durable tombstone commits before callers discard their open source.
    func forget() throws {
        try withSelectionLock {
            _ = try file().write(nil)
            removeLegacyDefaults()
        }
    }

    private func record() throws -> BackgroundSharedBookmarkRecord {
        try withSelectionLock {
            #if MAKTABAH_EXTENSION
            let result = try file().read(mayMigrate: false)
            #else
            let result = try file().read(legacyData: UserDefaults.standard.data(forKey: key), mayMigrate: true)
            removeLegacyDefaults()
            #endif
            return result
        }
    }

    private func removeLegacyDefaults() {
        UserDefaults.standard.removeIfPresent(forKey: key)
        UserDefaults.standard.removeIfPresent(forKey: legacyKey)
    }

    private func file() throws -> BackgroundSharedBookmarkFile {
        let root: URL
        if let override = ITorahSharedContainer.sharedRootOverride {
            root = override.appendingPathComponent("ChavrusaTextState", isDirectory: true)
        } else {
            #if os(iOS)
            if let group = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: ITorahSharedContainer.chavrusaTextAppGroupIdentifier) {
                root = group
            } else {
                #if targetEnvironment(simulator)
                root = try ITorahSharedContainer.resolveSharedRootURL().appendingPathComponent("ChavrusaTextState", isDirectory: true)
                #else
                throw ITorahSharedContainerError.appGroupUnavailable(ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
                #endif
            }
            #else
            root = try ITorahSharedContainer.resolveSharedRootURL().appendingPathComponent("ChavrusaTextState", isDirectory: true)
            #endif
        }
        return .init(url: root.appendingPathComponent("Otzaria/external-database-selection-v1.json"))
    }

    private func withSelectionLock<T>(_ operation: () throws -> T) throws -> T {
        guard let result = try ITorahStorageLock.tryWithLock(name: "otzaria-external-selection-v1", block: operation) else {
            throw BackgroundSharedStorageError.operationFailed
        }
        return result
    }
}

/// Any write, even of the same value, tells every view that reads a preference
/// to update. The selection is checked while views are drawn, so an
/// unconditional write there redraws the app without end.
extension UserDefaults {
    func setIfChanged(_ value: Bool, forKey key: String) {
        guard object(forKey: key) as? Bool != value else { return }
        set(value, forKey: key)
    }

    func removeIfPresent(forKey key: String) {
        guard object(forKey: key) != nil else { return }
        removeObject(forKey: key)
    }
}
