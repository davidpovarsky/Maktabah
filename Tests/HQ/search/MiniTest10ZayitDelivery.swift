// Compile with OtzariaDataProfile.swift and OtzariaDataProfileRegistry.swift.
// Pass the bundled miniTest10.profile.json as the first argument.
import Foundation

@main
struct MiniTest10ZayitDelivery {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let profile = try JSONDecoder().decode(OtzariaDataProfile.self, from: data)
        try profile.validate()
        let base = "https://github.com/davidpovarsky/Maktabah/releases/download/otzaria-miniTest10-v6"
        precondition(profile.databaseDownloadURL.absoluteString == "\(base)/miniTest10-seforim.db.zst")
        precondition(profile.otzariaManifestURL.absoluteString == "\(base)/otzaria-search-manifest.json")
        let expected = "\(base)-zayit-schema3/zayit-search-manifest.json"
        guard profile.zayitManifestURL.absoluteString == expected else {
            print("Unexpected Zayit manifest: \(profile.zayitManifestURL)")
            exit(1)
        }
        print("PASS: independent schema 3 release and original v6 database/search URLs")
    }
}
