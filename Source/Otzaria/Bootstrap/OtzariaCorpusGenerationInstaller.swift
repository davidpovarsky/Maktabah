import Foundation

enum OtzariaCorpusInstallationMode: Sendable {
    case databaseOnly
    case databaseAndZayit
}

struct OtzariaPreparedCorpusGeneration: Sendable {
    let previous: OtzariaCorpusGenerationInstaller.PreviousGeneration
    let index: ZayitPreparedCorpusIndex
}

/// A local observation of an original immutable installation member. Full
/// checksums are computed by the existing Zayit helper, then this observation is
/// rechecked under the original writer locks; it is never a content checksum.
struct OtzariaCorpusFileIdentity: Equatable, Sendable {
    let device: UInt64
    let inode: UInt64
    let bytes: UInt64
    let modified: Date
    let type: String

    init(_ url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let type = attributes[.type] as? FileAttributeType,
              type == .typeRegular || type == .typeDirectory,
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber,
              let bytes = attributes[.size] as? NSNumber,
              let modified = attributes[.modificationDate] as? Date else {
            throw ITorahSharedContainerError.invalidDataset("An original corpus member cannot be identified.")
        }
        self.device = device.uint64Value
        self.inode = inode.uint64Value
        self.bytes = bytes.uint64Value
        self.modified = modified
        self.type = type.rawValue
    }
}

/// Composition of the ORIGINAL database and Zayit installers. No transfer,
/// SQLite, query, index, or native activation engine is implemented here.
enum OtzariaCorpusGenerationInstaller: Sendable {
    struct PreviousGeneration: Sendable {
        let profileID: String
        let files: [URL: OtzariaCorpusFileIdentity]
        let absent: [URL]
        let manifests: [URL: Data]

        func validate() throws {
            guard profileID == OtzariaDataProfileRegistry.activeProfileID else { throw CancellationError() }
            for (url, identity) in files {
                if try OtzariaCorpusFileIdentity(url) != identity {
                    throw ITorahSharedContainerError.invalidDataset("The installed corpus changed during preparation.")
                }
            }
            for url in absent where FileManager.default.fileExists(atPath: url.path) {
                throw ITorahSharedContainerError.invalidDataset("The installed corpus changed during preparation.")
            }
            for (url, bytes) in manifests {
                if try Self.manifestBytes(url) != bytes {
                    throw ITorahSharedContainerError.invalidDataset("The installed corpus identity changed during preparation.")
                }
            }
        }

        private static func manifestBytes(_ url: URL) throws -> Data {
            try OtzariaCorpusGenerationInstaller.manifestBytes(url)
        }
    }

    /// This route is an explicit update of a selected managed production DB.
    /// Original standalone/first installation and external selections retain
    /// their original path. No search failure can force a DB-only redownload.
    static func capturePrevious(storage: OtzariaDatabaseStorage) throws -> PreviousGeneration {
        try ITorahSharedContainer.requireNoCorpusGenerationTransaction(profileID: storage.profileID)
        guard !FileManager.default.fileExists(atPath: storage.pendingInstallationManifestURL.path) else {
            throw ITorahSharedContainerError.invalidDataset("The original database installation must finish recovery first.")
        }
        let index = try ZayitSearchArtifactStorage()
        guard storage.profileID == OtzariaDataProfileRegistry.productionID,
              index.profileID == storage.profileID else { throw CancellationError() }
        let urls = [storage.finalDatabaseURL, storage.installationManifestURL,
                    index.finalIndex, index.installedManifest, lexicalURL]
        var files: [URL: OtzariaCorpusFileIdentity] = [:]
        var absent: [URL] = []
        for url in urls {
            if FileManager.default.fileExists(atPath: url.path) { files[url] = try .init(url) }
            else { absent.append(url) }
        }
        let dbData = try manifestBytes(storage.installationManifestURL)
        var manifests = [storage.installationManifestURL: dbData]
        let hasIndex = files[index.finalIndex] != nil
        guard hasIndex == (files[index.installedManifest] != nil) else {
            throw ITorahSharedContainerError.invalidDataset("The previous search installation requires recovery.")
        }
        if hasIndex {
            let data = try manifestBytes(index.installedManifest)
            manifests[index.installedManifest] = data
            try validatePair(database: storage.finalDatabaseURL, databaseData: dbData,
                             index: index.finalIndex, indexData: data)
        } else {
            _ = try validateDatabase(storage.finalDatabaseURL, data: dbData)
        }
        let previous = PreviousGeneration(profileID: storage.profileID, files: files,
                                          absent: absent, manifests: manifests)
        try previous.validate()
        return previous
    }

    static func publish(
        database: OtzariaPreparedDatabaseInstallation, storage: OtzariaDatabaseStorage,
        index: ZayitPreparedCorpusIndex, previous: PreviousGeneration,
        selection: OtzariaDatabaseAccessController.SelectionObservation
    ) throws -> URL {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let sourceDigest = OtzariaLibraryRelease.sha256Value(index.databaseManifest.digest),
              let archiveDigest = OtzariaLibraryRelease.sha256Value(index.databaseManifest.archiveDigest),
              storage.profileID == index.storage.profileID,
              selection.source == .managedInternal,
              selection.url?.standardizedFileURL == storage.finalDatabaseURL.standardizedFileURL else {
            throw ITorahSharedContainerError.invalidDataset("The selected managed corpus identity changed.")
        }
        let dbData = try encoder.encode(index.databaseManifest)
        let indexData = try encoder.encode(index.manifest)
        let candidate = ITorahSharedContainer.CorpusGenerationCandidate(
            profileID: storage.profileID, profileVersion: index.manifest.effectiveProfileVersion,
            database: database.stagingURL, databaseManifest: dbData,
            index: index.stagingURL, indexManifest: indexData,
            sourceAssetSHA256: sourceDigest, archiveSHA256: archiveDigest,
            databaseSHA256: index.databaseSHA256
        )
        return try OtzariaMaktabahBridge.shared.withManagedCorpusTransition(expected: selection) { transition in
            try ITorahSharedContainer.withCorpusGenerationMutation(profileID: storage.profileID) {
                try previous.validate()
                guard try OtzariaCorpusFileIdentity(database.stagingURL) == index.databaseFile,
                      try OtzariaCorpusFileIdentity(index.stagingURL) == index.indexFile,
                      try OtzariaCorpusFileIdentity(lexicalURL) == index.lexicalFile else {
                    throw ITorahSharedContainerError.invalidDataset("Prepared corpus resources changed before publication.")
                }
                try ITorahSharedContainer.publishCorpusGenerationUnderLock(
                    candidate,
                    validate: { db, metadata, directory, manifest in
                        guard db == database.stagingURL, directory == index.stagingURL,
                              metadata == dbData, manifest == indexData else { throw CancellationError() }
                        try ZayitSearchArtifactValidation.validateDatabaseIdentity(
                            index.manifest, installed: index.databaseManifest, canonicalSHA256: index.databaseSHA256
                        )
                        try ZayitSearchArtifactValidation.validate(directory, manifest: index.manifest)
                    },
                    validatePrevious: validatePrevious,
                    activate: transition.activate
                )
                return storage.finalDatabaseURL
            }
        }
    }

    static func recover(storage: OtzariaDatabaseStorage) throws {
        let marker = ITorahSharedContainer.corpusGenerationRecordURL(profileID: storage.profileID)
        guard FileManager.default.fileExists(atPath: marker.path) else { return }
        try OtzariaMaktabahBridge.shared.withClosedCorpusRecovery {
            try ITorahSharedContainer.withCorpusGenerationMutation(profileID: storage.profileID) {
                try ITorahSharedContainer.recoverCorpusGenerationUnderLock(
                    profileID: storage.profileID,
                    validate: { database, metadata, index, manifest in
                        try validatePair(database: database, databaseData: metadata, index: index, indexData: manifest)
                    },
                    validatePrevious: validatePrevious
                )
            }
        }
    }

    static var lexicalURL: URL {
        ITorahSharedContainer.searchResourcesRootURL.appendingPathComponent("lexical.db")
    }

    private static func manifestBytes(_ url: URL) throws -> Data {
        let identity = try OtzariaCorpusFileIdentity(url)
        guard identity.type == FileAttributeType.typeRegular.rawValue,
              (1...1_048_576).contains(identity.bytes) else {
            throw ITorahSharedContainerError.invalidDataset("The original installation manifest is invalid.")
        }
        let data = try Data(contentsOf: url)
        guard UInt64(data.count) == identity.bytes, try OtzariaCorpusFileIdentity(url) == identity else {
            throw ITorahSharedContainerError.invalidDataset("The original installation manifest changed while reading.")
        }
        return data
    }

    private static func validateDatabase(
        _ url: URL, data: Data
    ) throws -> OtzariaDatabaseInstallationManifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let installed = try decoder.decode(OtzariaDatabaseInstallationManifest.self, from: data)
        guard installed.repository == OtzariaLibraryRelease.repository,
              installed.hasValidProductionArchiveIdentity,
              installed.effectiveProfileID == OtzariaDataProfileRegistry.activeProfileID,
              installed.effectiveProfileVersion == OtzariaDataProfileRegistry.activeIdentity.version,
              UInt64(exactly: installed.databaseFileSize) == (try OtzariaCorpusFileIdentity(url)).bytes else {
            throw ITorahSharedContainerError.invalidDataset("The original database identity is incompatible.")
        }
        try OtzariaDatabaseAccessController.shared.validateDatabase(at: url)
        return installed
    }

    private static func validatePair(
        database: URL, databaseData: Data, index: URL, indexData: Data
    ) throws {
        let installed = try validateDatabase(database, data: databaseData)
        let manifest = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: indexData)
        let canonical = try ZayitSearchArtifactValidation.digest(database)
        try ZayitSearchArtifactValidation.validateDatabaseIdentity(
            manifest, installed: installed, canonicalSHA256: canonical
        )
        let lexical = try OtzariaCorpusFileIdentity(lexicalURL)
        guard UInt64(exactly: manifest.sharedLexicalDatabase.bytes) == lexical.bytes,
              try ZayitSearchArtifactValidation.digest(lexicalURL) == manifest.sharedLexicalDatabase.sha256.lowercased(),
              try OtzariaCorpusFileIdentity(lexicalURL) == lexical else {
            throw ITorahSharedContainerError.invalidDataset("The original shared lexical resource is incompatible.")
        }
        try ZayitSearchArtifactValidation.validate(index, manifest: manifest)
    }

    private static func validatePrevious(
        _ database: URL, _ databaseData: Data?, _ index: URL, _ indexData: Data?
    ) throws {
        guard let databaseData else {
            throw ITorahSharedContainerError.invalidDataset("The previous managed library identity is unavailable.")
        }
        if let indexData {
            try validatePair(database: database, databaseData: databaseData, index: index, indexData: indexData)
        } else {
            guard !FileManager.default.fileExists(atPath: index.path) else {
                throw ITorahSharedContainerError.invalidDataset("The previous search identity is unavailable.")
            }
            _ = try validateDatabase(database, data: databaseData)
        }
    }
}
