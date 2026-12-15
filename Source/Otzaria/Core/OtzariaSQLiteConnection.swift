import Foundation
import SQLite3

final class OtzariaSQLiteConnection: @unchecked Sendable {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.goldcreative.otsaria.sqlite", qos: .userInitiated)

    private init(db: OpaquePointer) {
        self.db = db
    }

    deinit {
        // The final strong reference can be released by read's queue closure.
        // Active readers retain self; queued readers only capture it weakly.
        // Destruction has exclusive access and must not sync to that queue.
        if let db { sqlite3_close(db) }
    }

    static func openReadOnly(url: URL) throws -> OtzariaSQLiteConnection {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw OtzariaSQLiteError.openFailed(
                message: "הקובץ לא נמצא במכשיר. אם הוא ב-iCloud, פתח אותו פעם אחת באפליקציית Files כדי שיורד למכשיר.",
                code: SQLITE_CANTOPEN
            )
        }

        var opened: OpaquePointer?
        // Read-only does not imply immutable. A Files-selected database may
        // contain committed WAL pages or change through another connection.
        // Preserve SQLite locking and change detection for every caller.
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(url.path, &opened, flags, nil)

        guard result == SQLITE_OK, let opened else {
            let message = otzariaSQLiteMessage(opened)
            if let opened { sqlite3_close(opened) }
            throw OtzariaSQLiteError.openFailed(message: message, code: result)
        }

        sqlite3_extended_result_codes(opened, 1)
        sqlite3_exec(opened, "PRAGMA query_only=ON;", nil, nil, nil)
        sqlite3_exec(opened, "PRAGMA foreign_keys=ON;", nil, nil, nil)

        return OtzariaSQLiteConnection(db: opened)
    }

    func read<T>(_ work: @escaping @Sendable (OpaquePointer) throws -> T) async throws -> T {
        let operation = OtzariaSQLiteReadCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard operation.enqueue(cancel: {
                    continuation.resume(throwing: CancellationError())
                }) else { return }

                queue.async { [weak self] in
                    guard let self, let db = self.db else {
                        guard operation.begin(database: nil) else { return }
                        let cancelled = operation.finish()
                        continuation.resume(throwing: cancelled
                            ? CancellationError() : OtzariaSQLiteError.databaseClosed)
                        return
                    }
                    guard operation.begin(database: db) else { return }

                    // A cancellation just before SQLite starts has no active
                    // statement to interrupt. The per-read progress callback
                    // also covers that race without observing another Task.
                    defer { withExtendedLifetime(self) {} }
                    sqlite3_progress_handler(db, 4_096, { context in
                        guard let context else { return 0 }
                        let operation = Unmanaged<OtzariaSQLiteReadCancellation>
                            .fromOpaque(context).takeUnretainedValue()
                        return operation.isCancelled ? 1 : 0
                    }, Unmanaged.passUnretained(operation).toOpaque())
                    do {
                        let value = try work(db)
                        // Remove both cancellation hooks before publication or
                        // the serial queue can admit the next original reader.
                        sqlite3_progress_handler(db, 0, nil, nil)
                        let cancelled = operation.finish()
                        if cancelled { continuation.resume(throwing: CancellationError()) }
                        else { continuation.resume(returning: value) }
                    } catch {
                        sqlite3_progress_handler(db, 0, nil, nil)
                        let cancelled = operation.finish()
                        continuation.resume(throwing: cancelled ? CancellationError() : error)
                    }
                }
            }
        } onCancel: {
            operation.cancel()
        }
    }

    func close() {
        queue.sync {
            if let db {
                sqlite3_close(db)
                self.db = nil
            }
        }
    }
}

/// One cancellation owner per queued read. A queued cancellation can return
/// immediately; an admitted read retains its connection until work and cleanup
/// finish. Holding this lock across interrupt prevents a late cancellation from
/// reaching a subsequent reader (or a closed SQLite handle).
private final class OtzariaSQLiteReadCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var database: OpaquePointer?
    private var queuedCancellation: (@Sendable () -> Void)?

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func enqueue(cancel: @escaping @Sendable () -> Void) -> Bool {
        lock.lock()
        if cancelled {
            lock.unlock()
            cancel()
            return false
        }
        queuedCancellation = cancel
        lock.unlock()
        return true
    }

    func begin(database: OpaquePointer?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled else { return false }
        queuedCancellation = nil
        self.database = database
        return true
    }

    func finish() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        database = nil
        queuedCancellation = nil
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let queued = queuedCancellation
        queuedCancellation = nil
        if let database { sqlite3_interrupt(database) }
        lock.unlock()
        queued?()
    }
}
