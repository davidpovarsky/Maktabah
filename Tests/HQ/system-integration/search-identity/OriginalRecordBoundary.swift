import Foundation

// Only application bootstrap/selection is outside this component. The runner
// inserts the verbatim original bridge read methods below. The actual original
// SQLite connection, SQL, schema projection, BooksData and identity types run.
// No search engine, installed corpus, App Group or native UI is replaced here.
final class OtzariaMaktabahBridge: @unchecked Sendable {
    let lock = NSRecursiveLock()
    var dbGeneration: UInt64 = 0
    let database: SQLiteDatabase

    init(database: SQLiteDatabase) { self.database = database }
    func requireDatabase() throws -> SQLiteDatabase { database }
    func retireObservedGeneration() { lock.withLock { dbGeneration &+= 1 } }

    // ORIGINAL_BRIDGE_READ_METHODS
}
