import Foundation
import SQLite3
import Darwin

/// Real full-v40 acceptance of the ORIGINAL extractor, grouped publication,
/// durable sidecars, admission fence, rollback and managed cold-open services.
/// The canonical preverified corpus is reused; no index is built and no remote
/// release request is made. The signed application/native engine are separate.
@main
enum FullV40PublicationAcceptance {
    enum Failure: Error { case assertion(String), injectedActivation }
    static let fm = FileManager.default
    static let production = "production"
    static let databaseHash = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
    static let sourceHash = "ab51577bad2f457e24ab5f28082ba830597951ab5738a39652dec821e1dff2e3"
    static let indexManifestHash = "577176375f735af240d8a1e84f0a1ad23bf18018ae4c0f716e8acb142d8d8691"
    static let archiveHash = "39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587"

    static func require(_ value: Bool, _ message: String) throws {
        guard value else { throw Failure.assertion(message) }
    }

    static func emit(_ object: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        fflush(stdout)
    }

    static func save(_ object: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    static func configure(_ root: URL) throws {
        try require(root.path.hasPrefix("/Users/m1/validation/otz-final01-library-"),
                    "Require the explicitly isolated acceptance root")
        ITorahSharedContainer.sharedRootOverride = root
        ITorahSharedContainer.legacyRootsOverride = []
        try require(OtzariaDataProfileRegistry.activeProfileID == production, "Require original production profile")
    }

    static func size(_ url: URL) throws -> Int64 {
        guard let bytes = try fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber else {
            throw Failure.assertion("Missing file size")
        }
        return bytes.int64Value
    }

    static func release() throws -> OtzariaLibraryRelease {
        let tag = "v40-20261123094345"
        let prefix = "https://github.com/Otzaria/SeforimLibrary/releases/download/" + tag + "/"
        func asset(_ id: Int64, _ name: String, _ bytes: Int64, _ sha: String) -> OtzariaLibraryRelease.Asset {
            .init(id: id, name: name, downloadURL: URL(string: prefix + name)!,
                  compressedSize: bytes, digest: "sha256:" + sha, updatedAt: nil)
        }
        let manifest = asset(782942035, "seforim-schema7.db.zst.manifest.json", 589, sourceHash)
        let parts = [
            asset(782942221, "seforim-schema7.db.zst.part-000", 1_992_294_400,
                  "91a9985084e5217b661664c3b53c357aaf354498752bf9f7c55d93581dcc9c33"),
            asset(782993890, "seforim-schema7.db.zst.part-001", 137_608_236,
                  "a5469c776bae891d49dfcf33986474416b56ee739c4b0fba37ef7eb9ec53af1a")
        ]
        let value = OtzariaLibraryRelease(id: 455390662, tag: tag, asset: manifest,
            multipart: .init(manifest: manifest, archiveName: "seforim-schema7.db.zst",
                             compressedSize: 2_129_902_636, digest: "sha256:" + archiveHash, parts: parts))
        _ = try value.validatedMultipart()
        return value
    }

    static func readDatabase(_ database: URL) throws -> [String: Any] {
        let connection = try SQLiteDatabase(path: database.path, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
        try require(sqlite3_db_readonly(connection.dbPointer, "main") == 1, "Corpus connection must be read-only")
        let count = try connection.fetch(query: "SELECT count(*) FROM book") { $0.int64(at: 0) }
        let first = try connection.fetch(query: "SELECT id FROM line ORDER BY id LIMIT 1") { $0.int64(at: 0) }
        try require(count == [8_259] && first.count == 1, "Real canonical corpus rows missing")
        return ["books": count[0], "first_line_id": first[0], "sqlite_readonly": true]
    }

    static func pair(
        database: URL, databaseData: Data, index: URL, indexData: Data,
        expectedDatabaseHash: String
    ) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let installed = try decoder.decode(OtzariaDatabaseInstallationManifest.self, from: databaseData)
        let manifest = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: indexData)
        try require(installed.hasValidProductionArchiveIdentity && size(database) == installed.databaseFileSize,
                    "Original DB installation sidecar mismatch")
        try ZayitSearchArtifactValidation.validateDatabaseIdentity(
            manifest, installed: installed, canonicalSHA256: expectedDatabaseHash)
        try ZayitSearchArtifactValidation.validate(index, manifest: manifest)
        _ = try readDatabase(database)
    }

    static func childFence(_ root: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["fence", root.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self)
        try require(process.terminationStatus == 0 && text.contains("FENCE_PASS"),
                    "A separate process bypassed the pending generation fence: " + text)
    }

    static func publish(source: URL, root: URL, output: URL) throws {
        try require(!fm.fileExists(atPath: root.path), "Refuse to replace an existing acceptance root")
        try configure(root)
        let storage = try OtzariaDatabaseStorage()
        let indexStorage = try ZayitSearchArtifactStorage()
        try storage.prepareDirectories()
        try indexStorage.prepare()
        let sourceManifest = source.appendingPathComponent("corpus-manifest.json")
        let indexManifestURL = source.appendingPathComponent("zayit-search-manifest.json")
        try require(try ZayitSearchArtifactValidation.digest(sourceManifest) == sourceHash, "Source manifest identity")
        try require(try ZayitSearchArtifactValidation.digest(indexManifestURL) == indexManifestHash, "Index manifest identity")
        let indexData = try Data(contentsOf: indexManifestURL)
        let indexManifest = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: indexData)
        let originalDB = source.appendingPathComponent("seforim.db")
        let preparedDB = storage.uniqueStagingDatabaseURL()
        try fm.copyItem(at: originalDB, to: preparedDB)
        try require(try size(preparedDB) == 4_355_063_808, "Full-v40 exact byte count")
        let actualDatabaseHash = try ZayitSearchArtifactValidation.digest(preparedDB)
        try require(actualDatabaseHash == databaseHash, "Full-v40 canonical SHA-256")
        let installed = OtzariaDatabaseInstallationManifest(release: try release(), databaseFileSize: 4_355_063_808)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let dbData = try encoder.encode(installed)

        let lexical = ITorahSharedContainer.searchResourcesRootURL.appendingPathComponent("lexical.db")
        try fm.createDirectory(at: lexical.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source.appendingPathComponent("lexical.db"), to: lexical)
        try require(try size(lexical) == indexManifest.sharedLexicalDatabase.bytes, "Lexical size mismatch")
        try require(try ZayitSearchArtifactValidation.digest(lexical) == indexManifest.sharedLexicalDatabase.sha256,
                    "Lexical SHA-256 mismatch")

        let stagedIndex = indexStorage.root.appendingPathComponent(
            "zayit-search-index.installing-" + String(ProcessInfo.processInfo.processIdentifier) + "-" + UUID().uuidString,
            isDirectory: true)
        try fm.createDirectory(at: stagedIndex, withIntermediateDirectories: true)
        var expanded: Int64 = 0
        let extractionStart = Date()
        for (number, part) in indexManifest.parts.enumerated() {
            try Task.checkCancellation()
            let input = source.appendingPathComponent("zayit-parts").appendingPathComponent(part.assetName)
            try require(try size(input) == part.packagedBytes, "Part size: " + part.assetName)
            try require(try ZayitSearchArtifactValidation.digest(input) == part.sha256.lowercased(),
                        "Part SHA-256: " + part.assetName)
            try require(OtzariaSearchArtifactPolicy.validateSafeRelativePath(part.destinationPath),
                        "Unsafe original index path")
            let destination = stagedIndex.appendingPathComponent(part.destinationPath)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            expanded += try OtzariaZstdStreamExtractor().extractPart(
                archiveURL: input, outputURL: destination, expectedOffset: part.destinationOffset,
                expectedOutputBytes: part.uncompressedBytes
            ) { _, _ in }
            if number % 10 == 9 || number + 1 == indexManifest.parts.count {
                try emit(["stage": "original-extractor", "parts": number + 1, "bytes": expanded])
            }
        }
        try require(expanded == indexManifest.extractedBytes, "Extracted index byte count")
        try pair(database: preparedDB, databaseData: dbData, index: stagedIndex,
                 indexData: indexData, expectedDatabaseHash: actualDatabaseHash)
        var retainedAdmission: ITorahSharedContainer.CorpusPublicationAdmission?
        let candidate = ITorahSharedContainer.CorpusGenerationCandidate(
            profileID: production, profileVersion: 1, database: preparedDB, databaseManifest: dbData,
            index: stagedIndex, indexManifest: indexData, sourceAssetSHA256: sourceHash,
            archiveSHA256: archiveHash, databaseSHA256: actualDatabaseHash)
        try ITorahSharedContainer.withCorpusGenerationMutation(profileID: production) {
            try ITorahSharedContainer.publishCorpusGenerationUnderLock(
                candidate,
                validate: { db, data, index, manifest in
                    try pair(database: db, databaseData: data, index: index, indexData: manifest,
                             expectedDatabaseHash: actualDatabaseHash)
                },
                validatePrevious: { db, data, index, manifest in
                    guard let data, let manifest else {
                        throw Failure.assertion("First installation has no previous pair")
                    }
                    try pair(database: db, databaseData: data, index: index, indexData: manifest,
                             expectedDatabaseHash: actualDatabaseHash)
                },
                activate: { admission in
                    try admission.validate(databaseURL: storage.finalDatabaseURL)
                    try ITorahSharedContainer.validateCorpusReadAdmission(
                        profileID: production, databaseURL: storage.finalDatabaseURL, publication: admission)
                    try childFence(root)
                    _ = try readDatabase(storage.finalDatabaseURL)
                    retainedAdmission = admission
                })
        }
        var expiredRejected = false
        do { try retainedAdmission?.validate(databaseURL: storage.finalDatabaseURL) }
        catch { expiredRejected = true }
        try require(expiredRejected, "Publication admission escaped its callback")
        try require(!fm.fileExists(atPath: ITorahSharedContainer.corpusGenerationRecordURL(profileID: production).path),
                    "Successful publication left an incomplete generation")

        // Genuine failure recovery over another prepared full pair. Original
        // previous inodes and sidecars must return; no fixture or content edit.
        let beforeDB = try OtzariaCorpusFileIdentity(storage.finalDatabaseURL)
        let beforeIndex = try OtzariaCorpusFileIdentity(indexStorage.finalIndex)
        let beforeDBData = try Data(contentsOf: storage.installationManifestURL)
        let beforeIndexData = try Data(contentsOf: indexStorage.installedManifest)
        let rollbackDB = storage.uniqueStagingDatabaseURL()
        let rollbackIndex = indexStorage.root.appendingPathComponent(
            "zayit-search-index.installing-" + String(ProcessInfo.processInfo.processIdentifier) + "-" + UUID().uuidString,
            isDirectory: true)
        try fm.copyItem(at: storage.finalDatabaseURL, to: rollbackDB)
        try fm.copyItem(at: indexStorage.finalIndex, to: rollbackIndex)
        let rejected = ITorahSharedContainer.CorpusGenerationCandidate(
            profileID: production, profileVersion: 1, database: rollbackDB, databaseManifest: beforeDBData,
            index: rollbackIndex, indexManifest: beforeIndexData, sourceAssetSHA256: sourceHash,
            archiveSHA256: archiveHash, databaseSHA256: actualDatabaseHash)
        var activations = 0
        var injectionObserved = false
        do {
            try ITorahSharedContainer.withCorpusGenerationMutation(profileID: production) {
                try ITorahSharedContainer.publishCorpusGenerationUnderLock(
                    rejected,
                    validate: { db, data, index, manifest in
                        try pair(database: db, databaseData: data, index: index, indexData: manifest,
                                 expectedDatabaseHash: actualDatabaseHash)
                    },
                    validatePrevious: { db, data, index, manifest in
                        guard let data, let manifest else { throw Failure.assertion("Lost previous sidecar") }
                        try pair(database: db, databaseData: data, index: index, indexData: manifest,
                                 expectedDatabaseHash: actualDatabaseHash)
                    },
                    activate: { admission in
                        activations += 1
                        try admission.validate(databaseURL: storage.finalDatabaseURL)
                        try childFence(root)
                        if activations == 1 { throw Failure.injectedActivation }
                        _ = try readDatabase(storage.finalDatabaseURL)
                    })
            }
        } catch Failure.injectedActivation { injectionObserved = true }
        try require(injectionObserved && activations == 2, "Original rollback did not reactivate the previous pair")
        try require(try OtzariaCorpusFileIdentity(storage.finalDatabaseURL) == beforeDB, "Previous DB inode not restored")
        try require(try OtzariaCorpusFileIdentity(indexStorage.finalIndex) == beforeIndex, "Previous index inode not restored")
        try require(try Data(contentsOf: storage.installationManifestURL) == beforeDBData, "Previous DB sidecar changed")
        try require(try Data(contentsOf: indexStorage.installedManifest) == beforeIndexData, "Previous index sidecar changed")
        try ITorahSharedContainer.validateCorpusReadAdmission(profileID: production, databaseURL: storage.finalDatabaseURL)
        try require(!fm.fileExists(atPath: ITorahSharedContainer.corpusGenerationRecordURL(profileID: production).path),
                    "Rollback left the generation fenced")

        let paths: [String: Any] = [
            "seforim_db": storage.finalDatabaseURL.path, "lexical_db": lexical.path,
            "index_dir": indexStorage.finalIndex.path,
            "database_manifest": storage.installationManifestURL.path,
            "index_manifest": indexStorage.installedManifest.path,
            "shared_root": root.path, "source_root": source.path]
        try save(paths, to: output.appendingPathComponent("MANAGED-PATHS.json"))
        try save([
            "status": "ORIGINAL_SERVICE_PUBLICATION_PASS",
            "scope": "full-v40 original storage/extractor/publication service",
            "database_bytes": 4_355_063_808, "database_sha256": actualDatabaseHash,
            "archive_sha256": archiveHash, "source_manifest_sha256": sourceHash,
            "index_manifest_sha256": indexManifestHash, "index_artifact_identity": indexManifest.artifactIdentity,
            "index_parts": indexManifest.parts.count, "index_extracted_bytes": expanded,
            "extraction_seconds": Date().timeIntervalSince(extractionStart),
            "original_grouped_publication": true, "separate_process_pending_read_rejected": true,
            "expired_admission_rejected": true, "full_pair_activation_failure_rollback": true,
            "previous_inodes_and_sidecars_restored": true, "paths": paths,
            "signed_app_group": false, "application_ui": false, "native_engine_open": false,
            "quick_check": "Reuse root restoration receipt; no duplicate full integrity scan",
            "database_preparation": "Reuse verified original canonical payload; no redundant decompression",
            "boundary": "Unchanged original service files; unused application/UI entry points fail if called"
        ], to: output.appendingPathComponent("PUBLICATION.json"))
        try emit(["status": "ORIGINAL_SERVICE_PUBLICATION_PASS", "paths": paths])
    }

    static func verify(root: URL, output: URL) async throws {
        try configure(root)
        let storage = try OtzariaDatabaseStorage()
        let indexStorage = try ZayitSearchArtifactStorage()
        let restored = try OtzariaDatabaseAccessController.shared.restoreIfNeeded()
        try require(restored?.standardizedFileURL == storage.finalDatabaseURL.standardizedFileURL,
                    "Original managed cold-open selected the wrong corpus")
        try require(OtzariaDatabaseAccessController.shared.source == .managedInternal, "Cold-open selection is not managed")
        let state = await ZayitSearchArtifactService.shared.status(databaseURL: restored)
        try require(state.isReady, "Original offline index status is not ready: " + String(describing: state))
        try ITorahSharedContainer.validateCorpusReadAdmission(profileID: production, databaseURL: storage.finalDatabaseURL)
        let rows = try readDatabase(storage.finalDatabaseURL)
        try pair(database: storage.finalDatabaseURL,
                 databaseData: Data(contentsOf: storage.installationManifestURL),
                 index: indexStorage.finalIndex, indexData: Data(contentsOf: indexStorage.installedManifest),
                 expectedDatabaseHash: databaseHash)
        let result: [String: Any] = [
            "status": "ORIGINAL_SERVICE_FRESH_PROCESS_PASS", "pid": ProcessInfo.processInfo.processIdentifier,
            "managed_restore": true, "original_offline_zayit_status_ready": true, "sqlite": rows,
            "scope": "original service cold-open; no signed app or native engine claim"]
        try save(result, to: output.appendingPathComponent("FRESH-PROCESS.json"))
        try emit(result)
    }

    static func main() async {
        do {
            let args = CommandLine.arguments
            guard args.count >= 3 else { throw Failure.assertion("Missing command/root") }
            if args[1] == "fence" {
                let root = URL(fileURLWithPath: args[2], isDirectory: true)
                try configure(root)
                var rejected = false
                do {
                    try ITorahSharedContainer.validateCorpusReadAdmission(
                        profileID: production, databaseURL: ITorahSharedContainer.databaseURL(profileID: production))
                } catch { rejected = true }
                try require(rejected, "Pending generation admitted an unrelated process")
                try emit(["status": "FENCE_PASS", "pid": ProcessInfo.processInfo.processIdentifier])
            } else if args[1] == "publish" {
                try require(args.count == 5, "Usage: publish source root output")
                try publish(source: URL(fileURLWithPath: args[2], isDirectory: true),
                            root: URL(fileURLWithPath: args[3], isDirectory: true),
                            output: URL(fileURLWithPath: args[4], isDirectory: true))
            } else if args[1] == "verify" {
                try require(args.count == 4, "Usage: verify root output")
                try await verify(root: URL(fileURLWithPath: args[2], isDirectory: true),
                                 output: URL(fileURLWithPath: args[3], isDirectory: true))
            } else { throw Failure.assertion("Unknown command") }
        } catch {
            fputs("FullV40PublicationAcceptance failed: \(error)\n", stderr)
            exit(1)
        }
    }
}
