import Foundation

// Native text layout, parsing, undo and platform views are explicit component
// boundaries. The complete ORIGINAL NotebookEditorSession/Storage/Draft code
// is compiled unchanged; these ports do not claim native renderer acceptance.
public enum FormatCommand: String, CaseIterable, Sendable { case bold, italic, checklist, table }
public enum LinkTarget { public enum Kind { case fixture } }
public struct LinkSuggestion {}
public struct FileLink {}
public struct TodoPart {}
@MainActor public protocol EditorControllerDelegate: AnyObject {
    func editorTextDidChange(_ editor: EditorController)
    func editorSelectionDidChange(_ editor: EditorController)
}
@MainActor public final class EditorController {
    public weak var delegate: (any EditorControllerDelegate)?
    let storage = NSMutableString(string: "")
    var selection = NSRange(location: 0, length: 0)
    public private(set) var inspectionGeneration: UInt64 = 0
    public var isReadOnly = true
    public private(set) var isWaitingForText = false
    public var allowsTitleEditing = false
    public var supportedCommands = Set<FormatCommand>()
    public var titleText = ""
    public var isFocused = false
    public var isEditingTitle = false
    public private(set) var syntax = NoteSyntax.markdown
    public private(set) var replaceCount = 0
    public private(set) var loadCount = 0
    public var text: String { storage as String }
    public init() {}
    public func load(text: String, folder: URL?, title: String, meta: String, syntax: NoteSyntax) {
        loadCount += 1
        storage.setString(text)
        titleText = title
        self.syntax = syntax
        inspectionGeneration &+= 1
        selection = NSRange(location: 0, length: 0)
    }
    func setSelection(_ range: NSRange) { selection = range }
    func selectionChanged() {
        inspectionGeneration &+= 1
        delegate?.editorSelectionDidChange(self)
    }
    public func replace(_ range: NSRange, with text: String) -> Bool {
        guard !isReadOnly, range.location != NSNotFound, range.location >= 0,
              range.length >= 0, range.location <= storage.length,
              range.length <= storage.length - range.location else { return false }
        replaceCount += 1
        storage.replaceCharacters(in: range, with: text)
        inspectionGeneration &+= 1
        selection = NSRange(location: range.location + (text as NSString).length, length: 0)
        delegate?.editorTextDidChange(self)
        selectionChanged()
        return true
    }
    public func beginEditing(then command: FormatCommand) {}
    public func setTitle(_ title: String) { titleText = title }
    public func updateAssetBaseURL(_ folder: URL?) {}
}
