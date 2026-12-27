#if os(iOS)
import SwiftUI
import TorahPDFKit

/// A highlight in a PDF: its words, colour and note.
struct MaayanotPDFAnnotationSheet: View {
    let session: PDFReadingSession
    let annotation: PDFUserAnnotation
    @State private var note: String
    @State private var color: UIColor
    @State private var isSaving = false
    @State private var failed = false
    @State private var confirmsDeletion = false
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    init(session: PDFReadingSession, annotation: PDFUserAnnotation) {
        self.session = session
        self.annotation = annotation
        _note = State(initialValue: annotation.note ?? "")
        _color = State(initialValue: UIColor(hex: annotation.colorHex) ?? UserDefaults.defaultHighlightColors[0])
    }

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var hasChanges: Bool {
        note != (annotation.note ?? "")
            || !AnnotationColorName.isSameColor(color, UIColor(hex: annotation.colorHex) ?? UserDefaults.defaultHighlightColors[0])
    }

    var body: some View {
        NavigationStack {
            ThemeForm {
                ThemeSection {
                    Text(annotation.anchor.quote).lineLimit(6)
                }
                ThemeSection(text("Note", "הערה")) {
                    iOSAutoDirectionTextView(text: $note).frame(minHeight: 110)
                }
                ThemeSection(text("Color", "צבע")) { colors }
                ThemeSection {
                    Button(text("Delete Highlight", "מחיקת ההדגשה"), icon: .delete, role: .destructive) { confirmsDeletion = true }
                }
            }
            .disabled(isSaving)
            .navigationTitle(text.pdfPage(session.pageLabel(at: annotation.anchor.pageIndex)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("Cancel", "ביטול")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Save", "שמירה"), action: save).disabled(isSaving)
                }
            }
        }
        .themeTint()
        .presentationDetents([.medium, .large])
        // Typed words are not lost by a swipe.
        .interactiveDismissDisabled(hasChanges)
        .alert(text("The change was not saved.", "השינוי לא נשמר."), isPresented: $failed) {
            Button(text("OK", "אישור"), role: .cancel) {}
        }
        .alert(text("Delete this highlight and its note?", "למחוק את ההדגשה ואת ההערה שלה?"), isPresented: $confirmsDeletion) {
            Button(text("Delete", "מחיקה"), role: .destructive) { perform { try await session.remove(annotation.id) } }
            Button(text("Cancel", "ביטול"), role: .cancel) {}
        }
    }

    private var colors: some View {
        HStack(spacing: 14) {
            ForEach(UserDefaults.defaultHighlightColors, id: \.self) { choice in
                let isSelected = AnnotationColorName.isSameColor(choice, color)
                Button { color = choice } label: {
                    Circle().fill(Color(uiColor: choice)).frame(width: 28, height: 28)
                        .overlay { Circle().stroke(.secondary.opacity(0.4), lineWidth: 1) }
                        .padding(3)
                        .overlay { Circle().stroke(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2) }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AnnotationColorName.name(for: choice))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func save() {
        guard hasChanges else { dismiss(); return }
        var changed = annotation
        let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
        changed.note = words.isEmpty ? nil : words
        changed.colorHex = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).hexString()
        changed.modifiedAt = .now
        perform { [changed] in try await session.update(changed) }
    }

    private func perform(_ change: @escaping @MainActor () async throws -> Void) {
        isSaving = true
        Task {
            do {
                try await change()
                dismiss()
            } catch {
                failed = true
            }
            isSaving = false
        }
    }
}
#endif
