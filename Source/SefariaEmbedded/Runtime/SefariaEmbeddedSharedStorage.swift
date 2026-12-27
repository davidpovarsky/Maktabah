import Foundation
import MaayanotBackgroundCore

/// Prepares only the original Sefaria-Mobile library directory before Hermes
/// imports DownloadControl/offline. Original history, authentication, preferences
/// and the main app's expanded JSON remain in their original private locations.
enum SefariaEmbeddedSharedStorage {
    private struct Configuration: Sendable {
        let libraryDirectory: URL?
        let expansionDirectory: URL?
    }

    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var configuration: Configuration?
    }

    private static let state = State()

    private static var isExtension: Bool {
        #if MAKTABAH_EXTENSION
        true
        #else
        false
        #endif
    }

    /// Called by both real Expo host constructors before bridge/module creation.
    /// A cold extension never invents a private fallback corpus.
    static func prepareForRuntime() throws {
        state.lock.lock()
        defer { state.lock.unlock() }
        guard state.configuration == nil else { return }
        let files = FileManager.default
        guard let documents = files.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw BackgroundSharedStorageError.unsafePath
        }
        let legacy = documents.appendingPathComponent("library", isDirectory: true)
        let sharedRoot: URL
        do {
            sharedRoot = try ITorahSharedContainer.resolveSharedRootURL()
        } catch {
            guard !isExtension else { throw error }
            // No migration took place. The original main-app defaults stay valid.
            state.configuration = Configuration(libraryDirectory: nil, expansionDirectory: nil)
            return
        }
        let namespace = sharedRoot.appendingPathComponent("SefariaMobile", isDirectory: true)
        let shared = namespace.appendingPathComponent("Library", isDirectory: true)
        let receipt = namespace.appendingPathComponent("library-sharing-v1.json")
        let library: URL
        do {
            guard let prepared = try ITorahStorageLock.tryWithLock(name: "sefaria-mobile-library-sharing-v1", block: {
                try BackgroundSharedDirectoryMigration.prepare(legacy: legacy, shared: shared,
                                                                receipt: receipt, mayMigrate: !isExtension)
            }) else { throw BackgroundSharedStorageError.ownerPreparationRequired }
            library = prepared
        } catch {
            // A failed publication after an atomic move must not make a second
            // empty private library. The next owner bootstrap can recover it.
            guard !isExtension, files.fileExists(atPath: legacy.path) else { throw error }
            state.configuration = Configuration(libraryDirectory: nil, expansionDirectory: nil)
            return
        }

        var expansion: URL?
        if isExtension {
            guard let caches = files.urls(for: .cachesDirectory, in: .userDomainMask).first else {
                throw BackgroundSharedStorageError.unsafePath
            }
            // Original unzip/cache logic stays private to this host lifetime.
            // The canonical corpus is never copied, expanded or modified here.
            let directory = caches.appendingPathComponent("Maktabah/SefariaMobile/Expansion", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            expansion = directory
        }
        state.configuration = Configuration(libraryDirectory: library, expansionDirectory: expansion)
    }

    static func searchDirectory() throws -> URL {
        try prepareForRuntime()
        guard let config = currentConfiguration else { throw LibraryBackendError.unavailableOffline }
        if let url = config.libraryDirectory { return url }
        guard !isExtension,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else { throw LibraryBackendError.unavailableOffline }
        return documents.appendingPathComponent("library", isDirectory: true)
    }

    /// A current native host must observe the current source bundle's actual
    /// original DownloadControl directory. A stale historical bundle fails here.
    static func verifyRuntimePaths() async throws {
        guard let configuration = currentConfiguration, let library = configuration.libraryDirectory else {
            throw BackgroundSharedStorageError.ownerPreparationRequired
        }
        try Task.checkCancellation()
        let nonce = UUID().uuidString
        let generation = await SefariaJSRPCBridge.shared.sessionEpoch
        let params = String(decoding: try JSONEncoder().encode(["nonce": nonce]), as: UTF8.self)
        let response = try await SefariaJSRPCBridge.shared.call(method: "runtime.originalLibraryStorage",
            paramsJson: params, generation: generation, timeoutMs: 2_000)
        try Task.checkCancellation()
        guard response.isSuccess, response.sessionGeneration == generation,
              await SefariaJSRPCBridge.shared.sessionEpoch == generation,
              let json = response.resultJson, json.utf8.count <= 4_096 else {
            throw SefariaRPCError(code: "ORIGINAL_STORAGE_CONTRACT_UNAVAILABLE",
                                 message: "The current original shared-library contract is unavailable.")
        }
        let value = try JSONDecoder().decode(RuntimePathProof.self, from: Data(json.utf8))
        let libraryURI = library.absoluteString.hasSuffix("/")
            ? String(library.absoluteString.dropLast()) : library.absoluteString
        let expansion = configuration.expansionDirectory
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        guard value.contract == "maktabah.original-library-paths.v1", value.nonce == nonce,
              value.libraryDirectory == libraryURI, value.downloadDirectory == libraryURI,
              value.expansionDirectory == expansion?.absoluteString else {
            throw SefariaRPCError(code: "ORIGINAL_STORAGE_CONTRACT_MISMATCH",
                                 message: "The loaded source bundle does not use the admitted original library.")
        }
    }

    private struct RuntimePathProof: Decodable {
        let contract: String
        let nonce: String
        let libraryDirectory: String
        let downloadDirectory: String
        let expansionDirectory: String
    }

    private static var currentConfiguration: Configuration? {
        state.lock.lock()
        defer { state.lock.unlock() }
        return state.configuration
    }

    /// Synchronous immutable constants, available before eager facade imports.
    /// Never perform migration from React Native's constants callback.
    static var bridgeConstants: [AnyHashable: Any] {
        state.lock.lock()
        defer { state.lock.unlock() }
        var storage: [String: Any] = ["schema": 1, "isExtension": isExtension,
                                     "sharedReady": state.configuration?.libraryDirectory != nil]
        if let library = state.configuration?.libraryDirectory {
            storage["libraryDirectory"] = library.absoluteString
        }
        if let expansion = state.configuration?.expansionDirectory {
            storage["expansionDirectory"] = expansion.absoluteString
        }
        return ["originalLibraryStorage": storage]
    }
}
