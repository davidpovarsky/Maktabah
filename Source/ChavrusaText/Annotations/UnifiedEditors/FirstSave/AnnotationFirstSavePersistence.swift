import Foundation
import SQLite3
import Synchronization

/// Historical metadata proven by the original replay validator. This is not a
/// current document, a delivery acknowledgement or a replacement CAS baseline.
struct AnnotationFirstSaveHistoricalCommit: Sendable, Equatable {
    let mutationID: UUID
    let namespace: String
    let annotationUUID: UUID
    let revision: Int64
    let sourceDigest: String
    let payloadDigest: String

    fileprivate init(_ version: AnnotationExchangeVersion) {
        mutationID = version.mutationID; namespace = version.namespace
        annotationUUID = version.annotationUUID; revision = version.revision
        sourceDigest = version.sourceDigest; payloadDigest = version.payloadDigest
    }
}

enum AnnotationFirstSaveRecoveryError: Error, Sendable, Equatable {
    case committedCurrentUnavailable
}

/// One explicit first-Save operation, retained through an uncertain outcome.
/// Its original LocalEditor intent is recorded only after insertion has assigned
/// the real row ID inside the outer transaction. It is never reconstructed from
/// a historical receipt or moved to a different profile/session.
final class AnnotationFirstSaveOperation: Sendable {
    let mutationID: UUID
    let annotationUUID: UUID
    fileprivate let preparationOwner: AnnotationFirstSavePersistence
    fileprivate let sessionID: UUID
    fileprivate let body: TorahAnnotationEnvelope.RichBody
    fileprivate let textPreview: String
    fileprivate let editorRevision: String?

    fileprivate struct Attempt: Sendable {
        let persistence: AnnotationLocalEditorPersistence
        let intent: AnnotationLocalEditorIntent
    }
    private struct State: Sendable {
        var attempt: Attempt?
        var committedReceipt: AnnotationExchangeCommit?
        var historicalCommit: AnnotationFirstSaveHistoricalCommit?
    }
    private let state = Mutex(State())

    /// Set only after this captured operation's actual outer COMMIT succeeded.
    var committedReceipt: AnnotationExchangeCommit? { state.withLock { $0.committedReceipt } }
    /// Retained even when a later current head cannot be delivered or adopted.
    var historicalCommit: AnnotationFirstSaveHistoricalCommit? { state.withLock { $0.historicalCommit } }

    fileprivate init(preparationOwner: AnnotationFirstSavePersistence,
                     mutationID: UUID, annotationUUID: UUID, sessionID: UUID,
                     body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                     editorRevision: String?) {
        self.preparationOwner = preparationOwner
        self.mutationID = mutationID; self.annotationUUID = annotationUUID
        self.sessionID = sessionID; self.body = body; self.textPreview = textPreview
        self.editorRevision = editorRevision
    }

    fileprivate func retainedAttempt() -> Attempt? { state.withLock { $0.attempt } }
    fileprivate func retain(_ value: Attempt) { state.withLock { $0.attempt = value } }
    fileprivate func confirmOuterCommit(_ receipt: AnnotationExchangeCommit) {
        state.withLock { if $0.committedReceipt == nil { $0.committedReceipt = receipt } }
    }
    fileprivate func retainValidatedHistoricalCommit(_ version: AnnotationExchangeVersion) {
        state.withLock { $0.historicalCommit = .init(version) }
    }
}

struct AnnotationFirstSaveCommitted: Sendable {
    let saved: AnnotationLocalEditorCommitted
    let persistence: AnnotationLocalEditorPersistence
}

/// Additive composition over the original repository/SQLite/local-body commit.
/// This owns no database, schema, synchronization engine or document format.
/// Constructing it and preparing an operation perform no database writes.
final class AnnotationFirstSavePersistence: Sendable {
    let connection: AnnotationLocalEditorConnection
    let owner: AnnotationLocalEditorLifetime
    let sessionID: UUID
    let annotationUUID: UUID
    let reservedAnnotation: Annotation
    private let repository: AnnotationRepository
    private let formats: Set<AnnotationLocalEditorBodyFormat>
    private let digest = AnnotationExchangePlatformDigest()

    init(connection: AnnotationLocalEditorConnection, owner: AnnotationLocalEditorLifetime,
         sessionID: UUID, reservedAnnotation: Annotation,
         repository: AnnotationRepository,
         formats: Set<AnnotationLocalEditorBodyFormat>) throws {
        guard owner !== connection.lifetime, reservedAnnotation.id == nil,
              let recordID = reservedAnnotation.ckRecordId,
              let uuid = UUID(uuidString: recordID), !formats.isEmpty else {
            throw AnnotationLocalEditorError.invalidIntent
        }
        self.connection = connection; self.owner = owner; self.sessionID = sessionID
        self.annotationUUID = uuid; self.reservedAnnotation = reservedAnnotation
        self.repository = repository; self.formats = formats
        try connection.requireCurrent(owner: owner)
    }

    func prepare(mutationID: UUID, body: TorahAnnotationEnvelope.RichBody,
                 textPreview: String, editorRevision: String?) throws -> AnnotationFirstSaveOperation {
        try connection.requireCurrent(owner: owner)
        guard formats.contains(where: { $0.accepts(body) }),
              body.bytes.count <= TorahAnnotationPayloadLimits.maximumBodyBytes else {
            throw AnnotationLocalEditorError.unsupportedBody
        }
        guard textPreview.utf8.count <= 8_192, !textPreview.utf8.contains(0),
              editorRevision.map({ $0.utf8.count <= 512 }) ?? true else {
            throw AnnotationLocalEditorError.invalidPreview
        }
        return .init(preparationOwner: self, mutationID: mutationID,
                     annotationUUID: annotationUUID, sessionID: sessionID,
                     body: body, textPreview: textPreview, editorRevision: editorRevision)
    }

    func owns(_ operation: AnnotationFirstSaveOperation) -> Bool {
        operation.preparationOwner === self && operation.sessionID == sessionID
            && operation.annotationUUID == annotationUUID
    }

    func commit(_ operation: AnnotationFirstSaveOperation) throws -> AnnotationFirstSaveCommitted {
        guard owns(operation) else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        return try connection.database.withSerializedAccess {
            guard sqlite3_get_autocommit(connection.database.dbPointer) != 0 else {
                throw SQLiteError.executionFailed("First Save requires its own outer transaction.")
            }
            try requireCurrentConnection()
            var committed: AnnotationFirstSaveCommitted?
            // Original nested savepoints remain unchanged. The final guard
            // admits the real outer COMMIT under DB -> owner -> connection
            // lifetime lock order, without reentering either lifetime inside it.
            try connection.database.transaction(commitGuard: { commit in
                try self.owner.withCurrent {
                    try self.connection.lifetime.withCurrent {
                        try Task.checkCancellation()
                        try commit()
                    }
                }
            }) {
                try requireCurrentConnection()
                let ledger = AnnotationExchangeLedger(database: connection.database, digest: digest)
                let hasSchema = try ledger.hasInstalledSchema()
                if hasSchema, let previous = try ledger.version(mutationID: operation.mutationID) {
                    guard previous.namespace == AnnotationLocalEditorPersistence.namespace,
                          previous.annotationUUID == annotationUUID,
                          let attempt = operation.retainedAttempt(),
                          attempt.intent.mutationID == operation.mutationID else {
                        // A fresh object cannot use a historical mutation as
                        // authority to insert again or invent its old baseline.
                        throw AnnotationExchangeError.idempotencyConflict
                    }
                    let saved: AnnotationLocalEditorCommitted
                    do { saved = try attempt.persistence.commit(attempt.intent) }
                    catch AnnotationExchangeError.staleRevision {
                        // With an existing mutation, original replayLocked
                        // validates its retained intent digest/identity BEFORE
                        // rejecting an advanced head. Preserve only that proven
                        // historical metadata, never invent a current snapshot.
                        operation.retainValidatedHistoricalCommit(previous)
                        throw AnnotationFirstSaveRecoveryError.committedCurrentUnavailable
                    }
                    guard saved.receipt.replayed else { throw AnnotationLocalEditorError.corruptRecord }
                    committed = .init(saved: saved, persistence: attempt.persistence)
                } else {
                    let source = try ledger.captureSource(annotationUUID: annotationUUID)
                    guard !source.exists else { throw AnnotationExchangeError.idempotencyConflict }
                    if hasSchema {
                        // A deleted document keeps its original history/UUID;
                        // new-note insertion cannot resurrect or replace it.
                        guard try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace,
                            annotationUUID: annotationUUID) == nil else {
                            throw AnnotationExchangeError.idempotencyConflict
                        }
                    }
                    var inserted = reservedAnnotation
                    inserted.note = operation.textPreview
                    inserted.lastModified = repository.now
                    inserted.tags = repository.sanitizeTagNames(inserted.tags)
                    let rowID = try repository.insertAnnotationRow(inserted, into: connection.database)
                    guard rowID > 0, let recordID = inserted.ckRecordId else {
                        throw AnnotationLocalEditorError.corruptRecord
                    }
                    try repository.replaceTags(inserted.tags, for: rowID, database: connection.database)
                    try connection.syncPending.addPendingSync(ckRecordId: recordID, operation: "upload")

                    let local = try AnnotationLocalEditorPersistence(connection: connection,
                        annotationID: rowID, annotationUUID: annotationUUID, sessionID: sessionID,
                        owner: owner, formats: formats, digest: digest)
                    let snapshot = try local.read()
                    guard snapshot.revision == 0, snapshot.document == nil, snapshot.version == nil else {
                        throw AnnotationExchangeError.staleRevision
                    }
                    let intent = try local.prepare(snapshot: snapshot, mutationID: operation.mutationID,
                        body: operation.body, textPreview: operation.textPreview,
                        editorRevision: operation.editorRevision)
                    // If this transaction rolls back, a later verified absence
                    // permits preparing a new row snapshot for the SAME request.
                    // If it committed, replay must reuse exactly this intent.
                    operation.retain(.init(persistence: local, intent: intent))
                    committed = .init(saved: try local.commit(intent), persistence: local)
                }
                guard committed != nil else { throw AnnotationLocalEditorError.corruptRecord }
                try requireCurrentConnection()
            }
            // No throwing owner/cancellation/readback check after outer COMMIT.
            // The session separately decides whether content may be delivered.
            let result = committed!
            operation.confirmOuterCommit(result.saved.receipt)
            return result
        }
    }

    private func requireCurrentConnection() throws {
        try Task.checkCancellation()
        try connection.requireCurrent(owner: owner)
        let files = try connection.database.fetch(query: "PRAGMA database_list;") { row in
            (row.string(at: 1), row.string(at: 2))
        }.filter { $0.0 == "main" }
        guard files.count == 1, let path = files.first?.1, !path.isEmpty,
              URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path.utf8.elementsEqual(
                connection.databaseURL.standardizedFileURL.resolvingSymlinksInPath().path.utf8) else {
            throw AnnotationLocalEditorError.wrongProfile
        }
    }
}
