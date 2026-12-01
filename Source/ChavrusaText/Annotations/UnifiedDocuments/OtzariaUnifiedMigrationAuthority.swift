#if canImport(UnifiedDocumentsMigration) && canImport(UnifiedDocumentsSDK)
import Foundation
import UnifiedDocumentsSDK
import UnifiedDocumentsMigration

/// The host-owned half of the ORIGINAL migration authority protocol. Local
/// retention/rollback are implemented, but cross-app staging admission remains
/// closed until the original provider supplies real discovery/write enforcement.
/// No parallel AnyApplicationSession, managed service or structural journal is
/// constructed here.
final class OtzariaUnifiedMigrationAuthority: UnifiedManagedMigrationAuthority, Sendable {
    let ledger: AnnotationExchangeUnifiedDocumentsLedger

    init(ledger: AnnotationExchangeUnifiedDocumentsLedger) { self.ledger = ledger }

    /// Explicit opt-in only. The ORIGINAL coordinator captures this plan after
    /// bounded native reads; we retain that exact Codable value and source cut.
    func retainOriginalPlan(_ plan: UnifiedManagedMigrationPlan,
                            consent: AnnotationExchangeUnifiedConsent,
                            observed: AnnotationExchangeUnifiedObservation) throws -> AnnotationExchangeUnifiedRetainedIntent {
        try validateScope(plan)
        guard consent.id == plan.consent.consentID, consent.scope == ledger.scope,
              case .originalNativeSource(let sourceObjectID) = consent.target,
              sourceObjectID.utf8.elementsEqual(plan.source.nativeObjectID.utf8) else {
            throw AnnotationExchangeUnifiedDocumentsError.explicitConsentRequired
        }
        try ledger.requireExistingNativeSource(objectID: plan.source.nativeObjectID,
                                               version: observed.version)
        return try ledger.admitAndRetain(intent(plan), consent: consent, observed: observed)
    }

    func requireSourceAuthorityAndStagingHold(for plan: UnifiedManagedMigrationPlan) async throws {
        try validateScope(plan)
        let retained = try ledger.recheckOriginalSourceAndConsent(intent(plan))
        try ledger.requireExistingNativeSource(objectID: plan.source.nativeObjectID,
                                               version: retained.sourceVersion)
        // An Otzaria-only row does not exclude the target from Pinkha/Notebook
        // listings or revoke a second mounted writer. There is no success path
        // here until that ORIGINAL shared provider contract is delivered.
        try ledger.requireSharedAuthorityEnforcement()
    }

    /// A future, fully admitted caller can retain a genuinely revalidated
    /// original receipt. This action still does not switch current authority.
    func retainRevalidatedPreparation(_ plan: UnifiedManagedMigrationPlan,
                                      coordinator: UnifiedManagedMigrationCoordinator,
                                      expectedHead: AnnotationExchangeUnifiedHead) async throws -> AnnotationExchangeUnifiedRetainedIntent {
        try validateScope(plan)
        _ = try ledger.recheckOriginalSourceAndConsent(intent(plan))
        let preparation = try await coordinator.revalidatePreparation(plan)
        try validatePreparation(preparation, plan: plan)
        _ = try ledger.recheckOriginalSourceAndConsent(intent(plan))
        return try ledger.retainUnselectedPreparation(operationID: plan.migrationID,
            target: preparation.target,
            originalReceipt: AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(preparation),
            expectedHead: expectedHead)
    }

    /// Roll back only the unselected local hold after the original SDK's fresh
    /// native source/target/backup checks. Neither source nor target is deleted,
    /// overwritten or relabeled as active by this operation.
    func rollbackUnselectedPreparation(_ plan: UnifiedManagedMigrationPlan,
                                       coordinator: UnifiedManagedMigrationCoordinator,
                                       expectedHead: AnnotationExchangeUnifiedHead) async throws -> AnnotationExchangeUnifiedHead {
        try validateScope(plan)
        _ = try ledger.recheckOriginalSourceAndConsent(intent(plan))
        let candidate = try await coordinator.prepareRollback(plan)
        try validatePreparation(candidate.preparation, plan: plan)
        let retained = try ledger.recheckOriginalSourceAndConsent(intent(plan))
        guard retained.head == expectedHead, retained.target == candidate.preparation.target,
              retained.preparationReceipt == (try AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(candidate.preparation)) else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
        return try ledger.releaseUnselectedHold(expectedHead, revokeConsent: false)
    }

    private func intent(_ plan: UnifiedManagedMigrationPlan) throws -> AnnotationExchangeUnifiedIntent {
        try .init(operationID: plan.migrationID, purpose: .managedMigration,
            originalContract: plan.contract,
            originalBytes: AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(plan),
            consentID: plan.consent.consentID)
    }

    private func validateScope(_ plan: UnifiedManagedMigrationPlan) throws {
        try ledger.requireCurrent()
        guard plan.contract.utf8.elementsEqual(UnifiedManagedMigrationPlan.contract.utf8),
              plan.source.scope == ledger.scope.documents,
              plan.source.logicalID == ledger.scope.annotationUUID,
              plan.consent.source == plan.source,
              plan.consent.serverReadableContentAcknowledged,
              plan.consent.serverReadableBackupAcknowledged,
              plan.consent.sourceRetentionAcknowledged,
              plan.sourceIsRetained, !plan.permitsAuthoritySwitch else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
    }

    private func validatePreparation(_ value: UnifiedManagedMigrationPreparation,
                                     plan: UnifiedManagedMigrationPlan) throws {
        guard value.contract.utf8.elementsEqual(plan.contract.utf8),
              value.migrationID == plan.migrationID, value.source == plan.source,
              value.target.scope == ledger.scope.documents,
              value.target.logicalID == ledger.scope.annotationUUID,
              value.consentID == plan.consent.consentID,
              value.sourceArchiveSHA256.utf8.elementsEqual(plan.archiveSHA256.utf8),
              !value.sourceWasDeleted, !value.permitsAuthoritySwitch, !value.provesPeerReplication else {
            throw AnnotationExchangeUnifiedDocumentsError.invalidIntent
        }
    }
}
#endif
