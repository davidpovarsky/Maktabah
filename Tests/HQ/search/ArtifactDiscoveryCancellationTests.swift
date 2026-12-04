import Foundation

// Ancillary boundary only: the production logger writes a shared Documents log.
// Keep the complete original release client, policy, and all models unchanged.
enum OtzariaIndexFileLogger {
    static func log(_ message: String) {}
    static func logError(_ message: String, error: Error) {}
}

private actor Gate {
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if opened { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func open() {
        opened = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

private actor Probe {
    private var urls: [URL] = []
    func record(_ url: URL) { urls.append(url) }
    func observed() -> [URL] { urls }
}

private struct Fixture: Sendable {
    let manifest: OtzariaSearchArtifactManifest
    let database: OtzariaDatabaseInstallationManifest
    let build: OtzariaSearchEngineBuildInfo
    let valid: Data
    let incompatible: Data
    let manifestURLs: [URL]

    init() throws {
        let hash = String(repeating: "a", count: 64)
        let release = OtzariaLibraryRelease(id: 42, tag: "fixture-v40", asset: .init(
            id: 7, name: "seforim.db.zst", downloadURL: URL(string: "https://discovery-test.invalid/db")!,
            compressedSize: 8, digest: "sha256:" + hash, updatedAt: nil))
        database = OtzariaDatabaseInstallationManifest(release: release, databaseFileSize: 16)
        let engine = OtzariaSearchArtifactManifest.LexicalEngine(
            repository: "fixture/original-engine", commit: String(repeating: "1", count: 40),
            engineVersion: "0.1.0", indexSchemaVersion: 4, defaultGenerationOrder: 5,
            tantivyVersion: "0.26.1", adapterVersion: "0.1.0", semanticSidecarRevision: "fixture")
        manifest = OtzariaSearchArtifactManifest(formatVersion: 1, artifactIdentity: "controlled-fixture",
            sourceDatabase: .init(repository: OtzariaLibraryRelease.repository,
                releaseTag: release.tag, releaseID: release.id, assetID: release.asset.id,
                assetName: release.asset.name, sourceAssetDigest: release.asset.digest!,
                compressedBytes: 8, databaseBytes: 16, databaseSHA256: hash, bookCount: 1, documentCount: 1),
            lexicalEngine: engine, resources: [:],
            lexicalArtifact: .init(documentCount: 1, sourceCount: 1, catalogueHash: hash,
                extractedBytes: 16, packagedBytes: 8, fileCount: 1,
                segmentsBeforeOptimize: 1, segmentsAfterOptimize: 1,
                parts: [.init(assetName: "part-000.zst", packagedBytes: 8, sha256: hash,
                    destinationPath: "segment.idx", destinationOffset: 0,
                    uncompressedBytes: 16, compression: "zstd")]), semantic: nil)
        build = OtzariaSearchEngineBuildInfo(upstreamRepository: engine.repository,
            upstreamBranch: "fixture", upstreamCommit: engine.commit, engineVersion: engine.engineVersion,
            indexSchemaVersion: engine.indexSchemaVersion, defaultGenerationOrder: engine.defaultGenerationOrder,
            semanticEnabled: false, semanticSidecarRevision: engine.semanticSidecarRevision,
            syncedAt: "fixture", adapterVersion: engine.adapterVersion, resourceHashes: [:])
        valid = try JSONEncoder().encode(manifest)
        var object = try JSONSerialization.jsonObject(with: valid) as! [String: Any]
        var source = object["sourceDatabase"] as! [String: Any]
        source["releaseID"] = 43
        object["sourceDatabase"] = source
        incompatible = try JSONSerialization.data(withJSONObject: object)
        manifestURLs = (301...303).map {
            URL(string: "https://discovery-test.invalid/\($0)/otzaria-search-manifest.json")!
        }
    }

    func releases(omitFirstPart: Bool = false, draft: Bool = false) throws -> Data {
        let rows: [[String: Any]] = manifestURLs.enumerated().map { index, url in
            let base = url.deletingLastPathComponent()
            let names = ["otzaria-search-manifest.json"]
                + (omitFirstPart && index == 0 ? [] : ["part-000.zst"])
            return ["id": 301 + index, "tag_name": "otzaria-search-data-fixture-\(301 + index)",
                "draft": draft, "assets": names.map {
                    ["name": $0, "browser_download_url": base.appendingPathComponent($0).absoluteString]
                }]
        }
        return try JSONSerialization.data(withJSONObject: rows)
    }
}

private enum Outcome: Equatable, Sendable {
    case artifact(OtzariaResolvedSearchArtifact)
    case cancelled, unavailable
    case failure(String)

    var artifact: OtzariaResolvedSearchArtifact? {
        if case .artifact(let value) = self { return value }
        return nil
    }
    var label: String {
        switch self {
        case .artifact(let value): return "artifact \(value.releaseID)"
        case .cancelled: return "cancelled"
        case .unavailable: return "unavailable"
        case .failure(let text): return text
        }
    }
}

@main
enum ArtifactDiscoveryCancellationTests {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }

    private static func observe(_ fixture: Fixture, releases: Data,
        loader: @escaping @Sendable (URL) async throws -> Data) async -> Outcome {
        do {
            return .artifact(try await OtzariaSearchArtifactReleaseClient().matchingArtifact(
                releasesData: releases, database: fixture.database,
                databaseBytes: 16, build: fixture.build, manifestLoader: loader))
        } catch is CancellationError { return .cancelled }
        catch let error as URLError where error.code == .cancelled { return .cancelled }
        catch OtzariaSearchArtifactError.cancelled { return .cancelled }
        catch OtzariaSearchArtifactError.unavailable { return .unavailable }
        catch { return .failure(String(describing: error)) }
    }

    @MainActor static func main() async throws {
        var checks: [Check] = []
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            checks.append(Check(name: name, passed: passed, detail: detail))
        }
        let fixture = try Fixture()
        let releases = try fixture.releases()
        check("original registry uses production identity", OtzariaDataProfileRegistry.activeProfileID == "production")
        try OtzariaSearchArtifactPolicy.validate(fixture.manifest, database: fixture.database,
                                                databaseBytes: 16, build: fixture.build)
        check("constructed fixture passes the complete original policy", true)

        // Preserve ordinary discovery and genuine per-candidate fallback.
        for scenario in ["valid", "incompatible", "malformed", "transport-error", "missing-part"] {
            let probe = Probe()
            let data = try fixture.releases(omitFirstPart: scenario == "missing-part")
            let result = await observe(fixture, releases: data) { url in
                await probe.record(url)
                if url == fixture.manifestURLs[0] {
                    switch scenario {
                    case "incompatible": return fixture.incompatible
                    case "malformed": return Data("{}".utf8)
                    case "transport-error": throw URLError(.timedOut)
                    default: break
                    }
                }
                return fixture.valid
            }
            let index = scenario == "valid" ? 0 : 1
            check("\(scenario) keeps the correct release", result.artifact?.releaseID == Int64(301 + index), result.label)
            check("\(scenario) preserves original manifest", result.artifact?.manifest == fixture.manifest)
            check("\(scenario) binds part URL to chosen release",
                  result.artifact?.partURLs["part-000.zst"] == fixture.manifestURLs[index]
                    .deletingLastPathComponent().appendingPathComponent("part-000.zst"))
            check("\(scenario) probes exactly the expected candidates",
                  await probe.observed() == Array(fixture.manifestURLs.prefix(index + 1)))
        }
        for draft in [false, true] {
            let probe = Probe()
            let result = await observe(fixture, releases: try fixture.releases(draft: draft)) { url in
                await probe.record(url)
                return fixture.incompatible
            }
            check("all rejected/draft=\(draft) remains unavailable", result == .unavailable, result.label)
            check("all rejected/draft=\(draft) preserves probe policy",
                  await probe.observed() == (draft ? [] : fixture.manifestURLs))
        }

        for data in [releases, Data("[]".utf8), Data("not JSON".utf8)] {
            let start = Gate(), probe = Probe()
            let task = Task {
                await start.wait()
                return await observe(fixture, releases: data) { url in
                    await probe.record(url)
                    return fixture.valid
                }
            }
            task.cancel()
            await start.open()
            let result = await task.value
            check("pre-cancelled discovery (\(data.count) bytes) reports cancellation", result == .cancelled, result.label)
            check("pre-cancelled discovery (\(data.count) bytes) starts no manifest probe", await probe.observed().isEmpty)
        }

        for cancellation in ["task-error", "URL-cancelled", "artifact-cancelled"] {
            let probe = Probe()
            let result = await observe(fixture, releases: releases) { url in
                await probe.record(url)
                if url == fixture.manifestURLs[0] {
                    switch cancellation {
                    case "task-error": throw CancellationError()
                    case "URL-cancelled": throw URLError(.cancelled)
                    default: throw OtzariaSearchArtifactError.cancelled
                    }
                }
                return fixture.valid
            }
            check("loader \(cancellation) is not swallowed", result == .cancelled, result.label)
            check("loader \(cancellation) does not probe another release", await probe.observed() == [fixture.manifestURLs[0]])
        }

        for reply in ["valid", "malformed", "incompatible", "transport-error", "second-candidate"] {
            let entered = Gate(), finish = Gate(), probe = Probe()
            let blockedIndex = reply == "second-candidate" ? 1 : 0
            let task = Task {
                await observe(fixture, releases: releases) { url in
                    await probe.record(url)
                    if reply == "second-candidate", url == fixture.manifestURLs[0] {
                        return fixture.incompatible
                    }
                    if url == fixture.manifestURLs[blockedIndex] {
                        await entered.open()
                        await finish.wait()
                        switch reply {
                        case "malformed": return Data("{}".utf8)
                        case "incompatible": return fixture.incompatible
                        case "transport-error": throw URLError(.timedOut)
                        default: break
                        }
                    }
                    return fixture.valid
                }
            }
            await entered.wait()
            task.cancel()
            await finish.open()
            let result = await task.value
            check("cancel during awaited \(reply) reply prevents publication", result == .cancelled, result.label)
            check("cancel during awaited \(reply) reply prevents further probes",
                  await probe.observed() == Array(fixture.manifestURLs.prefix(blockedIndex + 1)))
        }

        let failed = checks.filter { !$0.passed }.count
        let data = try JSONSerialization.data(withJSONObject: [
            "passed": checks.count - failed, "failed": failed,
            "boundary": "Whole original client/policy/models; controlled existing manifestLoader and no-op ancillary logger; no network, corpus or UI claim",
            "checks": try JSONSerialization.jsonObject(with: JSONEncoder().encode(checks))
        ], options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
        if failed != 0 { exit(1) }
    }
}
