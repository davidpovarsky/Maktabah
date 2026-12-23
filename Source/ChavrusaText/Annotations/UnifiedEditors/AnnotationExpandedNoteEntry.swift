#if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
import SwiftUI
import UIKit
import Observation

/// The note sheet's one expanded editor, in builds without the Anytype editor
/// (those keep their editor chooser). It only opens the registered editor and
/// takes the result back; storage, revisions and receipts stay with their owners.
@MainActor @Observable
final class AnnotationExpandedNoteModel {
    enum State: Equatable {
        case checking, plain
        /// Saved by the expanded editor: read here, edited there.
        case formatted
        /// Formatting this app version cannot open. Never edited, never replaced.
        case foreign
    }

    let plainDraftControl = AnnotationOriginalEditorPlainDraftControl()
    var modal: AnnotationOriginalEditorModal?
    var showsMessage = false
    private(set) var state: State = .checking
    private(set) var isOpening = false
    private var inspected: AnnotationLocalEditorSnapshot?
    @ObservationIgnored private var inspection: AnnotationLocalEditorSession?
    @ObservationIgnored private var generation: UInt64 = 0
    @ObservationIgnored private var owner: StudyWorkspaceMappingObservation?
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var coverIsVisible = false
    @ObservationIgnored private var outcome: AnnotationExpandedNoteReturn.Outcome = .closed
    @ObservationIgnored private weak var textView: UITextView?

    /// While the saved note is being checked the form works as it always did;
    /// the repository itself refuses a plain write over a formatted body.
    var allowsPlainEditing: Bool { state == .checking || state == .plain }
    var isLocked: Bool { isOpening || plainDraftControl.isLocked }

    func attach(_ view: UITextView, id: UUID) {
        textView = view
        plainDraftControl.attach(view, id: id)
        applyEditability()
    }

    /// Not `.disabled`: a long formatted note must still scroll and be selectable.
    private func applyEditability() {
        guard !plainDraftControl.isLocked else { return }
        textView?.isEditable = allowsPlainEditing
    }

    // MARK: - The saved note

    /// Reads only. A note that was merely opened keeps its stored form.
    func inspect(_ annotation: Annotation, workspace: StudyWorkspaceNavigationAdapter?) async {
        if owner == nil { owner = workspace?.mappingOwnershipObservation() }
        generation &+= 1
        let current = generation
        inspection?.retire()
        inspection = nil
        inspected = nil
        defer { if generation == current { applyEditability() } }
        guard annotation.id != nil, annotation.ckRecordId?.isEmpty == false else {
            state = .plain
            return
        }
        do {
            guard try AnnotationStore.shared.resolveAnnotationExchangeIdentity(annotation: annotation) != nil else {
                state = .plain
                return
            }
            let local = try AnnotationStore.shared.makeLocalAnnotationEditor(annotation: annotation,
                supportedFormats: NotebookAnnotationProjection.supportedFormats)
            inspection = local
            let snapshot = try await local.read()
            guard generation == current, inspection === local else { return local.retire() }
            if NotebookAnnotationProjection.isForeign(snapshot) {
                state = .foreign
            } else if NotebookAnnotationProjection.documentType(in: snapshot) != nil {
                state = .formatted
            } else {
                state = .plain
            }
            guard Self.isSameNote(snapshot.annotation, annotation) else { return }
            inspected = snapshot
        } catch {
            // The check failed, not the note: ordinary editing keeps its own
            // guard in the repository, only expanding is unavailable.
            guard generation == current else { return }
            if state == .checking { state = .plain }
        }
    }

    private static func isSameNote(_ saved: Annotation, _ shown: Annotation) -> Bool {
        saved.id == shown.id && saved.bkId == shown.bkId && saved.contentId == shown.contentId
            && saved.backendLocator == shown.backendLocator
            && saved.context.utf8.elementsEqual(shown.context.utf8)
            && (saved.note ?? "").utf8.elementsEqual((shown.note ?? "").utf8)
            && saved.colorHex.utf8.elementsEqual(shown.colorHex.utf8) && saved.type == shown.type
    }

    func canExpand(_ annotation: Annotation) -> Bool {
        guard !isLocked, modal == nil else { return false }
        return annotation.id == nil ? state == .plain : inspected != nil && state != .foreign
    }

    // MARK: - Opening

    func expand(_ annotation: Annotation, workspace: StudyWorkspaceNavigationAdapter?,
                presenter: AnnotationEditorScenePresenter?,
                draft: @escaping @MainActor () -> AnnotationOriginalEditorEntryDraft) {
        guard canExpand(annotation) else { return }
        do {
            guard let presenter, presenter.canPresent,
                  let factory = AnnotationEditorViewRegistry.shared.factory(for: .notebook) else {
                throw AnnotationEditorSwitchError.unavailable
            }
            outcome = .closed
            let request = AnnotationEditorViewRequest(annotation: annotation, workspace: workspace,
                owner: owner, inspected: inspected, isReady: true, mode: .fullScreen,
                validateSavedDraft: { try draft().requireUnchanged(annotation) },
                captureFirstSaveDraft: { try draft().captureFirstSave(annotation) },
                savedPlainDraft: savedPlainDraft(annotation, draft: draft),
                returnToNote: .init(canReceiveText: { [weak self] in self?.coverIsVisible == true },
                                    finish: { [weak self] in self?.outcome = $0 }))
            if annotation.id != nil, (try? request.validateSavedDraft()) == nil {
                try handOverChangedText(request, factory: factory, presenter: presenter)
                return
            }
            let presentation = try factory.makePresentation(for: request)
            do { try presenter.presentFullScreen(presentation) { deliver($0) } }
            catch {
                presentation.abandonBeforePresentation()
                throw error
            }
        } catch { showsMessage = true }
    }

    private func savedPlainDraft(_ annotation: Annotation,
                                 draft: @escaping @MainActor () -> AnnotationOriginalEditorEntryDraft)
        -> AnnotationEditorSavedPlainDraftInput? {
        guard state == .plain, let snapshot = inspected, let local = inspection, local.isCurrent,
              snapshot.sessionID == local.id else { return nil }
        let current = generation
        let validate: @MainActor () throws -> Void = { [weak self] in
            guard let self, self.generation == current, self.inspection === local, local.isCurrent,
                  self.state == .plain, self.modal == nil else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            _ = try draft().captureSavedPlainText(annotation)
        }
        return .init(localSessionID: local.id, validate: validate, makeAccess: { [plainDraftControl] in
            try validate()
            return try plainDraftControl.makeAccess(captureOriginalText: {
                try validate()
                return try draft().captureSavedPlainText(annotation)
            })
        })
    }

    /// Text changed in the form and not saved yet: it moves as an unsaved draft,
    /// with the form locked until the other editor really holds it.
    private func handOverChangedText(_ request: AnnotationEditorViewRequest,
                                     factory: any AnnotationEditorViewFactory,
                                     presenter: AnnotationEditorScenePresenter) throws {
        guard let factory = factory as? any AnnotationEditorSavedPlainDraftViewFactory else {
            throw AnnotationEditorSwitchError.unavailable
        }
        let prepared = try factory.prepareSavedPlainDraftHandoff(for: request)
        let coordinator = AnnotationEditorDraftSwitch(current: prepared.source)
        isOpening = true
        opening = Task { [weak self] in
            do {
                try await coordinator.switchEditor(using: prepared.factory) { candidate in
                    guard let self, let restored = candidate as? any AnnotationEditorDraftPresentationSession else {
                        throw AnnotationEditorSwitchError.cancelled
                    }
                    try request.requireCurrentOwner()
                    try presenter.presentFullScreen(restored.presentation) { self.deliver($0) }
                }
            } catch is CancellationError {
            } catch { self?.showsMessage = true }
            self?.isOpening = false
            self?.opening = nil
        }
    }

    private func deliver(_ content: AnyView) {
        coverIsVisible = true
        modal = .init {
            content
                .onAppear { [weak self] in self?.coverIsVisible = true }
                .onDisappear { [weak self] in self?.coverIsVisible = false }
        }
    }

    // MARK: - Coming back

    /// The cover is gone. The form is usable again before its owner acts on the result.
    func takeOutcome() -> AnnotationExpandedNoteReturn.Outcome {
        coverIsVisible = false
        plainDraftControl.resumeAfterReturn()
        applyEditability()
        defer { outcome = .closed }
        return outcome
    }

    func sheetDidDisappear() {
        plainDraftControl.sourceDidDisappear()
        guard modal == nil else { return }
        opening?.cancel()
        generation &+= 1
        inspection?.retire()
        inspection = nil
    }

    // MARK: - Tags of a formatted note

    /// The original tag commands already keep a formatted body and rebind it to
    /// the changed tags in the same transaction. Colour has no such command.
    static func saveTags(_ tags: [String], of annotation: Annotation) throws {
        guard let id = annotation.id else { throw AnnotationLocalEditorError.missingAnnotation }
        let repository = AnnotationStore.shared.repository
        let wanted = repository.sanitizeTagNames(tags)
        let old = Set(annotation.tags.map(repository.normalizedTagName))
        let new = Set(wanted.map(repository.normalizedTagName))
        let added = wanted.filter { !old.contains(repository.normalizedTagName($0)) }
        let removed = annotation.tags.filter { !new.contains(repository.normalizedTagName($0)) }
        if !added.isEmpty { try AnnotationStore.shared.addTags(added, toAnnotationIDs: [id]) }
        if !removed.isEmpty { try AnnotationStore.shared.removeTags(removed, fromAnnotationIDs: [id]) }
    }
}

/// The way in: one icon in the "Note" heading, beside the add-ons icon.
struct AnnotationExpandNoteButton: View {
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.annotationEditorScenePresenter) private var presenter
    @Bindable var model: AnnotationExpandedNoteModel
    let annotation: Annotation
    let draft: @MainActor () -> AnnotationOriginalEditorEntryDraft

    var body: some View {
        Group {
            // A sheet shown outside a reader scene has no owner to save under.
            if workspace != nil, presenter != nil {
                Button {
                    model.expand(annotation, workspace: workspace, presenter: presenter, draft: draft)
                } label: {
                    Group {
                        if model.isOpening { ProgressView() }
                        else { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(!model.canExpand(annotation))
                .accessibilityIdentifier("annotation-expand")
                .accessibilityLabel(Text("Expand", tableName: "UnifiedAnnotationEditors"))
            } else {
                Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            }
        }
        .task(id: annotation.id) { await model.inspect(annotation, workspace: workspace) }
        .alert(Text("The note could not be expanded.", tableName: "UnifiedAnnotationEditors"),
               isPresented: $model.showsMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("If you changed the colour, underline or tags, save the note first and then expand it.",
                 tableName: "UnifiedAnnotationEditors")
        }
    }
}
#endif
