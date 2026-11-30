import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum BackgroundSharedStorageError: Error, Sendable, Equatable {
    case ownerPreparationRequired, conflictingDirectories, unsafePath, differentVolume, invalidRecord, operationFailed
}

/// A storage-owner utility, not a second library store. The caller holds its
/// original cross-process lock. No corpus bytes are copied or merged.
public enum BackgroundSharedDirectoryMigration {
    private struct Receipt: Codable {
        let version: Int
        let state: String
        let directory: String
    }

    public static func prepare(legacy: URL, shared: URL, receipt: URL, mayMigrate: Bool) throws -> URL {
        let files = FileManager.default
        if !mayMigrate {
            guard let data = try? smallData(at: receipt),
                  let record = try? JSONDecoder().decode(Receipt.self, from: data),
                  record.version == 1, record.state == "ready",
                  record.directory == shared.standardizedFileURL.path else {
                throw BackgroundSharedStorageError.ownerPreparationRequired
            }
            try requireDirectory(shared)
            return shared
        }
        guard legacy.standardizedFileURL != shared.standardizedFileURL,
              !shared.standardizedFileURL.path.hasPrefix(legacy.standardizedFileURL.path + "/"),
              !legacy.standardizedFileURL.path.hasPrefix(shared.standardizedFileURL.path + "/") else {
            throw BackgroundSharedStorageError.unsafePath
        }
        try files.createDirectory(at: receipt.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writeReceipt(state: "preparing", shared: shared, at: receipt)
        do {
            let hasLegacy = files.fileExists(atPath: legacy.path)
            let hasShared = files.fileExists(atPath: shared.path)
            if hasLegacy {
                try requireDirectory(legacy)
                if hasShared {
                    try requireDirectory(shared)
                    guard try files.contentsOfDirectory(atPath: shared.path).isEmpty else {
                        throw BackgroundSharedStorageError.conflictingDirectories
                    }
                }
                try files.createDirectory(at: shared.deletingLastPathComponent(), withIntermediateDirectories: true)
                let sourceVolume = try files.attributesOfItem(atPath: legacy.path)[.systemNumber] as? NSNumber
                let targetVolume = try files.attributesOfItem(atPath: shared.deletingLastPathComponent().path)[.systemNumber] as? NSNumber
                guard let sourceVolume, let targetVolume, sourceVolume == targetVolume else {
                    throw BackgroundSharedStorageError.differentVolume
                }
                #if canImport(Darwin) || canImport(Glibc)
                guard rename(legacy.path, shared.path) == 0 else { throw BackgroundSharedStorageError.operationFailed }
                #else
                // FileManager moves within the already-proven same volume.
                if hasShared { try files.removeItem(at: shared) } // verified empty
                try files.moveItem(at: legacy, to: shared)
                #endif
            } else if hasShared {
                // Recovery when the original atomic rename succeeded and the
                // process ended before publishing the ready receipt.
                try requireDirectory(shared)
            } else {
                try files.createDirectory(at: shared, withIntermediateDirectories: true)
            }
            try writeReceipt(state: "ready", shared: shared, at: receipt)
            return shared
        } catch {
            try? writeReceipt(state: "blocked", shared: shared, at: receipt)
            throw error
        }
    }

    private static func requireDirectory(_ url: URL) throws {
        // AppGroup paths may have OS-owned aliases such as /var. The source
        // directory itself must be a real directory, never a symbolic link.
        guard try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeDirectory else {
            throw BackgroundSharedStorageError.unsafePath
        }
    }

    private static func writeReceipt(state: String, shared: URL, at url: URL) throws {
        let record = Receipt(version: 1, state: state, directory: shared.standardizedFileURL.path)
        try JSONEncoder().encode(record).write(to: url, options: .atomic)
    }

    private static func smallData(at url: URL) throws -> Data {
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        guard let size, size.intValue <= 4_096 else { throw BackgroundSharedStorageError.invalidRecord }
        return try Data(contentsOf: url)
    }
}

public struct BackgroundSharedBookmarkRecord: Codable, Sendable, Equatable {
    public let version: Int
    public let revision: UUID
    public let bookmark: Data?
}

/// Opaque original URL bookmark bytes with an explicit tombstone. Legacy
/// defaults can be imported once; they never resurrect a cleared selection.
public struct BackgroundSharedBookmarkFile: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    public func read(legacyData: Data? = nil, mayMigrate: Bool) throws -> BackgroundSharedBookmarkRecord {
        if FileManager.default.fileExists(atPath: url.path) {
            let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
            guard let size, size.intValue <= 524_288 else { throw BackgroundSharedStorageError.invalidRecord }
            let record = try JSONDecoder().decode(BackgroundSharedBookmarkRecord.self, from: Data(contentsOf: url))
            guard record.version == 1, record.bookmark.map({ !$0.isEmpty && $0.count <= 262_144 }) ?? true else {
                throw BackgroundSharedStorageError.invalidRecord
            }
            return record
        }
        guard mayMigrate else { throw BackgroundSharedStorageError.ownerPreparationRequired }
        return try write(legacyData)
    }

    @discardableResult
    public func write(_ data: Data?) throws -> BackgroundSharedBookmarkRecord {
        guard data.map({ !$0.isEmpty && $0.count <= 262_144 }) ?? true else {
            throw BackgroundSharedStorageError.invalidRecord
        }
        let record = BackgroundSharedBookmarkRecord(version: 1, revision: UUID(), bookmark: data)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: url, options: .atomic)
        guard try read(mayMigrate: false) == record else { throw BackgroundSharedStorageError.operationFailed }
        return record
    }
}
