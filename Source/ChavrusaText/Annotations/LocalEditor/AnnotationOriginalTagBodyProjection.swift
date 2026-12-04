import Foundation
import SQLite3
import OtzariaActionCore

enum AnnotationCloudEnvelopeError: Error, Sendable, Equatable {
    case invalidMetadata, invalidAsset, mismatchedPayload, mismatchedAnnotation
    case unavailableOwner, staleSource, stalePending, unsupportedBody, conflict
    case unsafeStorage, corruptReceipt, duplicateRecord
}

/// Original tag commands keep their existing SQL, queue and transaction.
/// Refresh only the local rich source binding after those metadata writes.
/// Reconstructing the OLD complete source with the CURRENT exact note and
/// matching its digest proves that no body/preview write is being adopted.
enum AnnotationOriginalTagBodyProjection {
    static func refresh(database: SQLiteDatabase, annotationID: Int64,
                        recordID: String?, digest: any AnnotationExchangeDigesting) throws {
        guard sqlite3_get_autocommit(database.dbPointer) == 0 else {
            throw AnnotationCloudEnvelopeError.unavailableOwner
        }
        let ledger = AnnotationExchangeLedger(database: database, digest: digest)
        guard try ledger.hasInstalledSchema(),
              let uuid = try AnnotationExchangeIdentity.resolve(database: database, annotationID: annotationID,
                  originalRecordID: recordID),
              let version = try ledger.currentVersion(namespace: AnnotationLocalEditorStoragePolicy.namespace,
                  annotationUUID: uuid) else { return }
        let current = try ledger.captureSource(annotationUUID: uuid)
        if current.digest == version.sourceDigest { return }
        guard current.exists, version.destinationsJSON == "[]",
              case .supported(let document, _) = try TorahAnnotationEnvelopeCodec.decode(version.payload),
              document.namespace == AnnotationLocalEditorStoragePolicy.namespace, document.annotationUUID == uuid,
              document.deletionState == .active, document.richBody != nil,
              document.source["state"]?.string == "present",
              document.source["snapshotSHA256"]?.string == version.sourceDigest,
              var oldFields = document.source["fields"]?.object,
              oldFields["note"] == nil,
              let oldTags = document.source["tags"],
              let actualFields = try AnnotationEnvelopeJSONCodec.decodeObject(current.canonicalBytes)["fields"]?.object,
              let actualNote = actualFields["note"] else { throw AnnotationCloudEnvelopeError.staleSource }
        oldFields["note"] = actualNote
        let reconstructed = try AnnotationExchangeValidation.canonical(.object([
            "annotationUUID": .string(uuid.uuidString), "state": .string("present"),
            "fields": .object(oldFields), "tags": oldTags,
        ]))
        guard try digest.sha256(reconstructed) == version.sourceDigest else {
            throw AnnotationCloudEnvelopeError.staleSource
        }
        var priorIdentity = oldFields, actualIdentity = actualFields
        priorIdentity.removeValue(forKey: "lastModified"); actualIdentity.removeValue(forKey: "lastModified")
        guard try AnnotationExchangeValidation.canonical(.object(priorIdentity))
            == AnnotationExchangeValidation.canonical(.object(actualIdentity)) else {
            throw AnnotationCloudEnvelopeError.staleSource
        }
        var fields = try AnnotationEnvelopeJSONCodec.decodeObject(version.payload)
        fields["source"] = .object(current.metadata)
        fields.removeValue(forKey: "otzariaLocalBodyCommit")
        fields["otzariaOriginalTagProjection"] = .object([
            "schemaVersion": .integer(1), "mutationID": .string(version.mutationID.uuidString),
            "payloadSHA256": .string(version.payloadDigest),
        ])
        let mutation = UUID()
        _ = try ledger.commitLocal(mutationID: mutation,
            payload: AnnotationExchangeValidation.canonical(.object(fields)),
            expectedSource: current, expectedRevision: version.revision)
        guard let projected = try ledger.version(mutationID: mutation) else {
            throw AnnotationCloudEnvelopeError.corruptReceipt
        }
        try ledger.enqueueLinkedVersion(projected)
    }
}
