#if canImport(UnifiedDocumentsSDK)
import Foundation
import SQLite3
import OtzariaActionCore
import UnifiedDocumentsSDK

/// Additive metadata in the ORIGINAL Annotation Exchange database. It borrows
/// the captured connection, original ledger and owner; it opens no database,
/// holds no independently editable document body, and performs no native write.
final class AnnotationExchangeUnifiedDocumentsLedger: Sendable {
    let scope: AnnotationExchangeUnifiedScope
    private let connection: AnnotationLocalEditorConnection
    private let owner: AnnotationLocalEditorLifetime
    private let ledger: AnnotationExchangeLedger
    private let digest: any AnnotationExchangeDigesting

    init(scope: AnnotationExchangeUnifiedScope, connection: AnnotationLocalEditorConnection,
         owner: AnnotationLocalEditorLifetime, ledger: AnnotationExchangeLedger,
         digest: any AnnotationExchangeDigesting) throws {
        guard owner !== connection.lifetime else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
        try connection.requireCurrent(owner: owner)
        self.scope = scope; self.connection = connection; self.owner = owner
        self.ledger = ledger; self.digest = digest
    }

    private var database: SQLiteDatabase { connection.database }
    private static let schema = "otzaria_annotation_exchange_unified_schema"
    private static let prefix = "otzaria_annotation_exchange_unified_"
    private static let heads = "otzaria_annotation_exchange_unified_heads"
    private static let intents = "otzaria_annotation_exchange_unified_intents"
    private static let receipts = "otzaria_annotation_exchange_unified_receipts"

    var isCurrent: Bool { owner.isCurrent && connection.lifetime.isCurrent }
    func requireCurrent() throws { try connection.requireCurrent(owner: owner) }

    /// Read-only, including on a legacy DB. This does not install extension
    /// tables, create a local annotation, allocate a UUID or infer consent.
    func observe() throws -> AnnotationExchangeUnifiedObservation {
        try requireCurrent()
        var value: AnnotationExchangeUnifiedObservation?
        try database.transaction {
            try requireCurrent()
            let source = try ledger.captureSource(annotationUUID: scope.annotationUUID)
            guard source.exists,
                  let version = try ledger.currentVersion(namespace: scope.namespace,
                                                          annotationUUID: scope.annotationUUID) else {
                throw AnnotationExchangeUnifiedDocumentsError.savedVersionRequired
            }
            try validateOriginal(source: source, version: version)
            let consent = try ledger.nativeConsentObservation(namespace: scope.namespace,
                                                               annotationUUID: scope.annotationUUID)
            value = .init(ledgerOwner: self, source: source, version: version,
                nativeConsent: consent, nativeConsentDigest: try nativeConsentDigest(),
                head: try currentHead())
        }
        try requireCurrent()
        guard let value else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return value
    }

    /// Admit an explicit immutable intention, atomically retaining its bytes
    /// and local staging hold. The original annotation remains authoritative.
    /// This return is NOT permission for the SDK's cross-app staging callback.
    func admitAndRetain(_ intent: AnnotationExchangeUnifiedIntent,
                        consent: AnnotationExchangeUnifiedConsent,
                        observed: AnnotationExchangeUnifiedObservation) throws -> AnnotationExchangeUnifiedRetainedIntent {
        guard observed.belongs(to: self), consent.scope == scope,
              consent.id == intent.consentID else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        switch (intent.purpose, consent.target) {
        case (.provenance, .existingDocument(_)), (.managedMigration, .originalNativeSource(_)): break
        default: throw AnnotationExchangeUnifiedDocumentsError.explicitConsentRequired
        }
        let decision = try consent.originalDecisionBytes
        guard decision.count <= 8192 else { throw AnnotationExchangeUnifiedDocumentsError.invalidIntent }
        let decisionHash = try checkedHash(decision)
        let hash = try checkedHash(intent.originalBytes)
        var result: AnnotationExchangeUnifiedRetainedIntent?
        try transaction {
            try requireOriginalUnchanged(observed)
            guard try !isConsentRevoked(consent.id) else {
                throw AnnotationExchangeUnifiedDocumentsError.revokedIntent
            }
            if let existing = try retainedIntent(operationID: intent.operationID) {
                try requireSameIntent(existing, intent: intent, decision: decision,
                                      source: observed.version, consentDigest: observed.nativeConsentDigest)
                guard existing.head.operationID == intent.operationID, existing.head.state == .held else {
                    throw AnnotationExchangeUnifiedDocumentsError.revokedIntent
                }
                result = existing
                return
            }
            guard try currentHead() == observed.head else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            if observed.head?.state == .held {
                throw AnnotationExchangeUnifiedDocumentsError.intentAlreadyRetained
            }
            try installSchemaExplicitly()
            try database.execute(query: """
                INSERT INTO main.\(Self.intents)
                (operation_id, profile_id, namespace, annotation_uuid, account_id, workspace_id, space_id,
                 purpose, original_contract, intent_digest, intent_base64, consent_id, decision_base64, decision_digest, consent_revoked,
                 source_mutation_id, source_revision, source_digest, payload_digest, native_consent_digest)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?);
                """, parameters: [intent.operationID.uuidString] + scopeParameters + [
                    intent.purpose.rawValue, intent.originalContract, hash, intent.originalBytes.base64EncodedString(),
                    intent.consentID.uuidString, decision.base64EncodedString(), decisionHash, observed.version.mutationID.uuidString,
                    observed.version.revision, observed.version.sourceDigest, observed.version.payloadDigest,
                    observed.nativeConsentDigest])
            try advanceHead(from: observed.head, operationID: intent.operationID, state: .held)
            result = try retainedIntent(operationID: intent.operationID)
            guard result != nil else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        }
        // Metadata only. An owner retiring AFTER COMMIT does not undo retention
        // or authorize a different UUID. The caller must recheck before delivery.
        guard let result else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return result
    }

    /// Reopen/retry uses the complete stored ORIGINAL intention. New source
    /// bytes, a new CAS, or a revoked/replaced head cannot adopt its old UUID.
    func recheckOriginalSourceAndConsent(_ intent: AnnotationExchangeUnifiedIntent) throws -> AnnotationExchangeUnifiedRetainedIntent {
        try requireCurrent()
        var result: AnnotationExchangeUnifiedRetainedIntent?
        try database.transaction {
            try requireCurrent()
            guard let existing = try retainedIntent(operationID: intent.operationID),
                  !existing.consentRevoked,
                  existing.head.operationID == intent.operationID, existing.head.state == .held else {
                throw AnnotationExchangeUnifiedDocumentsError.revokedIntent
            }
            try requireSameIntent(existing, intent: intent,
                                  decision: existing.originalDecisionBytes,
                                  source: existing.sourceVersion,
                                  consentDigest: existing.nativeConsentDigest)
            let source = try ledger.captureSource(annotationUUID: scope.annotationUUID)
            guard let current = try ledger.currentVersion(namespace: scope.namespace,
                                                           annotationUUID: scope.annotationUUID),
                  sameVersion(current, existing.sourceVersion),
                  try nativeConsentDigest() == existing.nativeConsentDigest else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            try validateOriginal(source: source, version: current)
            result = existing
        }
        try requireCurrent()
        guard let result else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return result
    }

    /// A receipt remains historical and unselected. This stores exact original
    /// SDK bytes; current native state must still be revalidated by that SDK.
    func retainUnselectedPreparation(operationID: UUID, target: UnifiedDocumentReference,
                                     originalReceipt: Data,
                                     expectedHead: AnnotationExchangeUnifiedHead) throws -> AnnotationExchangeUnifiedRetainedIntent {
        guard target.scope == scope.documents,
              !originalReceipt.isEmpty, originalReceipt.count <= AnnotationExchangeUnifiedIntent.maximumBytes else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        let targetBytes = try Self.encodeOriginal(target)
        let receiptHash = try checkedHash(originalReceipt)
        var result: AnnotationExchangeUnifiedRetainedIntent?
        try transaction {
            guard let existing = try retainedIntent(operationID: operationID),
                  existing.head == expectedHead, existing.head.operationID == operationID,
                  existing.head.state == .held else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            _ = try recheckOriginalSourceAndConsent(existing.intent)
            if let prior = existing.preparationReceipt {
                guard prior == originalReceipt, existing.target == target else {
                    throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
                }
                result = existing
                return
            }
            try database.execute(query: """
                INSERT INTO main.\(Self.receipts)
                (operation_id, target_base64, receipt_base64, receipt_digest) VALUES (?, ?, ?, ?);
                """, parameters: [operationID.uuidString, targetBytes.base64EncodedString(),
                                    originalReceipt.base64EncodedString(), receiptHash])
            try advanceHead(from: expectedHead, operationID: operationID, state: .held)
            result = try retainedIntent(operationID: operationID)
            guard result != nil else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        }
        guard let result else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return result
    }

    /// Explicit reversal of an UNSELECTED staging candidate only. No native
    /// object, attachment, original source, revision or prior receipt is deleted.
    /// A source edit does not prevent revoking permission for future preparation.
    func releaseUnselectedHold(_ expected: AnnotationExchangeUnifiedHead,
                               revokeConsent: Bool) throws -> AnnotationExchangeUnifiedHead {
        var result: AnnotationExchangeUnifiedHead?
        try transaction {
            guard try currentHead() == expected, expected.state == .held else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            if revokeConsent {
                guard let retained = try retainedIntent(operationID: expected.operationID) else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                // The old immutable intentions retain a monotonic revocation
                // marker for this complete scoped decision. Advancing a later
                // head can never make the same consent UUID live again.
                try database.execute(query: """
                    UPDATE main.\(Self.intents) SET consent_revoked = 1
                    WHERE \(Self.scopePredicate) AND consent_id = ?;
                    """, parameters: scopeParameters + [retained.intent.consentID.uuidString])
            }
            try advanceHead(from: expected, operationID: expected.operationID,
                            state: revokeConsent ? .revoked : .released)
            result = try currentHead()
            guard result != nil else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        }
        guard let result else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return result
    }

    func retainedOriginalIntent(operationID: UUID) throws -> AnnotationExchangeUnifiedRetainedIntent? {
        try requireCurrent()
        var result: AnnotationExchangeUnifiedRetainedIntent?
        try database.transaction { result = try retainedIntent(operationID: operationID) }
        try requireCurrent()
        return result
    }

    /// Migration may name only the original, explicitly linked native copy of
    /// this exact saved version. A list result/title/URL cannot create a link.
    func requireExistingNativeSource(objectID: String,
                                     version: AnnotationExchangeVersion) throws {
        try requireCurrent()
        try database.transaction {
            guard let current = try ledger.currentVersion(namespace: scope.namespace,
                                                           annotationUUID: scope.annotationUUID),
                  sameVersion(current, version) else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            let links = try ledger.nativeLinks(namespace: scope.namespace, annotationUUID: scope.annotationUUID)
            let matches = links.filter {
                $0.destination.destination == "anytype.original" &&
                $0.destination.account.utf8.elementsEqual(scope.documents.accountID.utf8) &&
                $0.destination.space.utf8.elementsEqual(scope.documents.spaceID.utf8) &&
                $0.objectID.utf8.elementsEqual(objectID.utf8)
            }
            guard matches.count == 1, let link = matches.first,
                  link.confirmedLocalRevision == version.revision,
                  try ledger.unresolvedLinkedReconciliations(for: [link]).isEmpty,
                  try !ledger.linkedDeliveries(for: link).contains(where: {
                      $0.state == .pending || $0.state == .dispatchMayHaveOccurred || $0.state == .needsReview
                  }) else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
        }
        try requireCurrent()
    }

    /// No production proof is available yet. An Otzaria-only hold must never
    /// satisfy the original SDK's required cross-host staging authority.
    func requireSharedAuthorityEnforcement() throws -> Never {
        try requireCurrent()
        throw AnnotationExchangeUnifiedDocumentsError.sharedAuthorityUnavailable
    }

    private func transaction(_ body: () throws -> Void) throws {
        try requireCurrent()
        // Depends on accepted original SQLite seam 7fb7a62. The order is the
        // established DB -> presentation/source owner -> connection lifetime.
        try database.transaction(commitGuard: { commit in
            try self.owner.withCurrent {
                try self.connection.lifetime.withCurrent {
                    try Task.checkCancellation()
                    try commit()
                }
            }
        }) {
            try self.requireCurrent()
            try body()
        }
    }

    private func requireOriginalUnchanged(_ observed: AnnotationExchangeUnifiedObservation) throws {
        guard observed.belongs(to: self) else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
        let fresh = try ledger.captureSource(annotationUUID: scope.annotationUUID)
        guard fresh.canonicalBytes == observed.source.canonicalBytes,
              fresh.digest == observed.source.digest, fresh.exists,
              let version = try ledger.currentVersion(namespace: scope.namespace, annotationUUID: scope.annotationUUID),
              sameVersion(version, observed.version),
              try ledger.nativeConsentObservation(namespace: scope.namespace, annotationUUID: scope.annotationUUID) == observed.nativeConsent,
              try nativeConsentDigest() == observed.nativeConsentDigest else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
        try validateOriginal(source: fresh, version: version)
    }

    private func validateOriginal(source: AnnotationExchangeSourceWitness, version: AnnotationExchangeVersion) throws {
        guard source.exists, source.annotationUUID == scope.annotationUUID,
              version.annotationUUID == scope.annotationUUID,
              version.namespace.utf8.elementsEqual(scope.namespace.utf8),
              version.sourceDigest == source.digest,
              case .supported(let envelope, let bytes) = try TorahAnnotationEnvelopeCodec.decode(version.payload),
              bytes == version.payload, envelope.annotationUUID == scope.annotationUUID,
              envelope.namespace.utf8.elementsEqual(scope.namespace.utf8), envelope.deletionState == .active,
              try AnnotationExchangeValidation.canonical(.object(envelope.source)) ==
                  AnnotationExchangeValidation.canonical(.object(source.metadata)),
              try checkedHash(bytes) == version.payloadDigest else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
        guard let recordID = try AnnotationExchangeIdentity.originalRecordID(
            database: database, annotationUUID: scope.annotationUUID) else {
            throw AnnotationExchangeUnifiedDocumentsError.savedVersionRequired
        }
        let deleting = try database.fetch(query: """
            SELECT COUNT(*) FROM sync_pending WHERE ck_record_id = ? COLLATE NOCASE AND operation = 'delete';
            """, parameters: [recordID]) { $0.int64(at: 0) }.first ?? 0
        guard deleting == 0 else { throw AnnotationLocalEditorError.pendingDeletion }
    }

    private func nativeConsentDigest() throws -> String {
        let entries = try ledger.nativeLinks(namespace: scope.namespace, annotationUUID: scope.annotationUUID,
                                             activeOnly: false).sorted { $0.id.uuidString < $1.id.uuidString }.map { link in
            ActionJSON.object(["id": .string(link.id.uuidString), "scope": link.destination.canonicalValue,
                               "objectID": .string(link.objectID), "active": .bool(link.active)])
        }
        return try checkedHash(AnnotationExchangeValidation.canonical(.array(entries)))
    }

    private func sameVersion(_ lhs: AnnotationExchangeVersion, _ rhs: AnnotationExchangeVersion) -> Bool {
        lhs.mutationID == rhs.mutationID && lhs.annotationUUID == rhs.annotationUUID && lhs.revision == rhs.revision &&
            lhs.namespace.utf8.elementsEqual(rhs.namespace.utf8) && lhs.sourceDigest == rhs.sourceDigest &&
            lhs.payloadDigest == rhs.payloadDigest && lhs.payload == rhs.payload &&
            lhs.destinationsJSON.utf8.elementsEqual(rhs.destinationsJSON.utf8)
    }

    private func requireSameIntent(_ existing: AnnotationExchangeUnifiedRetainedIntent,
                                   intent: AnnotationExchangeUnifiedIntent, decision: Data,
                                   source: AnnotationExchangeVersion, consentDigest: String) throws {
        guard existing.scope == scope, existing.intent.operationID == intent.operationID,
              existing.intent.purpose == intent.purpose,
              existing.intent.originalContract.utf8.elementsEqual(intent.originalContract.utf8),
              existing.intent.originalBytes == intent.originalBytes,
              existing.intent.consentID == intent.consentID, existing.originalDecisionBytes == decision,
              existing.intentDigest == (try checkedHash(intent.originalBytes)),
              sameVersion(existing.sourceVersion, source), existing.nativeConsentDigest == consentDigest else {
            throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
        }
    }

    private var scopeText: [String] {
        [scope.profileID.uuidString, scope.namespace, scope.annotationUUID.uuidString,
         scope.documents.accountID, scope.documents.workspaceID, scope.documents.spaceID]
    }
    private var scopeParameters: [Any] { scopeText }
    private static let scopePredicate = "profile_id = ? AND namespace = ? AND annotation_uuid = ? AND account_id = ? AND workspace_id = ? AND space_id = ?"

    private func isConsentRevoked(_ consentID: UUID) throws -> Bool {
        guard try hasSchema() else { return false }
        let rows = try database.fetch(query: """
            SELECT COUNT(*) FROM main.\(Self.intents)
            WHERE \(Self.scopePredicate) AND consent_id = ? AND consent_revoked = 1;
            """, parameters: scopeParameters + [consentID.uuidString]) { $0.int64(at: 0) }
        guard rows.count == 1, let count = rows.first, count >= 0 else {
            throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
        }
        return count > 0
    }

    private func currentHead() throws -> AnnotationExchangeUnifiedHead? {
        guard try hasSchema() else { return nil }
        let values = try database.fetch(query: "SELECT generation, operation_id, state FROM main.\(Self.heads) WHERE \(Self.scopePredicate);",
            parameters: scopeParameters) { row -> AnnotationExchangeUnifiedHead in
                guard row.type(at: 0) == SQLITE_INTEGER, row.int64(at: 0) > 0,
                      let id = UUID(uuidString: try Self.text(row, 1)),
                      id.uuidString == (try Self.text(row, 1)),
                      let state = AnnotationExchangeUnifiedHead.State(rawValue: try Self.text(row, 2)) else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                return .init(generation: row.int64(at: 0), operationID: id, state: state)
            }
        guard values.count <= 1 else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return values.first
    }

    private func advanceHead(from expected: AnnotationExchangeUnifiedHead?, operationID: UUID,
                             state: AnnotationExchangeUnifiedHead.State) throws {
        let generation = expected?.generation ?? 0
        guard generation < Int64.max else { throw AnnotationExchangeUnifiedDocumentsError.staleObservation }
        if let expected {
            try database.execute(query: """
                UPDATE main.\(Self.heads) SET generation = ?, operation_id = ?, state = ?
                WHERE \(Self.scopePredicate) AND generation = ? AND operation_id = ? AND state = ?;
                """, parameters: [generation + 1, operationID.uuidString, state.rawValue] + scopeParameters +
                    [expected.generation, expected.operationID.uuidString, expected.state.rawValue])
        } else {
            try database.execute(query: """
                INSERT INTO main.\(Self.heads)
                (profile_id, namespace, annotation_uuid, account_id, workspace_id, space_id, generation, operation_id, state)
                VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?);
                """, parameters: scopeParameters + [operationID.uuidString, state.rawValue])
        }
        guard try database.fetch(query: "SELECT changes();", mapping: { $0.int64(at: 0) }).first == 1 else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
    }

    private func retainedIntent(operationID: UUID) throws -> AnnotationExchangeUnifiedRetainedIntent? {
        guard try hasSchema() else { return nil }
        let values = try database.fetch(query: """
            SELECT profile_id, namespace, annotation_uuid, account_id, workspace_id, space_id,
                   purpose, original_contract, intent_digest, intent_base64, consent_id, decision_base64,
                   source_mutation_id, source_revision, source_digest, payload_digest, native_consent_digest,
                   decision_digest, consent_revoked
            FROM main.\(Self.intents) WHERE operation_id = ?;
            """, parameters: [operationID.uuidString]) { row -> AnnotationExchangeUnifiedRetainedIntent in
                for index in 0..<6 {
                    guard try Self.text(row, Int32(index)).utf8.elementsEqual(self.scopeText[index].utf8) else {
                        throw AnnotationExchangeUnifiedDocumentsError.wrongScope
                    }
                }
                guard let purpose = AnnotationExchangeUnifiedIntent.Purpose(rawValue: try Self.text(row, 6)),
                      let consent = UUID(uuidString: try Self.text(row, 10)),
                      consent.uuidString == (try Self.text(row, 10)),
                      let mutation = UUID(uuidString: try Self.text(row, 12)),
                      mutation.uuidString == (try Self.text(row, 12)), row.type(at: 13) == SQLITE_INTEGER,
                      let version = try self.ledger.version(mutationID: mutation),
                      version.revision == row.int64(at: 13), version.annotationUUID == self.scope.annotationUUID,
                      version.namespace.utf8.elementsEqual(self.scope.namespace.utf8),
                      version.sourceDigest == (try Self.text(row, 14)),
                      version.payloadDigest == (try Self.text(row, 15)),
                      let head = try self.currentHead() else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                let bytes = try Self.bytes(row, 9, maximum: AnnotationExchangeUnifiedIntent.maximumBytes)
                let hash = try Self.text(row, 8), nativeConsent = try Self.text(row, 16)
                guard try self.checkedHash(bytes) == hash, AnnotationExchangeValidation.digest(nativeConsent) else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                let receipt = try self.preparationReceipt(operationID: operationID)
                let decision = try Self.bytes(row, 11, maximum: 8192)
                guard try self.checkedHash(decision) == Self.text(row, 17),
                      row.type(at: 18) == SQLITE_INTEGER, [Int64(0), 1].contains(row.int64(at: 18)) else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                return .init(intent: try .init(operationID: operationID, purpose: purpose,
                    originalContract: Self.text(row, 7), originalBytes: bytes, consentID: consent),
                    scope: self.scope, originalDecisionBytes: decision, consentRevoked: row.int64(at: 18) == 1,
                    sourceVersion: version, nativeConsentDigest: nativeConsent, intentDigest: hash,
                    head: head, preparationReceipt: receipt?.0, target: receipt?.1)
            }
        guard values.count <= 1 else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return values.first
    }

    private func preparationReceipt(operationID: UUID) throws -> (Data, UnifiedDocumentReference)? {
        let values = try database.fetch(query: "SELECT target_base64, receipt_base64, receipt_digest FROM main.\(Self.receipts) WHERE operation_id = ?;",
            parameters: [operationID.uuidString]) { row in
                let targetBytes = try Self.bytes(row, 0, maximum: 8192)
                let target = try JSONDecoder().decode(UnifiedDocumentReference.self, from: targetBytes)
                let receipt = try Self.bytes(row, 1, maximum: AnnotationExchangeUnifiedIntent.maximumBytes)
                guard target.scope == self.scope.documents,
                      try Self.encodeOriginal(target) == targetBytes,
                      try self.checkedHash(receipt) == Self.text(row, 2) else {
                    throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
                }
                return (receipt, target)
            }
        guard values.count <= 1 else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return values.first
    }

    private func checkedHash(_ bytes: Data) throws -> String {
        let value = try digest.sha256(bytes)
        guard AnnotationExchangeValidation.digest(value) else { throw AnnotationExchangeUnifiedDocumentsError.corruptRecord }
        return value
    }

    static func encodeOriginal<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private static func text(_ row: SQLiteRow, _ index: Int32) throws -> String {
        guard row.type(at: index) == SQLITE_TEXT, let pointer = sqlite3_column_text(row.stmt, index) else {
            throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
        }
        let bytes = Data(bytes: pointer, count: Int(sqlite3_column_bytes(row.stmt, index)))
        guard let text = String(data: bytes, encoding: .utf8), Data(text.utf8) == bytes else {
            throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
        }
        return text
    }

    private static func bytes(_ row: SQLiteRow, _ index: Int32, maximum: Int) throws -> Data {
        let encoded = try text(row, index)
        guard encoded.utf8.count <= 4 * ((maximum + 2) / 3),
              let bytes = Data(base64Encoded: encoded), bytes.count <= maximum,
              bytes.base64EncodedString().utf8.elementsEqual(encoded.utf8) else {
            throw AnnotationExchangeUnifiedDocumentsError.corruptRecord
        }
        return bytes
    }

    private static var definitions: [(name: String, sql: String)] {
        let maximum = 4 * ((AnnotationExchangeUnifiedIntent.maximumBytes + 2) / 3)
        let scopeColumns = """
            profile_id TEXT NOT NULL CHECK(length(profile_id) = 36),
            namespace TEXT NOT NULL CHECK(length(namespace) BETWEEN 1 AND 512),
            annotation_uuid TEXT NOT NULL CHECK(length(annotation_uuid) = 36),
            account_id TEXT NOT NULL CHECK(length(account_id) BETWEEN 1 AND 1024),
            workspace_id TEXT NOT NULL CHECK(length(workspace_id) BETWEEN 1 AND 1024),
            space_id TEXT NOT NULL CHECK(length(space_id) BETWEEN 1 AND 1024)
            """
        return [
            (schema, "CREATE TABLE \(schema) (singleton INTEGER PRIMARY KEY CHECK(singleton = 1), version INTEGER NOT NULL CHECK(typeof(version) = 'integer' AND version = 1))"),
            (heads, """
                CREATE TABLE \(heads) (
                    \(scopeColumns),
                    generation INTEGER NOT NULL CHECK(typeof(generation) = 'integer' AND generation > 0),
                    operation_id TEXT NOT NULL CHECK(length(operation_id) = 36),
                    state TEXT NOT NULL CHECK(state IN ('held', 'released', 'revoked')),
                    PRIMARY KEY(profile_id, namespace, annotation_uuid, account_id, workspace_id, space_id)
                )
                """),
            (intents, """
                CREATE TABLE \(intents) (
                    operation_id TEXT PRIMARY KEY NOT NULL CHECK(length(operation_id) = 36),
                    \(scopeColumns),
                    purpose TEXT NOT NULL CHECK(purpose IN ('provenance', 'managed_migration')),
                    original_contract TEXT NOT NULL CHECK(length(original_contract) BETWEEN 1 AND 512),
                    intent_digest TEXT NOT NULL CHECK(length(intent_digest) = 64),
                    intent_base64 TEXT NOT NULL CHECK(length(intent_base64) BETWEEN 1 AND \(maximum)),
                    consent_id TEXT NOT NULL CHECK(length(consent_id) = 36),
                    decision_base64 TEXT NOT NULL CHECK(length(decision_base64) BETWEEN 1 AND 10924),
                    decision_digest TEXT NOT NULL CHECK(length(decision_digest) = 64),
                    consent_revoked INTEGER NOT NULL CHECK(typeof(consent_revoked) = 'integer' AND consent_revoked IN (0, 1)),
                    source_mutation_id TEXT NOT NULL CHECK(length(source_mutation_id) = 36),
                    source_revision INTEGER NOT NULL CHECK(typeof(source_revision) = 'integer' AND source_revision > 0),
                    source_digest TEXT NOT NULL CHECK(length(source_digest) = 64),
                    payload_digest TEXT NOT NULL CHECK(length(payload_digest) = 64),
                    native_consent_digest TEXT NOT NULL CHECK(length(native_consent_digest) = 64),
                    FOREIGN KEY(source_mutation_id) REFERENCES otzaria_annotation_exchange_versions(mutation_id)
                )
                """),
            (receipts, """
                CREATE TABLE \(receipts) (
                    operation_id TEXT PRIMARY KEY NOT NULL CHECK(length(operation_id) = 36),
                    target_base64 TEXT NOT NULL CHECK(length(target_base64) BETWEEN 1 AND 10924),
                    receipt_base64 TEXT NOT NULL CHECK(length(receipt_base64) BETWEEN 1 AND \(maximum)),
                    receipt_digest TEXT NOT NULL CHECK(length(receipt_digest) = 64),
                    FOREIGN KEY(operation_id) REFERENCES \(intents)(operation_id)
                )
                """)
        ]
    }

    private func hasSchema() throws -> Bool {
        let names = Self.definitions.map(\.name)
        let temporary = try database.fetch(query: "SELECT name, tbl_name, coalesce(sql, '') FROM sqlite_temp_master;") { row in
            [try Self.text(row, 0), try Self.text(row, 1), try Self.text(row, 2)]
        }
        guard !temporary.contains(where: { row in row.contains(where: { value in value.lowercased().contains(Self.prefix) }) }) else {
            throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema
        }
        let objects = try database.fetch(query: "SELECT name, type, tbl_name, sql FROM main.sqlite_master;") { row in
            (try Self.text(row, 0), try Self.text(row, 1), try Self.text(row, 2), row.string(at: 3))
        }.filter { $0.0.lowercased().hasPrefix(Self.prefix) || $0.2.lowercased().hasPrefix(Self.prefix) }
        guard !objects.isEmpty else { return false }
        guard try ledger.hasInstalledSchema() else { throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema }
        for definition in Self.definitions {
            let actual = objects.filter { $0.0 == definition.name }
            guard actual.count == 1, actual[0].1 == "table", actual[0].2 == definition.name,
                  actual[0].3 == definition.sql else { throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema }
        }
        let automatic = objects.filter { !names.contains($0.0) }
        let expected = Set([Self.heads, Self.intents, Self.receipts].map { "sqlite_autoindex_" + $0 + "_1" })
        guard automatic.count == expected.count, Set(automatic.map { $0.0 }) == expected,
              automatic.allSatisfy({ $0.1 == "index" && $0.3 == nil }) else {
            throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema
        }
        let version = try database.fetch(query: "SELECT singleton, version FROM main.\(Self.schema);") { row in
            (row.type(at: 0), row.int64(at: 0), row.type(at: 1), row.int64(at: 1))
        }
        guard version.count == 1, version[0].0 == SQLITE_INTEGER, version[0].1 == 1,
              version[0].2 == SQLITE_INTEGER, version[0].3 == 1 else {
            throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema
        }
        return true
    }

    private func installSchemaExplicitly() throws {
        guard sqlite3_get_autocommit(database.dbPointer) == 0,
              try ledger.hasInstalledSchema() else { throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema }
        if try !hasSchema() {
            for definition in Self.definitions { try database.execute(query: definition.sql) }
            try database.execute(query: "INSERT INTO main.\(Self.schema) (singleton, version) VALUES (1, 1);")
        }
        guard try hasSchema() else { throw AnnotationExchangeUnifiedDocumentsError.unsupportedSchema }
    }
}
#endif
