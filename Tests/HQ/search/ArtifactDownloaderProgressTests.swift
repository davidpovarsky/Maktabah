import CryptoKit
import Foundation

@main
enum ArtifactDownloaderProgressTests {
    private struct ProgressEvent: Sendable {
        let completed: Int64
        let total: Int64
    }

    private final class ProgressLog: @unchecked Sendable {
        private let lock = NSLock()
        private var events: [ProgressEvent] = []

        func append(completed: Int64, total: Int64) {
            lock.lock()
            defer { lock.unlock() }
            events.append(ProgressEvent(completed: completed, total: total))
        }

        func snapshot() -> [ProgressEvent] {
            lock.lock()
            defer { lock.unlock() }
            return events
        }
    }

    private enum Cache {
        case missing, valid, corrupt, partial(Int), oversized
    }

    private static func manifest(
        parts: [OtzariaSearchArtifactManifest.Part]
    ) -> OtzariaSearchArtifactManifest {
        let digest = String(repeating: "0", count: 64)
        let bytes = parts.reduce(Int64(0)) { $0 + $1.packagedBytes }
        return OtzariaSearchArtifactManifest(
            formatVersion: 1, artifactIdentity: "downloader-progress-regression",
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
                                   extractedBytes: bytes, packagedBytes: bytes, fileCount: parts.count,
                                   segmentsBeforeOptimize: 1, segmentsAfterOptimize: 1, parts: parts),
            semantic: nil
        )
    }

    static func main() async throws {
        guard CommandLine.arguments.count == 3,
              let baseURL = URL(string: CommandLine.arguments[2]),
              baseURL.scheme == "http", baseURL.host == "127.0.0.1" else {
            fatalError("Pass a new owned fixture directory and the loopback fixture URL")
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
        func check(_ condition: Bool, _ label: String) {
            if condition { passed += 1 } else { failed += 1 }
            print("\(condition ? "PASS" : "FAIL") \(label)")
        }
        func inode(_ url: URL) -> NSNumber? {
            (try? fm.attributesOfItem(atPath: url.path))?[.systemFileNumber] as? NSNumber
        }
        let payloads = [Data(repeating: 0x41, count: 32_768),
                        Data(repeating: 0x42, count: 65_536)]
        let names = ["a.part", "b.part"]
        let scenarios: [(String, [Cache])] = [
            ("bad-full-cache", [.corrupt]),
            ("mixed-caches", [.valid, .corrupt]),
            ("partial-resume", [.partial(12_345), .valid]),
            ("fresh-download", [.missing, .missing]),
            ("all-cached", [.valid, .valid]),
            ("oversized-cache", [.oversized])
        ]

        for (name, caches) in scenarios {
            let workspace = root.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
            var parts: [OtzariaSearchArtifactManifest.Part] = []
            var expectedURLs: [String: URL] = [:]
            var remoteURLs: [String: URL] = [:]
            var preservedInodes: [String: NSNumber] = [:]
            for (index, cache) in caches.enumerated() {
                let payload = payloads[index]
                let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
                let part = OtzariaSearchArtifactManifest.Part(
                    assetName: names[index], packagedBytes: Int64(payload.count), sha256: digest,
                    destinationPath: names[index], destinationOffset: 0,
                    uncompressedBytes: Int64(payload.count), compression: "none"
                )
                parts.append(part)
                let localURL = workspace.appendingPathComponent("\(digest).part")
                expectedURLs[part.assetName] = localURL
                remoteURLs[part.assetName] = baseURL.appendingPathComponent(name)
                    .appendingPathComponent(part.assetName)
                switch cache {
                case .missing:
                    break
                case .valid:
                    try payload.write(to: localURL)
                    preservedInodes[part.assetName] = inode(localURL)
                case .corrupt:
                    try Data(repeating: 0xff, count: payload.count).write(to: localURL)
                case .partial(let count):
                    try Data(payload.prefix(count)).write(to: localURL)
                    preservedInodes[part.assetName] = inode(localURL)
                case .oversized:
                    try (payload + Data(repeating: 0xff, count: 9)).write(to: localURL)
                }
            }
            let artifact = OtzariaResolvedSearchArtifact(
                releaseID: 1, releaseTag: "fixture", manifest: manifest(parts: parts),
                partURLs: remoteURLs
            )
            let log = ProgressLog()
            let result = try await OtzariaSearchArtifactDownloader().downloadAndVerify(
                artifact: artifact, workspaceURL: workspace
            ) { completed, total in
                log.append(completed: completed, total: total)
            }
            let events = log.snapshot()
            let total = artifact.manifest.lexicalArtifact.packagedBytes
            check(result == expectedURLs, "\(name): original API returned all verified parts")
            check(parts.enumerated().allSatisfy { index, part in
                (try? Data(contentsOf: expectedURLs[part.assetName]!)) == payloads[index]
            }, "\(name): downloaded and cached bytes equal the expected payload")
            check(!events.isEmpty, "\(name): progress was observed")
            check(events.allSatisfy { $0.total == total }, "\(name): declared total remains stable")
            check(events.allSatisfy { $0.completed >= 0 && $0.completed <= total },
                  "\(name): every progress callback remains within the total")
            check(events.last?.completed == total, "\(name): final progress equals the total")
            if !preservedInodes.isEmpty {
                check(preservedInodes.allSatisfy { asset, original in
                    inode(expectedURLs[asset]!) == original
                }, "\(name): healthy and resumable files retain their inodes")
            }
            print("TRACE \(name) callbacks=\(events.count) maximum=\(events.map(\.completed).max() ?? -1) final=\(events.last?.completed ?? -1) total=\(total)")
        }
        print("RESULT \(passed) PASS \(failed) FAIL")
        if failed != 0 { exit(1) }
    }
}
