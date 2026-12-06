import Foundation
import Observation
@MainActor @Observable
final class NotebookAnnotationEditorPresentation {
    enum Stage { case opening, editing, failed }
    let annotation: Annotation
    let session: NotebookEditorSession
    let storage: any NotebookAnnotationEditorStorage
    private let lifetime: AnnotationLocalEditorLifetime
    private(set) var stage: Stage = .opening
    private(set) var message: String?
    private var started = false
    private var closed = false
    private var saveOperation: Task<Void, Never>?
    private var retainedOpening: Task<Void, Never>?

    init(annotation: Annotation, storage: any NotebookAnnotationEditorStorage,
         lifetime: AnnotationLocalEditorLifetime) {
        self.annotation = annotation
        self.storage = storage
        self.lifetime = lifetime
        // This adapter does not grant asset-directory access. Formatting and
        // existing source markers remain original Notebook behavior.
        session = NotebookEditorSession(storage: storage,
            configuration: .init(showsWritingBar: false))
        session.mayWriteAssets = { _ in false }
    }

    var canSave: Bool { !closed && storage.isCurrent && session.canSave }
    var canClose: Bool { !session.isBusy && !session.hasUnacknowledgedSave
        && !session.hasUnacknowledgedCreation && saveOperation == nil }

    func beginUnsaved(_ draft: NotebookEditorDraft) throws {
        guard !started, !closed else { throw NotebookEditorError.busy }
        try storage.requireCurrent()
        try session.beginDraft(draft)
        started = true
        stage = .editing
    }

    func beginRetainedOpening() {
        guard retainedOpening == nil, !started, !closed else { return }
        retainedOpening = Task { [self] in
            await begin()
            retainedOpening = nil
        }
    }

    func begin() async {
        guard !started, !closed else { return }
        started = true
        do {
            try await session.open(documentID: storage.editorDocumentID)
            try storage.requireCurrent()
            stage = .editing
        } catch {
            stage = .failed
            message = String(localized: "Notebook could not open this note.", table: "UnifiedAnnotationEditors")
        }
    }

    func save() {
        guard canSave, saveOperation == nil else { return }
        message = nil
        saveOperation = Task { [self] in
            defer { saveOperation = nil }
            do {
                _ = try await session.save()
                if session.hasUnsavedChanges {
                    message = String(localized: "Earlier changes were saved. Your newer draft remains open.",
                                     table: "UnifiedAnnotationEditors")
                } else {
                    message = String(localized: "Note saved", table: "OriginalAnnotationEditor")
                }
            } catch NotebookAnnotationDeliveryError.committedWithoutOwnership {
                message = String(localized: "The save committed, but this editor no longer owns the note. Your draft remains open.",
                                 table: "UnifiedAnnotationEditors")
            } catch {
                message = String(localized: "The note could not be saved. Your draft remains open.",
                                 table: "UnifiedAnnotationEditors")
            }
        }
    }

    func close(discardingDraft: Bool = false) throws {
        guard canClose else { throw NotebookEditorError.unresolvedSave }
        if session.hasUnsavedChanges {
            guard discardingDraft else { throw NotebookEditorError.unsavedChanges }
            try session.cancelEditing()
        }
        retire()
    }

    func retire() {
        guard !closed else { return }
        closed = true
        retainedOpening?.cancel()
        lifetime.retire()
        storage.retire()
        session.configuration.isReadOnly = true
        // An admitted canonical write must deliver its actual receipt. Do not
        // cancel it and label a potentially committed transaction a rollback.
    }
}

extension NotebookAnnotationEditorPresentation {
    var fixtureOpeningFinished: Bool { started && retainedOpening == nil }
    var fixtureSaveFinished: Bool { saveOperation == nil }
}
