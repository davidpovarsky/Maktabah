#if os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
import Foundation
import NotebookKit

/// One host presentation over the original saved or reserved annotation owner.
@MainActor
protocol NotebookAnnotationEditorStorage: NotebookEditorStorage {
    var editorDocumentID: String { get }
    var isCurrent: Bool { get }
    var committedWithoutDelivery: AnnotationExchangeCommit? { get }
    func requireCurrent() throws
    func preferenceScope() throws -> AnnotationEditorPreferenceScope
    /// Reads the saved note again and refuses if anything changed since this
    /// editor loaded it. Called before the note sheet's own Save replaces it.
    func requireUnchangedSource() async throws
    func retire()
}

/// Narrow ports mirror the existing host operations, with no implementation or
/// authority of their own. Production injects only the original host owners.
@MainActor
protocol NotebookAnnotationLocalSession: AnyObject {
    var annotationUUID: UUID { get }
    var databaseURL: URL { get }
    var isCurrent: Bool { get }
    func read() async throws -> AnnotationLocalEditorSnapshot
    func prepareSave(snapshot: AnnotationLocalEditorSnapshot, mutationID: UUID,
                     body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                     editorRevision: String?) throws -> AnnotationLocalEditorIntent
    func save(_ intent: AnnotationLocalEditorIntent) async throws -> AnnotationLocalEditorOutcome
    func retire()
}
extension AnnotationLocalEditorSession: NotebookAnnotationLocalSession {}

@MainActor
protocol NotebookAnnotationSourceOwner: AnyObject {
    var annotationID: Int64 { get }
    var annotationUUID: UUID { get }
    var profileID: UUID { get }
    var isCurrent: Bool { get }
    func requireCurrent() throws
    func retire()
}
extension AnnotationOriginalEditorSourceObservation: NotebookAnnotationSourceOwner {}

/// A durable receipt is separate from permission to deliver document content.
/// This deliberately is not NotebookEditorStorageError, whose cases mean that
/// no write committed and would release the SDK's pending operation.
enum NotebookAnnotationDeliveryError: Error {
    case committedWithoutOwnership
}

/// One original Notebook session over one original local annotation owner.
/// Identity, source witness, CAS, durable operation receipts, unknown envelope
/// fields, sync_pending, CloudKit and outbox remain in AnnotationLocalEditorSession.
@MainActor
final class NotebookAnnotationStorage: NotebookAnnotationEditorStorage {
    private struct Pending {
        let changes: NotebookEditorChanges
        let baseline: NotebookEditorDocument
        let intent: AnnotationLocalEditorIntent
    }
    private struct Acknowledged {
        let changes: NotebookEditorChanges
        let baseline: NotebookEditorDocument
        let document: NotebookEditorDocument
        let receipt: AnnotationExchangeCommit
        let snapshot: AnnotationLocalEditorSnapshot
    }

    let local: any NotebookAnnotationLocalSession
    let sourceOwner: any NotebookAnnotationSourceOwner
    private let initialSnapshot: AnnotationLocalEditorSnapshot
    private var snapshot: AnnotationLocalEditorSnapshot?
    private var current: NotebookEditorDocument?
    private var pending: Pending?
    private var acknowledged: Acknowledged?
    private var busy = false
    private(set) var committedWithoutDelivery: AnnotationExchangeCommit?

    var editorDocumentID: String { local.annotationUUID.uuidString }

    var isCurrent: Bool { sourceOwner.isCurrent && local.isCurrent && committedWithoutDelivery == nil }

    init(local: any NotebookAnnotationLocalSession, sourceOwner: any NotebookAnnotationSourceOwner,
         inspected: AnnotationLocalEditorSnapshot) throws {
        try sourceOwner.requireCurrent()
        guard local.isCurrent, local.annotationUUID == inspected.annotationUUID,
              local.databaseURL == inspected.databaseURL,
              sourceOwner.annotationUUID == inspected.annotationUUID,
              sourceOwner.annotationID == inspected.annotation.id else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        _ = try NotebookAnnotationProjection.source(in: inspected)
        self.local = local
        self.sourceOwner = sourceOwner
        initialSnapshot = inspected
    }

    func requireCurrent() throws {
        try sourceOwner.requireCurrent()
        guard local.isCurrent, committedWithoutDelivery == nil else { throw AnnotationLocalEditorError.retired }
    }

    func load(documentID: String) async throws -> NotebookEditorDocument {
        guard !busy else { throw NotebookEditorError.busy }
        guard pending == nil else { throw NotebookEditorError.unresolvedSave }
        try requireCurrent()
        guard Self.sameText(documentID, initialSnapshot.annotationUUID.uuidString) else {
            throw NotebookEditorStorageError.notFound
        }
        busy = true
        defer { busy = false }
        let loaded = try await local.read()
        try requireCurrent()
        if snapshot == nil { try requireSameSavedSource(initialSnapshot, loaded) }
        let projected = try NotebookAnnotationProjection.document(from: loaded)
        snapshot = loaded
        current = projected
        return projected
    }

    func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument {
        // The original quick-note Save owns first insertion and its UUID.
        // Selecting a different editor never inserts or migrates a note.
        throw NotebookEditorStorageError.unsupportedProjection
    }

    func save(changes: NotebookEditorChanges,
              basedOn baseline: NotebookEditorDocument) async throws -> NotebookEditorDocument {
        guard !busy else { throw NotebookEditorError.busy }
        if let acknowledged, acknowledged.changes.operationID == changes.operationID {
            guard pending == nil else { throw NotebookEditorError.unresolvedSave }
            guard Self.sameChanges(acknowledged.changes, changes),
                  Self.sameDocument(acknowledged.baseline, baseline) else {
                throw NotebookEditorStorageError.unsupportedProjection
            }
            busy = true
            defer { busy = false }
            do {
                try requireCurrent()
                // The receipt proves the earlier write, not that its content
                // remains the original head. Never roll the editor back to a
                // cached snapshot after another writer or source change.
                let loaded = try await local.read()
                try requireCurrent()
                try requireSameSavedSource(acknowledged.snapshot, loaded)
                let projected = try NotebookAnnotationProjection.document(from: loaded,
                    title: acknowledged.document.title)
                guard Self.sameDocument(projected, acknowledged.document) else {
                    throw NotebookEditorError.invalidStorageResponse
                }
            } catch {
                // Readback or ownership failure cannot erase a known commit
                // or authorize another dispatch of its original operation.
                committedWithoutDelivery = acknowledged.receipt
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
            return acknowledged.document
        }

        let operation: Pending
        let resumingUncertainOperation: Bool
        if let pending {
            // The SDK retains exactly this operation after an unknown outcome.
            // Do not turn owner retirement into a definitive no-write response.
            guard Self.sameChanges(pending.changes, changes),
                  Self.sameDocument(pending.baseline, baseline) else {
                throw NotebookEditorError.unresolvedSave
            }
            guard committedWithoutDelivery == nil else {
                // The original host has proven this operation committed but
                // suppressed content delivery. Never submit it again.
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
            try requireCurrent()
            operation = pending
            resumingUncertainOperation = true
        } else {
            do { try requireCurrent() }
            catch { throw NotebookEditorStorageError.permissionDenied }
            guard let snapshot, let current, Self.sameDocument(baseline, current) else {
                throw NotebookEditorStorageError.conflict(currentRevision: current?.revision)
            }
            guard changes.title == nil, let changedSource = changes.source else {
                throw NotebookEditorStorageError.unsupportedProjection
            }
            let body = try NotebookAnnotationProjection.body(source: changedSource, syntax: baseline.syntax)
            let intent: AnnotationLocalEditorIntent
            do {
                // prepareSave validates an in-memory intent and performs no
                // write. Refusal here can safely release the SDK operation.
                intent = try local.prepareSave(snapshot: snapshot, mutationID: changes.operationID,
                    body: body, textPreview: NotebookAnnotationProjection.preview(of: changedSource, syntax: baseline.syntax),
                    editorRevision: changes.operationID.uuidString)
            } catch { throw NotebookEditorStorageError.unsupportedProjection }
            operation = .init(changes: changes, baseline: baseline, intent: intent)
            pending = operation
            resumingUncertainOperation = false
        }

        busy = true
        defer { busy = false }
        let outcome: AnnotationLocalEditorOutcome
        do { outcome = try await local.save(operation.intent) }
        catch AnnotationExchangeError.staleSource where !resumingUncertainOperation {
            pending = nil
            throw NotebookEditorStorageError.conflict(currentRevision: nil)
        } catch AnnotationExchangeError.staleRevision where !resumingUncertainOperation {
            pending = nil
            throw NotebookEditorStorageError.conflict(currentRevision: nil)
        }
        // On an uncertain retry, staleRevision can mean an earlier durable
        // receipt exists but a later head superseded it (original replayLocked).
        // That is not proof of no commit; retain that exact pending operation.

        let saved: NotebookEditorDocument
        let receipt: AnnotationExchangeCommit
        let committedSnapshot: AnnotationLocalEditorSnapshot
        switch outcome {
        case .committed(let committed):
            try validateReceipt(committed.receipt, operation: operation)
            do {
                guard committed.snapshot.annotationUUID == operation.intent.snapshot.annotationUUID,
                      committed.snapshot.revision == committed.receipt.revision,
                      committed.snapshot.version?.mutationID == committed.receipt.mutationID,
                      committed.snapshot.version?.payloadDigest == committed.receipt.payloadDigest else {
                    throw NotebookEditorError.invalidStorageResponse
                }
                try requireCurrent()
                // Read the acknowledged original snapshot, never an optimistic
                // copy of the requested source or the secondary text preview.
                saved = try NotebookAnnotationProjection.document(from: committed.snapshot, title: baseline.title)
                guard Self.sameText(saved.documentID, baseline.documentID),
                      Self.sameText(saved.projectionID, baseline.projectionID),
                      saved.syntax == baseline.syntax,
                      Self.sameText(saved.title, baseline.title),
                      Self.sameText(saved.source, operation.changes.source ?? baseline.source) else {
                    throw NotebookEditorError.invalidStorageResponse
                }
            } catch {
                // The validated receipt proves this operation committed. Keep
                // its draft/receipt and block redispatch, even if projection or
                // response validation failed while the owner remained current.
                // StorageError means no write to the original Notebook SDK.
                committedWithoutDelivery = committed.receipt
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
            receipt = committed.receipt
            committedSnapshot = committed.snapshot
        case .completedWithoutOwnership(let confirmedReceipt):
            try validateReceipt(confirmedReceipt, operation: operation)
            committedWithoutDelivery = confirmedReceipt
            // canDeliver=false is the original host's content-delivery barrier.
            // Do not synthesize a new document from requested source, a receipt
            // revision or old opaque bytes. Retain the SDK draft and operation.
            throw NotebookAnnotationDeliveryError.committedWithoutOwnership
        }
        snapshot = committedSnapshot
        acknowledged = .init(changes: operation.changes, baseline: operation.baseline,
                             document: saved, receipt: receipt, snapshot: committedSnapshot)
        pending = nil
        current = saved
        return saved
    }

    func preferenceScope() throws -> AnnotationEditorPreferenceScope {
        try requireCurrent()
        return try .init(profileID: sourceOwner.profileID, documentID: sourceOwner.annotationUUID.uuidString)
    }

    func requireUnchangedSource() async throws {
        guard !busy else { throw NotebookEditorError.busy }
        guard pending == nil else { throw NotebookEditorError.unresolvedSave }
        try requireCurrent()
        busy = true
        defer { busy = false }
        let loaded = try await local.read()
        try requireCurrent()
        try requireSameSavedSource(snapshot ?? initialSnapshot, loaded)
    }

    func retire() {
        sourceOwner.retire()
        local.retire()
    }

    // The original SDK's value types retain synthesized Equatable. Swift String
    // equality folds canonically equivalent Unicode; that cannot authorize a
    // different operation, baseline or acknowledged source at this boundary.
    private static func sameText(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    private static func sameOptionalText(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case (.some(let lhs), .some(let rhs)): sameText(lhs, rhs)
        default: false
        }
    }

    private static func sameChanges(_ lhs: NotebookEditorChanges, _ rhs: NotebookEditorChanges) -> Bool {
        lhs.operationID == rhs.operationID
            && sameOptionalText(lhs.source, rhs.source)
            && sameOptionalText(lhs.title, rhs.title)
    }

    private static func sameDocument(_ lhs: NotebookEditorDocument, _ rhs: NotebookEditorDocument) -> Bool {
        sameText(lhs.documentID, rhs.documentID)
            && sameText(lhs.projectionID, rhs.projectionID)
            && sameText(lhs.revision, rhs.revision)
            && sameText(lhs.title, rhs.title)
            && sameText(lhs.source, rhs.source)
            && lhs.syntax == rhs.syntax
            && sameOptionalText(lhs.assetBaseURL?.absoluteString, rhs.assetBaseURL?.absoluteString)
            && lhs.opaqueState == rhs.opaqueState
            && lhs.capabilities == rhs.capabilities
    }

    private func validateReceipt(_ receipt: AnnotationExchangeCommit, operation: Pending) throws {
        guard receipt.mutationID == operation.changes.operationID,
              receipt.namespace == AnnotationLocalEditorPersistence.namespace,
              receipt.annotationUUID == operation.intent.snapshot.annotationUUID,
              receipt.revision > operation.intent.snapshot.revision,
              AnnotationExchangeValidation.digest(receipt.payloadDigest) else {
            // A malformed acknowledgement is uncertain; never report a
            // definitive no-write result or discard the retained operation.
            throw NotebookEditorError.invalidStorageResponse
        }
    }

    private func requireSameSavedSource(_ expected: AnnotationLocalEditorSnapshot,
                                       _ actual: AnnotationLocalEditorSnapshot) throws {
        guard expected.annotationUUID == actual.annotationUUID,
              expected.annotation.id == actual.annotation.id,
              expected.databaseURL == actual.databaseURL,
              expected.source == actual.source, expected.revision == actual.revision,
              expected.version == actual.version else {
            throw NotebookEditorStorageError.conflict(currentRevision: NotebookAnnotationProjection.revision(actual))
        }
    }
}

// MARK: - Original unsaved draft / atomic first Save

/// A narrow testable port over the EXISTING first-Save transaction owner.
@MainActor
protocol NotebookAnnotationCreationSession: AnyObject {
    var annotationUUID: UUID { get }
    var annotation: Annotation { get }
    var profileID: UUID { get }
    var isCurrent: Bool { get }
    func requireCurrent() throws
    func prepareSave(mutationID: UUID, body: TorahAnnotationEnvelope.RichBody,
                     textPreview: String, editorRevision: String?) throws -> AnnotationFirstSaveOperation
    func save(_ operation: AnnotationFirstSaveOperation) async throws -> AnnotationLocalEditorOutcome
    func retire()
}
extension AnnotationFirstSaveSession: NotebookAnnotationCreationSession {}

/// No row, revision or new store exists while this original SDK draft is open.
/// Explicit Create retains the original prepared operation through unknown ACK,
/// then hands later edits to the existing saved-annotation storage adapter.
@MainActor
final class NotebookAnnotationFirstSaveStorage: NotebookAnnotationEditorStorage {
    private struct Pending {
        let request: NotebookEditorCreateRequest
        let operation: AnnotationFirstSaveOperation
    }
    private struct Acknowledged {
        let request: NotebookEditorCreateRequest
        let document: NotebookEditorDocument
        let receipt: AnnotationExchangeCommit
    }

    let first: any NotebookAnnotationCreationSession
    let draft: NotebookEditorDraft
    private let makeSavedStorage: @MainActor (AnnotationLocalEditorSnapshot) throws -> any NotebookAnnotationEditorStorage
    private var savedStorage: (any NotebookAnnotationEditorStorage)?
    private var pending: Pending?
    private var acknowledged: Acknowledged?
    private var busy = false
    private var hasHistoricalCommit = false
    private(set) var committedWithoutDelivery: AnnotationExchangeCommit?

    init(first: any NotebookAnnotationCreationSession,
         makeSavedStorage: @escaping @MainActor (AnnotationLocalEditorSnapshot) throws -> any NotebookAnnotationEditorStorage) throws {
        try first.requireCurrent()
        guard first.annotation.id == nil else { throw NotebookEditorStorageError.unsupportedProjection }
        let source = first.annotation.note ?? ""
        try NotebookAnnotationProjection.validate(source)
        self.first = first
        self.makeSavedStorage = makeSavedStorage
        draft = NotebookEditorDraft(documentID: first.annotationUUID.uuidString,
            projectionID: "annotation-draft", title: first.annotation.resolvedBookTitle,
            source: source, syntax: .markdown, capabilities: [.editSource])
    }

    var editorDocumentID: String { first.annotationUUID.uuidString }
    var isCurrent: Bool {
        first.isCurrent && committedWithoutDelivery == nil && !hasHistoricalCommit
            && (savedStorage?.isCurrent ?? true)
    }

    func requireCurrent() throws {
        try first.requireCurrent()
        guard committedWithoutDelivery == nil, !hasHistoricalCommit else {
            throw NotebookAnnotationDeliveryError.committedWithoutOwnership
        }
        try savedStorage?.requireCurrent()
    }

    func preferenceScope() throws -> AnnotationEditorPreferenceScope {
        try requireCurrent()
        return try .init(profileID: first.profileID, documentID: editorDocumentID)
    }

    func load(documentID: String) async throws -> NotebookEditorDocument {
        guard !busy else { throw NotebookEditorError.busy }
        guard pending == nil else { throw NotebookEditorError.unresolvedCreation }
        try requireCurrent()
        guard Self.exact(documentID, editorDocumentID), let savedStorage else {
            throw NotebookEditorStorageError.notFound
        }
        return try await savedStorage.load(documentID: documentID)
    }

    func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument {
        guard !busy else { throw NotebookEditorError.busy }
        if let acknowledged {
            guard pending == nil, Self.sameRequest(request, acknowledged.request),
                  let savedStorage else { throw NotebookEditorError.unresolvedCreation }
            busy = true
            defer { busy = false }
            do {
                try requireCurrent()
                // A historical creation receipt must not replace a later CAS head.
                let current = try await savedStorage.load(documentID: editorDocumentID)
                try requireCurrent()
                guard Self.sameDocument(current, acknowledged.document) else {
                    throw NotebookEditorError.invalidStorageResponse
                }
                return acknowledged.document
            } catch {
                committedWithoutDelivery = acknowledged.receipt
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
        }

        let operation: Pending
        if let pending {
            guard Self.sameRequest(request, pending.request) else {
                throw NotebookEditorError.unresolvedCreation
            }
            // Neither a proven original commit nor its historical proof permits
            // another dispatch. Keep the original draft/operation for recovery.
            guard committedWithoutDelivery == nil, !hasHistoricalCommit else {
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
            try requireCurrent()
            operation = pending
        } else {
            do { try requireCurrent() }
            catch { throw NotebookEditorStorageError.permissionDenied }
            guard request.operationID == draft.operationID,
                  request.reservedDocumentID.map({ Self.exact($0, editorDocumentID) }) == true,
                  Self.exact(request.title, draft.title), request.syntax == draft.syntax,
                  request.opaqueContext == draft.opaqueContext else {
                throw NotebookEditorStorageError.unsupportedProjection
            }
            let body = try NotebookAnnotationProjection.body(source: request.source, syntax: request.syntax)
            let prepared: AnnotationFirstSaveOperation
            do {
                prepared = try first.prepareSave(mutationID: request.operationID, body: body,
                    textPreview: NotebookAnnotationProjection.preview(of: request.source, syntax: request.syntax),
                    editorRevision: request.operationID.uuidString)
            } catch { throw NotebookEditorStorageError.unsupportedProjection }
            operation = .init(request: request, operation: prepared)
            pending = operation
        }

        busy = true
        defer { busy = false }
        let outcome: AnnotationLocalEditorOutcome
        do { outcome = try await first.save(operation.operation) }
        catch {
            // Original first-Save retains these facts after the outer COMMIT.
            // They are proof of a past operation, never a current document.
            committedWithoutDelivery = operation.operation.committedReceipt
            hasHistoricalCommit = operation.operation.historicalCommit != nil
            throw error
        }

        let committed: AnnotationLocalEditorCommitted
        switch outcome {
        case .completedWithoutOwnership(let receipt):
            try validate(receipt, operation: operation)
            committedWithoutDelivery = receipt
            throw NotebookAnnotationDeliveryError.committedWithoutOwnership
        case .committed(let value):
            try validate(value.receipt, operation: operation)
            committed = value
        }

        // Everything below follows a real COMMIT. A projection/readback failure
        // must NEVER escape as NotebookEditorStorageError (which means no write).
        var adopted: (any NotebookAnnotationEditorStorage)?
        do {
            try requireCurrent()
            guard committed.snapshot.annotationUUID == first.annotationUUID,
                  committed.snapshot.revision == committed.receipt.revision,
                  committed.snapshot.version?.mutationID == request.operationID,
                  committed.snapshot.version?.payloadDigest == committed.receipt.payloadDigest else {
                throw NotebookEditorError.invalidStorageResponse
            }
            let expected = try NotebookAnnotationProjection.document(from: committed.snapshot, title: request.title)
            guard Self.exact(expected.documentID, editorDocumentID),
                  Self.exact(expected.source, request.source), expected.syntax == request.syntax else {
                throw NotebookEditorError.invalidStorageResponse
            }
            let storage = try makeSavedStorage(committed.snapshot)
            adopted = storage
            let loaded = try await storage.load(documentID: editorDocumentID)
            try requireCurrent()
            try storage.requireCurrent()
            guard Self.sameDocument(loaded, expected) else { throw NotebookEditorError.invalidStorageResponse }
            savedStorage = storage
            acknowledged = .init(request: request, document: loaded, receipt: committed.receipt)
            pending = nil
            return loaded
        } catch {
            adopted?.retire()
            committedWithoutDelivery = committed.receipt
            throw NotebookAnnotationDeliveryError.committedWithoutOwnership
        }
    }

    func save(changes: NotebookEditorChanges,
              basedOn baseline: NotebookEditorDocument) async throws -> NotebookEditorDocument {
        guard !busy else { throw NotebookEditorError.busy }
        guard pending == nil else { throw NotebookEditorError.unresolvedCreation }
        try requireCurrent()
        guard let savedStorage else { throw NotebookEditorStorageError.notFound }
        do { return try await savedStorage.save(changes: changes, basedOn: baseline) }
        catch {
            if let receipt = savedStorage.committedWithoutDelivery { committedWithoutDelivery = receipt }
            throw error
        }
    }

    func requireUnchangedSource() async throws {
        guard !busy else { throw NotebookEditorError.busy }
        guard pending == nil else { throw NotebookEditorError.unresolvedCreation }
        try requireCurrent()
        try await savedStorage?.requireUnchangedSource()
    }

    func retire() {
        first.retire()
        savedStorage?.retire()
    }

    private func validate(_ receipt: AnnotationExchangeCommit, operation: Pending) throws {
        guard receipt.mutationID == operation.request.operationID,
              receipt.annotationUUID == first.annotationUUID,
              receipt.namespace == AnnotationLocalEditorPersistence.namespace,
              receipt.revision > 0, AnnotationExchangeValidation.digest(receipt.payloadDigest) else {
            throw NotebookEditorError.invalidStorageResponse
        }
    }

    private static func exact(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.elementsEqual(rhs.utf8) }
    private static func sameRequest(_ lhs: NotebookEditorCreateRequest, _ rhs: NotebookEditorCreateRequest) -> Bool {
        lhs.operationID == rhs.operationID && exact(lhs.title, rhs.title)
            && exact(lhs.source, rhs.source) && lhs.syntax == rhs.syntax
            && lhs.opaqueContext == rhs.opaqueContext
            && lhs.reservedDocumentID.map { Array($0.utf8) } == rhs.reservedDocumentID.map { Array($0.utf8) }
    }
    private static func sameDocument(_ lhs: NotebookEditorDocument, _ rhs: NotebookEditorDocument) -> Bool {
        exact(lhs.documentID, rhs.documentID) && exact(lhs.projectionID, rhs.projectionID)
            && exact(lhs.revision, rhs.revision) && exact(lhs.title, rhs.title) && exact(lhs.source, rhs.source)
            && lhs.syntax == rhs.syntax && lhs.assetBaseURL == rhs.assetBaseURL
            && lhs.opaqueState == rhs.opaqueState && lhs.capabilities == rhs.capabilities
    }
}
#endif
