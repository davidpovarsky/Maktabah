import Foundation
import OSLog

// This component gate executes the COMPLETE original AnnotationRepository,
// SQLiteDatabase, SyncPendingStore, lifetime, identity and new commit owner.
// No UI, CloudKit transport, rich-body edit or corpus decompression is exercised.
extension Logger {
    static let annotations = Logger(subsystem: "org.otzaria.system-note-tests", category: "annotations")
}
enum ReusableFunc {
    static func showAlert(title: String, message: String) { fatalError("Unexercised app alert") }
}
enum MaktabahUserDataEnvironment {
    // The unsigned component executable must never enter a user's App Group.
    // Redirect only the environment root to this database's owned fixture;
    // execute the actual production storage/lease implementation beneath it.
    static func connectionLifetime(for databaseURL: URL) throws -> (any Sendable)? {
        let root = databaseURL.deletingLastPathComponent().appendingPathComponent("OwnedLease", isDirectory: true)
        return try MaktabahUserDataStorage(root: root).connectionLease(for: databaseURL, extensionProcess: false)
    }
}
extension Array {
    func chunked(into count: Int) -> [[Element]] {
        stride(from: 0, to: self.count, by: count).map { Array(self[$0..<Swift.min($0 + count, self.count)]) }
    }
}
extension String {
    // Display-only boundary; raw note/locator/SQL bytes remain original.
    func convertToArabicDigits() -> String { self }
}
enum AnnotationLocalEditorPersistence {
    static func requirePlainWrite(database: SQLiteDatabase, annotationID: Int64, originalRecordID: String?) throws {
        fatalError("Rich/saved-note editing is outside new-note commit acceptance")
    }
}
enum AnnotationOriginalTagBodyProjection {
    static func refresh(database: SQLiteDatabase, annotationID: Int64, recordID: String?,
                        digest: any AnnotationExchangeDigesting) throws {
        fatalError("Existing rich-body tag projection is outside this component gate")
    }
}
