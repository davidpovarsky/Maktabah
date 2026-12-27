import Foundation

enum ZayitSearchDataValidator {
    static let currentIndexSchemaVersion = 3

    // Keep the original package metadata ceiling for manually selected indexes too.
    private static let maximumMetadataBytes = 16 * 1_024 * 1_024

    private struct IndexMetadata: Decodable {
        let schemaVersion: UInt32 // Match the native IndexMetadataAdmission range.
        enum CodingKeys: String, CodingKey { case schemaVersion = "schema_version" }
    }

    static func managedPaths(
        seforimDB: URL,
        lexicalDB: URL,
        indexDirectory: URL
    ) throws -> ZayitSearchDataPaths {
        try validate(seforim: seforimDB, lexical: lexicalDB, index: indexDirectory)
    }

    static func paths(in folder: URL, existingSeforimDB: URL? = nil) throws -> ZayitSearchDataPaths {
        let seforim = existingSeforimDB ?? folder.appendingPathComponent("seforim.db", isDirectory: false)
        let lexical = folder.appendingPathComponent("lexical.db", isDirectory: false)
        let index = folder.appendingPathComponent("zayit-search-index", isDirectory: true)
        return try validate(seforim: seforim, lexical: lexical, index: index)
    }

    private static func validate(seforim: URL, lexical: URL, index: URL) throws -> ZayitSearchDataPaths {
        let fm = FileManager.default
        let metadata = index.appendingPathComponent("zayit-index-metadata.json", isDirectory: false)

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: seforim.path) else { throw Error.missing("seforim.db") }
        guard fm.fileExists(atPath: lexical.path) else { throw Error.missing("lexical.db") }
        guard fm.fileExists(atPath: index.path, isDirectory: &isDir), isDir.boolValue else {
            throw Error.missing("zayit-search-index/")
        }
        guard fm.fileExists(atPath: metadata.path) else {
            throw Error.missing("zayit-search-index/zayit-index-metadata.json")
        }
        let metadataData = try readMetadata(metadata)
        guard let decoded = try? JSONDecoder().decode(IndexMetadata.self, from: metadataData) else {
            throw Error.damagedIndex
        }
        guard decoded.schemaVersion == currentIndexSchemaVersion else {
            throw Error.incompatibleIndex
        }
        return .init(seforimDb: seforim.path, lexicalDb: lexical.path, indexDir: index.path)
    }

    private static func readMetadata(_ url: URL) throws -> Data {
        // Preserve the original folder reader's support for a file alias.
        let target = url.resolvingSymlinksInPath()
        let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber,
              size.uint64Value <= UInt64(maximumMetadataBytes) else {
            throw Error.damagedIndex
        }
        let handle = try FileHandle(forReadingFrom: target)
        defer { try? handle.close() }
        let expectedBytes = try handle.seekToEnd()
        guard expectedBytes == size.uint64Value,
              expectedBytes <= UInt64(maximumMetadataBytes) else {
            throw Error.damagedIndex
        }
        try handle.seek(toOffset: 0)
        guard let data = try handle.read(upToCount: maximumMetadataBytes + 1),
              data.count == Int(expectedBytes), data.count <= maximumMetadataBytes,
              try handle.seekToEnd() == expectedBytes else {
            throw Error.damagedIndex
        }
        return data
    }

    enum Error: LocalizedError {
        case missing(String)
        case incompatibleIndex
        case damagedIndex
        var errorDescription: String? {
            switch self {
            case let .missing(value):
                return "Missing required item: \(value)"
            case .incompatibleIndex, .damagedIndex:
                return NSLocalizedString("This search index is out of date. Download the latest index or import an updated package.", comment: "Search index requires the current normalization contract")
            }
        }
    }
}
