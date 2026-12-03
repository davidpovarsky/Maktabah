#if canImport(UnifiedDocumentsSDK)
import Foundation
import OtzariaActionCore
import UnifiedDocumentsSDK

enum AnnotationExchangeUnifiedDocumentsError: Error, Equatable, Sendable {
    case wrongOwner, wrongScope, explicitConsentRequired, savedVersionRequired
    case staleObservation, invalidIntent, intentAlreadyRetained, revokedIntent
    case unsupportedSchema, corruptRecord, sharedAuthorityUnavailable
}

/// App-owned selection metadata. The document UUID and native scope are the
/// ORIGINAL identities; neither an SQLite row ID nor a second registry is used.
struct AnnotationExchangeUnifiedScope: Sendable, Equatable {
    let profileID: UUID
    let namespace: String
    let annotationUUID: UUID
    let documents: UnifiedDocumentScope

    init(profileID: UUID, namespace: String, annotationUUID: UUID,
         documents: UnifiedDocumentScope) throws {
        guard profileID != Self.zeroUUID, annotationUUID != Self.zeroUUID,
              AnnotationExchangeValidation.identifier(namespace) else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        self.profileID = profileID; self.namespace = namespace
        self.annotationUUID = annotationUUID; self.documents = documents
    }

    fileprivate static let zeroUUID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    var canonicalValue: ActionJSON {
        .object([
            "profileID": .string(profileID.uuidString), "namespace": .string(namespace),
            "annotationUUID": .string(annotationUUID.uuidString),
            "accountID": .string(documents.accountID),
            "workspaceID": .string(documents.workspaceID), "spaceID": .string(documents.spaceID)
        ])
    }
}

/// A live explicit host decision, deliberately not Decodable. A saved Boolean
/// or an imported envelope cannot mint renewed consent after revocation.
struct AnnotationExchangeUnifiedConsent: Sendable {
    enum Target: Sendable, Equatable {
        case existingDocument(UnifiedDocumentReference)
        case originalNativeSource(objectID: String)
    }
    let scope: AnnotationExchangeUnifiedScope
    let id: UUID
    let target: Target

    init(scope: AnnotationExchangeUnifiedScope, id: UUID, target: Target,
         serverReadableContentAcknowledged: Bool,
         serverReadableSourceMetadataAcknowledged: Bool,
         originalSourceRetentionAcknowledged: Bool) throws {
        guard id != AnnotationExchangeUnifiedScope.zeroUUID,
              serverReadableContentAcknowledged,
              serverReadableSourceMetadataAcknowledged,
              originalSourceRetentionAcknowledged else {
            throw AnnotationExchangeUnifiedDocumentsError.explicitConsentRequired
        }
        switch target {
        case .existingDocument(let reference):
            guard reference.scope == scope.documents else { throw AnnotationExchangeUnifiedDocumentsError.wrongScope }
        case .originalNativeSource(let objectID):
            guard AnnotationExchangeValidation.identifier(objectID) else { throw AnnotationExchangeUnifiedDocumentsError.wrongScope }
        }
        self.scope = scope; self.id = id; self.target = target
    }

    var originalDecisionBytes: Data {
        get throws {
            let selected: ActionJSON
            switch target {
            case .existingDocument(let reference):
                selected = .object(["kind": .string("existing-managed-document"),
                    "originalReferenceBase64": .string(try AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(reference).base64EncodedString())])
            case .originalNativeSource(let objectID):
                selected = .object(["kind": .string("original-native-source"), "objectID": .string(objectID)])
            }
            return try AnnotationExchangeValidation.canonical(.object([
                "contract": .string("otzaria-unified-consent-v1"),
                "scope": scope.canonicalValue, "consentID": .string(id.uuidString),
                "target": selected,
                "serverReadableContent": .bool(true), "serverReadableSourceMetadata": .bool(true),
                "originalSourceRetained": .bool(true)
            ]))
        }
    }
}

/// Only metadata about an ORIGINAL SDK intention. Its complete original bytes
/// are retained unchanged; the host neither decodes a document body from these
/// bytes for editing nor implements another request serializer or document store.
struct AnnotationExchangeUnifiedIntent: Sendable {
    enum Purpose: String, Sendable { case provenance, managedMigration = "managed_migration" }
    let operationID: UUID
    let purpose: Purpose
    let originalContract: String
    let originalBytes: Data
    let consentID: UUID

    init(operationID: UUID, purpose: Purpose, originalContract: String,
         originalBytes: Data, consentID: UUID) throws {
        guard operationID != AnnotationExchangeUnifiedScope.zeroUUID,
              consentID != AnnotationExchangeUnifiedScope.zeroUUID,
              !originalContract.isEmpty, originalContract.utf8.count <= 512,
              !originalContract.utf8.contains(0), !originalBytes.isEmpty,
              originalBytes.count <= Self.maximumBytes else {
            throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
        }
        self.operationID = operationID; self.purpose = purpose
        self.originalContract = originalContract; self.originalBytes = originalBytes
        self.consentID = consentID
    }

    // The carrier includes a base64-encoded original envelope; migration's
    // bounded preservation capsule is smaller. This is intent retention only.
    static let maximumBytes = 2 * TorahAnnotationEnvelopeCodec.maximumBytes + 65_536
}

struct AnnotationExchangeUnifiedHead: Sendable, Equatable {
    enum State: String, Sendable { case held, released, revoked }
    let generation: Int64
    let operationID: UUID
    let state: State

    /// No current release selects shared authority. A durable local staging row
    /// is not enforcement by the other apps, including after a restart.
    var selectsSharedAuthority: Bool { false }
}

struct AnnotationExchangeUnifiedRetainedIntent: Sendable {
    let intent: AnnotationExchangeUnifiedIntent
    let scope: AnnotationExchangeUnifiedScope
    let originalDecisionBytes: Data
    let consentRevoked: Bool
    let sourceVersion: AnnotationExchangeVersion
    let nativeConsentDigest: String
    let intentDigest: String
    let head: AnnotationExchangeUnifiedHead
    /// Exact ORIGINAL preparation/carrier receipt bytes, still unselected.
    let preparationReceipt: Data?
    let target: UnifiedDocumentReference?
}

/// Non-serializable observation from the same live ledger owner. It includes
/// full local source bytes, original version and the complete native-consent
/// history, so an absent -> link -> unlink cycle cannot renew a stale decision.
struct AnnotationExchangeUnifiedObservation: Sendable {
    fileprivate let ledgerOwner: AnnotationExchangeUnifiedDocumentsLedger
    let source: AnnotationExchangeSourceWitness
    let version: AnnotationExchangeVersion
    let nativeConsent: AnnotationExchangeNativeConsentObservation
    let nativeConsentDigest: String
    let head: AnnotationExchangeUnifiedHead?

    init(ledgerOwner: AnnotationExchangeUnifiedDocumentsLedger,
         source: AnnotationExchangeSourceWitness, version: AnnotationExchangeVersion,
         nativeConsent: AnnotationExchangeNativeConsentObservation,
         nativeConsentDigest: String, head: AnnotationExchangeUnifiedHead?) {
        self.ledgerOwner = ledgerOwner; self.source = source; self.version = version
        self.nativeConsent = nativeConsent; self.nativeConsentDigest = nativeConsentDigest; self.head = head
    }

    func belongs(to ledger: AnnotationExchangeUnifiedDocumentsLedger) -> Bool { ledgerOwner === ledger }
}
#endif
