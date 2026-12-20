import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

enum MaktabahUserDataStorageError: LocalizedError {
    case notPrepared, busy, conflict, invalidState, wrongLocation

    var errorDescription: String? {
        switch self {
        case .notPrepared: String(localized: "Open the app once to prepare shared notes and favorites.", table: "SystemIntegration")
        case .busy: String(localized: "Notes are currently in use. Close the editor and try again.", table: "SystemIntegration")
        case .conflict: String(localized: "Existing notes were preserved in both locations. Choose the data folder in the app.", table: "SystemIntegration")
        case .invalidState: String(localized: "The shared notes location could not be verified. Open the app and try again.", table: "SystemIntegration")
        case .wrongLocation: String(localized: "The notes folder changed. Open the editor again before saving.", table: "SystemIntegration")
        }
    }
}

/// The descriptor, not a repository's optional reference, owns this lease.
/// SQLiteDatabase retains it until all captured handles have closed.
final class MaktabahUserDataFileLease: @unchecked Sendable {
    private final class DescriptorCount: @unchecked Sendable {
        let lock = NSLock()
        var value = 0
    }
    private static let openDescriptors = DescriptorCount()
    static var hasOpenDescriptors: Bool {
        openDescriptors.lock.withLock { openDescriptors.value != 0 }
    }
    private let descriptor: Int32
    private var scopedURL: URL?

    init(url: URL, exclusive: Bool, wait: Bool = false) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = url.path.withCString { open($0, O_CREAT | O_RDWR | O_CLOEXEC, mode_t(0o600)) }
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let operation = (exclusive ? LOCK_EX : LOCK_SH) | (wait ? 0 : LOCK_NB)
        if flock(fd, operation) != 0 {
            let error = errno; close(fd)
            if error == EWOULDBLOCK || error == EAGAIN { throw MaktabahUserDataStorageError.busy }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
        }
        descriptor = fd
        Self.openDescriptors.lock.withLock { Self.openDescriptors.value += 1 }
    }

    func retainSecurityScope(_ url: URL) {
        if scopedURL == nil, url.startAccessingSecurityScopedResource() { scopedURL = url }
    }

    func downgradeToReader() throws {
        guard flock(descriptor, LOCK_SH | LOCK_NB) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    deinit {
        scopedURL?.stopAccessingSecurityScopedResource()
        flock(descriptor, LOCK_UN)
        close(descriptor)
        Self.openDescriptors.lock.withLock { Self.openDescriptors.value -= 1 }
    }
}

enum MaktabahUserDataAtomicFile {
    static func write<Value: Encodable>(_ value: Value, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }

    /// Foundation moveItem may copy across volumes. A database migration must
    /// either rename the exact files or stop with both locations recoverable.
    static func rename(_ source: URL, to destination: URL) throws {
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw MaktabahUserDataStorageError.conflict
        }
        let result = source.path.withCString { from in
            destination.path.withCString { to in
                #if canImport(Darwin)
                Darwin.rename(from, to)
                #else
                Glibc.rename(from, to)
                #endif
            }
        }
        guard result == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    }
}
