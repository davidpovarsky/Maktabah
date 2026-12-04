import CryptoKit
import Foundation

// Compile with the original downloader, artifact manifest, download models,
// data profile and profile registry. No network, corpus, engine or app fixture.
@main
enum ArtifactDownloaderCancellationTests {
    private actor StartGate {
        private var released = false
        private var waiter: CheckedContinuation<Void, Never>?

        func wait() async {
            if released { return }
            await withCheckedContinuation { waiter = $0 }
        }

        func release() {
            released = true
            waiter?.resume()
            waiter = nil
        }
    }

    private struct Observation: Sendable {
        let beganCancelled: Bool
        let returnedURL: URL?
        let cancelledError: Bool
        let error: String?
    }

    private static func attempt(
        downloader: OtzariaSearchArtifactDownloader,
        artifact: OtzariaResolvedSearchArtifact,
        part: OtzariaSearchArtifactManifest.Part,
        workspace: URL
    ) async -> Observation {
        let beganCancelled = Task.isCancelled
        do {
            let url = try await downloader.downloadAndVerifyPart(
                artifact: artifact, part: part, workspaceURL: workspace, progress: { _ in }
            )
            return Observation(beganCancelled: beganCancelled, returnedURL: url,
                               cancelledError: false, error: nil)
        } catch {
            return Observation(beganCancelled: beganCancelled, returnedURL: nil,
                               cancelledError: (error as? OtzariaSearchArtifactError) == .cancelled,
                               error: String(describing: error))
        }
    }

    private static func cancelledAttempt(
        downloader: OtzariaSearchArtifactDownloader,
        artifact: OtzariaResolvedSearchArtifact,
        part: OtzariaSearchArtifactManifest.Part,
        workspace: URL
    ) async -> Observation {
        let gate = StartGate()
        let task = Task {
            await gate.wait()
            return await attempt(downloader: downloader, artifact: artifact,
                                 part: part, workspace: workspace)
        }
        // A gate makes cancellation deterministic, before the public method starts
        // checking the complete cache. No sleeps or scheduler timing assumptions.
        task.cancel()
        await gate.release()
        return await task.value
    }

    private static func fixture(
        bytes: Data, workspace: URL
    ) -> (OtzariaResolvedSearchArtifact, OtzariaSearchArtifactManifest.Part, URL) {
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let part = OtzariaSearchArtifactManifest.Part(
            assetName: "fixture.part", packagedBytes: Int64(bytes.count), sha256: digest,
            destinationPath: "index.bin", destinationOffset: 0,
            uncompressedBytes: Int64(bytes.count), compression: "none"
        )
        let manifest = OtzariaSearchArtifactManifest(
            formatVersion: 1, artifactIdentity: "downloader-regression",
            sourceDatabase: .init(repository: "fixture", releaseTag: "fixture", releaseID: 1,
                                  assetID: 1, assetName: "fixture.db", sourceAssetDigest: digest,
                                  compressedBytes: 1, databaseBytes: 1, databaseSHA256: digest,
                                  bookCount: 1, documentCount: 1),
            lexicalEngine: .init(repository: "fixture", commit: "fixture", engineVersion: "1",
                                 indexSchemaVersion: 1, defaultGenerationOrder: 1,
                                 tantivyVersion: "fixture", adapterVersion: "fixture",
                                 semanticSidecarRevision: "fixture"),
            resources: [:],
            lexicalArtifact: .init(documentCount: 1, sourceCount: 1, catalogueHash: digest,
                                   extractedBytes: Int64(bytes.count), packagedBytes: Int64(bytes.count),
                                   fileCount: 1, segmentsBeforeOptimize: 1, segmentsAfterOptimize: 1,
                                   parts: [part]),
            semantic: nil
        )
        // The only remote URL is an absent local file. Healthy cache and cancelled
        // paths never need it; a corrupt-cache retry fails without external traffic.
        let artifact = OtzariaResolvedSearchArtifact(
            releaseID: 1, releaseTag: "fixture", manifest: manifest,
            partURLs: [part.assetName: workspace.appendingPathComponent("unavailable-source")]
        )
        return (artifact, part, workspace.appendingPathComponent("\(digest).part"))
    }

    static func main() async throws {
        guard CommandLine.arguments.count == 2 else {
            fatalError("Pass a new, owned fixture directory")
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: root.path) else {
            fatalError("Fixture directory already exists")
        }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        var passed = 0
        var failed = 0
        func check(_ result: Bool, _ label: String) {
            if result { passed += 1 } else { failed += 1 }
            print("\(result ? "PASS" : "FAIL") \(label)")
        }
        func inode(_ url: URL) -> NSNumber? {
            (try? fm.attributesOfItem(atPath: url.path))?[.systemFileNumber] as? NSNumber
        }
        let samples: [(String, Data)] = [
            ("small-unicode", Data("תורה\nCafé 👨‍👩‍👧‍👦\n".utf8)),
            ("multiple-hash-chunks", Data(repeating: 0x5a, count: 4 * 1_024 * 1_024 + 31)),
            ("empty-part", Data())
        ]

        for (name, bytes) in samples {
            let workspace = root.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
            let (artifact, part, cache) = fixture(bytes: bytes, workspace: workspace)
            try bytes.write(to: cache)
            let originalInode = inode(cache)
            let downloader = OtzariaSearchArtifactDownloader()
            let healthy = await attempt(downloader: downloader, artifact: artifact,
                                        part: part, workspace: workspace)
            check(healthy.returnedURL == cache, "\(name): complete cache accepted")
            check((try? Data(contentsOf: cache)) == bytes, "\(name): complete cache unchanged")

            let cancelled = await cancelledAttempt(downloader: downloader, artifact: artifact,
                                                   part: part, workspace: workspace)
            check(cancelled.beganCancelled, "\(name): deterministic cancelled task entered")
            check(cancelled.cancelledError, "\(name): cancellation returned")
            check((try? Data(contentsOf: cache)) == bytes, "\(name): cancellation preserves bytes")
            check(inode(cache) == originalInode, "\(name): cancellation preserves original file")

            let resumed = await attempt(downloader: downloader, artifact: artifact,
                                        part: part, workspace: workspace)
            check(resumed.returnedURL == cache, "\(name): later retry reuses complete cache")
        }

        let bytes = Data("original complete part".utf8)
        let cacheCases: [(String, Data?)] = [("partial", Data(bytes.prefix(7))), ("missing", nil)]
        for (name, cached) in cacheCases {
            let workspace = root.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
            let (artifact, part, cache) = fixture(bytes: bytes, workspace: workspace)
            if let cached { try Data(cached).write(to: cache) }
            let result = await cancelledAttempt(downloader: OtzariaSearchArtifactDownloader(),
                                                artifact: artifact, part: part, workspace: workspace)
            check(result.beganCancelled && result.cancelledError, "\(name): cancellation returned")
            check((try? Data(contentsOf: cache)) == cached,
                  "\(name): cancellation preserves existing cache state")
        }

        let corruptWorkspace = root.appendingPathComponent("corrupt", isDirectory: true)
        try fm.createDirectory(at: corruptWorkspace, withIntermediateDirectories: true)
        let (artifact, part, corruptCache) = fixture(bytes: bytes, workspace: corruptWorkspace)
        let corrupt = Data(repeating: 0xff, count: bytes.count)
        try corrupt.write(to: corruptCache)
        let rejected = await attempt(downloader: OtzariaSearchArtifactDownloader(),
                                     artifact: artifact, part: part, workspace: corruptWorkspace)
        check(rejected.returnedURL == nil && rejected.error != nil,
              "digest mismatch: corrupt complete cache rejected")
        check(!rejected.cancelledError, "digest mismatch: ordinary retry failure remains distinct")
        check(!fm.fileExists(atPath: corruptCache.path), "digest mismatch: invalid cache removed")

        print("RESULT \(passed) PASS \(failed) FAIL")
        if failed != 0 { exit(1) }
    }
}
