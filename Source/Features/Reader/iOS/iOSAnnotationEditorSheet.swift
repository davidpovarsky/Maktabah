import SwiftUI

struct iOSAnnotationEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State var annotation: Annotation
    let onSave: (Annotation) throws -> Void
    let onDelete: (Int64) throws -> Void
    // Native extensions await the same original persistence owner before closing.
    // Existing app presenters keep the original synchronous callback.
    var onSaveAsync: (@MainActor (Annotation) async throws -> Void)? = nil
    // Extension hosts may close their native extension context on Cancel.
    var onCancel: (@MainActor () -> Void)? = nil
    // Passive host observation only; Save/Cancel and persistence stay here.
    var onNativeTextView: ((UITextView?) -> Void)? = nil
    // Host-owned visibility observation mounts on the actual editor Form.
    // The editor's default presentation, editing and persistence remain unchanged.
    var nativeSurface: (@MainActor () -> AnyView)? = nil
    // Optional same-scene original List ownership; other presenters keep nil.
    #if !MAKTABAH_EXTENSION
    var nativeControls: MaayanotNativeAnnotationEditorControls.Attachment? = nil
    #endif
    @State private var nativeEditorViewID = UUID()
    @FocusState private var nativeTagsFocused: Bool

    @State private var noteText: String = ""
    @State private var selectedColorHex: String = ""
    @State private var isUnderline: Bool = false
    @State private var tagsText: String = ""
    @State private var operationErrorMessage: String?
    @State private var isSaving = false
    @State private var asyncSaveTask: Task<Void, Never>?
    @State private var editorIsVisible = false
    @State private var editorTextView: UITextView?
    @State private var hasInitialized: Bool = false
    @State private var hasRetainedMiniAppFiles = false
    #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
    @State private var originalEditorAvailability: AnnotationOriginalEditorAvailability = .checking
    @State private var originalEditorModal: AnnotationOriginalEditorModal?
    @State private var plainDraftControl = AnnotationOriginalEditorPlainDraftControl()
    #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
    @State private var expandedNote = AnnotationExpandedNoteModel()
    #endif

    private var showsLegacyExpandedEditorButton: Bool {
        #if MAKTABAH_EXTENSION
        true
        #else
        false
        #endif
    }

    private var allowsPlainEditing: Bool {
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        AnnotationOriginalEditorProductionEntry.qualificationOwnsEntry
            || annotation.id == nil || originalEditorAvailability.allowsPlainEditing
        #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
        expandedNote.allowsPlainEditing
        #else
        true
        #endif
    }
    /// A note formatted in the expanded editor is read here; its tags can still change.
    private var allowsTagEditing: Bool {
        #if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        allowsPlainEditing || expandedNote.state == .formatted
        #else
        allowsPlainEditing
        #endif
    }
    private var allowsScrollingText: Bool {
        #if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        true
        #else
        allowsPlainEditing
        #endif
    }
    @State private var miniAppsEditorID = UUID()

    /// The five colours always stand in the same order, so a choice does not move
    /// them. A note with another colour shows it as an extra circle at the end.
    /// The original listed the recent colours, whose order changed with each use.
    private var availableColors: [UIColor] {
        var colors = isUnderline ? UserDefaults.defaultUnderlineColors : UserDefaults.defaultHighlightColors
        guard !(isUnderline && selectedColorHex == "#000000"), let current = UIColor(hex: selectedColorHex),
              !colors.contains(where: { Self.isSameColor($0, current) })
        else { return colors }
        colors.append(current)
        return colors
    }

    private func isColorSelected(_ color: UIColor) -> Bool {
        if isUnderline {
            if color == .label {
                return selectedColorHex.isEmpty || selectedColorHex == "#000000" || selectedColorHex.caseInsensitiveCompare(UIColor.label.hexString()) == .orderedSame
            }
            return UIColor(hex: selectedColorHex).map { Self.isSameColor(color, $0) } ?? false
        } else {
            return UIColor(hex: selectedColorHex).map { Self.isSameColor(color, $0) } ?? false
        }
    }

    /// A stored hex and a system colour can differ in the last digit; the original's
    /// recent-colour list treats them as one colour too.
    private static func isSameColor(_ lhs: UIColor, _ rhs: UIColor) -> Bool {
        AnnotationColorName.isSameColor(lhs, rhs)
    }

    var body: some View {
        NavigationStack {
            ThemeForm {
                ThemeSection(header: { noteHeader }) {
                    iOSAutoDirectionTextView(text: nativeEditorBinding($noteText), onCreated: {
                        nativeEditorStateWillChange()
                        self.editorTextView = $0
                        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
                        plainDraftControl.attach($0, id: nativeEditorViewID)
                        #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
                        expandedNote.attach($0, id: nativeEditorViewID)
                        #endif
                        onNativeTextView?($0)
                    }, focusesWhenShown: startsWithKeyboard)
                        .frame(minHeight: 100)
                        .disabled(!allowsScrollingText || isEditingOperationActive)
                        #if !MAKTABAH_EXTENSION
                        .modifier(MaayanotNativeAnnotationEditorControl(attachment: nativeControls,
                            viewID: nativeEditorViewID, anchor: .body, bodyTextView: { editorTextView }))
                        #endif
                }

                #if DEBUG && os(iOS) && targetEnvironment(simulator) && !MAKTABAH_EXTENSION
                AnnotationOriginalEditorQualificationEntry(annotation: annotation, draft: {
                    .init(noteText: noteText,
                          nativeText: editorTextView?.text,
                          lastEnteredText: AccessibleAutoDirectionTextView.lastEnteredText,
                          nativeEditorIsCurrent: editorTextView?.window != nil
                            && AccessibleAutoDirectionTextView.activeInstance === editorTextView,
                          selectedColorHex: selectedColorHex,
                          isUnderline: isUnderline, tagsText: tagsText)
                }, closeOriginalSheet: { nativeEditorStateWillChange(); dismiss() })
                #endif

                #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
                AnnotationOriginalEditorProductionEntry(annotation: annotation, draft: {
                    .init(text: noteText, nativeText: editorTextView?.text,
                          nativeEditorIsMounted: editorTextView?.window != nil,
                          selectedColorHex: selectedColorHex, isUnderline: isUnderline,
                          tagsText: tagsText,
                           allowsPlainDraftTransfer: allowsPlainEditing && !isSaving && editorIsVisible
                             && originalEditorModal == nil && operationErrorMessage == nil)
                }, availability: nativeEditorBinding($originalEditorAvailability), present: { nativeEditorStateWillChange(); originalEditorModal = $0 },
                   showsOpenButton: showsLegacyExpandedEditorButton,
                   plainDraftControl: plainDraftControl, admitPlainDraft: { modal in
                       guard editorIsVisible, allowsPlainEditing, !isSaving,
                             operationErrorMessage == nil, originalEditorModal == nil,
                             editorTextView?.window != nil, plainDraftControl.isLocked else {
                           throw AnnotationEditorSwitchError.unavailable
                       }
                       nativeEditorStateWillChange()
                       originalEditorModal = modal
                       guard originalEditorModal?.id == modal.id else {
                           throw AnnotationEditorSwitchError.unavailable
                       }
                   })
                #endif

                ThemeSection("Style") {
                    Toggle("Underline", systemImage: "underline", isOn: underlineBinding)
                        #if !MAKTABAH_EXTENSION
                        .modifier(MaayanotNativeAnnotationEditorControl(attachment: nativeControls,
                            viewID: nativeEditorViewID, anchor: .style))
                        #endif

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(availableColors, id: \.self) { color in
                                let isSelected = isColorSelected(color)
                                Circle()
                                    .fill(Color(uiColor: color))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                                    )
                                    .padding(2)
                                    .overlay(
                                        Circle()
                                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                                    )
                                    // The original circle, with a finger-sized touch area.
                                    .contentShape(Rectangle().inset(by: -4))
                                    .onTapGesture { selectColor(color) }
                                    .accessibilityElement()
                                    .accessibilityLabel(color == .label ? String(localized: .Annotation.filterTextColor) : AnnotationColorName.name(for: color))
                                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                                    .accessibilityAction { selectColor(color) }
                            }
                        }
                        .padding(4)
                    }
                }

                .disabled(!allowsPlainEditing || isEditingOperationActive)

                ThemeSection("Tags (comma separated)") {
                    TextField("tag1, tag2...", text: nativeEditorBinding($tagsText))
                        #if !MAKTABAH_EXTENSION
                        .modifier(MaayanotNativeAnnotationEditorTagsFocus(enabled: nativeControls != nil,
                            focused: $nativeTagsFocused))
                        .modifier(MaayanotNativeAnnotationEditorControl(attachment: nativeControls,
                            viewID: nativeEditorViewID, anchor: .tags))
                        #endif
                        .environment(\.layoutDirection, .rightToLeft)
                }
                .disabled(!allowsTagEditing || isEditingOperationActive)
                // A note that was never saved has nothing to delete.
                if let annotationID = annotation.id {
                    ThemeSection {
                        Button(role: .destructive, action: {
                            deleteAnnotation(annotationID)
                        }) {
                            HStack {
                                Spacer()
                                Label { Text(.Annotation.deleteAnnotation) } icon: { Image(systemName: "trash") }
                                Spacer()
                            }
                        }
                        .disabled(isEditingOperationActive)
                        .accessibilityIdentifier("annotation-delete")
                    }
                }
            }
            .background { nativeSurface?() }
            #if !MAKTABAH_EXTENSION
            .modifier(MaayanotNativeAnnotationEditorForm(attachment: nativeControls,
                viewID: nativeEditorViewID, snapshot: {
                    .init(annotation: annotation, note: noteText, nativeNote: editorTextView?.text,
                        tags: tagsText, color: selectedColorHex, underline: isUnderline,
                        initialized: hasInitialized, allowsPlainEditing: allowsPlainEditing,
                        blocked: nativeEditorIsBlocked)
                }, bodyTextView: { editorTextView }, focusTags: { nativeTagsFocused = true }))
            #endif
            .interactiveDismissDisabled(isEditingOperationActive || hasUnsavedChanges)
            .navigationTitle(annotation.id == nil ? Text("Add Note") : Text(.Annotation.editAnnotation))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        cancelEditing()
                    }
                    .disabled(isEditingOperationActive)
                    .accessibilityIdentifier("annotation-cancel-toolbar")
                    .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        saveAnnotation()
                    } label: {
                        if isSaving {
                            ProgressView().accessibilityLabel(String(localized: "Saving Note", table: "SystemIntegration"))
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(!allowsTagEditing || isEditingOperationActive)
                    .accessibilityIdentifier("annotation-save-toolbar")
                    .accessibilityLabel("Save")
                }
            }
            #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
            // Own the expanded editor at the sheet root so scrolling or
            // removing a row from the Form cannot end its presentation.
            .fullScreenCover(item: nativeEditorBinding($originalEditorModal), onDismiss: { nativeEditorStateWillChange(); dismiss() }) { modal in
                modal.content.interactiveDismissDisabled(true)
            }
            #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
            .fullScreenCover(item: $expandedNote.modal, onDismiss: returnFromExpandedNote) { modal in
                modal.content.interactiveDismissDisabled(true)
            }
            #endif
            .onAppear {
                editorIsVisible = true
                #if !MAKTABAH_EXTENSION
                OtzariaMiniAppsCoordinator.shared.registerEditor(id: miniAppsEditorID,
                    currentText: {
                        // The add-ons row can be reached with the note scrolled out of view.
                        guard editorTextView?.window != nil else { return editorIsVisible ? noteText : nil }
                        return editorTextView?.text ?? noteText
                    },
                    didCommit: { saved in
                        nativeEditorStateWillChange()
                        annotation = saved
                        hasRetainedMiniAppFiles = OtzariaMiniAppsCoordinator.shared.hasRetainedFiles(for: saved)
                        nativeEditorStateWillChange()
                        noteText = saved.note ?? ""
                        AccessibleAutoDirectionTextView.lastEnteredText = noteText
                        nativeEditorStateWillChange()
                        editorTextView?.text = noteText
                    })
                hasRetainedMiniAppFiles = OtzariaMiniAppsCoordinator.shared.hasRetainedFiles(for: annotation)
                #endif
                guard !hasInitialized else { return }
                nativeEditorStateWillChange()
                hasInitialized = true
                nativeEditorStateWillChange()
                noteText = annotation.note ?? ""
                nativeEditorStateWillChange()
                isUnderline = annotation.type == .underline
                nativeEditorStateWillChange()
                selectedColorHex = annotation.colorHex
                if isUnderline, selectedColorHex.isEmpty || selectedColorHex == "#000000" {
                    nativeEditorStateWillChange()
                    selectedColorHex = "#000000"
                }
                nativeEditorStateWillChange()
                tagsText = annotation.tags.joined(separator: ", ")
                AccessibleAutoDirectionTextView.lastEnteredText = annotation.note
                #if DEBUG
                (editorTextView as? AccessibleAutoDirectionTextView)?.checkSmokeNoteInput()
                #endif
            }
            #if !MAKTABAH_EXTENSION
            .onReceive(NotificationCenter.default.publisher(for: .torahInspectorNotesDidChange)) { _ in
                hasRetainedMiniAppFiles = OtzariaMiniAppsCoordinator.shared.hasRetainedFiles(for: annotation)
            }
            #endif
            .onDisappear {
                editorIsVisible = false
                #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
                plainDraftControl.sourceDidDisappear()
                #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
                expandedNote.sheetDidDisappear()
                #endif
                asyncSaveTask?.cancel()
                nativeEditorStateWillChange()
                #if !MAKTABAH_EXTENSION
                OtzariaMiniAppsCoordinator.shared.unregisterEditor(id: miniAppsEditorID)
                #endif
                onNativeTextView?(nil)
                if AccessibleAutoDirectionTextView.activeInstance === editorTextView {
                    AccessibleAutoDirectionTextView.activeInstance = nil
                }
            }
            .alert(
                String(localized: "Could Not Save Annotation"),
                isPresented: Binding(
                    get: { operationErrorMessage != nil },
                    set: { if !$0 { nativeEditorStateWillChange(); operationErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { nativeEditorStateWillChange(); operationErrorMessage = nil }
            } message: {
                Text(operationErrorMessage ?? "")
            }
        }
    }

    private var isEditingOperationActive: Bool {
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        isSaving || plainDraftControl.isLocked
        #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
        isSaving || expandedNote.isLocked
        #else
        isSaving
        #endif
    }

    private var nativeEditorIsBlocked: Bool {
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        isEditingOperationActive || operationErrorMessage != nil || originalEditorModal != nil
        #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
        isEditingOperationActive || operationErrorMessage != nil || expandedNote.modal != nil
        #else
        isEditingOperationActive || operationErrorMessage != nil
        #endif
    }
    private func nativeEditorStateWillChange() {
        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        plainDraftControl.sourceWillChange()
        #elseif os(iOS) && canImport(NotebookKit) && !MAKTABAH_EXTENSION
        expandedNote.plainDraftControl.sourceWillChange()
        #endif
        #if !MAKTABAH_EXTENSION
        nativeControls?.controls.originalStateWillChange(viewID: nativeEditorViewID)
        #endif
    }
    private func nativeEditorBinding<Value>(_ original: Binding<Value>) -> Binding<Value> {
        #if MAKTABAH_EXTENSION
        return original
        #else
        return Binding(get: { original.wrappedValue }, set: {
            nativeEditorStateWillChange()
            original.wrappedValue = $0
        })
        #endif
    }

    /// Only the user's own switch picks a new colour. Reacting to the state
    /// itself also ran while opening, and repainted every underlined note.
    private var underlineBinding: Binding<Bool> {
        Binding(get: { isUnderline }, set: { newValue in
            guard newValue != isUnderline else { return }
            nativeEditorStateWillChange()
            isUnderline = newValue
            if newValue {
                let underlineColor = UserDefaults.standard.recentUnderlineColors.first ?? .label
                selectedColorHex = (underlineColor == .label) ? "#000000" : underlineColor.hexString()
            } else {
                let highlightColor = UserDefaults.standard.recentHighlightColors.first ?? .yellow
                selectedColorHex = highlightColor.hexString()
            }
        })
    }

    private func selectColor(_ color: UIColor) {
        nativeEditorStateWillChange()
        selectedColorHex = isUnderline && color == .label ? "#000000" : color.hexString()
    }

    /// Only an accidental swipe is held back; Cancel leaves at once, as in the original.
    private var hasUnsavedChanges: Bool {
        guard hasInitialized else { return false }
        return noteText != (annotation.note ?? "")
            || isUnderline != (annotation.type == .underline)
            || selectedColorHex.caseInsensitiveCompare(initialColorHex) != .orderedSame
            || tagsText != annotation.tags.joined(separator: ", ")
    }

    /// Adding a note starts with typing; opening an existing one starts with reading.
    private var startsWithKeyboard: Bool {
        #if MAKTABAH_EXTENSION
        false
        #else
        annotation.id == nil
        #endif
    }

    private var initialColorHex: String {
        annotation.type == .underline && annotation.colorHex.isEmpty ? "#000000" : annotation.colorHex
    }

    /// The original's "Note" heading. Our add-ons sit at its end as small icons,
    /// so the form keeps the original's rows and fits without scrolling.
    private var noteHeader: some View {
        HStack(spacing: 4) {
            Text("Note")
            Spacer(minLength: 0)
            #if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
            AnnotationExpandNoteButton(model: expandedNote, annotation: annotation, draft: {
                .init(text: noteText, nativeText: editorTextView?.text,
                      nativeEditorIsMounted: editorTextView?.window != nil,
                      selectedColorHex: selectedColorHex, isUnderline: isUnderline, tagsText: tagsText,
                      allowsPlainDraftTransfer: allowsPlainEditing && !isSaving && operationErrorMessage == nil)
            })
            #endif
            #if !MAKTABAH_EXTENSION
            if hasRetainedMiniAppFiles {
                Button {
                    nativeEditorStateWillChange()
                    OtzariaMiniAppsCoordinator.shared.shareRetainedFiles(
                        for: annotation, sourceView: editorTextView)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityIdentifier("otzaria-note-share-files")
                .accessibilityLabel(String(localized: "Share \(MaayanotName.addOn.text) Files"))
            }
            Button {
                nativeEditorStateWillChange()
                OtzariaMiniAppsCoordinator.shared.showEditor(annotation: annotation,
                    draft: editorTextView?.text ?? noteText,
                    selection: editorTextView?.selectedRange,
                    editorID: miniAppsEditorID, textView: editorTextView)
            } label: {
                Image(systemName: "square.grid.2x2")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!allowsPlainEditing || isEditingOperationActive)
            .accessibilityIdentifier("otzaria-note-miniapps")
            .accessibilityLabel(MaayanotName.addOns.text)
            #endif
        }
        // Without this the header's own text style would shrink the buttons.
        .textCase(nil)
    }

    #if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
    /// Cancel comes back to this form as it was. Text without formatting is saved
    /// here, by the form's own Save; a formatted note is already saved.
    private func returnFromExpandedNote() {
        nativeEditorStateWillChange()
        switch expandedNote.takeOutcome() {
        case .closed:
            break
        case .saved:
            dismiss()
        case .plainText(let text):
            noteText = text
            editorTextView?.text = text
            saveAnnotation()
        }
    }

    private func saveTagsOfFormattedNote() {
        do {
            try AnnotationExpandedNoteModel.saveTags(enteredTags, of: annotation)
            nativeEditorStateWillChange(); dismiss()
        } catch { operationErrorMessage = error.localizedDescription }
    }
    #endif

    private var enteredTags: [String] {
        tagsText
            .replacing("،", with: ",")
            .split(separator: ",")
            .compactMap { let t = String($0).trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
    }

    private func saveAnnotation() {
        guard !isEditingOperationActive else { return }
        nativeEditorStateWillChange()
        #if os(iOS) && canImport(NotebookKit) && !canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        if expandedNote.state == .formatted { return saveTagsOfFormattedNote() }
        #endif
        guard allowsPlainEditing else {
            nativeEditorStateWillChange()
            operationErrorMessage = String(localized: "Use the expanded editor to change this formatted note.",
                                           table: "OriginalAnnotationEditor")
            return
        }
        #if DEBUG
        (editorTextView as? AccessibleAutoDirectionTextView)?.checkSmokeNoteInput()
        #endif
        var updated = annotation
        // Empty input is an intentional edit. Only this sheet's native text
        // and binding own its draft; another window's global focus/AX state
        // must never choose the note body that is committed here.
        let rawCandidate = editorTextView?.text ?? noteText
        let trimmed = rawCandidate.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.note = trimmed.isEmpty ? nil : rawCandidate
        let finalHex: String = if isUnderline && (selectedColorHex.isEmpty || selectedColorHex == "#000000" || selectedColorHex.caseInsensitiveCompare(UIColor.label.hexString()) == .orderedSame) {
            "#000000"
        } else {
            selectedColorHex
        }
        updated.colorHex = finalHex
        updated.type = isUnderline ? .underline : .highlight

        updated.tags = enteredTags

        #if DEBUG
        Self.appendDebugLog("[saveAnnotation] rawCandidate='\(rawCandidate)', trimmed='\(trimmed)', tags='\(updated.tags)', id=\(String(describing: updated.id))\n")
        #endif

        if let onSaveAsync {
            nativeEditorStateWillChange()
            isSaving = true
            asyncSaveTask = Task { @MainActor in
                do {
                    try await onSaveAsync(updated)
                    // The callback returns only after durable persistence.
                    // Never turn that committed result into cancellation here.
                    nativeEditorStateWillChange()
                    isSaving = false
                    asyncSaveTask = nil
                    dismiss()
                } catch is CancellationError {
                    nativeEditorStateWillChange()
                    isSaving = false
                    asyncSaveTask = nil
                } catch {
                    nativeEditorStateWillChange()
                    isSaving = false
                    asyncSaveTask = nil
                    if editorIsVisible { operationErrorMessage = error.localizedDescription }
                }
            }
            return
        }
        do {
            try onSave(updated)
            #if DEBUG
            Self.appendDebugLog("[saveAnnotation] onSave succeeded\n")
            #endif
            nativeEditorStateWillChange(); dismiss()
        } catch {
            #if DEBUG
            Self.appendDebugLog("[saveAnnotation] onSave threw error: \(error.localizedDescription)\n")
            #endif
            nativeEditorStateWillChange()
            operationErrorMessage = error.localizedDescription
        }
    }

    private func cancelEditing() {
        guard !isEditingOperationActive else { return }
        nativeEditorStateWillChange()
        onCancel?()
        dismiss()
    }

    private func deleteAnnotation(_ id: Int64) {
        guard !isEditingOperationActive else { return }
        nativeEditorStateWillChange()
        #if DEBUG
        Self.appendDebugLog("[deleteAnnotation] id=\(id)\n")
        #endif
        do {
            try onDelete(id)
            #if DEBUG
            Self.appendDebugLog("[deleteAnnotation] onDelete succeeded\n")
            #endif
            nativeEditorStateWillChange(); dismiss()
        } catch {
            #if DEBUG
            Self.appendDebugLog("[deleteAnnotation] onDelete threw error: \(error.localizedDescription)\n")
            #endif
            nativeEditorStateWillChange()
            operationErrorMessage = error.localizedDescription
        }
    }

    #if DEBUG
    static func appendDebugLog(_ message: String) {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = dir.appendingPathComponent("note-save-debug.log")
        guard let data = message.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            }
        } else {
            try? data.write(to: fileURL)
        }
    }
    #endif
}

final class AccessibleAutoDirectionTextView: UITextView {
    static weak var activeInstance: AccessibleAutoDirectionTextView?
    static var lastEnteredText: String?
    var onTextChange: ((String) -> Void)?
    var focusesWhenShown = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard focusesWhenShown, window != nil else { return }
        focusesWhenShown = false
        DispatchQueue.main.async { [weak self] in _ = self?.becomeFirstResponder() }
    }

    func checkSmokeNoteInput() {
        #if DEBUG
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let file = dir.appendingPathComponent("smoke-note-input.txt")
        if let content = try? String(contentsOf: file, encoding: .utf8), !content.isEmpty {
            try? FileManager.default.removeItem(at: file)
            applyNewValue(content)
            DispatchQueue.main.async {
                self.resignFirstResponder()
            }
        }
        #endif
    }

    private func applyNewValue(_ newValue: String?) {
        let stringValue = newValue ?? ""
        Self.lastEnteredText = stringValue
        if super.text != stringValue {
            super.text = stringValue
        }
        super.accessibilityValue = stringValue
        onTextChange?(stringValue)
    }

    override var text: String! {
        get { super.text }
        set {
            applyNewValue(newValue)
        }
    }

    override var accessibilityValue: String? {
        get {
            #if DEBUG
            checkSmokeNoteInput()
            #endif
            // Accessibility describes this field, including a deliberate
            // empty value. Process-global text can belong to another window.
            return super.text ?? ""
        }
        set {
            super.accessibilityValue = newValue
            applyNewValue(newValue)
        }
    }

    override func accessibilityActivate() -> Bool {
        return true
    }

    override var attributedText: NSAttributedString! {
        get { super.attributedText }
        set {
            super.attributedText = newValue
            applyNewValue(newValue?.string)
        }
    }

    @objc func _accessibilitySetValue(_ value: Any?) -> Bool {
        let str = (value as? String) ?? (value as? NSAttributedString)?.string
        applyNewValue(str)
        return true
    }

    @objc func accessibilitySetValue(_ value: Any?) {
        let str = (value as? String) ?? (value as? NSAttributedString)?.string
        applyNewValue(str)
    }

    @objc func accessibilitySetValue(_ value: Any?, forAttribute attribute: Any?) {
        let str = (value as? String) ?? (value as? NSAttributedString)?.string
        applyNewValue(str)
    }

    @objc func _accessibilitySetValue(_ value: Any?, forAttribute attribute: Any?) {
        let str = (value as? String) ?? (value as? NSAttributedString)?.string
        applyNewValue(str)
    }

    override func setValue(_ value: Any?, forKey key: String) {
        if key == "accessibilityValue" || key == "value" || key == "text" {
            let str = (value as? String) ?? (value as? NSAttributedString)?.string
            applyNewValue(str)
        } else {
            super.setValue(value, forKey: key)
        }
    }

    override func insertText(_ text: String) {
        super.insertText(text)
        applyNewValue(super.text)
    }

    override func replace(_ range: UITextRange, withText text: String) {
        super.replace(range, withText: text)
        applyNewValue(super.text)
    }
}

/// Plain names for the palette's colours. The system's own names can repeat
/// ("red" for both red and pink) or read oddly; other colours keep the system name.
enum AnnotationColorName {
    private static let named: [(UIColor, LocalizedStringResource)] = [
        (.systemYellow, .Annotation.colorYellow), (.systemGreen, .Annotation.colorGreen),
        (.highlightBlue, .Annotation.colorBlue), (.systemPink, .Annotation.colorPink),
        (.systemPurple, .Annotation.colorPurple), (.systemRed, .Annotation.colorRed),
        (.systemBlue, .Annotation.colorBlue), (.systemOrange, .Annotation.colorOrange),
    ]

    /// The palette colour a stored colour is listed under in the notes filter.
    /// Colours with one plain name share one entry and its dot: a yellow saved in
    /// dark mode, the light one and an older #FFFF00 are all "yellow". The stored
    /// colour does not change. "#000000" is the text colour and stays itself.
    static func listedHex(for hex: String) -> String {
        guard hex != "#000000", let color = UIColor(hex: hex) else { return hex }
        let name = name(for: color)
        guard let first = named.first(where: { String(localized: $0.1) == name }) else { return hex }
        return first.0.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).hexString().uppercased()
    }

    static func name(for color: UIColor) -> String {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let target = color.resolvedColor(with: light)
        for (candidate, name) in named where isSameColor(candidate, color) {
            return String(localized: name)
        }
        // A colour from outside the palette (an older note's #FFFF00, say) takes the
        // nearest plain name; the system's own name read "very bright vivid yellow".
        let nearest = named.min { distance($0.0.resolvedColor(with: light), target)
            < distance($1.0.resolvedColor(with: light), target) }
        return nearest.map { String(localized: $0.1) } ?? color.accessibilityName
    }

    private static func components(_ color: UIColor) -> (CGFloat, CGFloat, CGFloat)? {
        var c: (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        guard color.getRed(&c.0, green: &c.1, blue: &c.2, alpha: &c.3) else { return nil }
        return (c.0, c.1, c.2)
    }

    private static func distance(_ lhs: UIColor, _ rhs: UIColor) -> CGFloat {
        guard let a = components(lhs), let b = components(rhs) else { return .greatestFiniteMagnitude }
        return (a.0 - b.0) * (a.0 - b.0) + (a.1 - b.1) * (a.1 - b.1) + (a.2 - b.2) * (a.2 - b.2)
    }

    /// A colour is saved as the value it had when it was chosen: in dark mode that is
    /// the dark value (#FFD60A for the palette's yellow, #FFCC00 in light mode), so
    /// a saved colour matches a palette colour in either appearance. Comparing the
    /// light values alone showed every note made in dark mode as an extra circle.
    static func isSameColor(_ palette: UIColor, _ saved: UIColor) -> Bool {
        [UIUserInterfaceStyle.light, .dark].contains { style in
            let trait = UITraitCollection(userInterfaceStyle: style)
            return isClose(palette.resolvedColor(with: trait), saved.resolvedColor(with: trait))
        }
    }

    private static func isClose(_ lhs: UIColor, _ rhs: UIColor) -> Bool {
        guard let a = components(lhs), let b = components(rhs) else { return false }
        return abs(a.0 - b.0) < 0.02 && abs(a.1 - b.1) < 0.02 && abs(a.2 - b.2) < 0.02
    }
}

struct iOSAutoDirectionTextView: UIViewRepresentable {
    @Binding var text: String
    var onCreated: ((UITextView) -> Void)? = nil
    var focusesWhenShown = false

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> AccessibleAutoDirectionTextView {
        let textView = AccessibleAutoDirectionTextView()
        textView.focusesWhenShown = focusesWhenShown
        AccessibleAutoDirectionTextView.activeInstance = textView
        textView.isAccessibilityElement = true
        textView.accessibilityIdentifier = "annotation-note-text"
        textView.accessibilityLabel = String(localized: "Note")
        textView.delegate = context.coordinator
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.backgroundColor = .clear
        textView.textColor = .label
        textView.isScrollEnabled = true
        textView.text = text
        textView.onTextChange = { newText in
            context.coordinator.textDidChange(newText, in: textView)
        }
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.handleTextDidChangeNotification(_:)),
            name: UITextView.textDidChangeNotification,
            object: textView
        )
        context.coordinator.updateParagraphAlignments(in: textView)
        #if DEBUG
        textView.checkSmokeNoteInput()
        #endif
        onCreated?(textView)
        DispatchQueue.main.async {
            onCreated?(textView)
        }
        return textView
    }

    func updateUIView(_ uiView: AccessibleAutoDirectionTextView, context: Context) {
        context.coordinator.parent = self
        guard !context.coordinator.isUpdating, uiView.markedTextRange == nil else { return }
        if uiView.text != text {
            let selectedRange = uiView.selectedRange
            uiView.text = text
            context.coordinator.updateParagraphAlignments(in: uiView)
            let clampedLocation = min(selectedRange.location, (uiView.text as NSString).length)
            uiView.selectedRange = NSRange(location: clampedLocation, length: 0)
        }
    }

    /// A short note keeps the original height; a longer one is read without
    /// scrolling inside a two-line window, up to a limit that leaves the form in view.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AccessibleAutoDirectionTextView,
                      context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let content = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: min(max(content, 100), 260))
    }

    @MainActor
    class Coordinator: NSObject, UITextViewDelegate {
        var parent: iOSAutoDirectionTextView
        var isUpdating = false

        init(_ parent: iOSAutoDirectionTextView) {
            self.parent = parent
        }

        func textDidChange(_ newText: String, in textView: UITextView) {
            guard !isUpdating else { return }
            parent.text = newText
            // Never restyle an active IME composition.
            guard textView.markedTextRange == nil else { return }
            isUpdating = true
            defer { isUpdating = false }

            let selectedRange = textView.selectedRange
            updateParagraphAlignments(in: textView)
            textView.selectedRange = selectedRange
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdating, textView.markedTextRange == nil else { return }
            updateTypingAttributes(in: textView)
        }

        @objc func handleTextDidChangeNotification(_ note: Notification) {
            guard let textView = note.object as? UITextView else { return }
            textDidChange(textView.text ?? "", in: textView)
        }

        func textViewDidChange(_ textView: UITextView) {
            textDidChange(textView.text ?? "", in: textView)
        }

        func updateParagraphAlignments(in textView: UITextView) {
            let font = textView.font ?? UIFont.preferredFont(forTextStyle: .body)
            textView.textStorage.applyAutoDirectionAlignments(font: font, color: .label)
            updateTypingAttributes(in: textView)
        }

        private func updateTypingAttributes(in textView: UITextView) {
            let font = textView.font ?? UIFont.preferredFont(forTextStyle: .body)
            textView.typingAttributes[.font] = font
            textView.typingAttributes[.foregroundColor] = UIColor.label
            textView.typingAttributes[.paragraphStyle] = NSParagraphStyle.autoDirection(
                for: textView.text ?? "",
                at: textView.selectedRange.location
            )
        }
    }
}
