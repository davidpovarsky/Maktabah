import SwiftUI
import Observation

enum AnnotationEditorPresentationPreference {
    static let storageKey = "otzaria.annotationEditor.presentation.v1"
}

extension AnnotationEditorPresentationMode {
    var localizedTitle: String {
        switch self {
        case .sidebar: String(localized: "Side panel", table: "UnifiedAnnotationEditors")
        case .window: String(localized: "Separate window", table: "UnifiedAnnotationEditors")
        case .fullScreen: String(localized: "Full screen", table: "UnifiedAnnotationEditors")
        }
    }
}

/// Retains an ORIGINAL editor model/controller while a presentation is hidden.
/// It contains no document body, serializer, storage engine or draft conversion.
/// A window's UUID is only a lookup token; the captured native owner remains
/// the authority every time the original content is mounted.
@MainActor @Observable
final class AnnotationEditorHostedPresentation: Identifiable {
    let id = UUID()
    let editor: AnnotationEditorKind
    let mode: AnnotationEditorPresentationMode
    let sourceScene: String
    let content: AnyView
    private(set) var isOwnerCurrent = true
    private(set) var isVisible = false
    private(set) var isClosed = false
    @ObservationIgnored private let owner: StudyWorkspaceMappingObservation
    @ObservationIgnored private weak var workspace: StudyWorkspaceNavigationAdapter?
    @ObservationIgnored private let retireUnopened: @MainActor () -> Void
    @ObservationIgnored private let beginRetainedOpening: @MainActor () -> Void
    @ObservationIgnored private let canCloseOriginal: @MainActor () -> Bool
    @ObservationIgnored private let hasUnconfirmedOriginalSave: @MainActor () -> Bool
    @ObservationIgnored private let discardOriginalDraft: @MainActor () throws -> Void
    @ObservationIgnored private var subscription: StudyWorkspaceMappingSubscription?
    @ObservationIgnored private var admitted = false
    @ObservationIgnored var onOriginalClose: (@MainActor () -> Void)?

    init<Content: View>(editor: AnnotationEditorKind, request: AnnotationEditorViewRequest,
                       retireUnopened: @escaping @MainActor () -> Void,
                       beginRetainedOpening: @escaping @MainActor () -> Void,
                       canCloseOriginal: @escaping @MainActor () -> Bool,
                       hasUnconfirmedOriginalSave: @escaping @MainActor () -> Bool,
                       discardOriginalDraft: @escaping @MainActor () throws -> Void,
                       @ViewBuilder content: () -> Content) throws {
        try request.requireCurrentOwner()
        guard let owner = request.owner else { throw AnnotationEditorSwitchError.wrongIdentity }
        self.editor = editor
        mode = request.mode
        sourceScene = owner.scene
        self.owner = owner
        workspace = request.workspace
        self.retireUnopened = retireUnopened
        self.beginRetainedOpening = beginRetainedOpening
        self.canCloseOriginal = canCloseOriginal
        self.hasUnconfirmedOriginalSave = hasUnconfirmedOriginalSave
        self.discardOriginalDraft = discardOriginalDraft
        self.content = AnyView(content())
    }

    var mayRenderOriginalContent: Bool {
        guard !isClosed, isOwnerCurrent,
              let current = workspace?.mappingOwnershipObservation(),
              current.coverage == .liveNativeSetters,
              current.source === owner.source, current.owner == owner.owner,
              current.scene.utf8.elementsEqual(owner.scene.utf8),
              current.epoch == owner.epoch, current.projection == owner.projection,
              current.source.event.phase == .available,
              current.source.event.epoch == owner.epoch else { return false }
        return true
    }

    func requireCurrentOwner() throws {
        guard mayRenderOriginalContent else {
            isOwnerCurrent = false
            throw AnnotationEditorSwitchError.wrongIdentity
        }
    }

    /// Subscribe before rechecking, without an await or an ownership gap.
    func admit() throws {
        guard !admitted else { throw AnnotationEditorSwitchError.unavailable }
        subscription = owner.source.subscribeInvalidation(owner: self) { presentation, _ in
            // The original storage/source lifetimes fence writes independently.
            // Conceal the old account's content, retaining any pending receipt
            // and private draft. Invalidation is not a discard acknowledgement.
            presentation.isOwnerCurrent = false
        }
        do { try requireCurrentOwner() }
        catch { subscription?.cancel(); subscription = nil; throw error }
        admitted = true
        // The retained model owns this unstructured opening task. SwiftUI may
        // cancel a view's .task when an inspector/window is hidden; that must
        // not permanently strand a still-retained original editor in opening.
        beginRetainedOpening()
    }

    func appeared() {
        do { try requireCurrentOwner(); isVisible = true }
        catch { isVisible = false }
    }

    func disappeared() {
        isVisible = false
        // A compact inspector adaptation, background transition or OS window
        // close must not retire an editor or cancel an admitted canonical save.
    }

    var mayDiscardUnavailableDraft: Bool {
        admitted && !isClosed && !mayRenderOriginalContent && canCloseOriginal()
    }

    var hasUnconfirmedSave: Bool { hasUnconfirmedOriginalSave() }

    /// An unavailable owner's hidden content cannot expose its original Close
    /// button. Explicit discard still belongs to that exact retained model,
    /// including its active-write and unresolved-receipt refusal rules.
    func discardUnavailableDraft() throws {
        guard admitted, !isClosed, !mayRenderOriginalContent else {
            throw AnnotationEditorSwitchError.unavailable
        }
        guard canCloseOriginal() else { throw AnnotationEditorSwitchError.busy }
        try discardOriginalDraft()
        // A throw/refusal must keep the registry and private draft in custody.
        // No current owner, saved note or replacement editor is looked up.
        originalEditorDidClose()
    }

    /// Called only AFTER the original editor's Close/Discard operation succeeds.
    /// The editor itself owns its dirty-draft and unresolved-save barriers.
    func originalEditorDidClose() {
        guard !isClosed else { return }
        isClosed = true
        isVisible = false
        subscription?.cancel()
        subscription = nil
        let finished = onOriginalClose
        onOriginalClose = nil
        finished?()
    }

    func abandonBeforePresentation() {
        guard !admitted, !isClosed else { return }
        isClosed = true
        subscription?.cancel()
        subscription = nil
        retireUnopened()
    }
}

/// Process-local custody only. This is not a durable recovery journal, a new
/// document identity, or permission to reopen a draft under a different owner.
@MainActor @Observable
final class AnnotationEditorWindowRegistry {
    static let shared = AnnotationEditorWindowRegistry()
    private var presentations: [UUID: AnnotationEditorHostedPresentation] = [:]

    func presentation(for id: UUID) -> AnnotationEditorHostedPresentation? {
        presentations[id]
    }

    fileprivate func retainAdmitted(_ presentation: AnnotationEditorHostedPresentation) throws {
        guard presentations[presentation.id] == nil else { throw AnnotationEditorSwitchError.unavailable }
        try presentation.admit()
        // No suspension separates original-owner admission and retained custody.
        presentations[presentation.id] = presentation
    }

    fileprivate func releaseClosed(_ presentation: AnnotationEditorHostedPresentation) {
        guard presentation.isClosed, presentations[presentation.id] === presentation else { return }
        presentations.removeValue(forKey: presentation.id)
    }
}

/// One native editor per reader scene. A new note cannot replace a hidden,
/// dirty or unresolved editor: its original Close/Discard must run first.
@MainActor @Observable
final class AnnotationEditorScenePresenter {
    private(set) var presentation: AnnotationEditorHostedPresentation?
    var isSidebarPresented = false
    @ObservationIgnored private var sourceScene: String?

    var canPresent: Bool { presentation == nil }

    func present(_ next: AnnotationEditorHostedPresentation) throws {
        guard canPresent, next.mode != .fullScreen else { throw AnnotationEditorSwitchError.unavailable }
        if let sourceScene, !sourceScene.utf8.elementsEqual(next.sourceScene.utf8) {
            throw AnnotationEditorSwitchError.wrongIdentity
        }
        try AnnotationEditorWindowRegistry.shared.retainAdmitted(next)
        sourceScene = next.sourceScene
        presentation = next
        next.onOriginalClose = { [weak self, weak next] in
            guard let next else { return }
            AnnotationEditorWindowRegistry.shared.releaseClosed(next)
            guard let self, self.presentation === next else { return }
            self.isSidebarPresented = false
            self.presentation = nil
            self.sourceScene = nil
        }
        isSidebarPresented = next.mode == .sidebar
    }

    func resumeSidebar() throws {
        guard let presentation, presentation.mode == .sidebar else {
            throw AnnotationEditorSwitchError.unavailable
        }
        try presentation.requireCurrentOwner()
        isSidebarPresented = true
    }
}

