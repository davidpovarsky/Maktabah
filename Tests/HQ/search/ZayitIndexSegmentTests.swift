import Foundation

@main
struct ZayitIndexSegmentTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let meta = root.appendingPathComponent("meta.json")
        let first = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
        let second = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        let valid = #"{"schema":[{"name":"text"}],"segments":[{"segment_id":"\#(first)","max_doc":1   },{"segment_id":"\#(second)","max_doc":9}]}"#
        let metadata = #"{"schema_version":3,"database_sha256":"test","index_documents":10}"#
        try Data(metadata.utf8).write(to: root.appendingPathComponent("zayit-index-metadata.json"))
        func part(_ name: String, _ text: String) -> ZayitSearchArtifactManifest.Part {
            .init(assetName: name, packagedBytes: 1, sha256: "test", destinationPath: name,
                  destinationOffset: 0, uncompressedBytes: Int64(text.utf8.count), compression: "zstd")
        }
        let manifest = ZayitSearchArtifactManifest(
            manifestSchemaVersion: 1, artifactIdentity: "test", component: "zayitIndex", version: "test",
            requiredDatabase: .init(releaseTag: "test", compressedAssetSHA256: "test", canonicalSHA256: "test", bytes: 1),
            engine: .init(indexSchemaVersion: 3, builderVersion: "test", builderCommit: "test",
                          upstreamCommit: "test", tantivyVersion: "0.22"),
            counts: .init(books: 2, lines: 8, documents: 10, splitLines: 0),
            stableBookIdentity: .init(field: "test", fallback: "test"),
            sharedLexicalDatabase: .init(version: "test", sha256: "test", bytes: 1),
            extractedBytes: Int64(valid.utf8.count + metadata.utf8.count), packagedBytes: 2,
            parts: [part("meta.json", valid), part("zayit-index-metadata.json", metadata)])
        try Data(valid.utf8).write(to: meta)
        try ZayitSearchArtifactValidation.validate(root, manifest: manifest)

        // A stale file left on disk cannot substitute for a declared package part.
        let encoded = String(decoding: try JSONEncoder().encode(manifest), as: UTF8.self)
        for name in ["meta.json", "zayit-index-metadata.json"] {
            let renamed = "other-" + name
            try fm.copyItem(at: root.appendingPathComponent(name), to: root.appendingPathComponent(renamed))
            let altered = encoded.replacingOccurrences(of: name, with: renamed)
            let incomplete = try JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: Data(altered.utf8))
            do {
                try ZayitSearchArtifactValidation.validate(root, manifest: incomplete)
                print("FAIL trusted undeclared " + name)
                exit(1)
            } catch ZayitSearchDistributionError.validationFailed {}
        }

        // Keep both file sizes and the package counts unchanged.
        var accepted = 0
        for damaged in [valid.replacingOccurrences(of: ":9", with: ":0"),
                        valid.replacingOccurrences(of: second, with: first),
                        valid.replacingOccurrences(of: second, with: first.uppercased()),
                        valid.replacingOccurrences(of: "1   ", with: "true")] {
            try Data(damaged.utf8).write(to: meta)
            do {
                try ZayitSearchArtifactValidation.validate(root, manifest: manifest)
                accepted += 1
            } catch ZayitSearchDistributionError.validationFailed {}
        }
        guard accepted == 0 else { print("FAIL accepted \(accepted) damaged segment lists"); exit(1) }
        print("PASS distinct complete segments required")
    }
}
