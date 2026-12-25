#if os(iOS)
import OtzariaActionCore
import SwiftUI

/// The compact Share surface is the app's original editor. It owns its fields,
/// native text view, Save validation, error alert and presentation lifecycle.
struct MaayanotCompactNoteEditor: View {
    let draft: MaayanotBackgroundNoteDraft
    let onSaved: @MainActor (ActionUserDataMutationReceipt) -> Void
    var onCancel: @MainActor () -> Void = {}
    @State private var finished = false

    var body: some View {
        iOSAnnotationEditorSheet(annotation: draft.annotation,
            onSave: { _ in throw MaayanotUserDataWriteError.changedSource },
            onDelete: { _ in throw MaayanotUserDataWriteError.changedSource },
            onSaveAsync: { annotation in
                guard !finished else { throw CancellationError() }
                let receipt = try await MaayanotBackgroundUserDataService.shared.saveNote(annotation, draft: draft)
                finished = true
                onSaved(receipt)
            }, onCancel: cancel)
        // The original editor cancels unfinished preparation on disappearance.
        // Do not report Cancel here: disappearance can occur after COMMIT and
        // before the awaited native invocation retirement returns its receipt.
    }

    private func cancel() {
        guard !finished else { return }
        finished = true
        onCancel()
    }
}
#endif
