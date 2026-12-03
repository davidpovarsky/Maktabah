#if os(iOS) && !MAKTABAH_EXTENSION
import Foundation

/// Original first-Save owner used by the genuine Notebook unsaved-draft contract.
/// Captures the original book/profile/scene and reserves a UUID in memory;
/// nothing is inserted until an explicit Save supplies a prepared operation.
/// Native host qualification remains separate from this source integration.
@MainActor
final class AnnotationFirstSaveSession {
    let id: UUID
    let annotationUUID: UUID
    let annotation: Annotation
    let profileID: UUID
    private let store: AnnotationStore
    private let persistence: AnnotationFirstSavePersistence
    private let mapping: StudyWorkspaceMappingObservation
    private let target: StudyWorkspaceMappingTarget
    private weak var workspace: StudyWorkspaceNavigationAdapter?
    private var subscription: StudyWorkspaceMappingSubscription?
    private nonisolated let lifetime: AnnotationLocalEditorLifetime
    private var busy = false
    private var admittedOperation: AnnotationFirstSaveOperation?

    fileprivate init(annotation: Annotation, store: AnnotationStore,
                     workspace: StudyWorkspaceNavigationAdapter,
                     supportedFormats: Set<AnnotationLocalEditorBodyFormat>) throws {
        guard annotation.id == nil,
              let mapping = workspace.mappingOwnershipObservation(),
              mapping.coverage == .liveNativeSetters,
              mapping.source.event.phase == .available,
              mapping.source.event.epoch == mapping.epoch,
              let tab = mapping.projection.activeTabID,
              let target = mapping.projection.targets[tab], target.readerOwner != nil,
              target.bookID == annotation.bkId else {
            throw AnnotationLocalEditorError.wrongOwner
        }
        if let locator = annotation.backendLocator {
            guard locator.backend == target.backend,
                  target.workKey?.utf8.elementsEqual(locator.workKey.utf8) == true else {
                throw AnnotationLocalEditorError.wrongOwner
            }
        }
        let connection = try store.repository.captureLocalEditorConnection()
        let reserved = store.repository.assigningAnnotationIdentityForInsertion(annotation)
        guard let uuid = reserved.ckRecordId.flatMap(UUID.init(uuidString:)) else {
            throw AnnotationLocalEditorError.invalidIntent
        }
        let lifetime = AnnotationLocalEditorLifetime()
        let id = UUID()
        self.id = id; self.annotationUUID = uuid; self.annotation = reserved
        self.store = store; self.workspace = workspace; self.mapping = mapping
        self.target = target; self.profileID = mapping.projection.profileID
        self.lifetime = lifetime
        persistence = try .init(connection: connection, owner: lifetime, sessionID: id,
            reservedAnnotation: reserved, repository: store.repository, formats: supportedFormats)
        subscription = mapping.source.subscribeInvalidation(owner: self) { owner, _ in owner.retire() }
        try requireCurrent()
    }

    deinit { lifetime.retire() }
    nonisolated func retire() { lifetime.retire() }

    var isCurrent: Bool {
        guard lifetime.isCurrent, persistence.connection.lifetime.isCurrent,
              let current = workspace?.mappingOwnershipObservation(),
              current.coverage == .liveNativeSetters, current.source === mapping.source,
              current.owner == mapping.owner, current.epoch == mapping.epoch,
              current.scene.utf8.elementsEqual(mapping.scene.utf8),
              current.projection == mapping.projection,
              current.source.event.phase == .available,
              current.source.event.epoch == mapping.epoch,
              let tab = current.projection.activeTabID,
              let actualTarget = current.projection.targets[tab],
              actualTarget.readerOwner == target.readerOwner,
              actualTarget.bookID == target.bookID, actualTarget.backend == target.backend,
              Self.sameOptionalText(actualTarget.workKey, target.workKey),
              let connection = try? store.repository.captureLocalEditorConnection(),
              connection.database === persistence.connection.database,
              connection.lifetime === persistence.connection.lifetime,
              connection.databaseURL.absoluteString.utf8.elementsEqual(
                persistence.connection.databaseURL.absoluteString.utf8) else {
            retire(); return false
        }
        return true
    }

    func requireCurrent() throws {
        guard isCurrent else { throw AnnotationLocalEditorError.retired }
    }

    func prepareSave(mutationID: UUID, body: TorahAnnotationEnvelope.RichBody,
                     textPreview: String, editorRevision: String?) throws -> AnnotationFirstSaveOperation {
        guard !busy, admittedOperation == nil else { throw AnnotationLocalEditorError.busy }
        try requireCurrent()
        return try persistence.prepare(mutationID: mutationID, body: body,
            textPreview: textPreview, editorRevision: editorRevision)
    }

    func save(_ operation: AnnotationFirstSaveOperation) async throws -> AnnotationLocalEditorOutcome {
        guard !busy else { throw AnnotationLocalEditorError.busy }
        try requireCurrent()
        guard persistence.owns(operation) else { throw AnnotationLocalEditorError.wrongOwner }
        if let admittedOperation {
            guard admittedOperation === operation else { throw AnnotationLocalEditorError.invalidIntent }
        } else { admittedOperation = operation }
        busy = true
        defer { busy = false }
        let storage = persistence, owner = lifetime
        let worker = Task.detached { try storage.commit(operation) }
        return try await withTaskCancellationHandler {
            let result = try await worker.value
            let saved = result.saved
            let canDeliver = isCurrent && result.persistence.canDeliver(saved)
            if !saved.receipt.replayed {
                if canDeliver && isCurrent {
                    // The unchanged original cache/recent-color/added-event and
                    // CloudKit admission run only after the OUTER COMMIT.
                    store.publishAddedAnnotation(saved.snapshot.annotation)
                } else {
                    // No old-profile row is installed in the shared cache or
                    // sent to a new account. Original sync_pending is durable.
                    store.clearAllCaches()
                    store.events.send(.treeInvalidated)
                }
            }
            guard canDeliver, isCurrent else { return .completedWithoutOwnership(saved.receipt) }
            return .committed(saved)
        } onCancel: {
            owner.retire()
            worker.cancel()
        }
    }

    private static func sameOptionalText(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case (.some(let lhs), .some(let rhs)): lhs.utf8.elementsEqual(rhs.utf8)
        default: false
        }
    }
}

extension AnnotationStore {
    /// Preparation only. The Notebook consumer calls its original SDK beginDraft
    /// before presenting; persistence still requires the user's explicit Save.
    @MainActor
    func prepareFirstAnnotationEditor(annotation: Annotation,
                                      workspace: StudyWorkspaceNavigationAdapter,
                                      supportedFormats: Set<AnnotationLocalEditorBodyFormat>) throws -> AnnotationFirstSaveSession {
        try .init(annotation: annotation, store: self, workspace: workspace,
                  supportedFormats: supportedFormats)
    }
}
#endif
