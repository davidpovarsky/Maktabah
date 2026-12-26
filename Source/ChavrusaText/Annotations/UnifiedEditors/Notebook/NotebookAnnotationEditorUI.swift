#if os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
import SwiftUI
import Observation
import NotebookKit

/// The factory mounts NotebookKit's original native editor, never a Markdown
/// preview or substitute SwiftUI text editor. Source projection is fail-closed.
@MainActor
struct NotebookAnnotationViewFactory: AnnotationEditorViewFactory, AnnotationEditorSavedPlainDraftViewFactory {
    let editor = AnnotationEditorKind.notebook
    /// Full screen only when it is the single expanded editor. Offering `.sidebar`
    /// would also bring back the empty iPad column (FORK_DECISIONS, "Note editor").
    #if canImport(AnytypeOriginalEditor)
    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)
    #else
    let presentationModes: Set<AnnotationEditorPresentationMode> = [.fullScreen]
    #endif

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
                    storage: storage, lifetime: lifetime, returnToNote: request.returnToNote,
                    startsPlain: true)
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
                            retainsModelWhenHidden: true)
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
                storage: storage, lifetime: lifetime, returnToNote: request.returnToNote,
                startsPlain: NotebookAnnotationProjection.documentType(in: inspected) == nil)
            return try AnnotationEditorHostedPresentation(editor: editor, request: request,
                retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() },
                canCloseOriginal: { model.canClose },
                hasUnconfirmedOriginalSave: {
                    model.session.hasUnacknowledgedSave || model.session.hasUnacknowledgedCreation
                        || model.storage.committedWithoutDelivery != nil
                },
                discardOriginalDraft: { try model.close(discardingDraft: true) }) {
                    NotebookAnnotationEditorView(model: model,
                        retainsModelWhenHidden: true)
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
            // The baseline of a restored plain draft has no formatted body.
            let opened = NotebookAnnotationEditorPresentation(annotation: request.annotation,
                storage: storage, lifetime: lifetime, returnToNote: request.returnToNote,
                startsPlain: true)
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
                        retainsModelWhenHidden: true)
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
    @ObservationIgnored private let returnToNote: AnnotationExpandedNoteReturn?
    @ObservationIgnored private let startsPlain: Bool
    /// Set after a save that also ends the editing; the view then leaves the screen.
    private(set) var isFinished = false
    /// Opened by the note sheet's expand button: its words, colours and buttons.
    var belongsToNoteSheet: Bool { returnToNote != nil }
    @ObservationIgnored private var handedOverSource: String?
    /// Text that came from the still-open sheet and was not touched here is not
    /// a draft to lose: the sheet still has it.
    var needsDiscardConfirmation: Bool {
        guard session.hasUnsavedChanges else { return false }
        guard let handedOverSource, returnToNote?.canReceiveText() == true else { return true }
        return !session.source.utf8.elementsEqual(handedOverSource.utf8)
    }

    init(annotation: Annotation, storage: any NotebookAnnotationEditorStorage,
         lifetime: AnnotationLocalEditorLifetime,
         returnToNote: AnnotationExpandedNoteReturn? = nil, startsPlain: Bool = false) {
        self.annotation = annotation
        self.storage = storage
        self.lifetime = lifetime
        self.returnToNote = returnToNote
        self.startsPlain = startsPlain
        // This adapter does not grant asset-directory access. Formatting and
        // existing source markers remain original Notebook behavior.
        // The sheet's editor has the original bar above the keyboard, limited to
        // editing. Links are left out: this host does not open them. Code is left
        // out as too technical for study notes; existing code still shows and saves.
        if returnToNote != nil { Self.useThemeAccent() }
        session = NotebookEditorSession(storage: storage, configuration: returnToNote == nil
            ? .init(showsWritingBar: false)
            : .init(supportedCommands: Set(FormatCommand.allCases).subtracting([.link, .code]),
                    limitsWritingBarToEditing: true,
                    // The strip above already shows the place.
                    showsTitle: false))
        session.mayWriteAssets = { _ in false }
    }

    /// Notebook draws its caret, check marks and pressed buttons itself, so the
    /// SwiftUI tint does not reach them. The app's AccentColor asset is empty, and
    /// Notebook would fall back to its own blue.
    private static func useThemeAccent() {
        let colors = MaayanotHanlinAppearance.colors(
            systemTheme: UserDefaults.standard.bool(forKey: "useDefaultTheme"), accent: nil)
        let accent = colors.accent.map { UIColor($0) } ?? .systemBlue
        // Notebook's own ink is blue-grey, foreign on the warm page.
        NotebookEditorAppearance.use(accent: accent, onAccent: colors.accentForeground.map { UIColor($0) },
                                     text: .label, barTools: accent)
    }

    var canSave: Bool { !closed && storage.isCurrent && session.canSave }
    var canClose: Bool { !session.isBusy && !session.hasUnacknowledgedSave
        && !session.hasUnacknowledgedCreation && saveOperation == nil }

    func beginUnsaved(_ draft: NotebookEditorDraft) throws {
        guard !started, !closed else { throw NotebookEditorError.busy }
        try storage.requireCurrent()
        try session.beginDraft(draft)
        handedOverSource = draft.source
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
            message = belongsToNoteSheet
                ? String(localized: "The note could not be opened.", table: "UnifiedAnnotationEditors")
                : String(localized: "Notebook could not open this note.", table: "UnifiedAnnotationEditors")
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
        handedOverSource = source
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
                if try await returnPlainText() { return }
                _ = try await session.save()
                if returnToNote != nil, !session.hasUnsavedChanges {
                    finish(.saved)
                } else if session.hasUnsavedChanges {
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

    /// A note that never had formatting and still has none stays an ordinary
    /// note: the sheet's own Save writes it, so it remains editable there and in
    /// older versions. A formatted body is never turned back into plain text.
    private func returnPlainText() async throws -> Bool {
        guard let returnToNote, startsPlain, returnToNote.canReceiveText(),
              !session.hasUnacknowledgedSave, !session.hasUnacknowledgedCreation,
              let syntax = session.document?.syntax ?? session.draft?.syntax,
              NotebookAnnotationProjection.isPlain(session.source, syntax: syntax) else { return false }
        try await storage.requireUnchangedSource()
        // Typing can continue during the read; decide on the text as it is now.
        let source = session.source
        guard returnToNote.canReceiveText(),
              NotebookAnnotationProjection.isPlain(source, syntax: syntax) else { return false }
        finish(.plainText(source))
        return true
    }

    private func finish(_ outcome: AnnotationExpandedNoteReturn.Outcome) {
        returnToNote?.finish(outcome)
        retire()
        isFinished = true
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
                    NotebookEditorView(session: model.session, showsToolbar: !model.belongsToNoteSheet)
                        .accessibilityIdentifier("annotation-notebook-editor-host")
                        .accessibilityElement(children: .contain)
                case .failed:
                    ContentUnavailableView {
                        Label {
                            if model.belongsToNoteSheet {
                                Text("The note could not be opened.", tableName: "UnifiedAnnotationEditors")
                            } else {
                                Text("Notebook could not open this note.", tableName: "UnifiedAnnotationEditors")
                            }
                        } icon: { Image(icon: .warning) }
                    }
                }
            }
            .background {
                // Every region, the keyboard's too: otherwise black or white shows
                // around the bar above the keyboard.
                if model.belongsToNoteSheet { Color.appBackground.ignoresSafeArea() }
            }
            .navigationTitle(model.belongsToNoteSheet
                ? Text("Note") : Text("Notebook", tableName: "UnifiedAnnotationEditors"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                if model.belongsToNoteSheet {
                    NoteSourceHeader(annotation: model.annotation) { statusLines }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        DisclosureGroup {
                            Text(model.annotation.context)
                                .font(.callout).lineLimit(4).textSelection(.enabled)
                                .accessibilityIdentifier("annotation-notebook-editor-source-context")
                        } label: {
                            Label(model.annotation.resolvedBookTitle, icon: .book)
                                .font(.subheadline)
                        }
                        .accessibilityIdentifier("annotation-notebook-editor-source")
                        statusLines
                    }
                    .padding(.horizontal).padding(.vertical, 8)
                    .background(.bar)
                }
            }
            .toolbar {
                if !model.belongsToNoteSheet {
                    ToolbarItem(placement: .topBarTrailing) {
                        AnnotationEditorNextOpeningMenu(isEnabled: model.storage.isCurrent && !model.session.isBusy,
                            scope: { try model.storage.preferenceScope() })
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if model.needsDiscardConfirmation { confirmingDiscard = true }
                        else { close(discardingDraft: model.session.hasUnsavedChanges) }
                    } label: {
                        if model.belongsToNoteSheet && model.session.hasUnsavedChanges { Text("Cancel") }
                        else { Text("Close", tableName: "OriginalAnnotationEditor") }
                    }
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
        .modifier(NoteSheetColors(isOn: model.belongsToNoteSheet))
        .interactiveDismissDisabled(model.session.hasUnsavedChanges || !model.canClose)
        .onChange(of: model.isFinished, initial: true) { _, finished in
            if finished { leave() }
        }
        .task {
            if !retainsModelWhenHidden { await model.begin() }
        }
        .onDisappear {
            if !retainsModelWhenHidden { model.retire() }
        }
    }

    @ViewBuilder private var statusLines: some View {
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

    private func close(discardingDraft: Bool = false) {
        do {
            try model.close(discardingDraft: discardingDraft)
            leave()
        }
        catch { closeFailed = true }
    }

    private func leave() {
        if let closeRetainedPresentation { closeRetainedPresentation() }
        else { dismiss() }
    }
}

/// Where a note belongs, in the words of the notes list: "שמות ו׳, ב׳".
enum NoteSourceReference {
    /// The book with the place stored in the note itself. A note that knows only its chapter
    /// says so ("שמות פרק ו׳"); a verse is never worked out from the text.
    static func text(for annotation: Annotation) -> String {
        let place = annotation.pageText ?? annotation.backendLocator.flatMap { locator -> String? in
            // A line of Otzaria's needs the database: `lineReference`.
            guard locator.backend != .otzaria, let place = BookAnnotationsViewModel.passage(at: locator) else { return nil }
            // In English the reference carries the book's key, which the title already names.
            return place.hasPrefix(locator.workKey + " ") ? String(place.dropFirst(locator.workKey.count + 1)) : place
        }
        return joined(title: annotation.resolvedBookTitle, place: place)
    }

    /// The printed reference of exactly this line. The notes list also accepts one of the next
    /// lines, which could name the verse after the one the note is on.
    static func lineReference(for annotation: Annotation) async -> String? {
        guard let locator = annotation.backendLocator, locator.backend == .otzaria,
              case .legacyLine(let line) = locator.position,
              let book = Annotation.extractOtzariaBookId(from: locator.workKey) else { return nil }
        let found = await Task.detached(priority: .userInitiated) {
            try? OtzariaMaayanotBridge.shared.fetchLineContent(bookId: book, lineIndex: Int(line))?.heRef
        }.value
        guard let found, !found.isEmpty else { return nil }
        return joined(title: annotation.resolvedBookTitle, place: found)
    }

    /// Otzaria's references already start with the book.
    static func joined(title: String, place: String?) -> String {
        guard let place, !place.isEmpty else { return title }
        guard !title.isEmpty, place != title, !place.hasPrefix(title + " "), !place.hasPrefix(title + ",") else { return place }
        return title + " " + place
    }
}

/// The source above an expanded note, on the same page as the note: its words start where the
/// note's do, and the note's colour is a thin rule in the margin beside them.
private struct NoteSourceHeader<Status: View>: View {
    let annotation: Annotation
    @ViewBuilder let status: Status
    @State private var width: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NoteSourceQuotation(annotation: annotation)
            status
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, NotebookEditorView.textMargin(forWidth: width))
        .padding(.top, 6).padding(.bottom, 10)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // The page's own colour, so nothing shows until the note scrolls under it.
        .background { Color.appBackground.ignoresSafeArea(edges: [.top, .horizontal]) }
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.appBackground, .appBackground.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 14).offset(y: 14)
                .allowsHitTesting(false)
        }
    }
}

/// The reference and the start of the quoted words; a tap unrolls them and rolls them up again.
private struct NoteSourceQuotation: View {
    let annotation: Annotation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reference: String
    @State private var isExpanded = false
    @State private var lineHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    /// A long source scrolls in its own place, so the note keeps room above the keyboard.
    private var heightLimit: CGFloat { max(150, min(lineHeight * 5, 230)) }
    private let quote: String

    init(annotation: Annotation) {
        self.annotation = annotation
        _reference = State(initialValue: NoteSourceReference.text(for: annotation))
        quote = annotation.quotedText?.readerPlainText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private var canExpand: Bool { !quote.isEmpty && fullHeight > lineHeight + 1 }

    private var ruleColor: Color {
        // An underline without a colour of its own is stored as black, unseen on a dark page.
        annotation.colorHex == "#000000" ? .primary : UIColor(hex: annotation.colorHex).map { Color($0) } ?? .primary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(reference)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if !quote.isEmpty { words }
        }
        .overlay(alignment: .leading) {
            // In the margin on the side the words start; an offset would not turn with the direction.
            Capsule().fill(ruleColor).frame(width: 3).padding(.vertical, 1)
                .alignmentGuide(.leading) { $0[.leading] + 11 }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quote.isEmpty ? reference : reference + ", " + (isExpanded ? quote : opening))
        .accessibilityValue(canExpand ? state : Text(verbatim: ""))
        .accessibilityAddTraits(canExpand ? .isButton : [])
        .accessibilityAction { toggle() }
        .accessibilityIdentifier("annotation-notebook-editor-source")
        // A Hebrew source is a Hebrew quotation in an English interface too.
        .environment(\.layoutDirection, LibraryPresentationPolicy.interfaceDirection(
            presentedText: quote.isEmpty ? reference : quote) == .rightToLeft ? .rightToLeft : .leftToRight)
        .task {
            if let line = await NoteSourceReference.lineReference(for: annotation) { reference = line }
        }
    }

    /// The whole text is always laid out, and only its height changes: the first line stays where it is.
    private var words: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                Text(quote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!isExpanded)
            .frame(height: isExpanded ? min(fullHeight, heightLimit) : lineHeight)
            .opacity(isExpanded ? 1 : 0)
            Text(opening)
                .lineLimit(1)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { lineHeight = $0 }
                .opacity(isExpanded ? 0 : 1)
        }
        .font(.subheadline)
        .foregroundStyle(Color.primary.opacity(0.7))
        .clipped()
    }

    /// Enough for one line on any screen, without the line breaks of the source.
    private var opening: String {
        String(quote.prefix(400)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var state: Text {
        isExpanded ? Text("Whole source shown", tableName: "UnifiedAnnotationEditors")
            : Text("Start of the source shown", tableName: "UnifiedAnnotationEditors")
    }

    private func toggle() {
        guard canExpand || isExpanded else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { isExpanded.toggle() }
    }
}

/// The note sheet's tint. A root tint does not reach this cover's toolbar.
private struct NoteSheetColors: ViewModifier {
    let isOn: Bool
    func body(content: Content) -> some View {
        if isOn { content.themeTint().presentationBackground(Color.appBackground) } else { content }
    }
}
#endif
