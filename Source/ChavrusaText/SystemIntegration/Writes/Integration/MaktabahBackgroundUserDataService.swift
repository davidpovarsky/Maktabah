#if os(iOS)
import Foundation
import OtzariaActionCore

/// Trusted native entry points. All source work goes through the exact original
/// per-backend background session; this owner creates no coordinator or engine.
@MainActor
final class MaktabahBackgroundUserDataService {
    static let shared = MaktabahBackgroundUserDataService()
    private init() {}

    func prepareNote(at locator: TextLocator, note: String? = nil, selectedText: String? = nil,
                     selectedRange: NSRange? = nil, textMode: LibraryReaderTextMode = .source,
                     requestID: UUID = UUID()) async throws
        -> MaktabahBackgroundNoteDraft {
        let source = MaktabahBackgroundLibraryService.shared
        _ = try await source.preparedExecutor(for: locator.backend)
        try MaktabahUserDataEnvironment.activateOriginalSharedState(mayMigrate: false)
        let work = try await source.work(for: .init(backend: ActionAppIdentityBridge.actionBackend(locator.backend),
            workKey: locator.workKey))
        let preview = try await source.textPreview(at: locator, maximumSegments: 1)
        try Task.checkCancellation()
        guard let segment = preview.section.segments.first,
              segment.locator.backend == locator.backend, segment.locator.workKey == locator.workKey else {
            throw MaktabahUserDataWriteError.missingSource
        }
        // Work/section roots use the original service's first reading unit.
        // A precise segment must survive unchanged; never choose another hit.
        guard segment.locator == locator || preview.section.locator == locator || work.locator == locator
            || locator.position == .canonicalRef(locator.workKey) else {
            throw MaktabahUserDataWriteError.changedSource
        }
        return try MaktabahBackgroundNoteDraftFactory.make(segment: segment, work: work, requestID: requestID,
            note: note, selectedText: selectedText, selectedRange: selectedRange, textMode: textMode)
    }

    @discardableResult
    func saveNote(_ annotation: Annotation, draft: MaktabahBackgroundNoteDraft) async throws
        -> ActionUserDataMutationReceipt {
        try MaktabahBackgroundNoteDraftFactory.validateEditableFields(annotation)
        let request = ActionUserDataMutationRequest(requestID: draft.id, locator: draft.reference,
            note: annotation.note ?? "")
        return try await execute(request, editor: .init(draft: draft, annotation: annotation))
    }

    @discardableResult
    func createNote(at reference: ActionTextRef, note: String, selectedText: String? = nil,
                    requestID: UUID = UUID()) async throws -> ActionUserDataMutationReceipt {
        guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, note.utf8.count <= 65_536 else {
            throw MaktabahUserDataWriteError.invalidNote
        }
        let locator = try ActionAppIdentityBridge.appLocator(reference)
        let draft = try await prepareNote(at: locator, note: note, selectedText: selectedText, requestID: requestID)
        return try await saveNote(draft.annotation, draft: draft)
    }

    @discardableResult
    func setFavorite(_ favorite: Bool, at reference: ActionTextRef, requestID: UUID = UUID()) async throws
        -> ActionUserDataMutationReceipt {
        try await execute(.init(requestID: requestID, locator: reference, favorite: favorite), editor: nil)
    }

    private func execute(_ request: ActionUserDataMutationRequest, editor: MaktabahNativeMutationPort.Editor?) async throws
        -> ActionUserDataMutationReceipt {
        let backend = ActionAppIdentityBridge.appBackend(request.locator.backend)
        let executor = try await MaktabahBackgroundLibraryService.shared.preparedExecutor(for: backend)
        try Task.checkCancellation()
        // The correlation scopes one attempt. The durable request UUID belongs
        // to original-store replay and must survive a failed attempt/retry.
        let context = ActionExecutionContext(subjectID: "system.user-data",
            origin: .appIntent, allowedBackends: [request.locator.backend], contentRights: [request.locator.backend],
            scopes: [.contentRead, .userDataWrite],
            allowedWorkKeys: [request.locator.backend: [request.locator.workKey]], maxActions: 1)
        do {
            let receipt = try await executor.executeUserDataMutation(request, context: context,
                port: MaktabahNativeMutationPort(editor: editor))
            await executor.finishNativeInvocation(context)
            return receipt
        } catch {
            await executor.finishNativeInvocation(context)
            throw error
        }
    }
}

@MainActor
private final class MaktabahNativeMutationPort: ActionUserDataMutationPort {
    struct Editor: Sendable {
        let draft: MaktabahBackgroundNoteDraft
        let annotation: Annotation
    }
    let editor: Editor?
    init(editor: Editor?) { self.editor = editor }

    func prepare(_ request: ActionUserDataMutationRequest, invocation: ActionPortInvocation) async throws
        -> any ActionUserDataPreparedCommit {
        try Task.checkCancellation()
        let locator = try ActionAppIdentityBridge.appLocator(request.locator)
        guard ActionAppIdentityBridge.actionBackend(locator.backend) == invocation.snapshot.backend else {
            throw MaktabahUserDataWriteError.changedSource
        }
        try MaktabahUserDataEnvironment.activateOriginalSharedState(mayMigrate: false)
        let storage = try MaktabahUserDataEnvironment.requiredStorage()
        guard let publication = try storage.publishedLocation() else { throw MaktabahUserDataStorageError.notPrepared }
        let databaseURL = URL(fileURLWithPath: publication.folderPath, isDirectory: true)
            .appendingPathComponent("Annotations.sqlite")
        // Even a favorite keeps the canonical publication leased through its
        // commit. A folder switch cannot invalidate an in-flight write.
        let lease = try storage.connectionLease(for: databaseURL, extensionProcess: true)
        let source = MaktabahBackgroundLibraryService.shared
        let work = try await source.work(for: .init(backend: request.locator.backend, workKey: request.locator.workKey,
            catalogRevision: request.locator.catalogRevision))
        switch request.operation {
        case .createNote:
            let preview = try await source.textPreview(at: locator, maximumSegments: 1)
            guard let segment = preview.section.segments.first, segment.locator == locator else {
                throw MaktabahUserDataWriteError.changedSource
            }
            let fresh = try MaktabahBackgroundNoteDraftFactory.make(segment: segment, work: work,
                requestID: request.requestID, note: request.note, selectedText: request.selectedText,
                selectedRange: editor?.draft.annotation.rangeDiacritics, textMode: editor?.draft.textMode ?? .source)
            let annotation: Annotation
            if let editor {
                guard editor.draft.reference == request.locator, editor.draft.id == request.requestID,
                      editor.annotation.note == request.note else { throw MaktabahUserDataWriteError.changedSource }
                annotation = try MaktabahBackgroundNoteDraftFactory.edited(editor.annotation, from: editor.draft, fresh: fresh)
            } else {
                annotation = fresh.annotation
                try MaktabahBackgroundNoteDraftFactory.validateEditableFields(annotation)
            }
            let repository = AnnotationRepository.shared
            let connection: AnnotationLocalEditorConnection
            if let current = try? repository.captureLocalEditorConnection() {
                guard current.databaseURL.standardizedFileURL == databaseURL.standardizedFileURL else {
                    throw MaktabahUserDataStorageError.wrongLocation
                }
                connection = current
            } else {
                guard FileManager.default.fileExists(atPath: databaseURL.path) else {
                    throw MaktabahUserDataStorageError.notPrepared
                }
                _ = try repository.setupAnnotationsDatabase(at: databaseURL.deletingLastPathComponent())
                connection = try repository.captureLocalEditorConnection()
            }
            try Task.checkCancellation()
            try storage.requireCurrent(publication)
            return MaktabahPreparedNativeMutation(request: request, storage: storage, publication: publication, lease: lease,
                value: .note(annotation, repository, connection, try MaktabahOriginalNoteCommit.digest(request: request, annotation: annotation)))
        case .setFavorite:
            guard editor == nil, request.favorite != nil else { throw MaktabahUserDataWriteError.changedSource }
            if locator != work.locator && locator.position != .canonicalRef(locator.workKey) {
                let preview = try await source.textPreview(at: locator, maximumSegments: 1)
                guard preview.section.locator == locator || preview.section.segments.contains(where: { $0.locator == locator }) else {
                    throw MaktabahUserDataWriteError.changedSource
                }
            }
            try Task.checkCancellation()
            try storage.requireCurrent(publication)
            let title = LibraryPresentationPolicy.prefersHebrew() ? work.heTitle ?? work.title : work.title
            return MaktabahPreparedNativeMutation(request: request, storage: storage, publication: publication, lease: lease,
                value: .favorite(locator, title, try MaktabahOriginalNoteCommit.digest(request: request, annotation: nil)))
        }
    }
}

@MainActor
private final class MaktabahPreparedNativeMutation: ActionUserDataPreparedCommit {
    enum Value {
        case note(Annotation, AnnotationRepository, AnnotationLocalEditorConnection, String)
        case favorite(TextLocator, String, String)
    }
    nonisolated let request: ActionUserDataMutationRequest
    let storage: MaktabahUserDataStorage
    let publication: MaktabahUserDataStorage.Location
    let lease: MaktabahUserDataFileLease
    let value: Value

    init(request: ActionUserDataMutationRequest, storage: MaktabahUserDataStorage,
         publication: MaktabahUserDataStorage.Location, lease: MaktabahUserDataFileLease, value: Value) {
        self.request = request; self.storage = storage; self.publication = publication
        self.lease = lease; self.value = value
    }

    func commit(authorizing: @MainActor () throws -> Void) throws -> ActionUserDataMutationReceipt {
        defer { withExtendedLifetime(lease) {} }
        let receipt: ActionUserDataMutationReceipt
        switch value {
        case let .note(annotation, repository, connection, digest):
            let result = try MaktabahOriginalNoteCommit.save(annotation, requestID: request.requestID,
                payloadDigest: digest, repository: repository, connection: connection) {
                    try storage.requireCurrent(publication)
                    try authorizing()
                }
            // Publish only after the real transaction committed. Original
            // foreground activation also reloads this same cache/event owner.
            AnnotationStore.shared.reloadAfterExternalChanges()
            receipt = .init(requestID: request.requestID, operation: request.operation, locator: request.locator,
                persistentIdentifier: result.recordID, replayed: result.replayed)
        case let .favorite(locator, title, digest):
            guard let favorite = request.favorite else { throw MaktabahUserDataWriteError.changedSource }
            let replayed = try QualifiedLocatorStore.shared.setFavoriteSynchronously(favorite, locator: locator,
                title: title, requestID: request.requestID, requestPayload: digest) {
                    try storage.requireCurrent(publication)
                    try authorizing()
                }
            receipt = .init(requestID: request.requestID, operation: request.operation, locator: request.locator,
                persistentIdentifier: locator.persistenceKey, replayed: replayed)
        }
        // The original write is already durable. This content-free hint wakes
        // an app window that stayed active; failure cannot undo that success.
        SharedUserDataChangeSignal.userData.publish()
        return receipt
    }
}
#endif
