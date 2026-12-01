#if canImport(UnifiedDocumentsProvenance) && canImport(UnifiedDocumentsSDK)
import Foundation
import UnifiedDocumentsSDK
import UnifiedDocumentsProvenance

/// Actual PRO02 authority conformance over Otzaria's ORIGINAL parser and ledger.
/// The caller supplies its current native owner operation and an explicit target
/// choice. The historical AnytypeOriginalEditor account is not an Any-native
/// managed authority and must not be used to construct that operation.
@MainActor
final class OtzariaUnifiedAnnotationCarrierAuthority: UnifiedAnnotationCarrierAuthority {
    static let originalEnvelopeContract = "otzaria-original-envelope"

    private let ledger: AnnotationExchangeUnifiedDocumentsLedger
    private let consent: AnnotationExchangeUnifiedConsent
    private let observed: AnnotationExchangeUnifiedObservation
    private let originalTarget: UnifiedDocumentReference
    private let originalNativeVersion: String
    private let requireCurrentOriginalOwner: @MainActor () throws -> Void

    init(ledger: AnnotationExchangeUnifiedDocumentsLedger,
         consent: AnnotationExchangeUnifiedConsent,
         observed: AnnotationExchangeUnifiedObservation,
         target: UnifiedDocumentSnapshot,
         requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void) throws {
        try requireCurrentOriginalOwner()
        try ledger.requireCurrent()
        guard observed.belongs(to: ledger), consent.scope == ledger.scope,
              case .existingDocument(let selected) = consent.target,
              selected == target.reference, target.reference.scope == ledger.scope.documents,
              !target.nativeVersion.isEmpty else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        self.ledger = ledger; self.consent = consent; self.observed = observed
        originalTarget = target.reference; originalNativeVersion = target.nativeVersion
        self.requireCurrentOriginalOwner = requireCurrentOriginalOwner
    }

    /// Exact supported original bytes for prepareAttachment; no source projection
    /// is serialized as a replacement envelope. Unknown envelope fields survive.
    func originalEnvelope() throws -> UnifiedOpaquePayload {
        try requireCurrentOriginalOwner()
        let current = try ledger.observe()
        guard current.version.mutationID == observed.version.mutationID,
              current.version.payload == observed.version.payload,
              current.source.canonicalBytes == observed.source.canonicalBytes,
              current.nativeConsentDigest == observed.nativeConsentDigest else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
        return try .init(contractIdentifier: Self.originalEnvelopeContract,
            schemaVersion: Int(TorahAnnotationEnvelopeCodec.schemaVersion),
            bytes: observed.version.payload)
    }

    func admitAndRetainOriginalIntent(_ intent: UnifiedAnnotationCarrierIntent) async throws -> UnifiedAnnotationParserWitness {
        try requireCurrentOriginalOwner()
        let envelope = try parseAndBindOriginal(intent)
        let retained = try ledger.admitAndRetain(descriptor(intent), consent: consent, observed: observed)
        // COMMIT already happened if retention succeeded. An owner/source change
        // now suppresses this witness; it does not erase or replace the intention.
        try requireCurrentOriginalOwner()
        let current = try ledger.recheckOriginalSourceAndConsent(retained.intent)
        return try witness(for: intent, envelope: envelope, retained: current)
    }

    func recheckOriginalSourceAndConsent(_ intent: UnifiedAnnotationCarrierIntent) async throws -> UnifiedAnnotationParserWitness {
        try requireCurrentOriginalOwner()
        let envelope = try parseAndBindOriginal(intent)
        let retained = try ledger.recheckOriginalSourceAndConsent(descriptor(intent))
        try requireCurrentOriginalOwner()
        return try witness(for: intent, envelope: envelope, retained: retained)
    }

    /// Preserve a genuinely re-read immutable carrier without selecting it.
    /// If the producer reports sourceAuthorityRejected, keep its handle and the
    /// original intention for review; this function must not adopt it silently.
    func retainVerifiedUnselectedCarrier(_ carrier: UnifiedImmutableAnnotationCarrier,
                                        using original: UnifiedAnnotationEnvelopeCarrier) async throws -> AnnotationExchangeUnifiedRetainedIntent {
        try requireCurrentOriginalOwner()
        _ = try parseAndBindOriginal(carrier.intent)
        guard original.scope == ledger.scope.documents,
              carrier.authorityState == .unselectedImmutableCarrier else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        _ = try ledger.recheckOriginalSourceAndConsent(descriptor(carrier.intent))
        let returned = try await original.readOriginalEnvelope(carrier)
        try requireCurrentOriginalOwner()
        guard returned.bytes == observed.version.payload,
              returned.contractIdentifier.utf8.elementsEqual(Self.originalEnvelopeContract.utf8),
              returned.schemaVersion == Int(TorahAnnotationEnvelopeCodec.schemaVersion) else {
            throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
        }
        let retained = try ledger.recheckOriginalSourceAndConsent(descriptor(carrier.intent))
        let result = try ledger.retainUnselectedPreparation(operationID: carrier.intent.operationID,
            target: carrier.intent.document,
            originalReceipt: AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(carrier),
            expectedHead: retained.head)
        // Any receipt is already durable; refusal here suppresses delivery to a
        // retired presenter and never changes that historical commit to no-write.
        try requireCurrentOriginalOwner()
        try ledger.requireCurrent()
        return result
    }

    private func descriptor(_ intent: UnifiedAnnotationCarrierIntent) throws -> AnnotationExchangeUnifiedIntent {
        try .init(operationID: intent.operationID, purpose: .provenance,
            originalContract: intent.contract, originalBytes: intent.canonicalIntentBytes(),
            consentID: consent.id)
    }

    private func parseAndBindOriginal(_ intent: UnifiedAnnotationCarrierIntent) throws -> TorahAnnotationEnvelope {
        guard intent.contract.utf8.elementsEqual(UnifiedDocumentsProvenanceContract.carrier.utf8),
              intent.serverReadableConsent, intent.document == originalTarget,
              intent.document.scope == ledger.scope.documents,
              intent.namespace.utf8.elementsEqual(ledger.scope.namespace.utf8),
              intent.annotationUUID == ledger.scope.annotationUUID,
              intent.originalNativeVersion.utf8.elementsEqual(originalNativeVersion.utf8),
              intent.originalEnvelope.contractIdentifier.utf8.elementsEqual(Self.originalEnvelopeContract.utf8),
              intent.originalEnvelope.schemaVersion == Int(TorahAnnotationEnvelopeCodec.schemaVersion),
              intent.originalEnvelope.bytes == observed.version.payload else {
            throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
        }
        switch try TorahAnnotationEnvelopeCodec.decode(intent.originalEnvelope.bytes) {
        case .supported(let envelope, let originalBytes):
            guard originalBytes == observed.version.payload,
                  envelope.namespace.utf8.elementsEqual(intent.namespace.utf8),
                  envelope.annotationUUID == intent.annotationUUID, envelope.deletionState == .active else {
                throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
            }
            return envelope
        case .unsupported(let version, _):
            throw AnnotationExchangeError.unsupportedVersion(version)
        }
    }

    private func witness(for intent: UnifiedAnnotationCarrierIntent,
                         envelope: TorahAnnotationEnvelope,
                         retained: AnnotationExchangeUnifiedRetainedIntent) throws -> UnifiedAnnotationParserWitness {
        guard retained.sourceVersion.payload == intent.originalEnvelope.bytes,
              retained.intent.originalBytes == (try intent.canonicalIntentBytes()),
              retained.sourceVersion.payloadDigest == intent.envelopeSHA256,
              retained.intentDigest == (try intent.intentSHA256()) else {
            throw UnifiedAnnotationCarrierFailure.invalidParserWitness
        }
        // Hashes come from the ORIGINAL locally validated immutable version and
        // retained full intent, not an imported witness or a string URL.
        return try .init(namespace: envelope.namespace, annotationUUID: envelope.annotationUUID,
            envelopeSchemaVersion: Int(TorahAnnotationEnvelopeCodec.schemaVersion),
            envelopeSHA256: retained.sourceVersion.payloadDigest,
            intentSHA256: retained.intentDigest)
    }
}
#endif
