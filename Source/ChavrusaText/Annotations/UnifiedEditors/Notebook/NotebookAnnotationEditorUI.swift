#if os(iOS) && canImport(NotebookKit) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
import SwiftUI
import Observation
import NotebookKit

/// The factory mounts NotebookKit's original native editor, never a Markdown
/// preview or substitute SwiftUI text editor. Source projection is fail-closed.
@MainActor
struct NotebookAnnotationViewFactory: AnnotationEditorViewFactory {
    let editor = AnnotationEditorKind.notebook
    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)

    func availability(for request: AnnotationEditorViewRequest) -> AnnotationEditorAvailability {
        guard request.annotation.id != nil else { return .savedNoteRequired }
        guard request.isReady, let inspected = request.inspected else { return .sourceUnavailable }
        do { try request.requireCurrentOwner() }
        catch { return .sourceUnavailable }
        guard presentationModes.contains(request.mode) else { return .unsupportedContent }
        do { try request.validateSavedDraft() }
        catch { return .draftTransferUnavailable }
        do { _ = try NotebookAnnotationProjection.source(in: inspected) }
        catch { return .unsupportedContent }
        return .available
    }

    func makePresentation(for request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
        try request.requireCurrentOwner()
        try request.validateSavedDraft()
        guard availability(for: request) == .available,
              let inspected = request.inspected, let workspace = request.workspace else {
            throw NotebookEditorStorageError.unsupportedProjection
        }
        let lifetime = AnnotationLocalEditorLifetime()
        let source = try AnnotationOriginalEditorSourceObservation(annotation: request.annotation,
            store: AnnotationStore.shared, workspace: workspace, presentationLifetime: lifetime)
        do {
            let local = try AnnotationStore.shared.makeLocalAnnotationEditor(annotation: request.annotation,
                supportedFormats: NotebookAnnotationProjection.supportedFormats)
            try source.bindLocal(local)
            let storage = try NotebookAnnotationStorage(local: local, sourceOwner: source, inspected: inspected)
            let model = NotebookAnnotationEditorPresentation(annotation: request.annotation,
                storage: storage, lifetime: lifetime)
            return try AnnotationEditorHostedPresentation(editor: editor, request: request,
                retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() }) {
                    NotebookAnnotationEditorView(model: model,
                        retainsModelWhenHidden: request.mode != .fullScreen)
                }
        } catch {
            lifetime.retire()
            source.retire()
            throw error
        }
    }
}

@MainActor @Observable
final class NotebookAnnotationEditorPresentation {
    enum Stage { case opening, editing, failed }
    let annotation: Annotation
    let session: NotebookEditorSession
    let storage: NotebookAnnotationStorage
    private let lifetime: AnnotationLocalEditorLifetime
    private(set) var stage: Stage = .opening
    private(set) var message: String?
    private var started = false
    private var closed = false
    private var saveOperation: Task<Void, Never>?
    private var retainedOpening: Task<Void, Never>?

    init(annotation: Annotation, storage: NotebookAnnotationStorage,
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
    var canClose: Bool { !session.isBusy && !session.hasUnacknowledgedSave && saveOperation == nil }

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
            try await session.open(documentID: storage.local.annotationUUID.uuidString)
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
                    if model.session.hasUnacknowledgedSave && !model.session.isBusy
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
