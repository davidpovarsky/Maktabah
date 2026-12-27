import CoreFoundation
import CryptoKit
import Foundation

struct ZayitSearchArtifactManifest: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1
    static let currentIndexSchemaVersion = 3

    let manifestSchemaVersion: Int
    var profileID: String? = nil
    var profileVersion: Int? = nil
    let artifactIdentity: String
    let component: String
    let version: String
    let requiredDatabase: RequiredDatabase
    let engine: Engine
    let counts: Counts
    let stableBookIdentity: StableBookIdentity
    let sharedLexicalDatabase: SharedLexicalDatabase
    let extractedBytes: Int64
    let packagedBytes: Int64
    let parts: [Part]

    var effectiveProfileID: String { profileID ?? OtzariaDataProfileRegistry.productionID }
    var effectiveProfileVersion: Int { profileVersion ?? 1 }

    struct RequiredDatabase: Codable, Equatable, Sendable {
        let releaseTag: String
        let compressedAssetSHA256: String
        let canonicalSHA256: String
        let bytes: Int64
    }

    struct Engine: Codable, Equatable, Sendable {
        let indexSchemaVersion: Int
        let builderVersion: String
        let builderCommit: String
        let upstreamCommit: String
        let tantivyVersion: String
    }

    struct Counts: Codable, Equatable, Sendable {
        let books: UInt64
        let lines: UInt64
        let documents: UInt64
        let splitLines: UInt64
    }

    struct StableBookIdentity: Codable, Equatable, Sendable {
        let field: String
        let fallback: String
    }

    struct SharedLexicalDatabase: Codable, Equatable, Sendable {
        let version: String
        let sha256: String
        let bytes: Int64
    }

    struct Part: Codable, Equatable, Sendable {
        let assetName: String
        let packagedBytes: Int64
        let sha256: String
        let destinationPath: String
        let destinationOffset: Int64
        let uncompressedBytes: Int64
        let compression: String
    }
}

enum ZayitSearchPackageState: Equatable, Sendable {
    case notInstalled
    case discovering
    case available(downloadBytes: Int64, installedBytes: Int64)
    case downloading(completed: Int64, total: Int64)
    case installing(completed: Int64, total: Int64)
    case ready(ZayitSearchArtifactManifest)
    case updateAvailable(installed: String, available: String)
    case repairRequired(String)
    case incompatible(String)
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

enum ZayitSearchDistributionError: LocalizedError, Sendable {
    case unavailable
    case malformedManifest(String)
    case incompatible(String)
    case missingPart(String)
    case unsafePath(String)
    case insufficientStorage(required: Int64, available: Int64)
    case invalidResponse(Int)
    case sizeMismatch(String)
    case digestMismatch(String)
    case extractionFailed(String)
    case validationFailed(String)
    case cancelled
    case operationInProgress

    var errorDescription: String? {
        switch self {
        case .unavailable: "אין עדיין חבילה תואמת לגרסת מסד זו"
        case .malformedManifest(let detail): "The \(MaayanotName.zayit.english) manifest is invalid: \(detail)"
        case .incompatible(let detail): "The \(MaayanotName.zayit.english) index is incompatible: \(detail)"
        case .missingPart(let name): "The \(MaayanotName.zayit.english) package is missing \(name)."
        case .unsafePath(let path): "The \(MaayanotName.zayit.english) package contains an unsafe path: \(path)"
        case .insufficientStorage(let required, let available):
            "\(MaayanotName.zayit.english) installation requires \(Self.bytes(required)); \(Self.bytes(available)) is available."
        case .invalidResponse(let status): "The \(MaayanotName.zayit.english) download failed (HTTP \(status))."
        case .sizeMismatch(let name): "The downloaded \(MaayanotName.zayit.english) part has the wrong size: \(name)."
        case .digestMismatch(let name): "The downloaded \(MaayanotName.zayit.english) part failed SHA-256 validation: \(name)."
        case .extractionFailed(let detail): "The \(MaayanotName.zayit.english) index could not be extracted: \(detail)"
        case .validationFailed(let detail): "The \(MaayanotName.zayit.english) index failed validation: \(detail)"
        case .cancelled: "The \(MaayanotName.zayit.english) download was cancelled and can be resumed later."
        case .operationInProgress: "A \(MaayanotName.zayit.english) installation is already in progress. Cancel it before replacing or removing the index."
        }
    }

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

extension ZayitSearchDistributionError: OtzariaStorageCapacityError {
    var storageCapacityFailure: OtzariaStorageCapacityFailure? {
        guard case let .insufficientStorage(required, available) = self else { return nil }
        return OtzariaStorageCapacityFailure(
            requiredBytes: max(0, required),
            availableBytes: max(0, available)
        )
    }
}

/// The original package validator, shared by installation and journal recovery.
enum ZayitSearchArtifactValidation: Sendable {
    nonisolated static func validateDatabaseIdentity(
        _ manifest: ZayitSearchArtifactManifest,
        installed: OtzariaDatabaseInstallationManifest, canonicalSHA256: String
    ) throws {
        guard manifest.component == "zayitIndex",
              manifest.manifestSchemaVersion == ZayitSearchArtifactManifest.currentSchemaVersion,
              manifest.engine.indexSchemaVersion == ZayitSearchArtifactManifest.currentIndexSchemaVersion,
              OtzariaDataProfileCompatibility.matchesActiveProfile(
                profileID: manifest.profileID, profileVersion: manifest.profileVersion
              ),
              installed.databaseFileSize == manifest.requiredDatabase.bytes,
              installed.releaseTag == manifest.requiredDatabase.releaseTag,
              installed.effectiveProfileID == manifest.effectiveProfileID,
              installed.effectiveProfileVersion == manifest.effectiveProfileVersion,
              OtzariaLibraryRelease.sha256Value(installed.digest)
                == manifest.requiredDatabase.compressedAssetSHA256.lowercased(),
              canonicalSHA256 == manifest.requiredDatabase.canonicalSHA256.lowercased() else {
            throw ZayitSearchDistributionError.incompatible("the index does not identify the prepared DB generation")
        }
    }

    /// The original streaming digest implementation, shared by transfer and
    /// grouped preparation/recovery. No second checksum engine is introduced.
    nonisolated static func digest(
        _ url: URL, cancellation: () throws -> Void = { try Task.checkCancellation() }
    ) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 4 * 1_024 * 1_024), !data.isEmpty {
            try cancellation()
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func validate(_ url: URL, manifest: ZayitSearchArtifactManifest) throws {
        // Check the actual installed output of every declared compressed part.
        // Metadata presence alone cannot prove that Tantivy's segments survived.
        guard !manifest.parts.isEmpty, manifest.parts.count <= 100_000,
              manifest.extractedBytes > 0 else {
            throw ZayitSearchDistributionError.validationFailed("empty or unbounded index layout")
        }
        let root = url.standardizedFileURL.resolvingSymlinksInPath()
        let grouped = Dictionary(grouping: manifest.parts, by: \.destinationPath)
        // Both metadata reads must pass the part size and file checks below.
        guard grouped["meta.json"] != nil, grouped["zayit-index-metadata.json"] != nil else {
            throw ZayitSearchDistributionError.validationFailed("Tantivy metadata is missing")
        }
        var total: Int64 = 0
        for (path, parts) in grouped {
            guard OtzariaSearchArtifactPolicy.validateSafeRelativePath(path) else {
                throw ZayitSearchDistributionError.unsafePath(path)
            }
            var length: Int64 = 0
            for part in parts.sorted(by: { $0.destinationOffset < $1.destinationOffset }) {
                let (end, overflow) = length.addingReportingOverflow(part.uncompressedBytes)
                guard part.destinationOffset == length, part.uncompressedBytes > 0, !overflow else {
                    throw ZayitSearchDistributionError.validationFailed("noncontiguous or invalid index part: " + path)
                }
                length = end
            }
            if ["meta.json", "zayit-index-metadata.json"].contains(path),
               length > 16 * 1_024 * 1_024 {
                throw ZayitSearchDistributionError.validationFailed("index metadata exceeds bounded size")
            }
            let destination = url.appendingPathComponent(path).standardizedFileURL
            let resolved = destination.resolvingSymlinksInPath()
            guard resolved.pathComponents.starts(with: root.pathComponents),
                  resolved.pathComponents.count > root.pathComponents.count else {
                throw ZayitSearchDistributionError.unsafePath(path)
            }
            let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  (attributes[.size] as? NSNumber)?.int64Value == length else {
                throw ZayitSearchDistributionError.validationFailed("missing or truncated index file: " + path)
            }
            let (nextTotal, overflow) = total.addingReportingOverflow(length)
            guard !overflow else {
                throw ZayitSearchDistributionError.validationFailed("index layout size overflow")
            }
            total = nextTotal
        }
        guard total == manifest.extractedBytes else {
            throw ZayitSearchDistributionError.validationFailed("index output size differs from manifest")
        }
        // Tantivy still performs its real engine open before session readiness.
        // This inexpensive package check also rejects a malformed meta.json.
        let metaData = try Data(contentsOf: url.appendingPathComponent("meta.json"))
        guard metaData.count <= 16 * 1_024 * 1_024,
              let meta = try JSONSerialization.jsonObject(with: metaData) as? [String: Any],
              let schema = meta["schema"] as? [[String: Any]], !schema.isEmpty,
              let segments = meta["segments"] as? [[String: Any]],
              manifest.counts.documents == 0 || !segments.isEmpty else {
            throw ZayitSearchDistributionError.validationFailed("invalid Tantivy index metadata")
        }
        // The builder creates a fresh index without deletions. A partial or repeated
        // segment list can otherwise hide matches even with every file still present.
        var segmentIDs = Set<String>()
        var documents: UInt64 = 0
        for segment in segments {
            guard let id = segment["segment_id"] as? String, !id.isEmpty,
                  segmentIDs.insert(id.lowercased().replacingOccurrences(of: "-", with: "")).inserted,
                  let number = segment["max_doc"] as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID(), let count = number as? UInt32,
                  segment["deletes"] == nil || segment["deletes"] is NSNull else {
                throw ZayitSearchDistributionError.validationFailed("invalid Tantivy index metadata")
            }
            documents += UInt64(count)
        }
        guard documents == manifest.counts.documents else {
            throw ZayitSearchDistributionError.validationFailed("metadata identity/count mismatch")
        }
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent("meta.json").path),
              FileManager.default.fileExists(atPath: url.appendingPathComponent("zayit-index-metadata.json").path) else {
            throw ZayitSearchDistributionError.validationFailed("Tantivy metadata is missing")
        }
        let metadataData = try Data(contentsOf: url.appendingPathComponent("zayit-index-metadata.json"))
        let object = try JSONSerialization.jsonObject(with: metadataData) as? [String: Any]
        guard (object?["schema_version"] as? NSNumber)?.intValue == manifest.engine.indexSchemaVersion,
              object?["database_sha256"] as? String == manifest.requiredDatabase.canonicalSHA256,
              (object?["index_documents"] as? NSNumber)?.uint64Value == manifest.counts.documents else {
            throw ZayitSearchDistributionError.validationFailed("metadata identity/count mismatch")
        }
    }
}

struct ZayitPreparedCorpusIndex: Sendable {
    let storage: ZayitSearchArtifactStorage
    let stagingURL: URL
    let manifest: ZayitSearchArtifactManifest
    let databaseManifest: OtzariaDatabaseInstallationManifest
    let databaseSHA256: String
    let databaseFile: OtzariaCorpusFileIdentity
    let indexFile: OtzariaCorpusFileIdentity
    let lexicalFile: OtzariaCorpusFileIdentity
}

struct ZayitSearchArtifactStorage: Sendable {
    static let reserveBytes: Int64 = 1_073_741_824
    let root: URL
    let downloads: URL
    let profileID: String

    init(profileID: String = OtzariaDataProfileRegistry.activeProfileID) throws {
        self.profileID = profileID
        root = OtzariaProfileStorage.applicationSupportRoot(
            base: ITorahSharedContainer.sharedRootURL, component: .zayitSearch, profileID: profileID
        )
        downloads = OtzariaProfileStorage.downloadsRoot(
            base: ITorahSharedContainer.downloadsRootURL, component: .zayitSearch, profileID: profileID
        )
    }

    init(root: URL, downloads: URL, profileID: String = OtzariaDataProfileRegistry.activeProfileID) {
        self.root = root
        self.downloads = downloads
        self.profileID = profileID
    }

    var finalIndex: URL { root.appendingPathComponent("zayit-search-index", isDirectory: true) }
    var installingIndex: URL { root.appendingPathComponent("zayit-search-index.installing", isDirectory: true) }
    var previousIndex: URL { root.appendingPathComponent("zayit-search-index.previous", isDirectory: true) }
    var installedManifest: URL { root.appendingPathComponent("zayit-installation.json") }

    func prepare() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try exclude(root)
        try exclude(downloads)
    }

    func cleanupOrphans(preservingPartialDownloads: Bool = true) throws {
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(profileID)") {
            guard profileID == OtzariaDataProfileRegistry.activeProfileID else {
                throw CancellationError()
            }
            try cleanupOrphansUnderLock(preservingPartialDownloads: preservingPartialDownloads)
        }
    }

    /// Explicit installation admission can restore its retained pair before any
    /// release request. Status/discovery remain read-only and never own cleanup.
    fileprivate func recoverInterruptedPublication() throws {
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(profileID)") {
            guard profileID == OtzariaDataProfileRegistry.activeProfileID else {
                throw CancellationError()
            }
            try recoverPublicationUnderLock()
        }
    }

    /// The caller owns zayit-search-mutation for this storage's profile.
    fileprivate func cleanupOrphansUnderLock(preservingPartialDownloads: Bool) throws {
        try recoverPublicationUnderLock()
        let manager = FileManager.default
        // Pre-journal versions retained only the old index, not its sidecar.
        // Never guess a missing previous manifest or discard an unverified pair.
        if manager.fileExists(atPath: previousIndex.path) {
            let manifestData = try Data(contentsOf: installedManifest)
            if manager.fileExists(atPath: finalIndex.path) {
                try validatePublication(finalIndex, manifestData: manifestData)
                try manager.removeItem(at: previousIndex)
            } else {
                try validatePublication(previousIndex, manifestData: manifestData)
                try manager.moveItem(at: previousIndex, to: finalIndex)
            }
        }
        try? manager.removeItem(at: installingIndex)
        guard !preservingPartialDownloads else { return }
        try? manager.removeItem(at: downloads)
    }

    fileprivate func recoverPublicationUnderLock() throws {
        try ITorahSharedContainer.requireNoCorpusGenerationTransaction(profileID: profileID)
        try ITorahSharedContainer.recoverZayitPublicationUnderLock(
            profileID: profileID, destinationPayload: finalIndex,
            destinationMetadata: installedManifest,
            validateInstallation: validatePublication
        )
    }

    fileprivate func validatePublication(_ index: URL, manifestData: Data) throws {
        let manifest = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: manifestData)
        guard manifest.component == "zayitIndex",
              manifest.effectiveProfileID == profileID,
              OtzariaDataProfileCompatibility.matchesActiveProfile(
                profileID: manifest.profileID, profileVersion: manifest.profileVersion
              ),
              manifest.manifestSchemaVersion == ZayitSearchArtifactManifest.currentSchemaVersion,
              manifest.engine.indexSchemaVersion == ZayitSearchArtifactManifest.currentIndexSchemaVersion else {
            throw ZayitSearchDistributionError.incompatible("publication manifest profile or schema changed")
        }
        try ZayitSearchArtifactValidation.validate(index, manifest: manifest)
        guard profileID == OtzariaDataProfileRegistry.activeProfileID else {
            throw CancellationError()
        }
    }

    func availableCapacity() -> Int64 {
        let values = try? root.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ])
        return values?.volumeAvailableCapacityForImportantUsage
            ?? Int64(values?.volumeAvailableCapacity ?? 0)
    }

    private func exclude(_ url: URL) throws {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutable.setResourceValues(values)
    }
}

private struct ZayitResolvedArtifact: Sendable {
    let releaseTag: String
    let manifest: ZayitSearchArtifactManifest
    let partURLs: [String: URL]
}

actor ZayitSearchArtifactService {
    static let shared = ZayitSearchArtifactService()
    static let repository = "davidpovarsky/Maktabah"
    static let manifestName = "zayit-search-manifest.json"

    typealias Progress = @Sendable (ZayitSearchPackageState) -> Void

    private var installTask: Task<Void, Error>?
    private var corpusPreparationTask: Task<ZayitPreparedCorpusIndex, Error>?
    private var cancelled = false

    func status(databaseURL: URL?) async -> ZayitSearchPackageState {
        do {
            let storage = try ZayitSearchArtifactStorage()
            // Observation must not erase another suspended installation's staging
            // or recovery files. Mutation/recovery belongs to explicit install/remove.
            guard let databaseURL else { return .incompatible("Seforim DB is not installed") }
            let installed = try installedManifest(storage: storage)
            guard let installed else { return .notInstalled }
            guard FileManager.default.fileExists(atPath: storage.finalIndex.path) else {
                return .repairRequired("installed manifest exists but the index directory is missing")
            }
            try validateCompatibility(installed, databaseURL: databaseURL)
            try validateStaging(storage.finalIndex, manifest: installed)
            return .ready(installed)
        } catch let error as ZayitSearchDistributionError {
            return .repairRequired(error.localizedDescription)
        } catch {
            return .repairRequired(error.localizedDescription)
        }
    }

    func discover(databaseURL: URL) async throws -> ZayitSearchPackageState {
        let artifact = try await resolveArtifact(matching: databaseURL)
        let storage = try ZayitSearchArtifactStorage()
        if let installed = try installedManifest(storage: storage) {
            do {
                try validateCompatibility(installed, databaseURL: databaseURL)
                try validateStaging(storage.finalIndex, manifest: installed)
            } catch {
                return .repairRequired(error.localizedDescription)
            }
            if installed.artifactIdentity == artifact.manifest.artifactIdentity {
                return .ready(installed)
            }
            return .updateAvailable(
                installed: installed.artifactIdentity,
                available: artifact.manifest.artifactIdentity
            )
        }
        return .available(
            downloadBytes: artifact.manifest.packagedBytes,
            installedBytes: artifact.manifest.extractedBytes
        )
    }

    func install(databaseURL: URL, lexicalDatabaseURL: URL, progress: @escaping Progress) async throws {
        guard installTask == nil, corpusPreparationTask == nil else {
            throw ZayitSearchDistributionError.operationInProgress
        }
        try Task.checkCancellation()
        cancelled = false
        let task = Task {
            try await performInstall(
                databaseURL: databaseURL, lexicalDatabaseURL: lexicalDatabaseURL, progress: progress
            )
        }
        installTask = task
        defer { installTask = nil }
        do {
            try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
        } catch {
            if cancelled || Task.isCancelled || error is CancellationError {
                throw ZayitSearchDistributionError.cancelled
            }
            throw error
        }
    }

    private func performInstall(
        databaseURL: URL, lexicalDatabaseURL: URL, progress: @escaping Progress
    ) async throws {
        try checkCancellation()
        let storage = try ZayitSearchArtifactStorage()
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        guard selection.url?.standardizedFileURL == databaseURL.standardizedFileURL else {
            throw ZayitSearchDistributionError.incompatible("database selection changed before installation")
        }
        let databaseFile = try OtzariaCorpusFileIdentity(databaseURL)
        let lexicalFile = try OtzariaCorpusFileIdentity(lexicalDatabaseURL)
        func validateSource() throws {
            try checkCancellation()
            guard storage.profileID == OtzariaDataProfileRegistry.activeProfileID,
                  selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                  try OtzariaCorpusFileIdentity(databaseURL) == databaseFile,
                  try OtzariaCorpusFileIdentity(lexicalDatabaseURL) == lexicalFile else {
                throw ZayitSearchDistributionError.incompatible("installation source changed during preparation")
            }
        }
        try storage.recoverInterruptedPublication()
        let artifact = try await resolveArtifact(matching: databaseURL)
        try validateSource()
        try validateLexicalDatabase(artifact.manifest, url: lexicalDatabaseURL)
        try await stage(artifact, storage: storage, stagingURL: storage.installingIndex, progress: progress)
        do {
            try checkCancellation()
            try promote(storage: storage, manifest: artifact.manifest, validateSource: validateSource)
            progress(.ready(artifact.manifest))
        } catch let error as ITorahStorageLock.AcquisitionError {
            throw error
        } catch {
            try? FileManager.default.removeItem(at: storage.installingIndex)
            throw error
        }
    }

    /// Uses the SAME release resolver, transfer loop, part checksums, extractor
    /// and package validator. Preparation leaves both installed members intact.
    func prepareForCorpus(
        database: OtzariaPreparedDatabaseInstallation, lexicalDatabaseURL: URL,
        progress: @escaping Progress
    ) async throws -> ZayitPreparedCorpusIndex {
        guard installTask == nil, corpusPreparationTask == nil else {
            throw ZayitSearchDistributionError.operationInProgress
        }
        cancelled = false
        let task = Task {
            let storage = try ZayitSearchArtifactStorage()
            try storage.recoverInterruptedPublication()
            let installed = OtzariaDatabaseInstallationManifest(
                release: database.release, databaseFileSize: database.databaseFileSize
            )
            let databaseFile = try OtzariaCorpusFileIdentity(database.stagingURL)
            let canonical = try digest(database.stagingURL)
            guard try OtzariaCorpusFileIdentity(database.stagingURL) == databaseFile else {
                throw ZayitSearchDistributionError.incompatible("prepared database changed during validation")
            }
            let identity = PreparedDatabaseIdentity(manifest: installed, canonicalSHA256: canonical)
            let artifact = try await resolveArtifact(preparedDatabase: identity)
            try checkCancellation()
            guard storage.profileID == OtzariaDataProfileRegistry.activeProfileID else { throw CancellationError() }
            let lexicalFile = try OtzariaCorpusFileIdentity(lexicalDatabaseURL)
            try validateLexicalDatabase(artifact.manifest, url: lexicalDatabaseURL)
            guard try OtzariaCorpusFileIdentity(lexicalDatabaseURL) == lexicalFile else {
                throw ZayitSearchDistributionError.incompatible("shared lexical resource changed during validation")
            }
            let staging = storage.root.appendingPathComponent(
                "zayit-search-index.installing-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)",
                isDirectory: true
            )
            do {
                try await stage(artifact, storage: storage, stagingURL: staging, progress: progress)
                try validateStaging(staging, manifest: artifact.manifest)
                return ZayitPreparedCorpusIndex(storage: storage, stagingURL: staging, manifest: artifact.manifest,
                    databaseManifest: installed, databaseSHA256: canonical,
                    databaseFile: databaseFile, indexFile: try OtzariaCorpusFileIdentity(staging),
                    lexicalFile: lexicalFile)
            } catch {
                try? FileManager.default.removeItem(at: staging)
                throw error
            }
        }
        corpusPreparationTask = task
        defer { corpusPreparationTask = nil }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func stage(
        _ artifact: ZayitResolvedArtifact, storage: ZayitSearchArtifactStorage,
        stagingURL: URL, progress: @escaping Progress
    ) async throws {
        try storage.prepare()
        let required = ZayitInstallCapacityPolicy.requiredBytes(
            extractedBytes: artifact.manifest.extractedBytes,
            packagedPartBytes: artifact.manifest.parts.map(\.packagedBytes)
        )
        let available = storage.availableCapacity()
        guard available >= required else {
            throw ZayitSearchDistributionError.insufficientStorage(required: required, available: available)
        }

        // Only the admitted installation may recover leftovers and create staging.
        // Read-only status/discovery must never delete a suspended transfer's files.
        try storage.cleanupOrphans()
        try FileManager.default.createDirectory(at: stagingURL, withIntermediateDirectories: true)
        var downloaded: Int64 = 0
        var extracted: Int64 = 0
        do {
            for part in artifact.manifest.parts {
                try checkCancellation()
                guard let remote = artifact.partURLs[part.assetName] else {
                    throw ZayitSearchDistributionError.missingPart(part.assetName)
                }
                let local = storage.downloads.appendingPathComponent("\(part.sha256).part")
                progress(.downloading(completed: downloaded, total: artifact.manifest.packagedBytes))
                let baseDownloaded = downloaded
                try await download(part, from: remote, to: local) { received in
                    progress(.downloading(completed: baseDownloaded + received, total: artifact.manifest.packagedBytes))
                }
                try checkCancellation()
                try verify(local, part: part)
                downloaded += part.packagedBytes
                let baseExtracted = extracted
                try extract(part, archive: local, root: stagingURL) { consumed in
                    progress(.installing(completed: baseExtracted + consumed, total: artifact.manifest.extractedBytes))
                }
                try checkCancellation()
                extracted += part.uncompressedBytes
                try FileManager.default.removeItem(at: local)
            }
            try checkCancellation()
            try validateStaging(stagingURL, manifest: artifact.manifest)
        } catch let error as ITorahStorageLock.AcquisitionError {
            // Retain the validated candidate when publication ownership failed.
            throw error
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            if cancelled || error is CancellationError { throw ZayitSearchDistributionError.cancelled }
            throw error
        }
    }

    func cancel() {
        cancelled = true
        installTask?.cancel()
        corpusPreparationTask?.cancel()
    }

    func remove() throws {
        guard installTask == nil, corpusPreparationTask == nil else {
            throw ZayitSearchDistributionError.operationInProgress
        }
        let storage = try ZayitSearchArtifactStorage()
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(storage.profileID)") {
            guard storage.profileID == OtzariaDataProfileRegistry.activeProfileID else {
                throw CancellationError()
            }
            try storage.recoverPublicationUnderLock()
            try? FileManager.default.removeItem(at: storage.finalIndex)
            try? FileManager.default.removeItem(at: storage.previousIndex)
            try? FileManager.default.removeItem(at: storage.installingIndex)
            try? FileManager.default.removeItem(at: storage.installedManifest)
            try storage.cleanupOrphansUnderLock(preservingPartialDownloads: false)
        }
    }
}

private extension ZayitSearchArtifactService {
    struct Release: Decodable {
        let tagName: String
        let assets: [Asset]
        enum CodingKeys: String, CodingKey { case tagName = "tag_name", assets }
    }
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL
        enum CodingKeys: String, CodingKey { case name, browserDownloadURL = "browser_download_url" }
    }

    struct PreparedDatabaseIdentity {
        let manifest: OtzariaDatabaseInstallationManifest
        let canonicalSHA256: String
    }

    func resolveArtifact(
        matching databaseURL: URL? = nil, preparedDatabase: PreparedDatabaseIdentity? = nil
    ) async throws -> ZayitResolvedArtifact {
        if OtzariaDataProfileRegistry.activeProfileID != OtzariaDataProfileRegistry.productionID {
            let profile: OtzariaDataProfile
            do {
                profile = try OtzariaDataProfileRegistry.requireActiveProfile()
            } catch {
                throw ZayitSearchDistributionError.incompatible(error.localizedDescription)
            }
            let (data, response) = try await URLSession.shared.data(from: profile.zayitManifestURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw ZayitSearchDistributionError.unavailable
            }
            let manifest = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: data)
            guard manifest.manifestSchemaVersion == ZayitSearchArtifactManifest.currentSchemaVersion,
                  manifest.engine.indexSchemaVersion == ZayitSearchArtifactManifest.currentIndexSchemaVersion else {
                throw ZayitSearchDistributionError.incompatible("unsupported manifest or index schema")
            }
            if let databaseURL {
                try validateCompatibility(manifest, databaseURL: databaseURL)
            }
            if let preparedDatabase {
                try validatePreparedCompatibility(manifest, database: preparedDatabase)
            }
            return .init(
                releaseTag: "otzaria-miniTest10-v\(profile.profileVersion)",
                manifest: manifest,
                partURLs: Dictionary(uniqueKeysWithValues: manifest.parts.map {
                    ($0.assetName, profile.releaseBaseURL.appendingPathComponent($0.assetName))
                })
            )
        }
        let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases?per_page=100")!
        var request = URLRequest(url: url)
        request.setValue("Maayanot-iOS-Zayit", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw ZayitSearchDistributionError.unavailable
        }
        let releases: [Release]
        do {
            releases = try JSONDecoder().decode([Release].self, from: data)
        } catch {
            throw ZayitSearchDistributionError.unavailable
        }
        for release in releases where release.tagName.hasPrefix("zayit-search-data-") {
            guard let manifestAsset = release.assets.first(where: { $0.name == Self.manifestName }) else { continue }
            guard let (manifestData, manifestResponse) = try? await URLSession.shared.data(from: manifestAsset.browserDownloadURL),
                  (manifestResponse as? HTTPURLResponse)?.statusCode == 200,
                  let manifest = try? JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: manifestData),
                  manifest.manifestSchemaVersion == ZayitSearchArtifactManifest.currentSchemaVersion,
                  manifest.engine.indexSchemaVersion == ZayitSearchArtifactManifest.currentIndexSchemaVersion else {
                continue
            }
            let urls = Dictionary(uniqueKeysWithValues: release.assets.map { ($0.name, $0.browserDownloadURL) })
            guard manifest.parts.allSatisfy({ urls[$0.assetName] != nil }) else { continue }
            if let databaseURL {
                do {
                    try validateCompatibility(manifest, databaseURL: databaseURL)
                } catch {
                    continue
                }
            }
            if let preparedDatabase {
                do { try validatePreparedCompatibility(manifest, database: preparedDatabase) }
                catch { continue }
            }
            return .init(releaseTag: release.tagName, manifest: manifest, partURLs: urls)
        }
        throw ZayitSearchDistributionError.unavailable
    }

    func validatePreparedCompatibility(
        _ manifest: ZayitSearchArtifactManifest, database: PreparedDatabaseIdentity
    ) throws {
        try ZayitSearchArtifactValidation.validateDatabaseIdentity(
            manifest, installed: database.manifest, canonicalSHA256: database.canonicalSHA256
        )
    }

    func validateCompatibility(_ manifest: ZayitSearchArtifactManifest, databaseURL: URL) throws {
        try ITorahSharedContainer.validateCorpusReadAdmission(
            profileID: manifest.effectiveProfileID, databaseURL: databaseURL
        )
        guard manifest.component == "zayitIndex",
              manifest.manifestSchemaVersion == ZayitSearchArtifactManifest.currentSchemaVersion,
              manifest.engine.indexSchemaVersion == ZayitSearchArtifactManifest.currentIndexSchemaVersion else {
            throw ZayitSearchDistributionError.incompatible("unsupported manifest or index schema")
        }
        guard OtzariaDataProfileCompatibility.matchesActiveProfile(
            profileID: manifest.profileID, profileVersion: manifest.profileVersion
        ) else {
            throw ZayitSearchDistributionError.incompatible("data profile identity mismatch")
        }
        let bytes = ((try? FileManager.default.attributesOfItem(atPath: databaseURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard bytes == manifest.requiredDatabase.bytes else {
            throw ZayitSearchDistributionError.incompatible("database size/identity mismatch")
        }
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        let installationURL: URL
        if selection.source == .managedInternal {
            guard selection.url?.standardizedFileURL == databaseURL.standardizedFileURL else {
                throw ZayitSearchDistributionError.incompatible("managed database selection changed")
            }
            installationURL = databaseURL.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        } else {
            // External folders have no managed release manifest. Bind their
            // original database bytes to the package instead of accepting size
            // alone; a same-sized replacement must not inherit another DB's IDs.
            guard let storage = try? OtzariaDatabaseStorage(),
                  databaseURL.standardizedFileURL == storage.finalDatabaseURL.standardizedFileURL,
                  FileManager.default.fileExists(atPath: storage.installationManifestURL.path) else {
                guard selection.source == .externalBookmark,
                      selection.url?.standardizedFileURL == databaseURL.standardizedFileURL else {
                    throw ZayitSearchDistributionError.incompatible("external database selection changed")
                }
                let observed = try OtzariaCorpusFileIdentity(databaseURL)
                let canonical = try digest(databaseURL)
                try checkCancellation()
                guard try OtzariaCorpusFileIdentity(databaseURL) == observed,
                      selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                      OtzariaDataProfileCompatibility.matchesActiveProfile(
                        profileID: manifest.profileID, profileVersion: manifest.profileVersion
                      ),
                      canonical == manifest.requiredDatabase.canonicalSHA256.lowercased() else {
                    throw ZayitSearchDistributionError.incompatible("external database identity changed or does not match the index")
                }
                return
            }
            installationURL = storage.installationManifestURL
        }
        let maximum = 1_048_576
        let attributes = try FileManager.default.attributesOfItem(atPath: installationURL.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.uint64Value <= UInt64(maximum) else {
            throw ZayitSearchDistributionError.incompatible("missing or oversized database installation manifest")
        }
        let file = try FileHandle(forReadingFrom: installationURL)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: maximum + 1),
              data.count == size.intValue, data.count <= maximum else {
            throw ZayitSearchDistributionError.incompatible("incomplete database installation manifest")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let installed = try (try? decoder.decode(OtzariaDatabaseInstallationManifest.self, from: data))
            ?? JSONDecoder().decode(OtzariaDatabaseInstallationManifest.self, from: data)
        let digest = installed.digest?.replacingOccurrences(of: "sha256:", with: "").lowercased()
        guard selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
              installed.databaseFileSize == bytes,
              installed.releaseTag == manifest.requiredDatabase.releaseTag,
              installed.effectiveProfileID == manifest.effectiveProfileID,
              installed.effectiveProfileVersion == manifest.effectiveProfileVersion,
              digest == manifest.requiredDatabase.compressedAssetSHA256.lowercased() else {
            throw ZayitSearchDistributionError.incompatible("the index was built for a different DB release")
        }
    }

    func validateLexicalDatabase(_ manifest: ZayitSearchArtifactManifest, url: URL) throws {
        let bytes = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard bytes == manifest.sharedLexicalDatabase.bytes else {
            throw ZayitSearchDistributionError.incompatible("shared lexical.db identity mismatch")
        }
        guard try digest(url) == manifest.sharedLexicalDatabase.sha256.lowercased() else {
            throw ZayitSearchDistributionError.incompatible("shared lexical.db checksum mismatch")
        }
    }

    func installedManifest(storage: ZayitSearchArtifactStorage) throws -> ZayitSearchArtifactManifest? {
        guard FileManager.default.fileExists(atPath: storage.installedManifest.path) else { return nil }
        return try JSONDecoder().decode(
            ZayitSearchArtifactManifest.self,
            from: Data(contentsOf: storage.installedManifest)
        )
    }

    func download(
        _ part: ZayitSearchArtifactManifest.Part,
        from remote: URL,
        to local: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        var existing = fileSize(local)
        if existing > part.packagedBytes { try? FileManager.default.removeItem(at: local); existing = 0 }
        if existing == part.packagedBytes { return }
        var request = URLRequest(url: remote)
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if existing > 0 { request.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range") }
        let (temporary, response) = try await URLSession.shared.download(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == (existing > 0 ? 206 : 200) else {
            if existing > 0, status == 200 {
                try? FileManager.default.removeItem(at: local)
                return try await download(part, from: remote, to: local, progress: progress)
            }
            throw ZayitSearchDistributionError.invalidResponse(status)
        }
        if existing == 0 {
            try? FileManager.default.removeItem(at: local)
            try FileManager.default.moveItem(at: temporary, to: local)
        } else {
            let input = try FileHandle(forReadingFrom: temporary)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: local)
            defer { try? output.close() }
            try output.seekToEnd()
            while let chunk = try input.read(upToCount: 4 * 1_024 * 1_024), !chunk.isEmpty {
                try checkCancellation()
                try output.write(contentsOf: chunk)
                existing += Int64(chunk.count)
                progress(existing)
            }
        }
        progress(fileSize(local))
    }

    func verify(_ url: URL, part: ZayitSearchArtifactManifest.Part) throws {
        guard fileSize(url) == part.packagedBytes else {
            throw ZayitSearchDistributionError.sizeMismatch(part.assetName)
        }
        guard try digest(url) == part.sha256.lowercased() else {
            try? FileManager.default.removeItem(at: url)
            throw ZayitSearchDistributionError.digestMismatch(part.assetName)
        }
    }

    func extract(
        _ part: ZayitSearchArtifactManifest.Part,
        archive: URL,
        root: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) throws {
        let destination = root.appendingPathComponent(part.destinationPath)
        guard OtzariaSearchArtifactPolicy.validateSafeRelativePath(part.destinationPath) else {
            throw ZayitSearchDistributionError.unsafePath(part.destinationPath)
        }
        let resolvedRoot = root.resolvingSymlinksInPath().path + "/"
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let resolvedDest = destination.deletingLastPathComponent()
            .resolvingSymlinksInPath()
            .appendingPathComponent(destination.lastPathComponent).path
        guard resolvedDest.hasPrefix(resolvedRoot) else {
            throw ZayitSearchDistributionError.unsafePath(part.destinationPath)
        }
        do {
            try OtzariaZstdStreamExtractor().extractPart(
                archiveURL: archive,
                outputURL: destination,
                expectedOffset: part.destinationOffset,
                expectedOutputBytes: part.uncompressedBytes
            ) { consumed, total in
                let fraction = total > 0 ? Double(consumed) / Double(total) : 0
                progress(Int64(Double(part.uncompressedBytes) * fraction))
            }
        } catch {
            if OtzariaStorageErrorNormalizer.failure(for: error) != nil {
                throw error
            }
            throw ZayitSearchDistributionError.extractionFailed(error.localizedDescription)
        }
    }

    func validateStaging(_ url: URL, manifest: ZayitSearchArtifactManifest) throws {
        try ZayitSearchArtifactValidation.validate(url, manifest: manifest)
    }

    func promote(
        storage: ZayitSearchArtifactStorage, manifest: ZayitSearchArtifactManifest,
        validateSource: () throws -> Void
    ) throws {
        try ITorahStorageLock.withLock(name: "zayit-search-mutation-\(storage.profileID)") {
            try validateSource()
            guard storage.profileID == OtzariaDataProfileRegistry.activeProfileID else {
                throw CancellationError()
            }
            let manager = FileManager.default
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try ITorahSharedContainer.publishZayitInstallationUnderLock(
                storage.installingIndex, to: storage.finalIndex,
                manifestData: encoder.encode(manifest), destinationMetadata: storage.installedManifest,
                profileID: storage.profileID, validateInstallation: storage.validatePublication
            )
            for item in (try? manager.contentsOfDirectory(at: storage.downloads, includingPropertiesForKeys: nil)) ?? [] {
                try? manager.removeItem(at: item)
            }
        }
    }

    func digest(_ url: URL) throws -> String {
        try ZayitSearchArtifactValidation.digest(url, cancellation: checkCancellation)
    }

    func checkCancellation() throws {
        if cancelled || Task.isCancelled { throw ZayitSearchDistributionError.cancelled }
    }

    func fileSize(_ url: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? 0
    }

    func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        return enumerator.compactMap { $0 as? URL }.reduce(0) { result, item in
            result + Int64((try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }
}

@MainActor
final class ZayitSearchDataController: ObservableObject {
    static let shared = ZayitSearchDataController()
    @Published private(set) var state: ZayitSearchPackageState = .notInstalled
    /// Changes only after an actual package mutation, independently of discovery UI state.
    @Published private(set) var revision: UInt64 = 0

    /// Retires late readiness publications from earlier refresh or source observations.
    private var refreshGeneration: UInt64 = 0

    func refresh(discover: Bool = false) async {
        guard !Task.isCancelled else { return }
        refreshGeneration &+= 1
        let generation = refreshGeneration
        let packageRevision = revision
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeIdentity
        guard let database = ZayitSearchExistingDatabaseProvider.currentURL else {
            state = .incompatible("Seforim DB is not installed")
            return
        }
        func ownsCurrentRefresh() -> Bool {
            refreshGeneration == generation && revision == packageRevision
                && OtzariaDatabaseAccessController.shared.selectionObservation() == selection
                && OtzariaDataProfileRegistry.activeIdentity == profile
                && ZayitSearchExistingDatabaseProvider.currentURL == database
        }
        func isCurrentRefresh() -> Bool {
            !Task.isCancelled && ownsCurrentRefresh()
        }
        guard isCurrentRefresh() else { return }
        let installed = await ZayitSearchArtifactService.shared.status(databaseURL: database)
        guard isCurrentRefresh() else { return }
        let presentsDiscovery = discover && !installed.isReady
        state = presentsDiscovery ? .discovering : installed
        defer {
            // Only retire this request's own transient; newer work stays authoritative.
            if presentsDiscovery && Task.isCancelled && ownsCurrentRefresh() && state == .discovering {
                state = installed
            }
        }
        guard discover else { return }
        do {
            let discovered = try await ZayitSearchArtifactService.shared.discover(databaseURL: database)
            guard isCurrentRefresh() else { return }
            state = discovered
        } catch {
            guard isCurrentRefresh() else { return }
            // GitHub availability does not determine whether an installed
            // original index is usable offline. Revalidate after the await so
            // a concurrent removal or damaged package cannot retain readiness.
            let current = await ZayitSearchArtifactService.shared.status(databaseURL: database)
            guard isCurrentRefresh() else { return }
            if current.isReady {
                state = current
                return
            }
            if let distribution = error as? ZayitSearchDistributionError,
               case .unavailable = distribution {
                state = .incompatible("אין עדיין חבילה תואמת לגרסת מסד זו")
            } else {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func install() async {
        guard let database = ZayitSearchExistingDatabaseProvider.currentURL,
              let lexical = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL else {
            state = .incompatible("Seforim DB or shared lexical.db is unavailable")
            return
        }
        // The service owns the mutation; UI publication belongs to its current source.
        let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeIdentity
        let isCurrentSource: @MainActor @Sendable () -> Bool = {
            OtzariaDatabaseAccessController.shared.selectionObservation() == selection
                && OtzariaDataProfileRegistry.activeIdentity == profile
                && ZayitSearchExistingDatabaseProvider.currentURL == database
        }
        guard isCurrentSource() else { return }
        do {
            try await ZayitSearchArtifactService.shared.install(
                databaseURL: database,
                lexicalDatabaseURL: lexical
            ) { [weak self] update in
                Task { @MainActor in
                    guard isCurrentSource() else { return }
                    self?.state = update
                }
            }
            revision &+= 1
            await refresh()
        } catch let error as ZayitSearchDistributionError {
            guard isCurrentSource() else { return }
            switch error {
            case .unavailable:
                state = .incompatible("אין עדיין חבילה תואמת לגרסת מסד זו")
            default:
                state = .failed(error.localizedDescription)
            }
        } catch {
            guard isCurrentSource() else { return }
            state = .failed(error.localizedDescription)
        }
    }

    func cancel() {
        Task { await ZayitSearchArtifactService.shared.cancel() }
    }

    func remove() {
        Task {
            do {
                try await ZayitSearchArtifactService.shared.remove()
                self.revision &+= 1
                state = .notInstalled
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }
}
