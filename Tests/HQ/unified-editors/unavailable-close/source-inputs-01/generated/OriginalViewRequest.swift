import SwiftUI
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
