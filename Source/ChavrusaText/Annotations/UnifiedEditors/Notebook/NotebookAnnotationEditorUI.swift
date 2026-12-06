#if os(iOS) && canImport(NotebookKit) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
import SwiftUI
import Observation
import NotebookKit

/// The factory mounts NotebookKit's original native editor, never a Markdown
/// preview or substitute SwiftUI text editor. Source projection is fail-closed.
@MainActor
struct NotebookAnnotationViewFactory: AnnotationEditorViewFactory, AnnotationEditorSavedPlainDraftViewFactory {
    let editor = AnnotationEditorKind.notebook
    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)

    func availability(for request: AnnotationEditorViewRequest) -> AnnotationEditorAvailability {
        guard request.isReady else { return .sourceUnavailable }
        do { try request.requireCurrentOwner() }
        catch { return .sourceUnavailable }
        guard presentationModes.contains(request.mode) else { return .unsupportedContent }
        if request.annotation.id == nil {
            do {
                guard let capture = request.captureFirstSaveDraft else { return .draftTransferUnavailable }
                let draft = try capture()
                guard draft.id == nil else { return .sourceUnavailable }
                try NotebookAnnotationProjection.validate(draft.note ?? "")
                return .available
            } catch { return .draftTransferUnavailable }
        }
        guard let inspected = request.inspected else { return .sourceUnavailable }
        do { try request.validateSavedDraft() }
        catch {
            do {
                guard let input = request.savedPlainDraft else { return .draftTransferUnavailable }
                try input.validate()
                _ = try Self.plainDraftBaseline(inspected)
            } catch { return .draftTransferUnavailable }
        }
        do { _ = try NotebookAnnotationProjection.source(in: inspected) }
        catch { return .unsupportedContent }
        return .available
    }

    func makePresentation(for request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
        try request.requireCurrentOwner()
        guard availability(for: request) == .available, let workspace = request.workspace else {
            throw NotebookEditorStorageError.unsupportedProjection
        }
        let lifetime = AnnotationLocalEditorLifetime()
        if request.annotation.id == nil {
            guard let capture = request.captureFirstSaveDraft else { throw NotebookEditorError.invalidDraft }
            let annotation = try capture()
            let first = try AnnotationStore.shared.prepareFirstAnnotationEditor(annotation: annotation,
                workspace: workspace, supportedFormats: NotebookAnnotationProjection.supportedFormats)
            do {
                let storage = try NotebookAnnotationFirstSaveStorage(first: first) { snapshot in
                    try first.requireCurrent()
                    return try Self.savedStorage(annotation: snapshot.annotation, inspected: snapshot,
                        workspace: workspace, lifetime: lifetime)
                }
                let model = NotebookAnnotationEditorPresentation(annotation: first.annotation,
                    storage: storage, lifetime: lifetime)
                // Install the actual original draft before custody moves or the
                // quick sheet disappears. This performs no storage operation.
                try model.beginUnsaved(storage.draft)
                return try AnnotationEditorHostedPresentation(editor: editor, request: request,
                    retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() },
                    canCloseOriginal: { model.canClose },
                    hasUnconfirmedOriginalSave: {
                        model.session.hasUnacknowledgedSave || model.session.hasUnacknowledgedCreation
                            || model.storage.committedWithoutDelivery != nil
                    },
                    discardOriginalDraft: { try model.close(discardingDraft: true) }) {
                        NotebookAnnotationEditorView(model: model,
                            retainsModelWhenHidden: request.mode != .fullScreen)
                    }
            } catch {
                lifetime.retire()
                first.retire()
                throw error
            }
        }

        try request.validateSavedDraft()
        guard let inspected = request.inspected else { throw NotebookEditorStorageError.unsupportedProjection }
        do {
            let storage = try Self.savedStorage(annotation: request.annotation, inspected: inspected,
                workspace: workspace, lifetime: lifetime)
            let model = NotebookAnnotationEditorPresentation(annotation: request.annotation,
                storage: storage, lifetime: lifetime)
            return try AnnotationEditorHostedPresentation(editor: editor, request: request,
                retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() },
                canCloseOriginal: { model.canClose },
                hasUnconfirmedOriginalSave: {
                    model.session.hasUnacknowledgedSave || model.session.hasUnacknowledgedCreation
                        || model.storage.committedWithoutDelivery != nil
                },
                discardOriginalDraft: { try model.close(discardingDraft: true) }) {
                    NotebookAnnotationEditorView(model: model,
                        retainsModelWhenHidden: request.mode != .fullScreen)
                }
        } catch {
            lifetime.retire()
            throw error
        }
    }


    func prepareSavedPlainDraftHandoff(for request: AnnotationEditorViewRequest) throws
        -> AnnotationEditorPreparedDraftSwitch {
        try request.requireCurrentOwner()
        guard request.isReady, presentationModes.contains(request.mode),
              let workspace = request.workspace, let inspected = request.inspected,
              let input = request.savedPlainDraft, input.localSessionID == inspected.sessionID else {
            throw AnnotationEditorSwitchError.unavailable
        }
        try input.validate()
        let baseline = try Self.plainDraftBaseline(inspected)
        let lifetime = AnnotationLocalEditorLifetime()
        let source = try AnnotationOriginalEditorSourceObservation(annotation: request.annotation,
            store: AnnotationStore.shared, workspace: workspace, presentationLifetime: lifetime)
        do {
            guard source.annotationUUID == inspected.annotationUUID,
                  source.profileID == request.owner?.projection.profileID else {
                throw AnnotationEditorSwitchError.wrongIdentity
            }
            let key = try AnnotationEditorSessionKey(profileID: source.profileID,
                documentID: inspected.annotationUUID.uuidString, localSessionID: input.localSessionID)
            let access = try input.makeAccess()
            let outgoing = try AnnotationEditorPlainDraftSession(key: key, access: access,
                maximumBodyBytes: TorahAnnotationPayloadLimits.maximumBodyBytes,
                requireOriginalSource: {
                    try request.requireCurrentOwner()
                    try input.validate()
                    try source.requireCurrent()
                }, retireReadOwner: {
                    lifetime.retire()
                    source.retire()
                })
            return .init(source: outgoing,
                factory: NotebookAnnotationPlainDraftFactory(request: request, key: key, baseline: baseline))
        } catch {
            lifetime.retire()
            source.retire()
            throw error
        }
    }

    /// Existing rich Notebook bodies and opaque Pinkha bodies cannot be
    /// reconstructed from the quick editor's secondary plain-text preview.
    fileprivate static func plainDraftBaseline(_ inspected: AnnotationLocalEditorSnapshot) throws
        -> NotebookEditorDocument {
        if let document = inspected.document {
            guard case .supported(let envelope, _) = document, envelope.richBody == nil else {
                throw NotebookEditorStorageError.unsupportedProjection
            }
        }
        return try NotebookAnnotationProjection.document(from: inspected)
    }

    fileprivate static func savedStorage(annotation: Annotation, inspected: AnnotationLocalEditorSnapshot,
                                     workspace: StudyWorkspaceNavigationAdapter,
                                     lifetime: AnnotationLocalEditorLifetime) throws -> NotebookAnnotationStorage {
        let source = try AnnotationOriginalEditorSourceObservation(annotation: annotation,
            store: AnnotationStore.shared, workspace: workspace, presentationLifetime: lifetime)
        do {
            let local = try AnnotationStore.shared.makeLocalAnnotationEditor(annotation: annotation,
                supportedFormats: NotebookAnnotationProjection.supportedFormats)
            try source.bindLocal(local)
            return try NotebookAnnotationStorage(local: local, sourceOwner: source, inspected: inspected)
        } catch {
            source.retire()
            throw error
        }
    }

}

/// Restores into the original saved document, never beginDraft/create and never
/// a terminal original-editor capture. The existing provider keeps the CAS and
/// opaque payload; only a later explicit original Save may persist changes.
@MainActor
private struct NotebookAnnotationPlainDraftFactory: AnnotationEditorDraftFactory {
    let editor = AnnotationEditorKind.notebook
    let request: AnnotationEditorViewRequest
    let key: AnnotationEditorSessionKey
    let baseline: NotebookEditorDocument

    func open(restoring draft: AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession {
        try Task.checkCancellation()
        try request.requireCurrentOwner()
        guard draft.key == key, let input = request.savedPlainDraft,
              let inspected = request.inspected, let workspace = request.workspace else {
            throw AnnotationEditorSwitchError.wrongIdentity
        }
        try input.validate()
        let lifetime = AnnotationLocalEditorLifetime()
        var model: NotebookAnnotationEditorPresentation?
        do {
            let storage = try NotebookAnnotationViewFactory.savedStorage(annotation: request.annotation,
                inspected: inspected, workspace: workspace, lifetime: lifetime)
            let opened = NotebookAnnotationEditorPresentation(annotation: request.annotation,
                storage: storage, lifetime: lifetime)
            model = opened
            try await opened.restorePlainDraft(draft, baseline: baseline)
            try Task.checkCancellation()
            try request.requireCurrentOwner()
            try input.validate()
            let presentation = try AnnotationEditorHostedPresentation(editor: editor, request: request,
                retireUnopened: { opened.retire() }, beginRetainedOpening: { opened.beginRetainedOpening() },
                canCloseOriginal: { opened.canClose },
                hasUnconfirmedOriginalSave: {
                    opened.session.hasUnacknowledgedSave || opened.session.hasUnacknowledgedCreation
                        || opened.storage.committedWithoutDelivery != nil
                }, discardOriginalDraft: { try opened.close(discardingDraft: true) }) {
                    NotebookAnnotationEditorView(model: opened,
                        retainsModelWhenHidden: request.mode != .fullScreen)
                }
            return NotebookAnnotationRestoredDraftSession(key: key, model: opened, presentation: presentation)
        } catch {
            model?.retire()
            lifetime.retire()
            throw error
        }
    }
}

@MainActor
private final class NotebookAnnotationRestoredDraftSession: AnnotationEditorDraftPresentationSession {
    let editor = AnnotationEditorKind.notebook
    let key: AnnotationEditorSessionKey
    let presentation: AnnotationEditorHostedPresentation
    private let model: NotebookAnnotationEditorPresentation
    private var retired = false

    init(key: AnnotationEditorSessionKey, model: NotebookAnnotationEditorPresentation,
         presentation: AnnotationEditorHostedPresentation) {
        self.key = key
        self.model = model
        self.presentation = presentation
    }

    // This adapter proves local → Notebook only. It does not invent a
    // nonterminal rich-export contract for switching back to Pinkha.
    var canTransferDraft: Bool { false }
    func checkpointDraft() async throws -> AnnotationEditorDraft {
        throw AnnotationEditorSwitchError.unavailable
    }
    func isCheckpointCurrent(_ draft: AnnotationEditorDraft) -> Bool { false }

    func validateRestoredDraft(_ draft: AnnotationEditorDraft) throws {
        guard !retired, draft.key == key else { throw AnnotationEditorSwitchError.wrongIdentity }
        try model.validateRestoredPlainDraft(draft)
    }

    func setEditingEnabled(_ enabled: Bool) {
        guard !retired else { return }
        model.setRestoredEditingEnabled(enabled)
    }

    func retire() {
        guard !retired else { return }
        retired = true
        presentation.abandonBeforePresentation()
        model.retire()
    }
}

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
    @ObservationIgnored private var restoredPlainDraft: RestoredPlainDraft?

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


    /// The SDK's actual load/select/replace methods preserve the original
    /// document snapshot and revision while editing only its in-memory source.
    fileprivate func restorePlainDraft(_ draft: AnnotationEditorDraft,
                                       baseline: NotebookEditorDocument) async throws {
        guard !started, !closed, draft.sourceEditor == .local,
              draft.format == "text/plain", draft.formatVersion == 1,
              case .local = draft.key.origin,
              baseline.documentID.utf8.elementsEqual(draft.key.documentID.utf8),
              let source = String(data: draft.bytes, encoding: .utf8),
              let selection = draft.selection else {
            throw AnnotationEditorSwitchError.invalidCheckpoint
        }
        try NotebookAnnotationProjection.validate(source)
        try storage.requireCurrent()
        started = true
        try await session.open(documentID: storage.editorDocumentID)
        try Task.checkCancellation()
        try storage.requireCurrent()
        guard let document = session.document, Self.sameOriginalDocument(document, baseline) else {
            throw AnnotationEditorSwitchError.staleCheckpoint
        }
        try session.select(NSRange(location: 0, length: (session.source as NSString).length))
        try session.replaceSelection(with: source)
        try session.select(selection)
        session.configuration.isReadOnly = true
        restoredPlainDraft = .init(draft: draft, baseline: baseline,
            controllerGeneration: session.controller.inspectionGeneration)
        try validateRestoredPlainDraft(draft)
        stage = .editing
    }

    fileprivate func validateRestoredPlainDraft(_ draft: AnnotationEditorDraft) throws {
        try storage.requireCurrent()
        guard !closed, let restoredPlainDraft, restoredPlainDraft.draft == draft,
              let document = session.document,
              Self.sameOriginalDocument(document, restoredPlainDraft.baseline),
              session.controller.inspectionGeneration == restoredPlainDraft.controllerGeneration,
              Data(session.source.utf8) == draft.bytes,
              session.controller.sourceSelection == draft.selection,
              session.configuration.isReadOnly, session.controller.isReadOnly,
              !session.isBusy, !session.hasUnacknowledgedSave, !session.hasUnacknowledgedCreation,
              !session.hasPendingRecovery, !session.isClosedForRecovery, session.draft == nil,
              session.pendingSaveOperationID == nil, session.pendingCreationOperationID == nil,
              storage.committedWithoutDelivery == nil else {
            throw AnnotationEditorSwitchError.staleCheckpoint
        }
    }

    fileprivate func setRestoredEditingEnabled(_ enabled: Bool) {
        guard !closed, storage.isCurrent else { return }
        session.configuration.isReadOnly = !enabled
    }

    private struct RestoredPlainDraft {
        let draft: AnnotationEditorDraft
        let baseline: NotebookEditorDocument
        let controllerGeneration: UInt64
    }

    private static func sameOriginalDocument(_ lhs: NotebookEditorDocument,
                                             _ rhs: NotebookEditorDocument) -> Bool {
        lhs == rhs && lhs.documentID.utf8.elementsEqual(rhs.documentID.utf8)
            && lhs.projectionID.utf8.elementsEqual(rhs.projectionID.utf8)
            && lhs.revision.utf8.elementsEqual(rhs.revision.utf8)
            && lhs.title.utf8.elementsEqual(rhs.title.utf8)
            && lhs.source.utf8.elementsEqual(rhs.source.utf8)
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

@MainActor
struct NotebookAnnotationEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.annotationRetainedEditorClose) private var closeRetainedPresentation
    let model: NotebookAnnotationEditorPresentation
    var retainsModelWhenHidden = false
    @State private var confirmingDiscard = false
    @State private var closeFailed = false

    var body: some View {
        NavigationStack {
            Group {
                switch model.stage {
                case .opening:
                    ProgressView {
                        Text("Opening the saved note…", tableName: "OriginalAnnotationEditor")
                    }
                case .editing:
                    NotebookEditorView(session: model.session)
                        .accessibilityIdentifier("annotation-notebook-editor-host")
                        .accessibilityElement(children: .contain)
                case .failed:
                    ContentUnavailableView {
                        Label {
                            Text("Notebook could not open this note.", tableName: "UnifiedAnnotationEditors")
                        } icon: { Image(systemName: "exclamationmark.triangle") }
                    }
                }
            }
            .navigationTitle(Text("Notebook", tableName: "UnifiedAnnotationEditors"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    DisclosureGroup {
                        Text(model.annotation.context)
                            .font(.callout).lineLimit(4).textSelection(.enabled)
                            .accessibilityIdentifier("annotation-notebook-editor-source-context")
                    } label: {
                        Label(model.annotation.resolvedBookTitle, systemImage: "book.closed")
                            .font(.subheadline)
                    }
                    .accessibilityIdentifier("annotation-notebook-editor-source")
                    if let message = model.message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("annotation-notebook-editor-status")
                    }
                    if (model.session.hasUnacknowledgedSave || model.session.hasUnacknowledgedCreation)
                        && !model.session.isBusy
                        && model.storage.committedWithoutDelivery == nil {
                        Text("The save outcome is unresolved. Keep this draft open and retry when available.",
                             tableName: "UnifiedAnnotationEditors")
                            .font(.footnote)
                    }
                }
                .padding(.horizontal).padding(.vertical, 8).background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    AnnotationEditorNextOpeningMenu(isEnabled: model.storage.isCurrent && !model.session.isBusy,
                        scope: { try model.storage.preferenceScope() })
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if model.session.hasUnsavedChanges { confirmingDiscard = true }
                        else { close() }
                    } label: { Text("Close", tableName: "OriginalAnnotationEditor") }
                    .disabled(!model.canClose)
                    .accessibilityIdentifier("annotation-notebook-editor-close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.session.isBusy {
                        ProgressView()
                    } else {
                        Button { model.save() } label: { Text("Save", tableName: "OriginalAnnotationEditor") }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("annotation-notebook-editor-save")
                    }
                }
            }
            .confirmationDialog(Text("Discard this draft?", tableName: "OriginalAnnotationEditor"),
                                isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button(role: .destructive) { close(discardingDraft: true) } label: {
                    Text("Discard draft", tableName: "OriginalAnnotationEditor")
                }
                Button(role: .cancel) {} label: { Text("Continue editing", tableName: "OriginalAnnotationEditor") }
            }
            .alert(Text("The note could not be closed safely.", tableName: "UnifiedAnnotationEditors"),
                   isPresented: $closeFailed) {
                Button("OK", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(model.session.hasUnsavedChanges || !model.canClose)
        .task {
            if !retainsModelWhenHidden { await model.begin() }
        }
        .onDisappear {
            if !retainsModelWhenHidden { model.retire() }
        }
    }

    private func close(discardingDraft: Bool = false) {
        do {
            try model.close(discardingDraft: discardingDraft)
            if let closeRetainedPresentation { closeRetainedPresentation() }
            else { dismiss() }
        }
        catch { closeFailed = true }
    }
}
#endif
