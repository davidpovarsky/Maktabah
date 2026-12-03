#if os(iOS) && canImport(NotebookKit) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
import Foundation
import NotebookKit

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
final class NotebookAnnotationStorage: NotebookEditorStorage {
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
            do { try requireCurrent() }
            catch {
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
                    body: body, textPreview: NotebookAnnotationProjection.preview(of: changedSource),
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
            guard committed.snapshot.annotationUUID == operation.intent.snapshot.annotationUUID,
                  committed.snapshot.revision == committed.receipt.revision,
                  committed.snapshot.version?.mutationID == committed.receipt.mutationID,
                  committed.snapshot.version?.payloadDigest == committed.receipt.payloadDigest else {
                throw NotebookEditorError.invalidStorageResponse
            }
            do { try requireCurrent() }
            catch {
                committedWithoutDelivery = committed.receipt
                throw NotebookAnnotationDeliveryError.committedWithoutOwnership
            }
            // Read the acknowledged original snapshot, never an optimistic copy
            // of the requested source. No post-COMMIT ownership failure can be
            // translated into a claim that the transaction did not happen.
            saved = try NotebookAnnotationProjection.document(from: committed.snapshot, title: baseline.title)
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
        guard Self.sameText(saved.documentID, baseline.documentID),
              Self.sameText(saved.projectionID, baseline.projectionID),
              saved.syntax == baseline.syntax,
              Self.sameText(saved.title, baseline.title),
              Self.sameText(saved.source, operation.changes.source ?? baseline.source) else {
            throw NotebookEditorError.invalidStorageResponse
        }
        snapshot = committedSnapshot
        acknowledged = .init(changes: operation.changes, baseline: operation.baseline,
                             document: saved, receipt: receipt)
        pending = nil
        current = saved
        return saved
    }

    func preferenceScope() throws -> AnnotationEditorPreferenceScope {
        try requireCurrent()
        return try .init(profileID: sourceOwner.profileID, documentID: sourceOwner.annotationUUID.uuidString)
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
#endif
