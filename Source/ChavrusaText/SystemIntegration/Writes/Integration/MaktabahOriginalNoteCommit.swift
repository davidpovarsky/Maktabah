import CryptoKit
import Foundation
import OtzariaActionCore

/// Durable replay metadata lives in the SAME original annotations transaction.
/// This is not an alternate notes store. The original repository still owns
/// the annotation row, tags, original identity alias and pending CloudKit queue.
enum MaktabahOriginalNoteCommit {
    struct Result: Sendable {
        let recordID: String
        let replayed: Bool
    }

    private static let table = "system_note_requests_v1"
    private static let createSQL = """
        CREATE TABLE IF NOT EXISTS system_note_requests_v1 (
            request_id TEXT PRIMARY KEY NOT NULL,
            payload_digest TEXT NOT NULL,
            annotation_id INTEGER NOT NULL,
            record_id TEXT NOT NULL
        );
        """

    static func save(_ annotation: Annotation, requestID: UUID, payloadDigest: String,
                     repository: AnnotationRepository, connection: AnnotationLocalEditorConnection,
                     authorizing: () throws -> Void) throws -> Result {
        guard annotation.id == nil, let record = annotation.ckRecordId,
              let scope = LibraryStudyAnnotationScope(recordID: record), scope.uuid == requestID,
              payloadDigest.utf8.count == 64 else { throw MaktabahUserDataWriteError.changedSource }
        let database = connection.database
        return try database.withSerializedAccess {
            try connection.lifetime.withCurrent {
                var result: Result?
                try database.transaction {
                    try authorizing()
                    try database.execute(query: createSQL)
                    let columns = Set(database.tableColumns(tableName: table))
                    guard columns == Set(["request_id", "payload_digest", "annotation_id", "record_id"]) else {
                        throw MaktabahUserDataWriteError.conflictingRequest
                    }
                    let rows = try database.fetch(query: """
                        SELECT payload_digest, annotation_id, record_id
                        FROM system_note_requests_v1 WHERE request_id = ?;
                        """, parameters: [requestID.uuidString.lowercased()]) {
                            ($0.string(at: 0) ?? "", $0.int64(at: 1), $0.string(at: 2) ?? "")
                        }
                    if let old = rows.first {
                        guard rows.count == 1, old.0 == payloadDigest, old.1 > 0, old.2 == record else {
                            throw MaktabahUserDataWriteError.conflictingRequest
                        }
                        // A later user edit/deletion must not be overwritten
                        // by retrying an already completed native request.
                        result = .init(recordID: old.2, replayed: true)
                    } else {
                        let saved = try repository.addAnnotation(annotation, using: connection)
                        _ = try AnnotationExchangeIdentity.registerLegacy(database: database,
                            annotationID: saved.id, originalRecordID: record)
                        try database.execute(query: """
                            INSERT INTO system_note_requests_v1
                            (request_id, payload_digest, annotation_id, record_id) VALUES (?, ?, ?, ?);
                            """, parameters: [requestID.uuidString.lowercased(), payloadDigest, saved.id, record])
                        result = .init(recordID: record, replayed: false)
                    }
                    // SQLite rollback covers the row, tags, identity, pending
                    // sync and receipt if cancellation/freshness fails here.
                    try authorizing()
                }
                guard let result else { throw MaktabahUserDataWriteError.changedSource }
                // Do not check cancellation after the original COMMIT.
                return result
            }
        }
    }

    static func digest(request: ActionUserDataMutationRequest, annotation: Annotation?) throws -> String {
        struct Payload: Encodable {
            let request: ActionUserDataMutationRequest
            let color: String?
            let type: Int?
            let tags: [String]?
            let range: NSRange?
            let sourceScope: String?
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let payload = Payload(request: request, color: annotation?.colorHex, type: annotation?.type.rawValue,
            tags: annotation?.tags, range: annotation?.rangeDiacritics, sourceScope: annotation?.ckRecordId)
        return SHA256.hash(data: try encoder.encode(payload)).map { String(format: "%02x", $0) }.joined()
    }
}
