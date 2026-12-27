import Foundation
import SQLite3
import OtzariaActionCore

/// Captures and acknowledges the ORIGINAL persistent CloudKit queue. The
/// snapshot owns one original connection; asynchronous work never reacquires
/// a repository or silently adopts a newly selected profile.
final class AnnotationCloudEnvelopeStore: Sendable {
    struct Pending: Sendable, Equatable {
        let rowID: Int64
        let recordID: String
        let operation: String
        let queuedAt: Int64

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.rowID == rhs.rowID && lhs.recordID.utf8.elementsEqual(rhs.recordID.utf8)
                && lhs.operation.utf8.elementsEqual(rhs.operation.utf8) && lhs.queuedAt == rhs.queuedAt
        }
    }
    struct Upload: Sendable {
        let value: AnnotationCloudUploadValue
        let version: AnnotationExchangeVersion?
        let source: AnnotationExchangeSourceWitness?
        let pending: Pending
    }
    struct UploadBatch: Sendable {
        fileprivate let owner: AnnotationCloudEnvelopeStore
        let items: [Upload]
        fileprivate let writes: AnnotationLocalEditorCloudWriteStamp
    }
    struct AcknowledgedBatch: Sendable {
        fileprivate let owner: AnnotationCloudEnvelopeStore
        fileprivate let items: [Upload]
        fileprivate let writes: AnnotationLocalEditorCloudWriteStamp
    }
    struct Changes: Sendable {
        var added: [Annotation] = []
        var updated: [Annotation] = []
        var deleted: [Annotation] = []
    }
    enum ImportOutcome: String, Sendable {
        case applied, alreadyReceived = "already_received", older, uploaded
        case conflict, unsupported, plainConflict = "plain_conflict", deletionConflict = "deletion_conflict"
    }
    enum RemoteObservation: Sendable {
        case missing
        case plain(Annotation, changeTag: String?)
        case rich(AnnotationCloudIncoming)
    }
    enum ReviewChoice: String, Sendable { case keepLocal, acceptIncoming }
    enum ReviewKind: Sendable, Equatable { case rich, plain, deletion, unsupported }
    struct ReviewSnapshot: Sendable, Identifiable {
        let id: String
        let kind: ReviewKind
        let currentPreview: String?
        let incomingPreview: String?
        let canKeepLocal: Bool
        let canAcceptIncoming: Bool
        fileprivate let owner: AnnotationCloudEnvelopeStore
        fileprivate let account: AnnotationLocalEditorLifetime
        fileprivate let destination: AnnotationExchangeDestination
        fileprivate let receipt: StoredReceipt
        fileprivate let annotation: Annotation?
        fileprivate let annotationUUID: UUID
        fileprivate let source: AnnotationExchangeSourceWitness
        fileprivate let version: AnnotationExchangeVersion?
        fileprivate let incoming: AnnotationCloudIncoming?
        fileprivate let pending: Pending?
        fileprivate let writes: AnnotationLocalEditorCloudWriteStamp
    }
    fileprivate struct StoredReceipt: Sendable, Equatable {
        let id: String, record: String, operation: String, outcome: String
        let message: String?, plain: Data, metadata: Data?, changeTag: String?
        let resolvedBy: String?, resolution: Data?
    }
    struct Review: Sendable, Identifiable {
        let id: String
        let recordID: String
        let messageID: UUID?
        let outcome: ImportOutcome
        let incoming: Data?
    }

    let connection: AnnotationLocalEditorConnection
    let digest: any AnnotationExchangeDigesting
    private let ledger: AnnotationExchangeLedger
    private static let receipts = "otzaria_annotation_cloud_import_receipts"
    private static let receiptSQL = """
        CREATE TABLE otzaria_annotation_cloud_import_receipts (
            account_scope TEXT NOT NULL CHECK(typeof(account_scope) = 'text' AND length(account_scope) = 64),
            destination_json TEXT NOT NULL CHECK(typeof(destination_json) = 'text' AND length(CAST(destination_json AS BLOB)) <= 16384),
            receipt_id TEXT NOT NULL CHECK(typeof(receipt_id) = 'text' AND length(receipt_id) = 64),
            record_name TEXT NOT NULL CHECK(typeof(record_name) = 'text' AND length(CAST(record_name AS BLOB)) BETWEEN 1 AND 512),
            message_id TEXT CHECK(message_id IS NULL OR (typeof(message_id) = 'text' AND length(message_id) = 36)),
            annotation_base64 TEXT NOT NULL CHECK(typeof(annotation_base64) = 'text' AND length(annotation_base64) <= 11184812),
            metadata_base64 TEXT CHECK(metadata_base64 IS NULL OR (typeof(metadata_base64) = 'text' AND length(metadata_base64) <= 5464)),
            change_tag_base64 TEXT CHECK(change_tag_base64 IS NULL OR (typeof(change_tag_base64) = 'text' AND length(change_tag_base64) <= 8192)),
            operation TEXT NOT NULL CHECK(operation IN ('save', 'delete', 'upload')),
            outcome TEXT NOT NULL CHECK(outcome IN ('applied', 'already_received', 'older', 'uploaded', 'conflict', 'unsupported', 'plain_conflict', 'deletion_conflict')),
            resolved_by TEXT CHECK(resolved_by IS NULL OR (typeof(resolved_by) = 'text' AND length(resolved_by) = 36)),
            resolution_json TEXT CHECK(resolution_json IS NULL OR (typeof(resolution_json) = 'text' AND length(CAST(resolution_json AS BLOB)) <= 16384)),
            PRIMARY KEY(account_scope, receipt_id)
        )
        """

    init(connection: AnnotationLocalEditorConnection, digest: any AnnotationExchangeDigesting) {
        self.connection = connection; self.digest = digest
        ledger = AnnotationExchangeLedger(database: connection.database, digest: digest)
    }

    func captureUploads(_ annotations: [Annotation], trackPending: Bool) throws -> UploadBatch {
        guard !annotations.isEmpty, annotations.count <= 300 else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        return try withOwnedTransaction {
            var items: [Upload] = []
            var identifiers = Set<String>()
            for expected in annotations {
                guard let id = expected.id, id > 0, let record = expected.ckRecordId,
                      !record.isEmpty, record.utf8.count <= 512,
                      identifiers.insert(record).inserted,
                      let actual = try self.annotation(id: id),
                      try AnnotationCloudPlainRecord.bytes(actual) == AnnotationCloudPlainRecord.bytes(expected) else {
                    throw AnnotationCloudEnvelopeError.staleSource
                }
                if trackPending { try connection.syncPending.addPendingSync(ckRecordId: record, operation: "upload") }
                guard let pending = try pending(record), pending.operation == "upload" else {
                    throw AnnotationCloudEnvelopeError.stalePending
                }
                let version: AnnotationExchangeVersion?
                let source: AnnotationExchangeSourceWitness?
                if try ledger.hasInstalledSchema(),
                   let uuid = try AnnotationExchangeIdentity.resolve(database: connection.database,
                        annotationID: id, originalRecordID: record) {
                    version = try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: uuid)
                    source = try ledger.captureSource(annotationUUID: uuid)
                } else { version = nil; source = nil }
                let envelope: AnnotationCloudEnvelope?
                if let version {
                    guard let source else { throw AnnotationCloudEnvelopeError.staleSource }
                    envelope = try .init(annotation: actual, version: version, source: source, digest: digest)
                } else { envelope = nil }
                items.append(.init(value: .init(annotation: actual, envelope: envelope),
                                   version: version, source: source, pending: pending))
            }
            return .init(owner: self, items: items, writes: try writeStamp())
        }
    }

    func validate(_ batch: UploadBatch, account: AnnotationLocalEditorLifetime) throws {
        try withOwnedTransaction(account: account) { try validateLocked(batch) }
    }

    /// Called only after the actual original CloudKit operation succeeded.
    /// Equal/ABA pending writes, account/profile retirement, a different body,
    /// or another database writer retain the original queue for a later pass.
    func acknowledge(_ batch: UploadBatch, account: AnnotationLocalEditorLifetime,
                     destination: AnnotationExchangeDestination? = nil) throws -> AcknowledgedBatch {
        try withOwnedTransaction(account: account) {
            try validateLocked(batch)
            guard batch.writes.totalChanges <= Int64.max - Int64(batch.items.count) else {
                throw AnnotationCloudEnvelopeError.stalePending
            }
            for item in batch.items {
                try connection.database.execute(query: """
                    DELETE FROM main.sync_pending WHERE rowid = ? AND ck_record_id = ? COLLATE BINARY
                    AND operation = 'upload' AND queued_at = ?;
                    """, parameters: [item.pending.rowID, item.pending.recordID, item.pending.queuedAt])
                guard sqlite3_changes64(connection.database.dbPointer) == 1 else {
                    throw AnnotationCloudEnvelopeError.stalePending
                }
            }
            var actual = try writeStamp()
            guard actual.totalChanges == batch.writes.totalChanges + Int64(batch.items.count),
                  actual.dataVersion == batch.writes.dataVersion,
                  try batch.items.allSatisfy({ try pending($0.pending.recordID) == nil }) else {
                throw AnnotationCloudEnvelopeError.stalePending
            }
            if let destination {
                for item in batch.items {
                    let before = try writeStamp()
                    let changes = try recordAcknowledgementLocked(item.value, destination: destination)
                    actual = try writeStamp()
                    guard changes >= 0, changes <= 1, before.totalChanges <= Int64.max - changes,
                          actual.totalChanges == before.totalChanges + changes,
                          actual.dataVersion == before.dataVersion else { throw AnnotationCloudEnvelopeError.stalePending }
                }
            }
            return .init(owner: self, items: batch.items, writes: actual)
        }
        // Returning proves COMMIT. A later retirement does not undo the ACK.
    }

    func validate(_ batch: AcknowledgedBatch, account: AnnotationLocalEditorLifetime) throws {
        try withOwnedTransaction(account: account) {
            guard batch.owner === self, try writeStamp() == batch.writes else { throw AnnotationCloudEnvelopeError.staleSource }
            for item in batch.items {
                guard let id = item.value.annotation.id, let actual = try annotation(id: id),
                      try AnnotationCloudPlainRecord.bytes(actual) == AnnotationCloudPlainRecord.bytes(item.value.annotation),
                      try pending(item.pending.recordID) == nil else { throw AnnotationCloudEnvelopeError.staleSource }
                if let source = item.source {
                    guard try ledger.captureSource(annotationUUID: source.annotationUUID) == source,
                          try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace,
                              annotationUUID: source.annotationUUID) == item.version else {
                        throw AnnotationCloudEnvelopeError.staleSource
                    }
                }
            }
            guard try writeStamp() == batch.writes else { throw AnnotationCloudEnvelopeError.staleSource }
        }
    }

    private func validateLocked(_ batch: UploadBatch) throws {
        guard batch.owner === self, try writeStamp() == batch.writes else { throw AnnotationCloudEnvelopeError.stalePending }
        for item in batch.items {
            guard let id = item.value.annotation.id, let current = try annotation(id: id),
                  try AnnotationCloudPlainRecord.bytes(current) == AnnotationCloudPlainRecord.bytes(item.value.annotation),
                  try pending(item.pending.recordID) == item.pending else { throw AnnotationCloudEnvelopeError.staleSource }
            if let source = item.source {
                guard try ledger.captureSource(annotationUUID: source.annotationUUID) == source,
                      try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace,
                          annotationUUID: source.annotationUUID) == item.version else {
                    throw AnnotationCloudEnvelopeError.staleSource
                }
            }
        }
        guard try writeStamp() == batch.writes else { throw AnnotationCloudEnvelopeError.stalePending }
    }

    /// The original row/tag SQL is supplied by AnnotationRepository and always
    /// receives this captured database explicitly. No live singleton is read
    /// while these nonrecursive connection/account lifetimes are held.
    func importChanges(annotations: [Annotation], incoming: [String: AnnotationCloudIncoming],
                       deletions: [String], account: AnnotationLocalEditorLifetime,
                       destination: AnnotationExchangeDestination, repository: AnnotationRepository) throws -> Changes {
        let current = try repository.captureLocalEditorConnection()
        guard current.database === connection.database, current.lifetime === connection.lifetime,
              current.databaseURL == connection.databaseURL,
              Set(annotations.compactMap(\.ckRecordId)).count == annotations.count,
              Set(incoming.keys).isSubset(of: Set(annotations.compactMap(\.ckRecordId))) else {
            throw AnnotationCloudEnvelopeError.unavailableOwner
        }
        return try withOwnedTransaction(account: account) {
            var changes = Changes()
            let queue = AnnotationSyncQueue(db: connection.database)
            for record in deletions {
                guard let local = try annotation(record: record) else { continue }
                let rich = try hasRichVersion(local)
                if try rich || (pending(record) != nil && !queue.isCopy(record)) {
                    if !rich { try queue.rememberDeletedBase(record, local: local) }
                    try retainReceipt(annotation: local, incoming: nil, changeTag: nil,
                        operation: "delete", destination: destination, messageID: nil, outcome: .deletionConflict)
                } else {
                    changes.deleted += try repository.applyCloudKitDeletions(recordIdsToDelete: [record], database: connection.database)
                }
            }
            for annotation in annotations {
                guard let record = annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.invalidMetadata }
                let result: (added: [Annotation], updated: [Annotation])
                // An unsent delete takes precedence over old zone events. Once delivered, iCloud-only restores are allowed.
                if let item = try queue.cloudDelete(record), !item.protectsRemote(annotation) { continue }
                if let incoming = incoming[record] {
                    guard try AnnotationCloudPlainRecord.bytes(incoming.annotation) == AnnotationCloudPlainRecord.bytes(annotation) else {
                        throw AnnotationCloudEnvelopeError.mismatchedAnnotation
                    }
                    result = try importEnvelope(incoming, destination: destination) {
                        try repository.applyCloudKitSaves(annotationsToSave: [annotation], database: connection.database, rich: true)
                    }
                } else if let local = try self.annotation(record: record), try hasRichVersion(local) {
                    // A legacy client cannot overwrite a rich body with only
                    // its preview, even if its plain timestamp is newer.
                    try retainReceipt(annotation: annotation, incoming: nil, changeTag: nil,
                        operation: "save", destination: destination, messageID: nil, outcome: .plainConflict)
                    result = ([], [])
                } else {
                    result = try repository.applyCloudKitSaves(annotationsToSave: [annotation], database: connection.database)
                }
                changes.added += result.added; changes.updated += result.updated
            }
            try repository.deleteUnusedTags(database: connection.database)
            return changes
        }
    }

    private func importEnvelope(_ incoming: AnnotationCloudIncoming, destination: AnnotationExchangeDestination,
                                applyOriginal: () throws -> (added: [Annotation], updated: [Annotation])) throws
        -> (added: [Annotation], updated: [Annotation]) {
        let envelope = incoming.envelope, meta = envelope.metadata
        guard let record = incoming.annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        // A deleted rich row leaves its immutable head behind. Replays must not become conflicts against that head.
        let queue = AnnotationSyncQueue(db: connection.database)
        if let time = try queue.deleted(record), (incoming.annotation.lastModified ?? 0) <= time / 1000,
           try queue.both { return ([], []) }
        if !(try ledger.hasInstalledSchema()) { try ledger.installSchema() }
        let message = try messageID(destination: destination, record: record, metadata: meta)
        // This durable inbox retains the EXACT original bytes and unknown keys.
        // A separate small receipt retains actual plain fields and metadata.
        _ = try ledger.recordIncoming(messageID: message, destination: destination, namespace: meta.namespace,
            annotationUUID: meta.annotationUUID, revision: meta.revision,
            payload: envelope.payload, expectedDigest: meta.payloadSHA256)
        let receipt = try receiptIdentity(annotation: incoming.annotation, incoming: envelope,
            changeTag: incoming.changeTag, operation: "save", destination: destination)
        if try recordedOutcome(scope: destination.account, receipt: receipt) != nil { return ([], []) }

        func retain(_ outcome: ImportOutcome) throws -> (added: [Annotation], updated: [Annotation]) {
            try retainReceipt(annotation: incoming.annotation, incoming: envelope, changeTag: incoming.changeTag,
                operation: "save", destination: destination, messageID: message, outcome: outcome)
            return ([], [])
        }
        guard case .supported(let decoded, _) = try TorahAnnotationEnvelopeCodec.decode(envelope.payload) else {
            return try retain(.unsupported)
        }
        guard envelope.annotationMatches, decoded.deletionState == .active, decoded.richBody != nil else {
            return try retain(.conflict)
        }
        let existing = try ledger.currentVersion(namespace: meta.namespace, annotationUUID: meta.annotationUUID)
        if let existing {
            if existing.mutationID == meta.mutationID && existing.payloadDigest == meta.payloadSHA256 {
                guard let current = try annotation(record: record),
                      try AnnotationCloudPlainRecord.bytes(current) == AnnotationCloudPlainRecord.bytes(incoming.annotation),
                      try ledger.captureSource(annotationUUID: existing.annotationUUID).digest == existing.sourceDigest else {
                    return try retain(.conflict)
                }
                return try retain(.alreadyReceived)
            }
            let fields = try AnnotationEnvelopeJSONCodec.decodeObject(existing.payload)
            if let origin = fields[Self.originKey]?.object,
               origin["accountScope"]?.string == destination.account,
               origin["mutationID"]?.string == meta.mutationID.uuidString,
               origin["payloadSHA256"]?.string == meta.payloadSHA256 {
                guard try ledger.captureSource(annotationUUID: existing.annotationUUID).digest == existing.sourceDigest,
                      try hasRetainedRemoteWitness(annotation: incoming.annotation,
                        metadata: envelope.originalMetadata, destination: destination) else {
                    return try retain(.conflict)
                }
                return try retain(.alreadyReceived)
            }
            // Another device may upload its locally rebound projection after
            // an ordinary tag/metadata pipeline pass. Its NEW local mutation
            // must never collide with the original immutable remote mutation.
            // An unchanged return is data-equivalent only after checking every
            // nonlocal envelope field and the original complete plain record.
            if try isUnchangedProjectionEcho(incoming, existing: existing, localFields: fields) {
                return try retain(.alreadyReceived)
            }
            // A CloudKit timestamp is not a causal relation between rich
            // versions. Even an ACKed local edit needs an explicit current-head
            // comparison before a different complete body becomes current.
            return try retain(.conflict)
        }
        if let pending = try pending(record) {
            let queue = AnnotationSyncQueue(db: connection.database)
            if pending.operation == "delete", let deletion = try queue.deleted(record) {
                if (incoming.annotation.lastModified ?? 0) <= deletion / 1000 { return try retain(.older) }
            } else if try !queue.isCopy(record) { return try retain(.conflict) }
        }
        if let previous = try ledger.version(mutationID: meta.mutationID) {
            // A mutation ID cannot be reused for different actual input bytes.
            _ = previous
            return try retain(.conflict)
        }
        if let local = try annotation(record: record), let remoteTime = incoming.annotation.lastModified,
           remoteTime == local.lastModified, existing != nil {
            return try retain(.conflict)
        }
        let result = try applyOriginal()
        guard let saved = result.added.first ?? result.updated.first, let id = saved.id,
              result.added.count + result.updated.count == 1 else { return try retain(.older) }
        let actualUUID: UUID
        if let resolved = try AnnotationExchangeIdentity.resolve(database: connection.database,
            annotationID: id, originalRecordID: saved.ckRecordId) {
            actualUUID = resolved
        } else {
            // This is the explicit authenticated import transaction, never an
            // inert lookup. Deterministic legacy identity was checked before I/O.
            actualUUID = try AnnotationExchangeIdentity.registerLegacy(database: connection.database,
                annotationID: id, originalRecordID: record)
        }
        guard actualUUID == meta.annotationUUID else { throw AnnotationCloudEnvelopeError.mismatchedAnnotation }
        let source = try ledger.captureSource(annotationUUID: actualUUID)
        var fields = try AnnotationEnvelopeJSONCodec.decodeObject(envelope.payload)
        fields["source"] = .object(source.metadata)
        // A remote save's intent digest is not authority for a local intent.
        fields.removeValue(forKey: "otzariaLocalBodyCommit")
        fields[Self.originKey] = .object([
            "schemaVersion": .integer(1), "accountScope": .string(destination.account),
            "messageID": .string(message.uuidString), "mutationID": .string(meta.mutationID.uuidString),
            "payloadSHA256": .string(meta.payloadSHA256), "remoteRevision": .integer(meta.revision),
        ])
        let payload = try AnnotationExchangeValidation.canonical(.object(fields))
        let projectionMutationID = UUID()
        let committed = try ledger.commitLocal(mutationID: projectionMutationID, payload: payload,
            expectedSource: source, expectedRevision: existing?.revision ?? 0)
        guard committed.deliveries.isEmpty,
              let version = try ledger.version(mutationID: projectionMutationID) else {
            throw AnnotationCloudEnvelopeError.corruptReceipt
        }
        // Existing consent alone creates native work. The original CloudKit
        // queue is untouched, so importing never echoes back to CloudKit.
        try ledger.enqueueLinkedVersion(version)
        try retainReceipt(annotation: incoming.annotation, incoming: envelope, changeTag: incoming.changeTag,
            operation: "save", destination: destination, messageID: message, outcome: .applied)
        return result
    }

    private static let originKey = "otzariaCloudImport"

    private func isUnchangedProjectionEcho(_ incoming: AnnotationCloudIncoming,
                                          existing: AnnotationExchangeVersion,
                                          localFields: ActionObject) throws -> Bool {
        var remote = try AnnotationEnvelopeJSONCodec.decodeObject(incoming.envelope.payload)
        guard let origin = remote[Self.originKey]?.object,
              origin["schemaVersion"]?.integer == 1,
              origin["mutationID"]?.string == existing.mutationID.uuidString,
              origin["payloadSHA256"]?.string == existing.payloadDigest,
              let record = incoming.annotation.ckRecordId,
              let local = try annotation(record: record),
              try AnnotationCloudPlainRecord.bytes(local) == AnnotationCloudPlainRecord.bytes(incoming.annotation),
              try ledger.captureSource(annotationUUID: existing.annotationUUID).digest == existing.sourceDigest else { return false }
        var retained = localFields
        for key in ["source", Self.originKey, "otzariaLocalBodyCommit"] {
            remote.removeValue(forKey: key); retained.removeValue(forKey: key)
        }
        return try AnnotationExchangeValidation.canonical(.object(remote))
            == AnnotationExchangeValidation.canonical(.object(retained))
    }

    func reviews(destination: AnnotationExchangeDestination, limit: Int = 100) throws -> [Review] {
        guard (1...100).contains(limit) else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        return try withOwnedTransaction {
            guard try hasReceiptSchema(install: false) else { return [] }
            let rows = try connection.database.fetch(query: """
                SELECT receipt_id, record_name, message_id, outcome FROM main.\(Self.receipts)
                WHERE account_scope = ? AND destination_json = ? AND resolved_by IS NULL
                AND outcome IN ('conflict', 'unsupported', 'plain_conflict', 'deletion_conflict')
                ORDER BY rowid LIMIT ?;
                """, parameters: [destination.account, try Self.scope(destination), limit]) { row in
                    (try Self.text(row, 0), try Self.text(row, 1), row.isNull(at: 2) ? nil : try Self.text(row, 2), try Self.text(row, 3))
                }
            return try rows.map { row in
                guard let outcome = ImportOutcome(rawValue: row.3) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                let message = row.2.flatMap(UUID.init(uuidString:))
                guard (row.2 == nil) == (message == nil) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                return .init(id: row.0, recordID: row.1, messageID: message, outcome: outcome,
                    incoming: try message.flatMap { try ledger.incomingBytes(messageID: $0, destination: destination) })
            }
        }
    }

    /// A real successful CloudKit operation is required at the caller. Both
    /// original ACK paths call this while already holding their actual DB and
    /// account/profile lifetimes; this method never reacquires those locks.
    @discardableResult
    func recordAcknowledgementLocked(_ value: AnnotationCloudUploadValue,
                                     destination: AnnotationExchangeDestination) throws -> Int64 {
        guard sqlite3_get_autocommit(connection.database.dbPointer) == 0 else {
            throw AnnotationCloudEnvelopeError.unavailableOwner
        }
        try validateOutgoingLocked(value)
        let before = sqlite3_total_changes64(connection.database.dbPointer)
        try retainReceipt(annotation: value.annotation, incoming: value.envelope, changeTag: nil,
            operation: "upload", destination: destination, messageID: nil, outcome: .uploaded)
        let after = sqlite3_total_changes64(connection.database.dbPointer)
        guard after >= before, after - before <= 1 else { throw AnnotationCloudEnvelopeError.stalePending }
        return after - before
    }

    /// This is local authorization for the exact server record just fetched.
    /// The caller must still use that CKRecord's real change tag with the
    /// original server compare-and-swap. A true result makes no database write,
    /// preserving the original pending/ACK witness across the remote operation.
    func authorizeUpload(_ value: AnnotationCloudUploadValue, remote: RemoteObservation,
                         destination: AnnotationExchangeDestination,
                         account: AnnotationLocalEditorLifetime) throws -> Bool {
        try withOwnedTransaction(account: account) {
            try validateOutgoingLocked(value)
            guard let record = value.annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.invalidMetadata }
            if case let .plain(other, _) = remote, value.envelope == nil,
               try AnnotationSyncQueue(db: connection.database).cloudWins(local: value.annotation, remote: other) {
                return false
            }
            if try explicitlyKept(value, remote: remote, destination: destination) { return true }
            switch remote {
            case .missing:
                // A real deletion followed by a newer edit deliberately recreates this plain record.
                if value.envelope == nil, let deleted = try AnnotationSyncQueue(db: connection.database).deleted(record),
                   (value.annotation.lastModified ?? 0) > deleted / 1000 { return true }
                let known = try hasKnownRemote(record: record, destination: destination)
                if !known { return true }
            case .plain(let annotation, _):
                guard annotation.ckRecordId?.utf8.elementsEqual(record.utf8) == true else {
                    throw AnnotationCloudEnvelopeError.mismatchedAnnotation
                }
                // The unchanged original plain-note path remains available.
                // A first rich conversion over a remote plain version is shown
                // for explicit review rather than assuming a causal relation.
                if value.envelope == nil { return true }
            case .rich(let incoming):
                guard incoming.annotation.ckRecordId?.utf8.elementsEqual(record.utf8) == true,
                      incoming.envelope.annotationMatches else { break }
                if let outgoing = value.envelope,
                   incoming.envelope.metadata.namespace == outgoing.metadata.namespace,
                   incoming.envelope.metadata.annotationUUID == outgoing.metadata.annotationUUID {
                    let metadata = incoming.envelope.metadata
                    if metadata == outgoing.metadata, incoming.envelope.payload == outgoing.payload,
                       try AnnotationCloudPlainRecord.bytes(incoming.annotation)
                            == AnnotationCloudPlainRecord.bytes(value.annotation) { return true }
                    if let ancestor = try ledger.version(mutationID: metadata.mutationID),
                       ancestor.namespace == outgoing.metadata.namespace,
                       ancestor.annotationUUID == outgoing.metadata.annotationUUID,
                       ancestor.payloadDigest == metadata.payloadSHA256,
                       ancestor.payload == incoming.envelope.payload,
                       ancestor.revision <= outgoing.metadata.revision,
                       try hasRetainedRemoteWitness(annotation: incoming.annotation,
                            metadata: incoming.envelope.originalMetadata, destination: destination) { return true }
                    let fields = try AnnotationEnvelopeJSONCodec.decodeObject(outgoing.payload)
                    if let origin = fields[Self.originKey]?.object,
                       origin["accountScope"]?.string == destination.account,
                       origin["mutationID"]?.string == metadata.mutationID.uuidString,
                       origin["payloadSHA256"]?.string == metadata.payloadSHA256,
                       let message = origin["messageID"]?.string.flatMap(UUID.init(uuidString:)),
                       try ledger.incomingBytes(messageID: message, destination: destination) == incoming.envelope.payload,
                       try hasRetainedRemoteWitness(annotation: incoming.annotation,
                            metadata: incoming.envelope.originalMetadata, destination: destination) {
                        return true
                    }
                    // An unchanged receiver-side projection can return to the
                    // origin device. Compare all nonlocal fields against its
                    // actual immutable ancestor before allowing a newer save.
                    var remoteFields = try AnnotationEnvelopeJSONCodec.decodeObject(incoming.envelope.payload)
                    if let origin = remoteFields[Self.originKey]?.object,
                       let id = origin["mutationID"]?.string.flatMap(UUID.init(uuidString:)),
                       let ancestor = try ledger.version(mutationID: id),
                       ancestor.namespace == outgoing.metadata.namespace,
                       ancestor.annotationUUID == outgoing.metadata.annotationUUID,
                       ancestor.revision <= outgoing.metadata.revision,
                       origin["payloadSHA256"]?.string == ancestor.payloadDigest {
                        var earlier = try AnnotationEnvelopeJSONCodec.decodeObject(ancestor.payload)
                        for key in ["source", Self.originKey, "otzariaLocalBodyCommit"] {
                            remoteFields.removeValue(forKey: key); earlier.removeValue(forKey: key)
                        }
                        let samePlain: Bool
                        if ancestor.mutationID == outgoing.metadata.mutationID {
                            samePlain = try AnnotationCloudPlainRecord.bytes(incoming.annotation)
                                == AnnotationCloudPlainRecord.bytes(value.annotation)
                        } else {
                            let witness = try AnnotationCloudEnvelope.Metadata(namespace: ancestor.namespace,
                                annotationUUID: ancestor.annotationUUID, mutationID: ancestor.mutationID,
                                revision: ancestor.revision, payloadSHA256: ancestor.payloadDigest,
                                annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(incoming.annotation)))
                            samePlain = try hasRetainedRemoteWitness(annotation: incoming.annotation,
                                metadata: witness.bytes, destination: destination)
                        }
                        if samePlain, try AnnotationExchangeValidation.canonical(.object(remoteFields))
                            == AnnotationExchangeValidation.canonical(.object(earlier)) { return true }
                    }
                }
            }
            try retainRemoteConflict(remote, local: value.annotation, destination: destination)
            return false
        }
    }

    func reviewSnapshots(annotationID: Int64?, expectedRecordID: String?, destination: AnnotationExchangeDestination,
                         account: AnnotationLocalEditorLifetime) throws -> [ReviewSnapshot] {
        try withOwnedTransaction(account: account) {
            let record: String?
            if let annotationID {
                guard let expectedRecordID, let value = try annotation(id: annotationID), let key = value.ckRecordId,
                      key.utf8.elementsEqual(expectedRecordID.utf8) else {
                    throw AnnotationCloudEnvelopeError.staleSource
                }
                record = key
            } else {
                guard expectedRecordID == nil else { throw AnnotationCloudEnvelopeError.staleSource }
                record = nil
            }
            let receipts = try storedReceipts(destination: destination, record: record, unresolvedOnly: true)
                .filter { ["conflict", "unsupported", "plain_conflict", "deletion_conflict"].contains($0.outcome) }
            return try receipts.map { receipt in
                let current = try annotation(record: receipt.record)
                let uuid = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: receipt.record)
                let source = try ledger.captureSource(annotationUUID: uuid)
                let version = try ledger.hasInstalledSchema()
                    ? ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: uuid) : nil
                let incoming = try retainedIncoming(receipt, destination: destination)
                let pending = try pending(receipt.record)
                let nativeBlocked = try hasPendingNative(uuid)
                let canKeep = current != nil && (pending == nil || pending?.operation == "upload")
                let supported: Bool
                if let incoming, incoming.envelope.annotationMatches,
                   case .supported(let document, _) = try TorahAnnotationEnvelopeCodec.decode(incoming.envelope.payload) {
                    supported = document.deletionState == .active && document.richBody != nil
                } else { supported = false }
                let kind: ReviewKind = receipt.operation == "delete" ? .deletion
                    : receipt.outcome == "unsupported" ? .unsupported : incoming == nil ? .plain : .rich
                return .init(id: receipt.id, kind: kind, currentPreview: current?.note,
                    incomingPreview: try AnnotationCloudPlainRecord.annotation(bytes: receipt.plain).note,
                    canKeepLocal: canKeep,
                    canAcceptIncoming: canKeep && (supported || receipt.operation == "delete") && !nativeBlocked,
                    owner: self, account: account, destination: destination, receipt: receipt,
                    annotation: current, annotationUUID: uuid, source: source, version: version,
                    incoming: incoming, pending: pending, writes: try writeStamp())
            }
        }
    }

    /// Explicit review applies exactly the displayed snapshot. Both previous
    /// versions remain immutable; a stale token cannot be repaired by looking
    /// up its ID again. Native pending/uncertain work is never discarded here.
    func resolve(_ snapshot: ReviewSnapshot, choice: ReviewChoice,
                 account: AnnotationLocalEditorLifetime, repository: AnnotationRepository) throws -> Annotation? {
        let currentConnection = try repository.captureLocalEditorConnection()
        guard snapshot.owner === self, snapshot.account === account,
              currentConnection.database === connection.database,
              currentConnection.lifetime === connection.lifetime,
              currentConnection.databaseURL == connection.databaseURL else { throw AnnotationCloudEnvelopeError.unavailableOwner }
        return try withOwnedTransaction(account: account) {
            guard try writeStamp() == snapshot.writes,
                  try storedReceipts(destination: snapshot.destination, record: snapshot.receipt.record,
                    id: snapshot.id).first == snapshot.receipt,
                  snapshot.receipt.resolvedBy == nil,
                  try pending(snapshot.receipt.record) == snapshot.pending,
                  try ledger.captureSource(annotationUUID: snapshot.annotationUUID) == snapshot.source else {
                throw AnnotationCloudEnvelopeError.staleSource
            }
            let version = try ledger.hasInstalledSchema()
                ? ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: snapshot.annotationUUID) : nil
            guard version == snapshot.version, let original = snapshot.annotation, let id = original.id,
                  let current = try annotation(id: id),
                  try AnnotationCloudPlainRecord.bytes(current) == AnnotationCloudPlainRecord.bytes(original) else {
                throw AnnotationCloudEnvelopeError.staleSource
            }
            let resolutionID = UUID()
            let result: Annotation?
            switch choice {
            case .keepLocal:
                guard snapshot.canKeepLocal else { throw AnnotationCloudEnvelopeError.unsupportedBody }
                // Inert review never registers a legacy alias. The explicit
                // choice does, so its durable authorization binds the real
                // original row/tag identities rather than an absent witness.
                _ = try registerOriginalIdentity(current, expected: snapshot.annotationUUID)
                try connection.syncPending.addPendingSync(ckRecordId: snapshot.receipt.record, operation: "upload")
                result = current
            case .acceptIncoming:
                guard snapshot.canAcceptIncoming, try !hasPendingNative(snapshot.annotationUUID) else {
                    throw AnnotationCloudEnvelopeError.unsupportedBody
                }
                if snapshot.receipt.operation == "delete" {
                    _ = try registerOriginalIdentity(current, expected: snapshot.annotationUUID)
                    let links = try ledger.nativeLinks(namespace: AnnotationLocalEditorPersistence.namespace,
                        annotationUUID: snapshot.annotationUUID)
                    var consent = try ledger.nativeConsentObservation(namespace: AnnotationLocalEditorPersistence.namespace,
                        annotationUUID: snapshot.annotationUUID)
                    for link in links where link.active {
                        consent = try ledger.unlinkNativeCopy(link, expectedConsent: consent)
                    }
                    try deleteReviewedPending(snapshot.pending)
                    let deleted = try repository.applyCloudKitDeletions(recordIdsToDelete: [snapshot.receipt.record],
                        database: connection.database)
                    guard deleted.count == 1, deleted[0].id == id, try annotation(id: id) == nil else {
                        throw AnnotationCloudEnvelopeError.staleSource
                    }
                    if let version {
                        // The original ledger requires an absent original row
                        // for a tombstone. Its prior full body stays immutable;
                        // no native deletion or outgoing CloudKit echo is made.
                        let absent = try ledger.captureSource(annotationUUID: snapshot.annotationUUID)
                        guard !absent.exists else { throw AnnotationCloudEnvelopeError.staleSource }
                        var fields = try AnnotationEnvelopeJSONCodec.decodeObject(version.payload)
                        fields["source"] = .object(absent.metadata)
                        fields["richBody"] = .null; fields["textPreview"] = .string("")
                        fields["deletionState"] = .string("tombstone")
                        fields.removeValue(forKey: "otzariaLocalBodyCommit")
                        fields.removeValue(forKey: Self.originKey)
                        fields["otzariaCloudDeletion"] = .object([
                            "schemaVersion": .integer(1), "accountScope": .string(snapshot.destination.account),
                            "receiptID": .string(snapshot.id), "priorMutationID": .string(version.mutationID.uuidString),
                        ])
                        let commit = try ledger.commitLocal(mutationID: resolutionID,
                            payload: AnnotationExchangeValidation.canonical(.object(fields)),
                            expectedSource: absent, expectedRevision: version.revision)
                        guard commit.deliveries.isEmpty else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                    }
                    try repository.deleteUnusedTags(database: connection.database)
                    result = nil
                    break
                }
                guard let incoming = snapshot.incoming, incoming.envelope.annotationMatches,
                      case .supported(let document, _) = try TorahAnnotationEnvelopeCodec.decode(incoming.envelope.payload),
                      document.deletionState == .active, document.richBody != nil else {
                    throw AnnotationCloudEnvelopeError.unsupportedBody
                }
                if !(try ledger.hasInstalledSchema()) { try ledger.installSchema() }
                _ = try repository.updateCloudKitAnnotation(db: connection.database, ann: incoming.annotation, existingId: id)
                let uuid = try registerOriginalIdentity(current, expected: snapshot.annotationUUID)
                let fresh = try ledger.captureSource(annotationUUID: uuid)
                var fields = try AnnotationEnvelopeJSONCodec.decodeObject(incoming.envelope.payload)
                fields["source"] = .object(fresh.metadata); fields.removeValue(forKey: "otzariaLocalBodyCommit")
                fields[Self.originKey] = .object([
                    "schemaVersion": .integer(1), "accountScope": .string(snapshot.destination.account),
                    "messageID": .string(snapshot.receipt.message!),
                    "mutationID": .string(incoming.envelope.metadata.mutationID.uuidString),
                    "payloadSHA256": .string(incoming.envelope.metadata.payloadSHA256),
                    "remoteRevision": .integer(incoming.envelope.metadata.revision),
                ])
                let commit = try ledger.commitLocal(mutationID: resolutionID,
                    payload: AnnotationExchangeValidation.canonical(.object(fields)), expectedSource: fresh,
                    expectedRevision: version?.revision ?? 0)
                guard commit.deliveries.isEmpty, let accepted = try ledger.version(mutationID: resolutionID) else {
                    throw AnnotationCloudEnvelopeError.corruptReceipt
                }
                try ledger.enqueueLinkedVersion(accepted)
                try deleteReviewedPending(snapshot.pending)
                guard let actual = try annotation(id: id) else { throw AnnotationCloudEnvelopeError.staleSource }
                result = actual
            }
            let resolvedSource = try ledger.captureSource(annotationUUID: snapshot.annotationUUID)
            let resolvedVersion = try ledger.hasInstalledSchema()
                ? ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: snapshot.annotationUUID) : nil
            let resolution = try resolutionBytes(choice: choice, local: result ?? current,
                source: resolvedSource, version: resolvedVersion)
            try connection.database.execute(query: """
                UPDATE main.\(Self.receipts) SET resolved_by=?, resolution_json=?
                WHERE account_scope=? AND destination_json=? AND receipt_id=? AND resolved_by IS NULL;
                """, parameters: [resolutionID.uuidString, String(decoding: resolution, as: UTF8.self),
                    snapshot.destination.account, try Self.scope(snapshot.destination), snapshot.id])
            guard sqlite3_changes64(connection.database.dbPointer) == 1 else { throw AnnotationCloudEnvelopeError.staleSource }
            return result
        }
    }

    private func validateOutgoingLocked(_ value: AnnotationCloudUploadValue) throws {
        guard let id = value.annotation.id, let current = try annotation(id: id),
              try AnnotationCloudPlainRecord.bytes(current) == AnnotationCloudPlainRecord.bytes(value.annotation),
              let record = current.ckRecordId else {
            throw AnnotationCloudEnvelopeError.staleSource
        }
        let uuid = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: record)
        let version = try ledger.hasInstalledSchema()
            ? ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: uuid) : nil
        if let envelope = value.envelope {
            guard let version, version.mutationID == envelope.metadata.mutationID,
                  version.payload == envelope.payload, version.payloadDigest == envelope.metadata.payloadSHA256,
                  try ledger.captureSource(annotationUUID: uuid).digest == version.sourceDigest,
                  try digest.sha256(AnnotationCloudPlainRecord.bytes(current)) == envelope.metadata.annotationSHA256 else {
                throw AnnotationCloudEnvelopeError.staleSource
            }
        } else if version != nil { throw AnnotationCloudEnvelopeError.staleSource }
    }

    private func hasPendingNative(_ uuid: UUID) throws -> Bool {
        let links = try ledger.nativeLinks(namespace: AnnotationLocalEditorPersistence.namespace,
            annotationUUID: uuid, activeOnly: false)
        if try !ledger.unresolvedLinkedReconciliations(for: links).isEmpty { return true }
        for link in links {
            if try ledger.linkedDeliveries(for: link).contains(where: {
                $0.state == .pending || $0.state == .dispatchMayHaveOccurred || $0.state == .needsReview
            }) { return true }
        }
        return false
    }

    private func retainedIncoming(_ receipt: StoredReceipt, destination: AnnotationExchangeDestination) throws -> AnnotationCloudIncoming? {
        guard let metadata = receipt.metadata else { return nil }
        guard let message = receipt.message.flatMap(UUID.init(uuidString:)),
              let payload = try ledger.incomingBytes(messageID: message, destination: destination) else {
            throw AnnotationCloudEnvelopeError.corruptReceipt
        }
        let annotation = try AnnotationCloudPlainRecord.annotation(bytes: receipt.plain)
        return .init(annotation: annotation, envelope: try .init(annotation: annotation, metadata: metadata,
            payload: payload, digest: digest), changeTag: receipt.changeTag)
    }

    private func hasKnownRemote(record: String, destination: AnnotationExchangeDestination) throws -> Bool {
        guard try hasReceiptSchema(install: false) else { return false }
        let found = try connection.database.fetch(query: """
            SELECT 1 FROM main.\(Self.receipts) WHERE account_scope=? AND destination_json=?
            AND record_name=? COLLATE BINARY AND (outcome IN ('uploaded','applied')
                OR resolved_by IS NOT NULL OR operation='delete') LIMIT 1;
            """, parameters: [destination.account, try Self.scope(destination), record]) { $0.int64(at: 0) }
        return !found.isEmpty
    }

    private func hasRetainedRemoteWitness(annotation: Annotation, metadata: Data,
                                           destination: AnnotationExchangeDestination) throws -> Bool {
        guard let record = annotation.ckRecordId, try hasReceiptSchema(install: false) else { return false }
        let rows = try connection.database.fetch(query: """
            SELECT outcome,resolution_json FROM main.\(Self.receipts)
            WHERE account_scope=? AND destination_json=? AND record_name=? COLLATE BINARY
            AND annotation_base64=? COLLATE BINARY AND metadata_base64=? COLLATE BINARY
            AND (outcome IN ('uploaded','applied') OR resolved_by IS NOT NULL) LIMIT 100;
            """, parameters: [destination.account, try Self.scope(destination), record,
                AnnotationCloudPlainRecord.bytes(annotation).base64EncodedString(), metadata.base64EncodedString()]) {
                (try Self.text($0, 0), $0.isNull(at: 1) ? nil : try Self.text($0, 1))
            }
        for (outcome, resolution) in rows {
            if outcome == ImportOutcome.uploaded.rawValue || outcome == ImportOutcome.applied.rawValue { return true }
            if let resolution,
               try AnnotationEnvelopeJSONCodec.decodeObject(Data(resolution.utf8))["choice"]?.string == ReviewChoice.acceptIncoming.rawValue {
                return true
            }
        }
        return false
    }

    private func storedReceipts(destination: AnnotationExchangeDestination, record: String? = nil,
                                id: String? = nil, unresolvedOnly: Bool = false,
                                resolvedOnly: Bool = false) throws -> [StoredReceipt] {
        guard try hasReceiptSchema(install: false) else { return [] }
        var parameters: [Any] = [destination.account, try Self.scope(destination)]
        var predicate = "account_scope=? AND destination_json=?"
        if let record { predicate += " AND record_name=? COLLATE BINARY"; parameters.append(record) }
        if let id { predicate += " AND receipt_id=?"; parameters.append(id) }
        if unresolvedOnly { predicate += " AND resolved_by IS NULL AND outcome IN ('conflict','unsupported','plain_conflict','deletion_conflict')" }
        if resolvedOnly { predicate += " AND resolved_by IS NOT NULL" }
        return try connection.database.fetch(query: """
            SELECT receipt_id,record_name,message_id,annotation_base64,metadata_base64,change_tag_base64,
                   operation,outcome,resolved_by,resolution_json FROM main.\(Self.receipts)
            WHERE \(predicate) ORDER BY rowid DESC LIMIT 100;
            """, parameters: parameters) { row in
                func optionalText(_ index: Int32) throws -> String? { row.isNull(at: index) ? nil : try Self.text(row, index) }
                func data(_ index: Int32) throws -> Data? {
                    guard let text = try optionalText(index) else { return nil }
                    guard let value = Data(base64Encoded: text), value.base64EncodedString() == text else {
                        throw AnnotationCloudEnvelopeError.corruptReceipt
                    }
                    return value
                }
                guard let plain = try data(3) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                let tagData = try data(5), tag = tagData.flatMap { String(data: $0, encoding: .utf8) }
                guard (tagData == nil) == (tag == nil) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                return .init(id: try Self.text(row, 0), record: try Self.text(row, 1),
                    operation: try Self.text(row, 6), outcome: try Self.text(row, 7), message: try optionalText(2),
                    plain: plain, metadata: try data(4), changeTag: tag, resolvedBy: try optionalText(8),
                    resolution: try optionalText(9).map { Data($0.utf8) })
            }
    }

    private func registerOriginalIdentity(_ annotation: Annotation, expected: UUID) throws -> UUID {
        guard let id = annotation.id, let record = annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.staleSource }
        let uuid: UUID
        if let existing = try AnnotationExchangeIdentity.resolve(database: connection.database,
            annotationID: id, originalRecordID: record) { uuid = existing }
        else {
            uuid = try AnnotationExchangeIdentity.registerLegacy(database: connection.database,
                annotationID: id, originalRecordID: record)
        }
        guard uuid == expected, try ledger.captureSource(annotationUUID: uuid).exists else {
            throw AnnotationCloudEnvelopeError.mismatchedAnnotation
        }
        return uuid
    }

    private func deleteReviewedPending(_ pending: Pending?) throws {
        guard let pending else { return }
        try connection.database.execute(query: "DELETE FROM main.sync_pending WHERE rowid=? AND ck_record_id=? COLLATE BINARY AND operation='upload' AND queued_at=?;",
            parameters: [pending.rowID, pending.recordID, pending.queuedAt])
        guard sqlite3_changes64(connection.database.dbPointer) == 1 else { throw AnnotationCloudEnvelopeError.stalePending }
    }

    private func resolutionBytes(choice: ReviewChoice, local: Annotation,
                                 source: AnnotationExchangeSourceWitness, version: AnnotationExchangeVersion?) throws -> Data {
        try AnnotationExchangeValidation.canonical(.object([
            "schemaVersion": .integer(1), "choice": .string(choice.rawValue),
            "localPlainSHA256": .string(digest.sha256(AnnotationCloudPlainRecord.bytes(local))),
            "localMutationID": version.map { .string($0.mutationID.uuidString) } ?? .null,
            "localPayloadSHA256": version.map { .string($0.payloadDigest) } ?? .null,
            "localSourceSHA256": .string(source.digest),
        ]))
    }

    private func explicitlyKept(_ value: AnnotationCloudUploadValue, remote: RemoteObservation,
                                destination: AnnotationExchangeDestination) throws -> Bool {
        guard let record = value.annotation.ckRecordId else { return false }
        let currentPlain = try digest.sha256(AnnotationCloudPlainRecord.bytes(value.annotation))
        let uuid = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: record)
        let source = try ledger.captureSource(annotationUUID: uuid)
        for receipt in try storedReceipts(destination: destination, record: record, resolvedOnly: true) {
            guard let bytes = receipt.resolution else { continue }
            let fields = try AnnotationEnvelopeJSONCodec.decodeObject(bytes)
            guard fields["schemaVersion"]?.integer == 1, fields["choice"]?.string == ReviewChoice.keepLocal.rawValue,
                  fields["localPlainSHA256"]?.string == currentPlain,
                  fields["localSourceSHA256"]?.string == source.digest,
                  fields["localMutationID"] == (value.envelope.map { .string($0.metadata.mutationID.uuidString) } ?? .null),
                  fields["localPayloadSHA256"] == (value.envelope.map { .string($0.metadata.payloadSHA256) } ?? .null) else { continue }
            switch remote {
            case .missing: if receipt.operation == "delete" { return true }
            case .plain(let annotation, let tag):
                if receipt.operation == "save", receipt.metadata == nil,
                   try receipt.plain == AnnotationCloudPlainRecord.bytes(annotation),
                   receipt.changeTag == nil || receipt.changeTag?.utf8.elementsEqual(tag?.utf8 ?? "".utf8) == true { return true }
            case .rich(let incoming):
                if receipt.operation == "save", receipt.metadata == incoming.envelope.originalMetadata,
                   try receipt.plain == AnnotationCloudPlainRecord.bytes(incoming.annotation),
                   receipt.changeTag == nil || receipt.changeTag?.utf8.elementsEqual(incoming.changeTag?.utf8 ?? "".utf8) == true { return true }
            }
        }
        return false
    }

    private func retainRemoteConflict(_ remote: RemoteObservation, local: Annotation,
                                      destination: AnnotationExchangeDestination) throws {
        switch remote {
        case .missing:
            try retainReceipt(annotation: local, incoming: nil, changeTag: nil, operation: "delete",
                destination: destination, messageID: nil, outcome: .deletionConflict)
        case .plain(let annotation, let tag):
            try retainReceipt(annotation: annotation, incoming: nil, changeTag: tag, operation: "save",
                destination: destination, messageID: nil, outcome: .plainConflict)
        case .rich(let incoming):
            if !(try ledger.hasInstalledSchema()) { try ledger.installSchema() }
            guard let record = incoming.annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.invalidMetadata }
            let metadata = incoming.envelope.metadata
            let message = try messageID(destination: destination, record: record, metadata: metadata)
            _ = try ledger.recordIncoming(messageID: message, destination: destination, namespace: metadata.namespace,
                annotationUUID: metadata.annotationUUID, revision: metadata.revision,
                payload: incoming.envelope.payload, expectedDigest: metadata.payloadSHA256)
            let outcome: ImportOutcome
            if case .unsupported = try TorahAnnotationEnvelopeCodec.decode(incoming.envelope.payload) { outcome = .unsupported }
            else { outcome = .conflict }
            try retainReceipt(annotation: incoming.annotation, incoming: incoming.envelope, changeTag: incoming.changeTag,
                operation: "save", destination: destination, messageID: message, outcome: outcome)
        }
    }

    func annotation(id: Int64) throws -> Annotation? {
        let rows = try connection.database.fetch(query: "SELECT * FROM main.annotations WHERE id = ?;", parameters: [id]) {
            connection.mapRow($0, [])
        }
        guard rows.count <= 1 else { throw AnnotationCloudEnvelopeError.staleSource }
        guard var value = rows.first else { return nil }
        value.tags = try connection.database.fetch(query: """
            SELECT t.name FROM main.tags t INNER JOIN main.annotation_tags a ON t.id = a.tagId
            WHERE a.annotationId = ? ORDER BY t.name COLLATE NOCASE ASC;
            """, parameters: [id]) { $0.string(at: 0) ?? "" }
        return value
    }

    func annotation(record: String) throws -> Annotation? {
        let ids = try connection.database.fetch(query: "SELECT id, ckRecordId FROM main.annotations WHERE ckRecordId = ? COLLATE NOCASE;",
            parameters: [record]) { (row: SQLiteRow) in (row.int64(at: 0), try Self.text(row, 1)) }
        guard ids.count <= 1 else { throw AnnotationCloudEnvelopeError.staleSource }
        guard let match = ids.first else { return nil }
        guard match.1.utf8.elementsEqual(record.utf8) else { throw AnnotationCloudEnvelopeError.staleSource }
        return try annotation(id: match.0)
    }

    private func hasRichVersion(_ value: Annotation) throws -> Bool {
        guard try ledger.hasInstalledSchema(), let id = value.id,
              let uuid = try AnnotationExchangeIdentity.resolve(database: connection.database,
                  annotationID: id, originalRecordID: value.ckRecordId) else { return false }
        return try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: uuid) != nil
    }

    private func pending(_ record: String) throws -> Pending? {
        let rows = try connection.database.fetch(query: """
            SELECT rowid, ck_record_id, operation, queued_at FROM main.sync_pending
            WHERE ck_record_id = ? COLLATE NOCASE;
            """, parameters: [record]) { row in
                Pending(rowID: row.int64(at: 0), recordID: try Self.text(row, 1),
                        operation: try Self.text(row, 2), queuedAt: row.int64(at: 3))
            }
        guard rows.count <= 1 else { throw AnnotationCloudEnvelopeError.stalePending }
        if let row = rows.first {
            guard row.rowID > 0, row.recordID.utf8.elementsEqual(record.utf8),
                  ["upload", "delete"].contains(row.operation), row.queuedAt >= 0 else {
                throw AnnotationCloudEnvelopeError.stalePending
            }
        }
        return rows.first
    }

    private func writeStamp() throws -> AnnotationLocalEditorCloudWriteStamp {
        let total = sqlite3_total_changes64(connection.database.dbPointer)
        let versions = try connection.database.fetch(query: "PRAGMA data_version;") { $0.int64(at: 0) }
        guard total >= 0, versions.count == 1, versions[0] >= 0 else { throw AnnotationCloudEnvelopeError.stalePending }
        return .init(totalChanges: total, dataVersion: versions[0])
    }

    func withOwnedTransaction<T>(account: AnnotationLocalEditorLifetime? = nil, _ body: () throws -> T) throws -> T {
        guard account !== connection.lifetime else { throw AnnotationCloudEnvelopeError.unavailableOwner }
        return try connection.database.withSerializedAccess {
            guard sqlite3_get_autocommit(connection.database.dbPointer) != 0 else {
                throw AnnotationCloudEnvelopeError.unavailableOwner
            }
            return try connection.lifetime.withCurrent {
                func transaction() throws -> T {
                    var result: T?
                    try connection.database.transaction {
                        try Task.checkCancellation()
                        result = try body()
                        try Task.checkCancellation()
                    }
                    guard let result else { throw AnnotationCloudEnvelopeError.corruptReceipt }
                    return result
                }
                if let account { return try account.withCurrent { try transaction() } }
                return try transaction()
            }
        }
    }

    private func messageID(destination: AnnotationExchangeDestination, record: String,
                           metadata: AnnotationCloudEnvelope.Metadata) throws -> UUID {
        let raw = try AnnotationExchangeValidation.canonical(.array([
            .string("otzaria.cloud-envelope-message.v1"), destination.canonicalValue,
            .string(record), .string(metadata.mutationID.uuidString), .string(metadata.payloadSHA256),
        ]))
        let hash = try digest.sha256(raw)
        guard AnnotationExchangeValidation.digest(hash) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        let hex = Array(hash.utf8)
        var bytes: [UInt8] = try stride(from: 0, to: 32, by: 2).map {
            guard let value = UInt8(String(decoding: hex[$0..<($0 + 2)], as: UTF8.self), radix: 16) else {
                throw AnnotationCloudEnvelopeError.corruptReceipt
            }
            return value
        }
        bytes[6] = (bytes[6] & 0x0f) | 0x80; bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private func receiptIdentity(annotation: Annotation, incoming: AnnotationCloudEnvelope?, changeTag: String?,
                                 operation: String, destination: AnnotationExchangeDestination) throws -> String {
        try digest.sha256(AnnotationExchangeValidation.canonical(.array([
            .string("otzaria.cloud-import-receipt.v1"), destination.canonicalValue, .string(operation),
            .string(AnnotationCloudPlainRecord.bytes(annotation).base64EncodedString()),
            incoming.map { .string($0.originalMetadata.base64EncodedString()) } ?? .null,
            changeTag.map { .string(Data($0.utf8).base64EncodedString()) } ?? .null,
        ])))
    }

    private func retainReceipt(annotation: Annotation, incoming: AnnotationCloudEnvelope?, changeTag: String?,
                               operation: String, destination: AnnotationExchangeDestination,
                               messageID: UUID?, outcome: ImportOutcome) throws {
        guard let record = annotation.ckRecordId, !record.isEmpty, record.utf8.count <= 512,
              AnnotationExchangeValidation.digest(destination.account) else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        let plain = try AnnotationCloudPlainRecord.bytes(annotation)
        guard plain.count <= 8_388_608, (changeTag?.utf8.count ?? 0) <= 6_144 else {
            throw AnnotationExchangeError.payloadTooLarge
        }
        _ = try hasReceiptSchema(install: true)
        let id = try receiptIdentity(annotation: annotation, incoming: incoming, changeTag: changeTag,
            operation: operation, destination: destination)
        if let old = try recordedOutcome(scope: destination.account, receipt: id) {
            guard old == outcome else { throw AnnotationCloudEnvelopeError.corruptReceipt }
            return
        }
        try connection.database.execute(query: """
            INSERT INTO main.\(Self.receipts)
            (account_scope, destination_json, receipt_id, record_name, message_id, annotation_base64, metadata_base64, change_tag_base64, operation, outcome)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, parameters: [destination.account, try Self.scope(destination), id, record, messageID.map { $0.uuidString as Any } ?? NSNull(),
                plain.base64EncodedString(), incoming.map { $0.originalMetadata.base64EncodedString() as Any } ?? NSNull(),
                changeTag.map { Data($0.utf8).base64EncodedString() as Any } ?? NSNull(), operation, outcome.rawValue])
        guard sqlite3_changes64(connection.database.dbPointer) == 1 else { throw AnnotationCloudEnvelopeError.corruptReceipt }
    }

    private static func scope(_ destination: AnnotationExchangeDestination) throws -> String {
        guard let value = String(data: try AnnotationExchangeValidation.canonical(destination.canonicalValue), encoding: .utf8),
              value.utf8.count <= 16_384 else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        return value
    }

    private func recordedOutcome(scope: String, receipt: String) throws -> ImportOutcome? {
        guard try hasReceiptSchema(install: false) else { return nil }
        let values = try connection.database.fetch(query: "SELECT outcome FROM main.\(Self.receipts) WHERE account_scope = ? AND receipt_id = ?;",
            parameters: [scope, receipt]) { try Self.text($0, 0) }
        guard values.count <= 1 else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        guard let value = values.first else { return nil }
        guard let outcome = ImportOutcome(rawValue: value) else { throw AnnotationCloudEnvelopeError.corruptReceipt }
        return outcome
    }

    private func hasReceiptSchema(install: Bool) throws -> Bool {
        let db = connection.database
        let temporary = try db.fetch(query: "SELECT name FROM sqlite_temp_master WHERE name = ? COLLATE NOCASE OR tbl_name = ? COLLATE NOCASE;",
            parameters: [Self.receipts, Self.receipts]) { $0.string(at: 0) }
        guard temporary.isEmpty else { throw AnnotationExchangeError.schemaMismatch }
        func objects() throws -> [(String, String, String, String?)] {
            try db.fetch(query: "SELECT name, type, tbl_name, sql FROM main.sqlite_master WHERE name = ? COLLATE NOCASE OR tbl_name = ? COLLATE NOCASE;",
                parameters: [Self.receipts, Self.receipts]) { (try Self.text($0, 0), try Self.text($0, 1), try Self.text($0, 2), $0.string(at: 3)) }
        }
        var values = try objects()
        if values.isEmpty {
            guard install else { return false }
            try db.execute(query: Self.receiptSQL); values = try objects()
        }
        func normalized(_ sql: String) -> String { sql.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }
        let tables = values.filter { $0.1 == "table" }, indexes = values.filter { $0.1 == "index" }
        guard values.count == 2, tables.count == 1, indexes.count == 1,
              tables[0].0 == Self.receipts, tables[0].2 == Self.receipts,
              tables[0].3.map(normalized) == normalized(Self.receiptSQL),
              indexes[0].0 == "sqlite_autoindex_\(Self.receipts)_1", indexes[0].2 == Self.receipts,
              indexes[0].3 == nil else { throw AnnotationExchangeError.schemaMismatch }
        return true
    }

    private static func text(_ row: SQLiteRow, _ column: Int32) throws -> String {
        guard row.type(at: column) == SQLITE_TEXT, let value = row.string(at: column),
              value.utf8.count == Int(sqlite3_column_bytes(row.stmt, column)), !value.utf8.contains(0) else {
            throw AnnotationCloudEnvelopeError.corruptReceipt
        }
        return value
    }
}

enum AnnotationCloudUploadRecovery {
    case stop, split, skip

    static func decide(_ error: any Error, count: Int, attempted: Bool) -> Self {
        // A fetch failure affects the whole run. Never retry an ambiguous save or ACK.
        guard !attempted else { return .stop }
        switch error {
        case AnnotationLocalEditorCloudDeferral.invalidRecord, AnnotationLocalEditorCloudDeferral.sourceChanged,
             AnnotationLocalEditorCloudDeferral.pendingChanged, AnnotationCloudEnvelopeError.staleSource,
             AnnotationCloudEnvelopeError.stalePending, AnnotationCloudEnvelopeError.conflict,
             AnnotationCloudEnvelopeError.unsupportedBody, AnnotationCloudEnvelopeError.invalidMetadata:
            return count > 1 ? .split : .skip
        default: return .stop
        }
    }
}
