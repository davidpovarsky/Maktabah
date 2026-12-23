#if os(iOS) && (canImport(AnytypeOriginalEditor) || (canImport(NotebookKit) && !MAKTABAH_EXTENSION))
import Foundation
import SwiftUI
import UIKit
import Observation

// What the note sheet and any expanded editor share. It lived in the Anytype
// editor's file, so a build without that framework could not open Notebook.

/// Normal note editing can never replace an opaque rich body with its preview.
enum AnnotationOriginalEditorAvailability: Equatable {
    case checking, plain, rich, unavailable

    var allowsPlainEditing: Bool { self == .plain }
    var allowsExpansion: Bool { self == .plain || self == .rich }
}

/// Compare the mounted quick editor at the actual tap, including whitespace.
/// Static text from another window never grants ownership of this note.
struct AnnotationOriginalEditorEntryDraft {
    let text: String
    let nativeText: String?
    let nativeEditorIsMounted: Bool
    let selectedColorHex: String
    let isUnderline: Bool
    let tagsText: String
    var allowsPlainDraftTransfer = false

    func requireUnchanged(_ annotation: Annotation) throws {
        guard let id = annotation.id, id > 0,
              let recordID = annotation.ckRecordId, !recordID.isEmpty else {
            throw AnnotationOriginalEditorUIError.saveFirst
        }
        let originalColor = annotation.type == .underline
            && (annotation.colorHex.isEmpty || annotation.colorHex == "#000000")
            ? "#000000" : annotation.colorHex
        let originalText = annotation.note ?? ""
        guard nativeEditorIsMounted, let nativeText,
              text.utf8.elementsEqual(originalText.utf8),
              nativeText.utf8.elementsEqual(originalText.utf8),
              isUnderline == (annotation.type == .underline),
              selectedColorHex.utf8.elementsEqual(originalColor.utf8),
              tagsText.utf8.elementsEqual(annotation.tags.joined(separator: ", ").utf8) else {
            throw AnnotationOriginalEditorUIError.saveChangesFirst
        }
    }

    /// Transfer only a saved plain note's full current source. Style and tags
    /// remain owned by the quick editor and must still match the saved source.
    func captureSavedPlainText(_ annotation: Annotation) throws -> String {
        guard let id = annotation.id, id > 0,
              let recordID = annotation.ckRecordId, !recordID.isEmpty else {
            throw AnnotationOriginalEditorUIError.saveFirst
        }
        let originalColor = annotation.type == .underline
            && (annotation.colorHex.isEmpty || annotation.colorHex == "#000000")
            ? "#000000" : annotation.colorHex
        guard allowsPlainDraftTransfer, nativeEditorIsMounted, let nativeText,
              nativeText.utf8.elementsEqual(text.utf8),
              isUnderline == (annotation.type == .underline),
              selectedColorHex.utf8.elementsEqual(originalColor.utf8),
              tagsText.utf8.elementsEqual(annotation.tags.joined(separator: ", ").utf8) else {
            throw AnnotationOriginalEditorUIError.saveChangesFirst
        }
        return nativeText
    }
    /// Capture only this mounted quick editor. Reservation and persistence
    /// belong to the original first-Save owner, after the new editor is chosen.
    func captureFirstSave(_ annotation: Annotation) throws -> Annotation {
        guard annotation.id == nil, nativeEditorIsMounted, let nativeText,
              nativeText.utf8.elementsEqual(text.utf8) else {
            throw AnnotationOriginalEditorUIError.changed
        }
        var captured = annotation
        captured.note = nativeText
        captured.colorHex = isUnderline
            && (selectedColorHex.isEmpty || selectedColorHex == "#000000"
                || selectedColorHex.caseInsensitiveCompare(UIColor.label.hexString()) == .orderedSame)
            ? "#000000" : selectedColorHex
        captured.type = isUnderline ? .underline : .highlight
        // The same original quick-sheet tag projection; the original repository
        // still sanitizes these names in its one atomic first-Save transaction.
        captured.tags = tagsText.replacing("،", with: ",").split(separator: ",")
            .compactMap { let tag = String($0).trimmingCharacters(in: .whitespacesAndNewlines)
                return tag.isEmpty ? nil : tag }
        return captured
    }

}

#if !MAKTABAH_EXTENSION
/// Locks only the captured ORIGINAL UITextView while its full draft is handed
/// to another original editor. No global active-view lookup grants authority.
@MainActor @Observable
final class AnnotationOriginalEditorPlainDraftControl {
    private(set) var isLocked = false
    @ObservationIgnored private weak var textView: UITextView?
    @ObservationIgnored private var viewID: UUID?
    @ObservationIgnored private var mountGeneration: UInt64 = 0
    @ObservationIgnored private var editGeneration: UInt64 = 0
    @ObservationIgnored private var lockID: UUID?
    @ObservationIgnored private var restoreInput: (@MainActor () -> Void)?

    func attach(_ view: UITextView, id: UUID) {
        guard textView !== view || viewID != id else { return }
        mountGeneration &+= 1
        textView = view
        viewID = id
    }

    func sourceWillChange() { editGeneration &+= 1 }
    func sourceDidDisappear() { mountGeneration &+= 1 }

    /// The handed-over draft came back: the expanded editor closed and the quick
    /// form continues. Until then the lock stays, so two editors never both type.
    func resumeAfterReturn() {
        lockID = nil
        isLocked = false
        let restore = restoreInput
        restoreInput = nil
        restore?()
    }

    func makeAccess(captureOriginalText: @escaping @MainActor () throws -> String) throws
        -> AnnotationEditorPlainDraftAccess {
        guard !isLocked, lockID == nil, let view = textView, let id = viewID,
              let window = view.window else { throw AnnotationEditorSwitchError.unavailable }
        _ = try captureOriginalText()
        let mount = mountGeneration
        let operation = UUID()
        var priorEditable: Bool?
        var priorInteraction: Bool?
        return AnnotationEditorPlainDraftAccess(capture: { [weak self, weak view, weak window] in
            guard let self, let view, let window, self.textView === view, self.viewID == id,
                  self.mountGeneration == mount, view.window === window,
                  self.lockID == nil || self.lockID == operation else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            let source = try captureOriginalText()
            guard Data((view.text ?? "").utf8) == Data(source.utf8) else {
                throw AnnotationEditorSwitchError.staleCheckpoint
            }
            return .init(bytes: Data(source.utf8), selection: view.selectedRange,
                         editGeneration: self.editGeneration)
        }, setEditingEnabled: { [weak self, weak view, weak window] enabled in
            guard let self else { return }
            if enabled {
                guard self.lockID == operation else { return }
                self.lockID = nil
                self.isLocked = false
                // The lock token may be released after a remount, but only
                // its captured window owner may restore these native flags.
                if let view, let window, self.textView === view, self.viewID == id,
                   self.mountGeneration == mount, view.window === window {
                    if let priorEditable { view.isEditable = priorEditable }
                    if let priorInteraction { view.isUserInteractionEnabled = priorInteraction }
                }
            } else {
                guard self.lockID == nil, !self.isLocked, let view, let window,
                      self.textView === view, self.viewID == id,
                      self.mountGeneration == mount, view.window === window,
                      (try? captureOriginalText()) != nil else { return }
                priorEditable = view.isEditable
                priorInteraction = view.isUserInteractionEnabled
                self.lockID = operation
                self.isLocked = true
                let editable = view.isEditable, interaction = view.isUserInteractionEnabled
                self.restoreInput = { [weak view] in
                    view?.isEditable = editable
                    view?.isUserInteractionEnabled = interaction
                }
                // Drain this window's pending native input before checkpointing.
                window.endEditing(true)
                guard self.lockID == operation, self.textView === view, self.viewID == id,
                      self.mountGeneration == mount, view.window === window else { return }
                view.isEditable = false
                view.isUserInteractionEnabled = false
            }
        }, ownsInputLock: { [weak self] in
            self?.lockID == operation && self?.isLocked == true
        })
    }
}
#endif

enum AnnotationOriginalEditorUIError: LocalizedError {
    case saveFirst, saveChangesFirst, unavailable, changed, closed
    var errorDescription: String? {
        switch self {
        case .saveFirst:
            String(localized: "Save this note before opening the expanded editor.", table: "OriginalAnnotationEditor")
        case .saveChangesFirst:
            String(localized: "Save your text, style and tag changes first.", table: "OriginalAnnotationEditor")
        case .unavailable:
            String(localized: "The expanded editor is unavailable for this note.", table: "OriginalAnnotationEditor")
        case .changed:
            String(localized: "This note changed. Close this sheet and open the note again.", table: "OriginalAnnotationEditor")
        case .closed:
            String(localized: "The editor has closed.", table: "OriginalAnnotationEditor")
        }
    }
}

@MainActor
struct AnnotationOriginalEditorModal: Identifiable {
    let id = UUID()
    let content: AnyView

    init<Content: View>(@ViewBuilder content: () -> Content) {
        self.content = AnyView(content())
    }
}
#endif
