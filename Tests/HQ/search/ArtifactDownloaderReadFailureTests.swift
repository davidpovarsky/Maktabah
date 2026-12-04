import CryptoKit
import Foundation

// Execute against the complete original downloader and four original model files.
// All permission changes are limited to new disposable fixture files.
@main
enum ArtifactDownloaderReadFailureTests {
    private final class ProgressLog: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Int64] = []
        func append(_ value: Int64) {
            lock.lock(); defer { lock.unlock() }
            values.append(value)
        }
        func snapshot() -> [Int64] {
            lock.lock(); defer { lock.unlock() }
            return values
        }
    }

    private enum FixtureError: Error { case missingResult }

    private static func manifest(_ part: OtzariaSearchArtifactManifest.Part) -> OtzariaSearchArtifactManifest {
        let digest = String(repeating: "0", count: 64)
        return OtzariaSearchArtifactManifest(
            formatVersion: 1, artifactIdentity: "read-failure-regression",
            sourceDatabase: .init(repository: "fixture", releaseTag: "fixture", releaseID: 1,
                assetID: 1, assetName: "fixture.db", sourceAssetDigest: digest, compressedBytes: 1,
                databaseBytes: 1, databaseSHA256: digest, bookCount: 1, documentCount: 1),
            lexicalEngine: .init(repository: "fixture", commit: "fixture", engineVersion: "1",
                indexSchemaVersion: 1, defaultGenerationOrder: 1, tantivyVersion: "fixture",
                adapterVersion: "fixture", semanticSidecarRevision: "fixture"),
            resources: [:],
            lexicalArtifact: .init(documentCount: 1, sourceCount: 1, catalogueHash: digest,
                extractedBytes: part.packagedBytes, packagedBytes: part.packagedBytes,
                fileCount: 1, segmentsBeforeOptimize: 1, segmentsAfterOptimize: 1, parts: [part]),
            semantic: nil)
    }

    private static func download(
        _ downloader: OtzariaSearchArtifactDownloader,
        artifact: OtzariaResolvedSearchArtifact,
        part: OtzariaSearchArtifactManifest.Part,
        workspace: URL,
        allParts: Bool,
        log: ProgressLog
    ) async throws -> URL {
        if allParts {
            let result = try await downloader.downloadAndVerify(
                artifact: artifact, workspaceURL: workspace
            ) { completed, _ in log.append(completed) }
            guard let url = result[part.assetName] else { throw FixtureError.missingResult }
            return url
        }
        return try await downloader.downloadAndVerifyPart(
            artifact: artifact, part: part, workspaceURL: workspace
        ) { log.append($0) }
    }

    static func main() async throws {
        guard getuid() != 0, CommandLine.arguments.count == 3,
              let baseURL = URL(string: CommandLine.arguments[2]),
              baseURL.scheme == "http", baseURL.host == "127.0.0.1" else {
            fatalError("Run as a non-root user with a new fixture directory and owned loopback URL")
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: root.path) else { fatalError("Fixture directory exists") }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        var passed = 0, failed = 0
        func check(_ value: Bool, _ label: String) {
            if value { passed += 1 } else { failed += 1 }
            print("\(value ? "PASS" : "FAIL") \(label)")
        }
        func inode(_ url: URL) -> NSNumber? {
            (try? fm.attributesOfItem(atPath: url.path))?[.systemFileNumber] as? NSNumber
        }
        func mode(_ url: URL) -> Int? {
            ((try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions] as? NSNumber)?.intValue
        }

        let payload = Data(repeating: 0x41, count: 32_768)
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let part = OtzariaSearchArtifactManifest.Part(
            assetName: "a.part", packagedBytes: Int64(payload.count), sha256: digest,
            destinationPath: "a.part", destinationOffset: 0,
            uncompressedBytes: Int64(payload.count), compression: "none")
        func artifact(_ scenario: String) -> OtzariaResolvedSearchArtifact {
            .init(releaseID: 1, releaseTag: "fixture", manifest: manifest(part),
                  partURLs: [part.assetName: baseURL.appendingPathComponent(scenario)
                    .appendingPathComponent(part.assetName)])
        }

        for allParts in [true, false] {
            let scenario = allParts ? "unreadable-all" : "unreadable-part"
            let workspace = root.appendingPathComponent(scenario, isDirectory: true)
            try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
            let file = workspace.appendingPathComponent("\(digest).part")
            try payload.write(to: file)
            let originalInode = inode(file)
            try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)

            // Independent native FileHandle probe proves the fixture is actually
            // unreadable; the expected error is not supplied by a test double.
            var nativeError: NSError?
            do {
                let handle = try FileHandle(forReadingFrom: file)
                try handle.close()
            } catch { nativeError = error as NSError }
            check(nativeError != nil, "\(scenario): native FileHandle denies the read")
            let downloader = OtzariaSearchArtifactDownloader()
            var operationError: NSError?
            do {
                _ = try await download(downloader, artifact: artifact(scenario), part: part,
                                       workspace: workspace, allParts: allParts, log: ProgressLog())
            } catch { operationError = error as NSError }
            check(nativeError != nil && operationError?.domain == nativeError?.domain
                  && operationError?.code == nativeError?.code,
                  "\(scenario): original read error is propagated")
            check(fm.fileExists(atPath: file.path), "\(scenario): unverified cache is retained")
            check(originalInode != nil && inode(file) == originalInode,
                  "\(scenario): retained cache keeps its inode")
            check(mode(file) == 0, "\(scenario): unreadable file is not replaced")

            if fm.fileExists(atPath: file.path) {
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
            check((try? Data(contentsOf: file)) == payload,
                  "\(scenario): original bytes survive permission restoration")
            do {
                let result = try await download(downloader, artifact: artifact(scenario), part: part,
                    workspace: workspace, allParts: allParts, log: ProgressLog())
                check(result == file && (try? Data(contentsOf: result)) == payload,
                      "\(scenario): retry verifies restored original bytes")
            } catch { check(false, "\(scenario): retry after restoration failed") }
            print("TRACE \(scenario) native=\(nativeError?.domain ?? "none"):\(nativeError?.code ?? -1) operation=\(operationError?.domain ?? "none"):\(operationError?.code ?? -1)")
        }

        for scenario in ["readable-valid", "readable-corrupt", "partial-resume", "oversized"] {
            let workspace = root.appendingPathComponent(scenario, isDirectory: true)
            try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
            let file = workspace.appendingPathComponent("\(digest).part")
            switch scenario {
            case "readable-valid": try payload.write(to: file)
            case "readable-corrupt": try Data(repeating: 0xff, count: payload.count).write(to: file)
            case "partial-resume": try Data(payload.prefix(12_345)).write(to: file)
            default: try (payload + Data(repeating: 0xff, count: 9)).write(to: file)
            }
            let originalInode = inode(file)
            let log = ProgressLog()
            let result = try await download(OtzariaSearchArtifactDownloader(),
                artifact: artifact(scenario), part: part, workspace: workspace,
                allParts: true, log: log)
            check(result == file, "\(scenario): original API returns the verified part")
            check((try? Data(contentsOf: file)) == payload, "\(scenario): final payload is exact")
            let progress = log.snapshot()
            check(!progress.isEmpty && progress.allSatisfy { $0 >= 0 && $0 <= part.packagedBytes }
                  && progress.last == part.packagedBytes, "\(scenario): bounded progress reaches total")
            if scenario == "readable-valid" || scenario == "partial-resume" {
                check(originalInode != nil && inode(file) == originalInode,
                      "\(scenario): healthy or resumable inode survives")
            }
        }

        let workspace = root.appendingPathComponent("cancelled", isDirectory: true)
        try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
        let file = workspace.appendingPathComponent("\(digest).part")
        try payload.write(to: file)
        let originalInode = inode(file)
        let cancelledArtifact = artifact("cancelled")
        let task = Task.detached {
            while !Task.isCancelled { await Task.yield() }
            do {
                _ = try await OtzariaSearchArtifactDownloader().downloadAndVerifyPart(
                    artifact: cancelledArtifact, part: part, workspaceURL: workspace
                ) { _ in }
                return false
            } catch OtzariaSearchArtifactError.cancelled { return true }
            catch { return false }
        }
        task.cancel()
        check(await task.value, "cancelled: cancellation remains distinct from corrupt data")
        check((try? Data(contentsOf: file)) == payload, "cancelled: complete bytes remain")
        check(originalInode != nil && inode(file) == originalInode, "cancelled: inode remains")

        print("RESULT \(passed) PASS \(failed) FAIL")
        if failed != 0 {
            try fm.removeItem(at: root)
            exit(1)
        }
    }
}
