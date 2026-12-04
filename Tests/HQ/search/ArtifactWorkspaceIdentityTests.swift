import Foundation

// Compile this file with the complete original artifact Policy, Manifest,
// SearchModels/Mode, DatabaseDownloadModels and DataProfile/Registry sources.
// Run with -OtzariaDataProfile production. No filesystem or network is used.
private struct WorkspaceIdentityFixture {
    let manifest: OtzariaSearchArtifactManifest
    let database: OtzariaDatabaseInstallationManifest
    let build: OtzariaSearchEngineBuildInfo

    init() {
        let hash = String(repeating: "a", count: 64)
        let release = OtzariaLibraryRelease(id: 42, tag: "fixture-v40", asset: .init(
            id: 7, name: "seforim.db.zst",
            downloadURL: URL(string: "https://workspace-identity.invalid/db")!,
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
                compressedBytes: 8, databaseBytes: 16, databaseSHA256: hash,
                bookCount: 1, documentCount: 1),
            lexicalEngine: engine, resources: ["required-resource": .init(version: nil, bytes: 4, sha256: hash)],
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
            syncedAt: "fixture", adapterVersion: engine.adapterVersion,
            resourceHashes: ["required-resource": hash])
    }

    func changed(_ edit: (inout [String: Any]) -> Void) throws -> OtzariaSearchArtifactManifest {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as! [String: Any]
        edit(&object)
        return try JSONDecoder().decode(OtzariaSearchArtifactManifest.self,
                                        from: JSONSerialization.data(withJSONObject: object))
    }

    func error(for manifest: OtzariaSearchArtifactManifest) -> OtzariaSearchArtifactError? {
        do {
            try OtzariaSearchArtifactPolicy.validate(manifest, database: database,
                                                    databaseBytes: 16, build: build)
            return nil
        } catch let error as OtzariaSearchArtifactError { return error }
        catch { return .validationFailed(String(describing: error)) }
    }
}

@main
enum ArtifactWorkspaceIdentityTests {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }

    static func main() throws {
        let fixture = WorkspaceIdentityFixture()
        var checks: [Check] = []
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            checks.append(Check(name: name, passed: passed, detail: detail))
        }
        check("original production profile selected", OtzariaDataProfileRegistry.activeProfileID == "production")
        check("complete original fixture accepted", fixture.error(for: fixture.manifest) == nil)

        let safeIdentities = [
            "controlled-fixture", "hash_with-dash.1", "package identity", " ",
            "אוצריא", "étude", "cafe\u{0301}", "📚",
            "%2F", "%2E%2E", "a%00b", "a?b#c",
            "102293b3a63c7f73fa05298457073804e57e020486753f8f6b8f7964ce29f17e",
            "f8fea8efcac5fc06b272a061b44f0e0ee66d16ae12f1e864f9510e437e929139",
        ]
        // A synthetic URL only: the test never creates this directory.
        let root = URL(fileURLWithPath: "/otzaria-policy-fixture/Downloads", isDirectory: true)
        for identity in safeIdentities {
            let manifest = try fixture.changed { $0["artifactIdentity"] = identity }
            let error = fixture.error(for: manifest)
            check("safe opaque identity accepted: \(identity.debugDescription)", error == nil,
                  String(describing: error))
            // This is the Foundation operation used by the unchanged original
            // Storage.workspaceURL; it is a URL witness, not installer execution.
            let workspace = root.appendingPathComponent(identity, isDirectory: true)
            check("safe identity remains one unchanged URL component: \(identity.debugDescription)",
                  workspace.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL
                    && workspace.lastPathComponent == identity,
                  workspace.absoluteString)
        }

        let unsafeIdentities = [
            "", ".", "..", "/", "/absolute", "../sibling", "../../outside",
            "part/..", "one/two", "a//b", "a/", "./a", "./",
            "\\", "a\\b", "..\\x", "C:foo", "scheme:thing", "a\u{0}b", "\u{0}",
        ]
        for identity in unsafeIdentities {
            let manifest = try fixture.changed { $0["artifactIdentity"] = identity }
            let error = fixture.error(for: manifest)
            check("unsafe artifact identity rejected: \(identity.debugDescription)",
                  error == .malformedManifest("invalid artifact identity"), String(describing: error))
        }

        // Independently expected paths show why an admitted empty/dot/traversal
        // identity cannot safely name a per-artifact workspace. No cleanup runs.
        for (identity, expected) in [
            ("", "/otzaria-policy-fixture/Downloads"),
            (".", "/otzaria-policy-fixture/Downloads"),
            ("..", "/otzaria-policy-fixture"),
            ("../sibling", "/otzaria-policy-fixture/sibling"),
            ("one/two", "/otzaria-policy-fixture/Downloads/one/two"),
        ] {
            let actual = root.appendingPathComponent(identity, isDirectory: true).standardizedFileURL.path
            check("Foundation workspace path witness: \(identity.debugDescription)", actual == expected, actual)
        }

        // Preserve existing independent admission gates with a safe identity.
        let badFormat = try fixture.changed { $0["formatVersion"] = 2 }
        check("format compatibility still rejects", fixture.error(for: badFormat) == .incompatible("manifest format 2"))
        let badSource = try fixture.changed {
            var source = $0["sourceDatabase"] as! [String: Any]
            source["releaseID"] = 43
            $0["sourceDatabase"] = source
        }
        check("source database identity still rejects", fixture.error(for: badSource) == .incompatible("source database identity"))
        let badResources = try fixture.changed { $0["resources"] = [:] as [String: Any] }
        check("required resource identity still rejects", fixture.error(for: badResources) == .incompatible("resource required-resource"))
        let badPath = try fixture.changed {
            var artifact = $0["lexicalArtifact"] as! [String: Any]
            var parts = artifact["parts"] as! [[String: Any]]
            parts[0]["destinationPath"] = "../segment.idx"
            artifact["parts"] = parts
            $0["lexicalArtifact"] = artifact
        }
        check("part destination safety still rejects", fixture.error(for: badPath) == .invalidPartPath("../segment.idx"))
        let badTotals = try fixture.changed {
            var artifact = $0["lexicalArtifact"] as! [String: Any]
            artifact["packagedBytes"] = 9
            $0["lexicalArtifact"] = artifact
        }
        check("artifact totals still reject", fixture.error(for: badTotals) == .malformedManifest("inconsistent lexical totals"))
        let nestedPart = try fixture.changed {
            var artifact = $0["lexicalArtifact"] as! [String: Any]
            var parts = artifact["parts"] as! [[String: Any]]
            parts[0]["destinationPath"] = "segments/nested.idx"
            artifact["parts"] = parts
            $0["lexicalArtifact"] = artifact
        }
        check("safe nested part paths remain accepted", fixture.error(for: nestedPart) == nil)

        let failed = checks.filter { !$0.passed }.count
        let data = try JSONSerialization.data(withJSONObject: [
            "passed": checks.count - failed, "failed": failed,
            "boundary": "Seven whole original production files; pure full-policy validation and Foundation URL witnesses; no filesystem, network, installer, engine or UI execution",
            "checks": try JSONSerialization.jsonObject(with: JSONEncoder().encode(checks)),
        ], options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
        if failed != 0 { exit(1) }
    }
}
