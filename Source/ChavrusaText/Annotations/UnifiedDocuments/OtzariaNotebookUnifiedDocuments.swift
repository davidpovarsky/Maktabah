#if canImport(NotebookUnifiedDocuments) && canImport(UnifiedDocumentsSDK) && canImport(NotebookKit) && canImport(PinkhaAnyNative)
import Foundation
import Observation
import NotebookKit
import NotebookUnifiedDocuments
import PinkhaAnyNative
import UnifiedDocumentsSDK

/// A read-only review through the ORIGINAL managed workspace. This requires the
/// coherent original scoped-borrow API; a local ledger hold grants no authority
/// to create, edit, migrate or select a shared document.
@MainActor
enum OtzariaNotebookUnifiedDocuments {
    static func makeUnselectedReview(
        ledger: AnnotationExchangeUnifiedDocumentsLedger,
        operationID: UUID,
        presentation: AnyNativePresentationSession,
        sourceOwner: StudyWorkspaceMappingObservation,
        requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void
    ) async throws -> ReviewPresentation {
        try Task.checkCancellation()
        let hostOwner = try OriginalReviewSourceOwner(owner: sourceOwner,
            profileID: ledger.scope.profileID, requireCurrentOriginalOwner: requireCurrentOriginalOwner)
        var admitted = false
        defer { if !admitted { hostOwner.retire() } }
        let requireCurrentHostOwner: @MainActor () throws -> Void = { try hostOwner.requireCurrent() }
        guard let retained = try ledger.retainedOriginalIntent(operationID: operationID),
              let reference = retained.target, retained.preparationReceipt != nil,
              reference.scope == ledger.scope.documents,
              reference.logicalID == ledger.scope.annotationUUID else {
            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
        }
        try requireUnchanged(ledger: ledger, retained: retained,
                             requireCurrentOriginalOwner: requireCurrentHostOwner)
        let workspace = try await presentation.managedEditorWorkspace(
            expectedAccountID: reference.scope.accountID,
            expectedSpaceID: reference.scope.spaceID)
        try Task.checkCancellation()
        try requireUnchanged(ledger: ledger, retained: retained,
                             requireCurrentOriginalOwner: requireCurrentHostOwner)

        let storage = try OriginalReviewStorage(workspace: workspace, ledger: ledger,
            retained: retained, requireCurrentOriginalOwner: requireCurrentHostOwner)
        let review = try ReviewPresentation(workspace: workspace, storage: storage, sourceOwner: hostOwner)
        do {
            try await review.open(documentID: NotebookUnifiedEditorStorage.documentID(for: reference.logicalID))
            admitted = true
            return review
        } catch {
            await review.retireAndWait()
            throw error
        }
    }

    /// Retain this owner and mount its optional session only while isCurrent.
    /// Original scene/source invalidation and native account/Space revocation
    /// clear the published session synchronously. Explicit host close must still
    /// retire this owner; hiding an unchanged scene does not create a new owner.
    @MainActor @Observable
    final class ReviewPresentation {
        private(set) var session: NotebookEditorSession?
        var isCurrent: Bool { session != nil && sourceOwner.isCurrent && storage.isCurrent }
        @ObservationIgnored private let workspace: AnyNativeManagedWorkspace
        @ObservationIgnored private let storage: OriginalReviewStorage
        @ObservationIgnored private let sourceOwner: OriginalReviewSourceOwner
        @ObservationIgnored private var registration: UUID?

        fileprivate init(workspace: AnyNativeManagedWorkspace, storage: OriginalReviewStorage,
                         sourceOwner: OriginalReviewSourceOwner) throws {
            self.workspace = workspace
            self.storage = storage
            self.sourceOwner = sourceOwner
            session = NotebookEditorSession(storage: storage,
                configuration: .init(isReadOnly: true, supportedCommands: [],
                                     toolbarCommands: [], showsWritingBar: false))
            do {
                registration = try workspace.register(revoke: { [weak self] in self?.retire() }, drain: {
                    // Every read is already in this SAME workspace's awaited native
                    // slot. Its own drain joins it. Awaiting that slot from another
                    // native lifetime callback would create a close dependency.
                })
                try sourceOwner.bind(self)
            } catch {
                retire()
                throw error
            }
        }

        fileprivate func open(documentID: String) async throws {
            guard let session else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
            try await session.open(documentID: documentID)
            try Task.checkCancellation()
            try storage.requireCurrent()
            guard self.session === session else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
        }

        func retire() {
            storage.retire()
            session = nil
            if let registration {
                self.registration = nil
                workspace.unregister(registration)
            }
            sourceOwner.retire()
        }

        /// Explicit host close may join its own wrapper calls. Never invoke this
        /// from inside performEditorOperation or the native lifetime drain.
        func retireAndWait() async {
            retire()
            await storage.drain()
        }

        isolated deinit {
            storage.retire()
            sourceOwner.retire()
            if let registration { workspace.unregister(registration) }
        }
    }

    /// A presentation fence over the EXISTING source-owned mapping, never an
    /// account/document grant. Subscribe before the first native await, retain
    /// the exact epoch, and never adopt a replacement scene after publication.
    @MainActor
    fileprivate final class OriginalReviewSourceOwner {
        private let owner: StudyWorkspaceMappingObservation
        private let requireCurrentOriginalOwner: @MainActor () throws -> Void
        private var subscription: StudyWorkspaceMappingSubscription?
        private weak var review: ReviewPresentation?
        private var active = true

        var isCurrent: Bool {
            active && owner.source.event.phase == .available
                && owner.source.event.epoch == owner.epoch
        }

        init(owner: StudyWorkspaceMappingObservation, profileID: UUID,
             requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void) throws {
            self.owner = owner
            self.requireCurrentOriginalOwner = requireCurrentOriginalOwner
            guard owner.coverage == .liveNativeSetters,
                  owner.projection.profileID == profileID else {
                throw AnnotationExchangeUnifiedDocumentsError.wrongOwner
            }
            subscription = owner.source.subscribeInvalidation(owner: self) { owner, _ in owner.retire() }
            do { try requireCurrent() }
            catch { retire(); throw error }
        }

        func requireCurrent() throws {
            do {
                guard isCurrent else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
                try requireCurrentOriginalOwner()
                guard isCurrent else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
            } catch {
                retire()
                throw error
            }
        }

        func bind(_ review: ReviewPresentation) throws {
            try requireCurrent()
            guard self.review == nil else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
            self.review = review
        }

        func retire() {
            guard active else { return }
            active = false
            subscription?.cancel()
            subscription = nil
            let retained = review
            review = nil
            retained?.retire()
        }

        isolated deinit { subscription?.cancel() }
    }

    /// Only an original workspace and immutable retained intent survive between
    /// reads. Service, journal, SDK adapter, queue and Notebook projection storage
    /// are constructed/borrowed and fully consumed INSIDE each native operation.
    @MainActor
    fileprivate final class OriginalReviewStorage: NotebookEditorStorage {
        private let workspace: AnyNativeManagedWorkspace
        private let ledger: AnnotationExchangeUnifiedDocumentsLedger
        private let retained: AnnotationExchangeUnifiedRetainedIntent
        private let requireCurrentOriginalOwner: @MainActor () throws -> Void
        private var active = true
        private var calls: [UUID: Task<NotebookEditorDocument, Error>] = [:]
        private var drainWaiters: [CheckedContinuation<Void, Never>] = []

        var isCurrent: Bool { active && workspace.isCurrent }

        init(workspace: AnyNativeManagedWorkspace, ledger: AnnotationExchangeUnifiedDocumentsLedger,
             retained: AnnotationExchangeUnifiedRetainedIntent,
             requireCurrentOriginalOwner: @escaping @MainActor () throws -> Void) throws {
            self.workspace = workspace
            self.ledger = ledger
            self.retained = retained
            self.requireCurrentOriginalOwner = requireCurrentOriginalOwner
            try requireCurrent()
        }

        func requireCurrent() throws {
            guard isCurrent,
                  workspace.scope.accountID.utf8.elementsEqual(ledger.scope.documents.accountID.utf8),
                  workspace.scope.spaceID.utf8.elementsEqual(ledger.scope.documents.spaceID.utf8) else {
                throw AnnotationExchangeUnifiedDocumentsError.wrongOwner
            }
            try requireUnchanged(ledger: ledger, retained: retained,
                                 requireCurrentOriginalOwner: requireCurrentOriginalOwner)
        }

        func load(documentID: String) async throws -> NotebookEditorDocument {
            try Task.checkCancellation()
            try requireCurrent()
            guard let reference = retained.target,
                  documentID.utf8.elementsEqual(NotebookUnifiedEditorStorage.documentID(for: reference.logicalID).utf8) else {
                throw NotebookEditorStorageError.notFound
            }
            let workspace = workspace, ledger = ledger, retained = retained
            let requireCurrentOriginalOwner = requireCurrentOriginalOwner
            let id = UUID()
            let work = Task { @MainActor in
                try Task.checkCancellation()
                return try await workspace.performEditorOperation { service, journal in
                    try Task.checkCancellation()
                    let original = try await MainActor.run {
                        try requireUnchanged(ledger: ledger, retained: retained,
                            requireCurrentOriginalOwner: requireCurrentOriginalOwner)
                        let store = try ManagedDocumentsAdapter(service: service,
                            workspaceID: ledger.scope.documents.workspaceID)
                        guard store.scope == reference.scope else {
                            throw AnnotationExchangeUnifiedDocumentsError.wrongScope
                        }
                        let queue = try ManagedDocumentsOfflineQueue(scope: store.scope, journal: journal)
                        return NotebookUnifiedEditorStorage(store: store, queue: queue,
                            queueDrainPolicy: .hostManaged,
                            resolveReference: { logicalID in
                                try requireUnchanged(ledger: ledger, retained: retained,
                                    requireCurrentOriginalOwner: requireCurrentOriginalOwner)
                                guard logicalID == reference.logicalID else {
                                    throw AnnotationExchangeUnifiedDocumentsError.wrongScope
                                }
                                return reference
                            }, registerReference: { _ in
                                throw NotebookEditorStorageError.permissionDenied
                            }, selection: .readOnlyDocument)
                    }
                    // Only the Sendable original value leaves this borrow.
                    return try await original.load(documentID: documentID)
                }
            }
            calls[id] = work
            defer { finish(id) }
            let result = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: { work.cancel() }
            try Task.checkCancellation()
            try requireCurrent()
            guard result.documentID.utf8.elementsEqual(documentID.utf8),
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

        func retire() {
            guard active else { return }
            active = false
            for call in calls.values { call.cancel() }
        }

        func drain() async {
            guard !calls.isEmpty else { return }
            await withCheckedContinuation { drainWaiters.append($0) }
        }

        private func finish(_ id: UUID) {
            calls.removeValue(forKey: id)
            if calls.isEmpty {
                let waiters = drainWaiters
                drainWaiters.removeAll()
                for waiter in waiters { waiter.resume() }
            }
        }
    }

    private static func requireUnchanged(
        ledger: AnnotationExchangeUnifiedDocumentsLedger,
        retained: AnnotationExchangeUnifiedRetainedIntent,
        requireCurrentOriginalOwner: @MainActor () throws -> Void
    ) throws {
        try requireCurrentOriginalOwner()
        let current = try ledger.recheckOriginalSourceAndConsent(retained.intent)
        guard current.head == retained.head, current.target == retained.target,
              current.preparationReceipt == retained.preparationReceipt,
              let reference = current.target, reference.scope == ledger.scope.documents,
              reference.logicalID == ledger.scope.annotationUUID else {
            throw AnnotationExchangeUnifiedDocumentsError.staleObservation
        }
    }
}
#endif
