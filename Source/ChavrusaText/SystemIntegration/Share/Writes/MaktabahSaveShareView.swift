#if os(iOS)
import SwiftUI
import OtzariaActionCore

struct MaktabahSaveShareView: View {
    @Bindable var session: MaktabahShareWriteSession
    let cancel: () -> Void
    let saved: @MainActor (ActionUserDataMutationReceipt) -> Void
    let finish: (String) -> Void

    var body: some View {
        MaktabahCompactShareView(model: session.reader, cancel: cancel, finish: finish,
            saveNote: { session.prepareNote() },
            addFavorite: { session.addFavorite(onSaved: saved) })
        .disabled(session.isBusy)
        .overlay {
            if session.isBusy {
                ProgressView(session.isPreparing ? MaktabahShareCopy.preparingNote : MaktabahShareCopy.saving)
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("system-share-write-progress")
            }
        }
        .sheet(item: $session.draft, onDismiss: { session.cancelDraft() }) { draft in
            MaktabahCompactNoteEditor(draft: draft, onSaved: saved,
                                     onCancel: { session.cancelDraft() })
        }
        .alert(MaktabahShareCopy.failure,
            isPresented: Binding(get: { session.errorMessage != nil },
                                 set: { if !$0 { session.errorMessage = nil } })) {
            Button(MaktabahShareCopy.close, role: .cancel) { session.errorMessage = nil }
        } message: { Text(session.errorMessage ?? "") }
        .accessibilityIdentifier("system-share-save-root")
    }
}
#endif
