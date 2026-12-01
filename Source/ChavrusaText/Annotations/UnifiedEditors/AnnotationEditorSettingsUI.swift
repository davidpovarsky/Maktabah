import SwiftUI

extension AnnotationEditorKind {
    var localizedTitle: String {
        switch self {
        case .local: String(localized: "Otzaria", table: "UnifiedAnnotationEditors")
        case .notebook: String(localized: "Notebook", table: "UnifiedAnnotationEditors")
        case .pinkha: String(localized: "Pinkha / Anytype", table: "UnifiedAnnotationEditors")
        }
    }
}

/// Native rows inserted into the existing annotation settings Section.
/// These controls only write presentation preferences.
@MainActor
struct AnnotationEditorSettingsRows: View {
    @State private var preferences = AnnotationEditorPreferences.shared
    @State private var errorMessage: String?

    private let types: [(id: String, title: String)] = [
        ("text/plain", "Plain text"), ("text/markdown", "Markdown"),
        ("text/asciidoc", "AsciiDoc"), ("rich", "Rich document")
    ]

    var body: some View {
        Picker(selection: Binding(
            get: { preferences.defaultEditor },
            set: { choice in update { try preferences.setDefault(choice) } }
        )) {
            ForEach(AnnotationEditorKind.allCases) { editor in
                Text(editor.localizedTitle).tag(editor).disabled(!isAvailable(editor))
            }
        } label: {
            Text("Default note editor", tableName: "UnifiedAnnotationEditors")
        }
        .disabled(!preferences.storageIsSupported)
        .accessibilityIdentifier("annotation-editor-default")

        #if os(iOS) && !MAKTABAH_EXTENSION
        AnnotationEditorPresentationSettingsRow()
        #endif

        DisclosureGroup {
            ForEach(types, id: \.id) { type in
                Picker(selection: Binding(
                    get: { preferences.typeOverride(for: type.id) },
                    set: { choice in update { try preferences.setEditor(choice, for: type.id) } }
                )) {
                    Text("Use app default", tableName: "UnifiedAnnotationEditors")
                        .tag(AnnotationEditorKind?.none)
                    ForEach(AnnotationEditorKind.allCases) { editor in
                        Text(editor.localizedTitle).tag(Optional(editor))
                            .disabled(!isAvailable(editor))
                    }
                } label: {
                    Text(LocalizedStringKey(type.title), tableName: "UnifiedAnnotationEditors")
                }
                .accessibilityIdentifier("annotation-editor-type-\(type.id)")
                .disabled(!preferences.storageIsSupported)
            }
        } label: {
            Text("Editor by document type", tableName: "UnifiedAnnotationEditors")
        }

        Text("Changing the editor does not move or duplicate your notes.",
             tableName: "UnifiedAnnotationEditors")
            .font(.footnote)
            .foregroundStyle(.secondary)

        if !preferences.storageIsSupported {
            Text("Saved editor preferences could not be read.",
                 tableName: "UnifiedAnnotationEditors")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        if let errorMessage {
            Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func isAvailable(_ editor: AnnotationEditorKind) -> Bool {
        if editor == .local { return true }
        #if os(iOS) && !MAKTABAH_EXTENSION
        return AnnotationEditorViewRegistry.shared.hasFactory(for: editor)
        #else
        return false
        #endif
    }

    private func update(_ body: () throws -> Void) {
        do { try body(); errorMessage = nil }
        catch {
            errorMessage = String(localized: "The editor preference could not be saved.",
                                  table: "UnifiedAnnotationEditors")
        }
    }
}
