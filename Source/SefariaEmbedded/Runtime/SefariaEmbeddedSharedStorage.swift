import Foundation
#if targetEnvironment(simulator) && !MAKTABAH_EXTENSION
import CryptoKit
#endif
import MaktabahBackgroundCore

/// Prepares only the original Sefaria-Mobile library directory before Hermes
/// imports DownloadControl/offline. Original history, authentication, preferences
/// and the main app's expanded JSON remain in their original private locations.
enum SefariaEmbeddedSharedStorage {
    private struct Configuration: Sendable {
        let libraryDirectory: URL?
        let expansionDirectory: URL?
        var catalogSHA256: String? = nil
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
        #if targetEnvironment(simulator) && !MAKTABAH_EXTENSION
        if let expected = ProcessInfo.processInfo.environment["MAKTABAH_INTERNAL_CATALOG_SHA256"] {
            state.configuration = try internalConfiguration(documents: documents, expected: expected)
            return
        }
        #endif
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

    #if targetEnvironment(simulator) && !MAKTABAH_EXTENSION
    private struct InternalPointer: Decodable { let catalog: String }
    private struct InternalCatalog: Decodable {
        struct Book: Decodable { let size: Int; let sha256: String }
        let format: Int
        let scope: String
        let books: [String: Book]
    }

    // Cold-start only. A running bridge keeps its immutable generation.
    private static func internalConfiguration(documents: URL, expected: String) throws -> Configuration {
        let files = FileManager.default
        let invalid = BackgroundSharedStorageError.unsafePath
        func hex(_ bytes: SHA256.Digest) -> String {
            bytes.map { String(format: "%02x", $0) }.joined()
        }
        let root = documents.appendingPathComponent("MaktabahInternal", isDirectory: true)
        let pointer = root.appendingPathComponent("active.json")
        guard expected.utf8.count == 64, expected.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              try pointer.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              try JSONDecoder().decode(InternalPointer.self, from: Data(contentsOf: pointer)).catalog == expected else {
            throw invalid
        }
        let generation = root.appendingPathComponent(expected, isDirectory: true)
        let library = generation.appendingPathComponent("Library", isDirectory: true)
        let manifest = generation.appendingPathComponent("catalog.json")
        for url in [generation, library, manifest] {
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { throw invalid }
        }
        let data = try Data(contentsOf: manifest)
        guard hex(SHA256.hash(data: data)) == expected else { throw invalid }
        let catalog = try JSONDecoder().decode(InternalCatalog.self, from: data)
        guard catalog.format == 1, catalog.scope == "INTERNAL_ONLY", !catalog.books.isEmpty,
              Set(try files.contentsOfDirectory(atPath: library.path)) == Set(catalog.books.keys) else { throw invalid }
        for (name, book) in catalog.books {
            guard name.hasSuffix(".zip"), !name.contains("/"), !name.contains("\\") else { throw invalid }
            let url = library.appendingPathComponent(name)
            let attributes = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
            guard attributes.isSymbolicLink == false, attributes.isRegularFile == true,
                  attributes.fileSize == book.size, book.size > 0 else { throw invalid }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            var hash = SHA256()
            while let block = try file.read(upToCount: 1024 * 1024), !block.isEmpty { hash.update(data: block) }
            guard hex(hash.finalize()) == book.sha256 else { throw invalid }
        }
        let expansion = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: expansion, withIntermediateDirectories: true)
        return Configuration(libraryDirectory: library, expansionDirectory: expansion, catalogSHA256: expected)
    }
    #endif

    static func searchDirectory() throws -> URL {
        try prepareForRuntime()
        guard let config = currentConfiguration else { throw LibraryBackendError.unavailableOffline }
        if let url = config.libraryDirectory { return url }
        guard !isExtension,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else { throw LibraryBackendError.unavailableOffline }
        return documents.appendingPathComponent("library", isDirectory: true)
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
        if let digest = state.configuration?.catalogSHA256 {
            storage["catalogSHA256"] = digest
        }
        return ["originalLibraryStorage": storage]
    }
}
