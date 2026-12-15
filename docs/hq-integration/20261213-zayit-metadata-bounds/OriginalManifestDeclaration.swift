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

