import SwiftUI
@MainActor enum CapturedOriginalFactory {
static func pinkha(model: AnnotationOriginalEditorProductionPresentation, request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
let editor = AnnotationEditorKind.pinkha
return try AnnotationEditorHostedPresentation(editor: editor, request: request,
            retireUnopened: { model.retire() }, beginRetainedOpening: { model.beginRetainedOpening() },
            canCloseOriginal: { model.canClose },
            hasUnconfirmedOriginalSave: { model.hasUnconfirmedSave },
            discardOriginalDraft: {
                guard model.close(discardingChanges: true) else { throw AnnotationEditorSwitchError.busy }
            }) {
                AnnotationOriginalEditorProductionView(model: model,
                    retainsModelWhenHidden: request.mode != .fullScreen)
            }
}
static func notebookFirst(model: NotebookAnnotationEditorPresentation, storage: FixtureNotebookStorage, request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
let editor = AnnotationEditorKind.notebook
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
}
static func notebookSaved(model: NotebookAnnotationEditorPresentation, request: AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
let editor = AnnotationEditorKind.notebook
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
}
}
