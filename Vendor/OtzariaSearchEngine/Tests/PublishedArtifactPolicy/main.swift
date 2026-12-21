import Foundation

// Runs the app's own admission rules on real package manifests. Compile it
// with Scripts/check-search-artifact-policy.sh, which adds the app sources.

struct Failure: Error, CustomStringConvertible {
    let description: String
}

func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw Failure(description: message) }
}

func rejects(_ body: () throws -> Void) -> Bool {
    do { try body(); return false } catch { return true }
}

struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let id: Int64
        let name: String
        let size: Int64
        let digest: String?
        let browser_download_url: URL

        var model: OtzariaLibraryRelease.Asset {
            .init(id: id, name: name, downloadURL: browser_download_url,
                  compressedSize: size, digest: digest, updatedAt: nil)
        }
    }

    let id: Int64
    let tag_name: String
    let assets: [Asset]
}

struct ArchivePlan: Decodable {
    struct Part: Decodable { let name: String }
    let archive: String
    let size: Int64
    let sha256: String
    let parts: [Part]
}

struct BuildReport: Decodable {
    let engine: OtzariaSearchEngineBuildInfo
}

var options: [String: String] = [:]
var remaining = CommandLine.arguments.dropFirst()
while let name = remaining.popFirst() {
    guard name.hasPrefix("--"), let value = remaining.popFirst() else {
        throw Failure(description: "unexpected argument \(name)")
    }
    options[String(name.dropFirst(2))] = value
}

func option(_ name: String) throws -> String {
    guard let value = options[name] else { throw Failure(description: "--\(name) is required") }
    return value
}

func decode<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(contentsOf: URL(fileURLWithPath: path)))
}

// The installation record the app writes for this official library release.
let release = try decode(GitHubRelease.self, option("release"))
let planData = try Data(contentsOf: URL(fileURLWithPath: option("library-manifest")))
let plan = try JSONDecoder().decode(ArchivePlan.self, from: planData)
func asset(_ name: String) throws -> OtzariaLibraryRelease.Asset {
    guard let found = release.assets.first(where: { $0.name == name }) else {
        throw Failure(description: "the library release has no asset \(name)")
    }
    return found.model
}
let remote = try asset(plan.archive + ".manifest.json")
try require(Int64(planData.count) == remote.compressedSize, "library manifest size differs")
let library = OtzariaLibraryRelease(
    id: release.id, tag: release.tag_name, asset: remote,
    multipart: .init(manifest: remote, archiveName: plan.archive, compressedSize: plan.size,
                     digest: "sha256:" + plan.sha256, parts: try plan.parts.map { try asset($0.name) })
)
let databaseSHA256 = try option("database-sha256")
guard let databaseBytes = Int64(try option("database-bytes")) else {
    throw Failure(description: "--database-bytes must be a number")
}
let database = OtzariaDatabaseInstallationManifest(release: library, databaseFileSize: databaseBytes)
try require(database.hasValidProductionArchiveIdentity, "invalid library archive identity")
print("library \(release.tag_name): installation identity accepted")

if let path = options["otzaria-manifest"] {
    let manifest = try decode(OtzariaSearchArtifactManifest.self, path)
    let build = try decode(BuildReport.self, option("build-report")).engine
    func validate(_ bytes: Int64, _ installed: OtzariaDatabaseInstallationManifest) throws {
        try OtzariaSearchArtifactPolicy.validate(
            manifest, database: installed, databaseBytes: bytes, build: build
        )
    }
    try validate(databaseBytes, database)
    try require(manifest.sourceDatabase.databaseSHA256 == databaseSHA256, "database SHA-256 differs")
    let other = OtzariaDatabaseInstallationManifest(release: library, databaseFileSize: databaseBytes + 1)
    try require(rejects { try validate(databaseBytes + 1, other) }, "a different database was accepted")

    let fingerprint = OtzariaIndexFingerprint(
        databasePath: "/seforim.db", fileSize: UInt64(databaseBytes), modificationTime: 0
    )
    let identity = try OtzariaSearchArtifactPolicy.artifactProducerIdentity(
        manifest: manifest, database: fingerprint, requiredResourceNames: Set(build.resourceHashes.keys)
    )
    try require(
        OtzariaSearchArtifactPolicy.managedIdentityMatchesCanonicalData(
            identity, currentDatabase: fingerprint, build: build, trustedManifest: manifest
        ),
        "the installed index identity would not be readable"
    )
    print("otzaria \(manifest.artifactIdentity.prefix(12)): accepted by OtzariaSearchArtifactPolicy")

    if options["discover"] == "true" {
        let found = try await OtzariaSearchArtifactReleaseClient().matchingArtifact(
            database: database, databaseBytes: databaseBytes, build: build
        )
        try require(found.manifest == manifest, "discovery selected \(found.releaseTag) instead")
        print("otzaria discovery: \(found.releaseTag) with \(found.partURLs.count) parts")
    }
}

if let path = options["zayit-manifest"] {
    let manifest = try decode(ZayitSearchArtifactManifest.self, path)
    func validate(_ sha256: String) throws {
        try ZayitSearchArtifactValidation.validateDatabaseIdentity(
            manifest, installed: database, canonicalSHA256: sha256
        )
    }
    try validate(databaseSHA256)
    try require(rejects { try validate(String(repeating: "0", count: 64)) }, "a different database was accepted")
    if let index = options["zayit-index"] {
        try ZayitSearchArtifactValidation.validate(URL(fileURLWithPath: index), manifest: manifest)
        print("zayit \(manifest.artifactIdentity.prefix(12)): installed files accepted")
    }
    print("zayit \(manifest.artifactIdentity.prefix(12)): accepted by ZayitSearchArtifactValidation")
}
