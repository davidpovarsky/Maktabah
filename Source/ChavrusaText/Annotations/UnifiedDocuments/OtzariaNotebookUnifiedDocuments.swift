#if canImport(NotebookUnifiedDocuments) && canImport(UnifiedDocumentsSDK) && canImport(NotebookKit)
import Foundation
import NotebookKit
import NotebookUnifiedDocuments
import UnifiedDocumentsSDK

/// Mounts the ORIGINAL Notebook consumer over the borrowed ORIGINAL managed
/// service and queue. Until cross-app authority exists, a prepared target may
/// be reviewed read-only; it cannot become an independent editable copy.
@MainActor
enum OtzariaNotebookUnifiedDocuments {
    // PRO02 is publishing the scoped AnyNativePresentationSession borrower.
    // Do not expose a retained editor backed by an unregistered escaped service
    // while that ORIGINAL operation/drain contract is missing.
    @available(*, unavailable, message: "Requires the published original AnyNativePresentationSession scoped borrower and drain registration before mounting.")
    static func makeUnselectedReview(
        ledger: AnnotationExchangeUnifiedDocumentsLedger,
        operationID: UUID,
        store: ManagedDocumentsAdapter,
        queue: ManagedDocumentsOfflineQueue,
        requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void
    ) async throws -> NotebookEditorSession {
        try requireCurrentOriginalOwner()
        let queueScope = await queue.scope
        try requireCurrentOriginalOwner()
        guard store.scope == ledger.scope.documents, queueScope == ledger.scope.documents,
              let retained = try ledger.retainedOriginalIntent(operationID: operationID),
              let reference = retained.target, retained.preparationReceipt != nil else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        _ = try ledger.recheckOriginalSourceAndConsent(retained.intent)
        let original = NotebookUnifiedEditorStorage(
            store: store, queue: queue, queueDrainPolicy: .hostManaged,
            resolveReference: { logicalID in
                try requireCurrentOriginalOwner()
                let current = try ledger.recheckOriginalSourceAndConsent(retained.intent)
                guard logicalID == reference.logicalID, current.target == reference,
                      current.preparationReceipt == retained.preparationReceipt else {
                    throw AnnotationExchangeUnifiedDocumentsError.staleObservation
                }
                return reference
            },
            registerReference: { _ in
                // Creation is not enrollment and must not invent a mapping.
                throw AnnotationExchangeUnifiedDocumentsError.sharedAuthorityUnavailable
            },
            selection: .readOnlyDocument
        )
        let storage = OriginalReviewStorage(original: original, ledger: ledger,
            retained: retained, requireCurrentOriginalOwner: requireCurrentOriginalOwner)
        let session = NotebookEditorSession(storage: storage,
            configuration: .init(toolbarCommands: []))
        try await session.open(documentID: NotebookUnifiedEditorStorage.documentID(for: reference.logicalID))
        try requireCurrentOriginalOwner()
        _ = try ledger.recheckOriginalSourceAndConsent(retained.intent)
        return session
    }

    /// This ownership guard delegates reads to PRO01's actual adapter. It does
    /// not reimplement projection, serialization, CAS, queueing or reconciliation.
    /// There is no mutation dispatch in the unselected review route.
    @MainActor
    private final class OriginalReviewStorage: NotebookEditorStorage {
        let original: NotebookUnifiedEditorStorage
        let ledger: AnnotationExchangeUnifiedDocumentsLedger
        let retained: AnnotationExchangeUnifiedRetainedIntent
        let requireCurrentOriginalOwner: @MainActor () throws -> Void

        init(original: NotebookUnifiedEditorStorage, ledger: AnnotationExchangeUnifiedDocumentsLedger,
             retained: AnnotationExchangeUnifiedRetainedIntent,
             requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void) {
            self.original = original; self.ledger = ledger; self.retained = retained
            self.requireCurrentOriginalOwner = requireCurrentOriginalOwner
        }

        func load(documentID: String) async throws -> NotebookEditorDocument {
            try requireCurrentOriginalOwner()
            _ = try ledger.recheckOriginalSourceAndConsent(retained.intent)
            let result = try await original.load(documentID: documentID)
            try requireCurrentOriginalOwner()
            let current = try ledger.recheckOriginalSourceAndConsent(retained.intent)
            guard current.target == retained.target,
                  current.preparationReceipt == retained.preparationReceipt,
                  result.capabilities == .readOnly else {
                throw AnnotationExchangeUnifiedDocumentsError.staleObservation
            }
            return result
        }

        func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument {
            throw NotebookEditorStorageError.permissionDenied
        }

        func save(changes: NotebookEditorChanges, basedOn: NotebookEditorDocument) async throws -> NotebookEditorDocument {
            throw NotebookEditorStorageError.permissionDenied
        }
    }
}
#endif
