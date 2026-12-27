#if os(iOS) && !MAKTABAH_EXTENSION
import SwiftUI
import Observation

/// Exact original read-owner and mounted quick-editor access. The input does
/// not carry fabricated remote account/space identifiers or a saved revision.
@MainActor
struct AnnotationEditorSavedPlainDraftInput {
    let localSessionID: UUID
    let validate: @MainActor () throws -> Void
    let makeAccess: @MainActor () throws -> AnnotationEditorPlainDraftAccess
}

@MainActor
struct AnnotationEditorPreparedDraftSwitch {
    let source: any AnnotationEditorDraftSession
    let factory: any AnnotationEditorDraftFactory
}

@MainActor
protocol AnnotationEditorSavedPlainDraftViewFactory {
    func prepareSavedPlainDraftHandoff(for request: AnnotationEditorViewRequest) throws
        -> AnnotationEditorPreparedDraftSwitch
}

@MainActor
protocol AnnotationEditorDraftPresentationSession: AnnotationEditorDraftSession {
    var presentation: AnnotationEditorHostedPresentation { get }
}

/// Concrete host request. The same original saved Annotation and scene owner
/// are handed to an SDK factory; no storage/account is inferred by the picker.
@MainActor
struct AnnotationEditorViewRequest {
    let annotation: Annotation
    let workspace: StudyWorkspaceNavigationAdapter?
    let owner: StudyWorkspaceMappingObservation?
    let inspected: AnnotationLocalEditorSnapshot?
    let isReady: Bool
    let mode: AnnotationEditorPresentationMode
    let validateSavedDraft: @MainActor () throws -> Void
    var captureFirstSaveDraft: (@MainActor () throws -> Annotation)? = nil
    var savedPlainDraft: AnnotationEditorSavedPlainDraftInput? = nil
    /// Set only by the note sheet's single expand button; see AnnotationExpandedNoteReturn.
    var returnToNote: AnnotationExpandedNoteReturn? = nil

    /// The sheet captures its real scene/profile once. A callback from that
    /// sheet cannot retarget itself to whichever account became current later.
    func requireCurrentOwner() throws {
        guard let owner, let current = workspace?.mappingOwnershipObservation(),
              current.coverage == .liveNativeSetters,
              current.source === owner.source, current.owner == owner.owner,
              current.scene.utf8.elementsEqual(owner.scene.utf8),
              current.epoch == owner.epoch, current.projection == owner.projection,
              current.source.event.phase == .available,
              current.source.event.epoch == owner.epoch else {
            throw AnnotationEditorSwitchError.wrongIdentity
        }
    }
}

/// The way back from the expanded editor to the note sheet that opened it.
/// Without it the editor keeps its own lifecycle, as the editor chooser expects.
@MainActor
struct AnnotationExpandedNoteReturn {
    enum Outcome: Equatable {
        case closed, saved
        /// Nothing was formatted, so the sheet saves the text with its own ordinary Save.
        case plainText(String)
    }
    /// False once the sheet is gone; the editor must then save by itself.
    let canReceiveText: @MainActor () -> Bool
    let finish: @MainActor (Outcome) -> Void
}

@MainActor
protocol AnnotationEditorViewFactory {
    var editor: AnnotationEditorKind { get }
    var presentationModes: Set<AnnotationEditorPresentationMode> { get }
    func availability(for request: AnnotationEditorViewRequest) -> AnnotationEditorAvailability
    func makePresentation(for request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation
}

/// Registration requires a concrete factory for the original editor.
/// No placeholder, preview-text editor, or SDK-present Boolean is registered.
@MainActor @Observable
final class AnnotationEditorViewRegistry {
    static let shared = AnnotationEditorViewRegistry()
    private var factories: [AnnotationEditorKind: any AnnotationEditorViewFactory] = [:]

    private init() {
        #if canImport(AnytypeOriginalEditor)
        let original = AnnotationOriginalPinkhaViewFactory()
        factories[original.editor] = original
        #endif
        #if canImport(NotebookKit)
        let notebook = NotebookAnnotationViewFactory()
        factories[notebook.editor] = notebook
        #endif
    }

    /// With one expanded editor there is nothing to choose: the note sheet has a
    /// single expand button, and settings show no editor or format choices.
    var offersEditorChoice: Bool { hasFactory(for: .pinkha) }

    func hasFactory(for editor: AnnotationEditorKind) -> Bool {
        factories[editor] != nil
    }

    func register(_ factory: any AnnotationEditorViewFactory) throws {
        guard factory.editor != .local, factories[factory.editor] == nil else {
            throw AnnotationEditorSwitchError.unavailable
        }
        factories[factory.editor] = factory
    }

    func factory(for editor: AnnotationEditorKind) -> (any AnnotationEditorViewFactory)? {
        factories[editor]
    }
}

#if canImport(AnytypeOriginalEditor)
/// Uses the already integrated ORIGINAL Pinkha controller, save barrier and
/// original SQLite/CloudKit/ledger owner. It does not emulate the native editor.
@MainActor
private struct AnnotationOriginalPinkhaViewFactory: AnnotationEditorViewFactory {
    let editor = AnnotationEditorKind.pinkha
    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)

    func availability(for request: AnnotationEditorViewRequest) -> AnnotationEditorAvailability {
        guard request.annotation.id != nil else { return .savedNoteRequired }
        guard request.isReady, request.inspected != nil else { return .sourceUnavailable }
        do { try request.requireCurrentOwner() }
        catch { return .sourceUnavailable }
        guard presentationModes.contains(request.mode) else { return .unsupportedContent }
        do { try request.validateSavedDraft() }
        catch { return .draftTransferUnavailable }
        guard let inspected = request.inspected else { return .sourceUnavailable }
        do { _ = try AnnotationOriginalEditorMount.nativeBody(in: inspected) }
        catch { return .unsupportedContent }
        return .available
    }

    func makePresentation(for request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
        try request.requireCurrentOwner()
        try request.validateSavedDraft()
        guard availability(for: request) == .available,
              let inspected = request.inspected, let workspace = request.workspace else {
            throw AnnotationEditorSwitchError.unavailable
        }
        let model = AnnotationOriginalEditorProductionPresentation(
            annotation: request.annotation, inspected: inspected, workspace: workspace,
            requireOriginalOwner: { try request.requireCurrentOwner() })
        return try AnnotationEditorHostedPresentation(editor: editor, request: request,
            retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() },
            canCloseOriginal: { model.canClose },
            hasUnconfirmedOriginalSave: { model.hasUnconfirmedSave },
            discardOriginalDraft: {
                guard model.close(discardingChanges: true) else { throw AnnotationEditorSwitchError.busy }
            }) {
                AnnotationOriginalEditorProductionView(model: model,
                    retainsModelWhenHidden: true)
            }
    }
}
#endif

/// Additive row in the original quick editor. The original text view, save
/// callbacks, rich-body guard and expanded-editor lifecycle remain the owners.
@MainActor
struct AnnotationEditorChoiceRow: View {
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.annotationEditorScenePresenter) private var presenter
    @Environment(\.annotationEditorReturnToReader) private var returnToReader
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AnnotationEditorPresentationPreference.storageKey)
    private var preferredPresentation = AnnotationEditorPresentationMode.fullScreen.rawValue
    @State private var selectedPresentation: AnnotationEditorPresentationMode?
    let annotation: Annotation
    let inspected: AnnotationLocalEditorSnapshot?
    let isReady: Bool
    let allowsOriginalPlain: Bool
    let validateSavedDraft: @MainActor () throws -> Void
    var captureFirstSaveDraft: (@MainActor () throws -> Annotation)? = nil
    var savedPlainDraft: AnnotationEditorSavedPlainDraftInput? = nil
    let present: @MainActor (AnyView) -> Void
    var admitSavedPlainDraft: (@MainActor (AnyView) throws -> Void)? = nil

    @State private var preferences = AnnotationEditorPreferences.shared
    @State private var registry = AnnotationEditorViewRegistry.shared
    @State private var scope: AnnotationEditorPreferenceScope?
    @State private var message: String?
    @State private var automaticAttempt: String?
    @State private var expectedOwner: StudyWorkspaceMappingObservation?
    @State private var didCaptureOwner = false
    @State private var draftSwitchID: UUID?
    @State private var draftSwitchTask: Task<Void, Never>?
    @State private var draftSwitchCoordinator: AnnotationEditorDraftSwitch?

    private var profileID: UUID? {
        workspace?.mappingOwnershipObservation()?.projection.profileID
    }
    private var documentType: String {
        #if canImport(NotebookKit)
        if let inspected, let type = NotebookAnnotationProjection.documentType(in: inspected) { return type }
        #endif
        return allowsOriginalPlain ? "text/plain" : "rich"
    }
    private var preferred: AnnotationEditorKind {
        preferences.editor(for: documentType, scope: scope)
    }
    private var presentationMode: AnnotationEditorPresentationMode {
        let requested = selectedPresentation
            ?? AnnotationEditorPresentationMode(rawValue: preferredPresentation) ?? .fullScreen
        // iPhone cannot open an independent window. Keep the preference intact
        // and use the existing full-screen host on this device only.
        return requested == .window && !supportsMultipleWindows ? .fullScreen : requested
    }
    private var request: AnnotationEditorViewRequest {
        .init(annotation: annotation, workspace: workspace, owner: expectedOwner,
              inspected: inspected, isReady: isReady, mode: presentationMode,
              validateSavedDraft: validateSavedDraft, captureFirstSaveDraft: captureFirstSaveDraft,
               savedPlainDraft: savedPlainDraft)
    }

    var body: some View {
        ThemeSection {
            Picker(selection: Binding(
                get: { presentationMode }, set: { selectedPresentation = $0 }
            )) {
                ForEach(AnnotationEditorPresentationMode.allCases, id: \.self) { mode in
                    Label(mode.localizedTitle, icon: mode.icon).tag(mode)
                        .disabled(mode == .window && !supportsMultipleWindows)
                }
            } label: {
                Label {
                    Text("Open editor in", tableName: "UnifiedAnnotationEditors")
                } icon: { Image(icon: .editorPlacement) }
            }
            .accessibilityIdentifier("annotation-editor-presentation")
            .disabled(draftSwitchID != nil)

            Menu {
                ForEach(AnnotationEditorKind.allCases) { editor in
                    Button { choose(editor, rememberForNote: true) } label: {
                        if preferred == editor {
                            Label(editor.localizedTitle, icon: .selected)
                        } else {
                            Label(editor.localizedTitle, icon: editor.icon)
                        }
                    }
                    .disabled(!canChoose(editor))
                    .accessibilityIdentifier("annotation-editor-option-\(editor.rawValue)")
                    .accessibilityHint(availabilityHint(editor))
                }
                if let scope, preferences.documentOverride(for: scope) != nil {
                    Divider()
                    Button {
                        do {
                            try request.requireCurrentOwner()
                            try preferences.setEditor(nil, for: scope)
                        }
                        catch { showPreferenceError() }
                    } label: {
                        Label {
                            Text("Use app default", tableName: "UnifiedAnnotationEditors")
                        } icon: { Image(icon: .appDefault) }
                    }
                }
            } label: {
                LabeledContent {
                    Text(preferred.localizedTitle)
                } label: {
                    Label {
                        Text("Note editor", tableName: "UnifiedAnnotationEditors")
                    } icon: {
                        Image(icon: .noteEditor)
                    }
                }
            }
            .accessibilityIdentifier("annotation-editor-choice")
            .disabled(draftSwitchID != nil)

            if draftSwitchID != nil {
                HStack {
                    ProgressView()
                    Text("Opening the saved note…", tableName: "OriginalAnnotationEditor")
                    Spacer()
                    Button("Cancel", icon: .cancel, action: cancelDraftSwitch)
                }
                .accessibilityIdentifier("annotation-editor-draft-transfer")
            }


            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("annotation-editor-choice-message")
            }
        }
        .task(id: IdentityRefresh(profileID: profileID, recordID: annotation.ckRecordId, ready: isReady)) {
            refreshScope()
        }
        .task(id: AutomaticOpen(scope: scope, editor: preferred, ready: isReady,
                                available: canChoose(preferred))) {
            openPreferredSavedEditorIfReady()
        }
        .onDisappear { cancelDraftSwitch() }
    }

    private func canChoose(_ editor: AnnotationEditorKind) -> Bool {
        guard draftSwitchID == nil, preferences.storageIsSupported,
              (try? request.requireCurrentOwner()) != nil else { return false }
        if editor == .local { return allowsOriginalPlain }
        if presentationMode != .fullScreen && presenter?.canPresent != true { return false }
        return registry.factory(for: editor)?.availability(for: request) == .available
    }

    private func availabilityHint(_ editor: AnnotationEditorKind) -> String {
        if editor != .local, presentationMode != .fullScreen, presenter?.canPresent != true {
            return String(localized: "An editor is already open. Return to it before opening another note.",
                          table: "UnifiedAnnotationEditors")
        }
        if editor == .local {
            return allowsOriginalPlain ? "" : String(
                localized: "Use a rich editor for this note.", table: "UnifiedAnnotationEditors")
        }
        switch registry.factory(for: editor)?.availability(for: request) ?? .sdkUnavailable {
        case .available: return ""
        case .sdkUnavailable:
            return String(localized: "This editor is not available in this version.", table: "UnifiedAnnotationEditors")
        case .savedNoteRequired:
            return String(localized: "Save this note before opening this editor.", table: "UnifiedAnnotationEditors")
        case .draftTransferUnavailable:
            return String(localized: "Keep editing here, or save your changes before opening this editor.", table: "UnifiedAnnotationEditors")
        case .unsupportedContent, .sourceUnavailable:
            return String(localized: "This editor is unavailable for the current note.", table: "UnifiedAnnotationEditors")
        }
    }

    private func choose(_ editor: AnnotationEditorKind, rememberForNote: Bool) {
        guard draftSwitchID == nil else { return }
        do { try request.requireCurrentOwner() }
        catch {
            message = String(localized: "This editor is unavailable for the current note.",
                             table: "UnifiedAnnotationEditors")
            return
        }
        if editor == .local {
            guard allowsOriginalPlain else { return }
            if rememberForNote, let scope {
                do { try preferences.setEditor(editor, for: scope); message = nil }
                catch { showPreferenceError() }
            } else if rememberForNote, annotation.id == nil {
                // A manual quick-editor choice wins over a queued default.
                // This is only chooser state, never a saved-note preference.
                automaticAttempt = attemptID(for: preferred, scope: nil)
            }
            return
        }
        guard let factory = registry.factory(for: editor) else {
            message = String(localized: "This editor is not available in this version.",
                             table: "UnifiedAnnotationEditors")
            return
        }
        do {
            // Only the explicitly supported saved plain-source adapter can
            // transfer a dirty draft. Other original editor guards stay intact.
            if annotation.id != nil || editor != .notebook {
                do { try validateSavedDraft() }
                catch {
                    guard annotation.id != nil, editor == .notebook,
                          let draftFactory = factory as? any AnnotationEditorSavedPlainDraftViewFactory else {
                        throw error
                    }
                    try beginSavedPlainDraftSwitch(factory: draftFactory, editor: editor,
                                                   rememberForNote: rememberForNote)
                    return
                }
            }
            let presentation = try factory.makePresentation(for: request)
            var delivered = false
            defer { if !delivered { presentation.abandonBeforePresentation() } }
            if presenter?.canPresent != true {
                throw AnnotationEditorSwitchError.unavailable
            }
            // Publishing a manual preference also changes the task identity.
            // Mark this exact attempt first so that task cannot present twice.
            automaticAttempt = attemptID(for: editor, scope: scope)
            if rememberForNote, let scope { try preferences.setEditor(editor, for: scope) }
            message = nil
            if presentation.mode == .fullScreen {
                guard let presenter else { throw AnnotationEditorSwitchError.unavailable }
                try presenter.presentFullScreen(presentation, deliver: present)
            } else {
                guard let presenter else { throw AnnotationEditorSwitchError.unavailable }
                try presenter.present(presentation)
                if presentation.mode == .window {
                    openWindow(id: AnnotationEditorDetachedWindow.sceneID, value: presentation.id)
                }
                // The quick draft was validated unchanged at this very tap.
                // The actual model is now held by the original reader scene.
                if let returnToReader { returnToReader() }
                else { dismiss() }
            }
            delivered = true
        } catch {
            message = String(localized: "Keep editing here, or save your changes before opening this editor.",
                             table: "UnifiedAnnotationEditors")
        }
    }


    /// The old quick editor remains mounted and locked until the actual
    /// Notebook session has restored and validated its full unsaved source.
    private func beginSavedPlainDraftSwitch(
        factory: any AnnotationEditorSavedPlainDraftViewFactory,
        editor: AnnotationEditorKind, rememberForNote: Bool
    ) throws {
        guard draftSwitchID == nil else { throw AnnotationEditorSwitchError.busy }
        let capturedRequest = request
        guard capturedRequest.mode != .fullScreen || admitSavedPlainDraft != nil else {
            throw AnnotationEditorSwitchError.unavailable
        }
        let capturedScope = scope
        let prepared = try factory.prepareSavedPlainDraftHandoff(for: capturedRequest)
        let coordinator = AnnotationEditorDraftSwitch(current: prepared.source)
        let operation = UUID()
        automaticAttempt = attemptID(for: editor, scope: capturedScope)
        draftSwitchID = operation
        draftSwitchCoordinator = coordinator
        message = nil
        draftSwitchTask = Task { @MainActor in
            defer {
                if draftSwitchID == operation {
                    draftSwitchTask = nil
                    draftSwitchCoordinator = nil
                    draftSwitchID = nil
                }
            }
            do {
                try await coordinator.switchEditor(using: prepared.factory) { candidate in
                    guard draftSwitchID == operation,
                          let restored = candidate as? any AnnotationEditorDraftPresentationSession else {
                        throw AnnotationEditorSwitchError.cancelled
                    }
                    try capturedRequest.requireCurrentOwner()
                    let presentation = restored.presentation
                    if presenter?.canPresent != true {
                        throw AnnotationEditorSwitchError.unavailable
                    }
                    if rememberForNote, let capturedScope {
                        try preferences.setEditor(editor, for: capturedScope)
                    }
                    // Everything that can reject the handoff precedes native
                    // admission. There is no suspension after this point.
                    if presentation.mode == .fullScreen {
                        guard let presenter, let admitSavedPlainDraft else {
                            throw AnnotationEditorSwitchError.unavailable
                        }
                        try presenter.presentFullScreen(presentation, deliver: admitSavedPlainDraft)
                    } else {
                        guard let presenter else { throw AnnotationEditorSwitchError.unavailable }
                        try presenter.present(presentation)
                        if presentation.mode == .window {
                            openWindow(id: AnnotationEditorDetachedWindow.sceneID, value: presentation.id)
                        }
                        if let returnToReader { returnToReader() }
                        else { dismiss() }
                    }
                }
            } catch is CancellationError {
                // The captured original input has already been unlocked by its
                // coordinator; cancellation is not a save or a discarded draft.
            } catch {
                if draftSwitchID == operation {
                    message = String(localized: "Keep editing here, or save your changes before opening this editor.",
                                     table: "UnifiedAnnotationEditors")
                }
            }
        }
    }

    private func cancelDraftSwitch() {
        draftSwitchTask?.cancel()
        draftSwitchCoordinator?.cancelSwitch()
        // A cancelled provider read may drain later. Free this chooser now;
        // the old operation ID and exact input-lock token fence its completion.
        // Synchronous native admission keeps isSwitching true until it returns.
        if draftSwitchCoordinator?.isSwitching != true {
            draftSwitchTask = nil
            draftSwitchCoordinator = nil
            draftSwitchID = nil
        }
    }

    private func refreshScope() {
        scope = nil
        if !didCaptureOwner {
            expectedOwner = workspace?.mappingOwnershipObservation()
            didCaptureOwner = true
        }
        guard (try? request.requireCurrentOwner()) != nil else {
            // Never adopt a later profile to make this old sheet actionable.
            // An initially unavailable owner has an explicit recovery route.
            message = String(localized: "The note owner is unavailable. Close and reopen this note.",
                             table: "UnifiedAnnotationEditors")
            return
        }
        guard let profileID = expectedOwner?.projection.profileID,
              let uuid = try? AnnotationStore.shared.resolveAnnotationExchangeIdentity(annotation: annotation) else { return }
        scope = try? AnnotationEditorPreferenceScope(profileID: profileID, documentID: uuid.uuidString)
    }

    private func openPreferredSavedEditorIfReady() {
        guard isReady, preferred != .local, canChoose(preferred),
              let attempt = attemptID(for: preferred, scope: scope) else { return }
        guard automaticAttempt != attempt else { return }
        automaticAttempt = attempt
        choose(preferred, rememberForNote: false)
    }

    private func attemptID(for editor: AnnotationEditorKind, scope: AnnotationEditorPreferenceScope?) -> String? {
        if let scope {
            return scope.profileID.uuidString + "/" + scope.documentID + "/" + editor.rawValue
        }
        guard annotation.id == nil else { return nil }
        // First-Save identity still belongs to the original factory. This key
        // only deduplicates openings during this captured chooser's lifetime.
        return "unsaved/" + editor.rawValue
    }

    private func showPreferenceError() {
        message = String(localized: "The editor preference could not be saved.",
                         table: "UnifiedAnnotationEditors")
    }

    private struct IdentityRefresh: Hashable {
        let profileID: UUID?
        let recordID: String?
        let ready: Bool
    }
    private struct AutomaticOpen: Hashable {
        let scope: AnnotationEditorPreferenceScope?
        let editor: AnnotationEditorKind
        let ready: Bool
        let available: Bool
    }
}

/// A preference action for the NEXT presentation. It never switches, closes,
/// exports or saves the current original editor, including its private draft.
@MainActor
struct AnnotationEditorNextOpeningMenu: View {
    let isEnabled: Bool
    let scope: @MainActor () throws -> AnnotationEditorPreferenceScope
    @State private var preferences = AnnotationEditorPreferences.shared
    @State private var registry = AnnotationEditorViewRegistry.shared
    @State private var couldNotSave = false

    var body: some View {
        Menu {
            Section {
                Button { setNextEditor(nil) } label: {
                    Label {
                        Text("Use app default", tableName: "UnifiedAnnotationEditors")
                    } icon: { Image(icon: .appDefault) }
                }
                .accessibilityIdentifier("annotation-editor-next-default")
                ForEach(AnnotationEditorKind.allCases) { editor in
                    Button { setNextEditor(editor) } label: { Label(editor.localizedTitle, icon: editor.icon) }
                        .disabled(editor != .local && !registry.hasFactory(for: editor))
                        .accessibilityIdentifier("annotation-editor-next-\(editor.rawValue)")
                }
            } header: {
                Text("Applies to the next opening", tableName: "UnifiedAnnotationEditors")
            }
        } label: {
            Label {
                Text("Editor for next opening", tableName: "UnifiedAnnotationEditors")
            } icon: { Image(icon: .noteEditor) }
        }
        .disabled(!isEnabled || !preferences.storageIsSupported)
        .accessibilityIdentifier("annotation-editor-next-opening")
        .accessibilityHint(Text("Your current draft stays open.", tableName: "UnifiedAnnotationEditors"))
        .alert(Text("The editor preference could not be saved.", tableName: "UnifiedAnnotationEditors"),
               isPresented: $couldNotSave) {
            Button("OK", role: .cancel) {}
        }
    }

    private func setNextEditor(_ editor: AnnotationEditorKind?) {
        do {
            // Resolve only through the live presentation's captured owner.
            // A stale callback cannot select another profile's preference.
            let current = try scope()
            try preferences.setEditor(editor, for: current)
        } catch { couldNotSave = true }
    }
}
#endif
