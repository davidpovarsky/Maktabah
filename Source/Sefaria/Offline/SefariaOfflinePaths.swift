import Foundation
#if os(iOS)
import MaayanotBackgroundCore
#endif

struct SefariaOfflinePaths: Sendable {
    let root: URL
    /// A blocked migration never becomes an empty successful extension source.
    let sharedStorageIsReady: Bool
    var schemaRoot: URL { root.appendingPathComponent("schema-\(SefariaExportContract.currentSchema)", isDirectory: true) }
    var packages: URL { schemaRoot.appendingPathComponent("packages", isDirectory: true) }
    var standaloneWorks: URL { schemaRoot.appendingPathComponent("standalone-works", isDirectory: true) }
    var expandedBooks: URL {
        #if MAKTABAH_EXTENSION
        extensionCacheRoot.appendingPathComponent("schema-\(SefariaExportContract.currentSchema)/expanded", isDirectory: true)
        #else
        schemaRoot.appendingPathComponent("expanded", isDirectory: true)
        #endif
    }
    var staging: URL {
        #if MAKTABAH_EXTENSION
        extensionCacheRoot.appendingPathComponent("staging", isDirectory: true)
        #else
        root.appendingPathComponent("staging", isDirectory: true)
        #endif
    }
    #if MAKTABAH_EXTENSION
    private var extensionCacheRoot: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Maktabah/SefariaOffline", isDirectory: true)
    }
    #endif
    var state: URL { root.appendingPathComponent("installed-state.json") }
    var manifestCache: URL { root.appendingPathComponent("packages.json") }

    init(root: URL? = nil) {
        if let root {
            self.root = root
            sharedStorageIsReady = false
            return
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let legacy = support.appendingPathComponent("Maktabah/SefariaOffline", isDirectory: true)
        #if os(iOS)
        let namespace = ITorahSharedContainer.sharedRootURL.appendingPathComponent("Sefaria", isDirectory: true)
        let shared = namespace.appendingPathComponent("Offline", isDirectory: true)
        let receipt = namespace.appendingPathComponent("offline-sharing-v1.json")
        #if MAKTABAH_EXTENSION
        let mayMigrate = false
        #else
        let mayMigrate = true
        #endif
        do {
            guard let ready = try ITorahStorageLock.tryWithLock(name: "sefaria-offline-sharing-v1", block: {
                try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared,
                                                                receipt: receipt, mayMigrate: mayMigrate)
            }) else { throw BackgroundSharedStorageError.ownerPreparationRequired }
            self.root = ready
            sharedStorageIsReady = true
        } catch {
            // A failed migration preserves the original owner's files and path.
            // Background entry points reject this state before reading providers.
            self.root = FileManager.default.fileExists(atPath: legacy.path) ? legacy : shared
            sharedStorageIsReady = false
        }
        #else
        // Neither Mac app has the iTorah App Group. Keep existing downloads in place.
        self.root = legacy
        sharedStorageIsReady = false
        #endif
    }

    static func safeComponent(_ value: String) -> String {
        Data(value.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
    }

    func standaloneArchive(for workKey: String) -> URL {
        standaloneWorks.appendingPathComponent("\(Self.safeComponent(workKey)).zip")
    }
}
