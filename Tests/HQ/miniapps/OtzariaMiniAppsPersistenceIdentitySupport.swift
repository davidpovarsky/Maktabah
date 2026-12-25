import Foundation
import SQLite3

// Explicit annotation repository/editor boundary doubles for portable tests.
// The entire original MiniApps persistence, original receipt journal and actual
// SQLiteDatabase execute unchanged; no app, rich editor or CloudKit claim.
struct TextLocator: Codable, Sendable { let key: String }
enum AnnotationType: Int, Sendable {
    case note = 0
    static func from(int: Int) -> Self { .note }
}
struct Annotation: Sendable {
    var id: Int64?
    var bkId: Int
    var contentId: Int
    var range: NSRange
    var rangeDiacritics: NSRange
    var colorHex: String
    var type: AnnotationType
    var note: String?
    var createdAt: Int64
    var context: String
    var page: Int
    var part: Int
    var tags: [String]
    var ckRecordId: String?
    var backendLocator: TextLocator?
    var lastModified: Int64?
}
final class TestLifetime: @unchecked Sendable {
    func requireCurrent() throws {}
}
final class TestPendingSync: @unchecked Sendable {
    let database: SQLiteDatabase
    init(_ database: SQLiteDatabase) { self.database = database }
    func addPendingSync(ckRecordId: String, operation: String) throws {
        try database.execute(query: "INSERT INTO pending(record_id, operation) VALUES (?, ?);",
                             parameters: [ckRecordId, operation])
    }
}
final class AnnotationLocalEditorConnection: @unchecked Sendable {
    let database: SQLiteDatabase
    let databaseURL: URL
    let lifetime = TestLifetime()
    let syncPending: TestPendingSync
    init(database: SQLiteDatabase, url: URL) {
        self.database = database; self.databaseURL = url
        self.syncPending = TestPendingSync(database)
    }
    func mapRow(_ row: SQLiteRow, _ tags: [String]) -> Annotation {
        Annotation(id: row.int64(at: 0), bkId: 17, contentId: 23,
            range: NSRange(location: 4, length: 3), rangeDiacritics: NSRange(location: 4, length: 3),
            colorHex: "#FFFFFF", type: .note, note: row.string(at: 2), createdAt: 101,
            context: "מקור", page: 1, part: 1, tags: tags, ckRecordId: row.string(at: 1),
            backendLocator: nil, lastModified: row.isNull(at: 3) ? nil : row.int64(at: 3))
    }
}
final class AnnotationRepository: @unchecked Sendable {
    static let shared = AnnotationRepository(connection: nil)
    let connection: AnnotationLocalEditorConnection?
    var dbURL: URL? { connection?.databaseURL }
    init(connection: AnnotationLocalEditorConnection?) { self.connection = connection }
    func captureLocalEditorConnection() throws -> AnnotationLocalEditorConnection {
        guard let connection else { throw OtzariaMiniAppsError.missingDocument }
        return connection
    }
    func insertAnnotationRow(_ annotation: Annotation, into database: SQLiteDatabase) throws -> Int64 {
        preconditionFailure("New-note creation is outside these existing-note identity checks")
    }
    func sanitizeTagNames(_ tags: [String]) -> [String] { tags }
    func normalizedTagName(_ tag: String) -> String { tag.lowercased() }
}
enum AnnotationLocalEditorPersistence { static let namespace = "unused-rich-fixture" }
enum AnnotationLocalEditorError: Error { case noConnection, wrongOwner, missingAnnotation }
enum AnnotationExchangeError: Error { case corruptRecord }
enum AnnotationPlainWriteError: Error { case unavailable, requiresExpandedEditor }
struct AnnotationExchangePlatformDigest {}
struct TestStoredVersion { let payload: Data; let destinationsJSON: String }
enum TestDeletionState { case active }
struct TestEnvelope { let deletionState: TestDeletionState; let richBody: Data? }
enum TestDecode { case supported(TestEnvelope, Int), unsupported }
enum TorahAnnotationEnvelopeCodec {
    static func decode(_ data: Data) throws -> TestDecode {
        preconditionFailure("Rich-body decoding is outside these plain-note fixtures")
    }
}
struct AnnotationExchangeLedger {
    let database: SQLiteDatabase
    init(database: SQLiteDatabase, digest: AnnotationExchangePlatformDigest) { self.database = database }
    func hasInstalledSchema() throws -> Bool {
        let value = try database.fetch(query:
            "SELECT COUNT(*) FROM sqlite_master WHERE name LIKE 'otzaria_%';") { $0.int(at: 0) }.first ?? -1
        precondition(value == 0, "This fixture requires no annotation ledger schema")
        return false
    }
    func currentVersion(namespace: String, annotationUUID: UUID) throws -> TestStoredVersion? {
        preconditionFailure("Rich version lookup is outside these plain-note fixtures")
    }
}
struct LibraryStudyAnnotationScope {
    init?(recordID: String) { return nil }
}
enum AnnotationExchangeIdentity {
    static func resolve(database: SQLiteDatabase, annotationID: Int64, originalRecordID: String?) throws -> UUID? {
        preconditionFailure("Rich alias lookup is outside these plain-note fixtures")
    }
    static func registerLegacy(database: SQLiteDatabase, annotationID: Int64, originalRecordID: String) throws -> Int {
        preconditionFailure("New-note registration is outside these existing-note identity checks")
    }
}
