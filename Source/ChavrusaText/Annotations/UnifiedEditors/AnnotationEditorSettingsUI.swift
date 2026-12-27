import SwiftUI

extension AnnotationEditorKind {
    var localizedTitle: String {
        switch self {
        case .local: MaayanotName.otzaria.text
        case .notebook: String(localized: "Notebook", table: "UnifiedAnnotationEditors")
        case .pinkha: String(localized: "Pinkha / Anytype", table: "UnifiedAnnotationEditors")
        }
    }

    var icon: MaayanotIcon {
        switch self {
        case .local: .plainNote
        case .notebook: .formattedNote
        case .pinkha: .blockEditor
        }
    }
}

/// The note editors that a build adds to the original one. A build without them
/// has nothing to choose, and shows nothing. Saved choices always stay in effect.
/// These controls only write presentation preferences.
@MainActor
struct AnnotationEditorSettingsRows: View {
    @State private var preferences = AnnotationEditorPreferences.shared
    @State private var errorMessage: String?

    private let types: [(id: String, title: String)] = [
        ("text/plain", "Plain text"), ("text/markdown", "Markdown"),
        ("text/asciidoc", "AsciiDoc"), ("rich", "Rich document")
    ]

    /// One expanded editor opens from the note itself, so it leaves nothing to choose here.
    private var offersChoice: Bool {
        #if os(iOS) && !MAKTABAH_EXTENSION
        AnnotationEditorViewRegistry.shared.offersEditorChoice
        #else
        false
        #endif
    }

    /// Opening style and the choice by format follow the default. They are shown
    /// where a saved choice may need undoing, and in development builds.
    private var showsTypeChoices: Bool {
        #if DEBUG
        true
        #else
        types.contains { preferences.typeOverride(for: $0.id) != nil }
        #endif
    }

    var body: some View {
        if offersChoice {
            Section {
                rows
            } header: {
                Text("Note editor", tableName: "UnifiedAnnotationEditors")
            }
        }
    }

    @ViewBuilder
    private var rows: some View {
        Picker(selection: Binding(
            get: { preferences.defaultEditor },
            set: { choice in update { try preferences.setDefault(choice) } }
        )) {
            ForEach(AnnotationEditorKind.allCases) { editor in
                Label(editor.localizedTitle, icon: editor.icon).tag(editor).disabled(!isAvailable(editor))
            }
        } label: {
            Label {
                Text("Default note editor", tableName: "UnifiedAnnotationEditors")
            } icon: { Image(icon: .noteEditor) }
        }
        .disabled(!preferences.storageIsSupported)
        .accessibilityIdentifier("annotation-editor-default")

        #if DEBUG && os(iOS) && !MAKTABAH_EXTENSION
        AnnotationEditorPresentationSettingsRow()
        #endif

        if showsTypeChoices {
            DisclosureGroup {
                ForEach(types, id: \.id) { type in
                    Picker(selection: Binding(
                        get: { preferences.typeOverride(for: type.id) },
                        set: { choice in update { try preferences.setEditor(choice, for: type.id) } }
                    )) {
                        Label {
                            Text("Use app default", tableName: "UnifiedAnnotationEditors")
                        } icon: { Image(icon: .appDefault) }
                            .tag(AnnotationEditorKind?.none)
                        ForEach(AnnotationEditorKind.allCases) { editor in
                            Label(editor.localizedTitle, icon: editor.icon).tag(Optional(editor))
                                .disabled(!isAvailable(editor))
                        }
                    } label: {
                        Label {
                            Text(LocalizedStringKey(type.title), tableName: "UnifiedAnnotationEditors")
                        } icon: { Image(icon: .documentType) }
                    }
                    .accessibilityIdentifier("annotation-editor-type-\(type.id)")
                    .disabled(!preferences.storageIsSupported)
                }
            } label: {
                Label {
                    Text("Editor by document type", tableName: "UnifiedAnnotationEditors")
                } icon: { Image(icon: .documentType) }
            }
        }

        #if os(iOS)
        NavigationLink {
            AnnotationBackfillView()
        } label: {
            Label {
                Text("Prepare existing notes", tableName: "AnnotationBackfill")
            } icon: { Image(icon: .prepareNotes) }
        }
        .accessibilityIdentifier("annotation-backfill-settings")
        #endif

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
