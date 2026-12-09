import Foundation
import Observation

// Explicit UIKit boundary only. The original controller and its access DTOs
// below are extracted verbatim. These fixtures do not prove native rendering,
// UIKit lifecycle delivery, mounted editor acceptance or persistence.
@MainActor final class UIWindow {
    var onEndEditing: (() -> Void)?
    @discardableResult func endEditing(_ force: Bool) -> Bool {
        onEndEditing?()
        return true
    }
}
@MainActor final class UITextView {
    weak var window: UIWindow?
    var text: String? = "שָׁלוֹם\nfull unsaved draft"
    var selectedRange = NSRange(location: 0, length: 0)
    var isEditable = true
    var isUserInteractionEnabled = false
}

@MainActor final class Fixture {
    var originalWindow: UIWindow? = UIWindow()
    var replacementWindow: UIWindow?
    let view = UITextView()
    let control = AnnotationOriginalEditorPlainDraftControl()
    let id = UUID()

    init(editable: Bool = true, interactive: Bool = false) {
        view.window = originalWindow
        view.isEditable = editable
        view.isUserInteractionEnabled = interactive
        control.attach(view, id: id)
    }

    func access() throws -> AnnotationEditorPlainDraftAccess {
        try control.makeAccess(captureOriginalText: { [view] in view.text ?? "" })
    }
}

@MainActor enum Check {
    static var assertions = 0
    static var failures: [String] = []
    static func that(_ value: @autoclosure () -> Bool, _ label: String) {
        assertions += 1
        if !value() { failures.append(label) }
    }
    static func released(_ fixture: Fixture, _ access: AnnotationEditorPlainDraftAccess) {
        that(!fixture.control.isLocked, "the completed operation releases its own lock")
        that(!access.ownsInputLock(), "the retired token does not retain input ownership")
    }
    static func unchangedDraft(_ fixture: Fixture) {
        that(fixture.view.text == "שָׁלוֹם\nfull unsaved draft", "complete original draft bytes remain unchanged")
    }
}

@MainActor @main struct QuickEditorUnlockControls {
    static func main() {
        let name = CommandLine.arguments.dropFirst().first ?? ""
        var errorText: String?
        do { try run(name) }
        catch { errorText = String(describing: error) }
        let passed = errorText == nil && Check.failures.isEmpty
        var report: [String: Any] = [
            "case": name, "status": passed ? "PASS" : "FAIL",
            "assertions": Check.assertions, "failures": Check.failures
        ]
        if let errorText { report["error"] = errorText }
        print(String(data: try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), encoding: .utf8)!)
        exit(passed ? 0 : 1)
    }

    static func run(_ name: String) throws {
        let f = Fixture(editable: name != "same_owner_prior_disabled",
                        interactive: name == "same_owner_prior_disabled")
        let access = try f.access()
        switch name {
        case "same_owner_prior_flags", "same_owner_prior_disabled", "same_owner_source_edit":
            let expectedEditable = f.view.isEditable
            let expectedInteraction = f.view.isUserInteractionEnabled
            access.setEditingEnabled(false)
            Check.that(f.control.isLocked && !f.view.isEditable && !f.view.isUserInteractionEnabled,
                       "captured input is locked before handoff")
            if name == "same_owner_source_edit" { f.control.sourceWillChange() }
            access.setEditingEnabled(true)
            Check.that(f.view.isEditable == expectedEditable, "same mounted owner recovers its prior editability")
            Check.that(f.view.isUserInteractionEnabled == expectedInteraction, "same mounted owner recovers its prior interaction flag")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "replacement_view_is_untouched":
            access.setEditingEnabled(false)
            let replacement = UITextView()
            replacement.window = f.originalWindow
            replacement.isEditable = false
            replacement.isUserInteractionEnabled = true
            f.control.attach(replacement, id: UUID())
            access.setEditingEnabled(true)
            Check.that(!replacement.isEditable && replacement.isUserInteractionEnabled,
                       "a different replacement view retains its own flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "replacement_id_is_untouched":
            access.setEditingEnabled(false)
            f.control.attach(f.view, id: UUID())
            f.view.isEditable = false
            f.view.isUserInteractionEnabled = true
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "a replacement ID retains its own flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "old_token_cannot_unlock_next_operation":
            access.setEditingEnabled(false)
            access.setEditingEnabled(true)
            let next = try f.access()
            next.setEditingEnabled(false)
            access.setEditingEnabled(true)
            Check.that(f.control.isLocked && next.ownsInputLock(), "an old callback cannot release the next token")
            Check.that(!f.view.isEditable && !f.view.isUserInteractionEnabled, "the next original operation remains locked")
            next.setEditingEnabled(true)
            Check.that(f.view.isEditable && !f.view.isUserInteractionEnabled, "the next owner restores its own prior flags")
            Check.released(f, next)
            Check.unchangedDraft(f)

        case "same_view_remount_preserves_new_flags":
            access.setEditingEnabled(false)
            f.control.sourceDidDisappear()
            f.view.window = nil
            f.view.window = f.originalWindow
            f.view.isEditable = false
            f.view.isUserInteractionEnabled = true
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "an old mounted generation cannot overwrite replacement owner flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "same_view_new_window_preserves_new_flags":
            access.setEditingEnabled(false)
            f.replacementWindow = UIWindow()
            f.view.window = f.replacementWindow
            f.view.isEditable = false
            f.view.isUserInteractionEnabled = true
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "an old window cannot overwrite a reparented view's flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "detached_view_preserves_current_flags":
            access.setEditingEnabled(false)
            f.view.window = nil
            f.view.isEditable = false
            f.view.isUserInteractionEnabled = true
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "an unmounted view is not restored by an old callback")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "reentrant_focus_drain_preserves_replacement_flags":
            f.originalWindow?.onEndEditing = {
                f.control.sourceDidDisappear()
                f.view.isEditable = false
                f.view.isUserInteractionEnabled = true
            }
            access.setEditingEnabled(false)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "focus-drain reentry does not disable a replacement owner")
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "unlock after focus-drain reentry does not restore stale flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        case "released_window_preserves_current_flags":
            access.setEditingEnabled(false)
            f.view.window = nil
            f.originalWindow = nil
            f.view.isEditable = false
            f.view.isUserInteractionEnabled = true
            access.setEditingEnabled(true)
            Check.that(!f.view.isEditable && f.view.isUserInteractionEnabled,
                       "a released captured window cannot restore flags")
            Check.released(f, access)
            Check.unchangedDraft(f)

        default:
            Check.that(false, "unknown case")
        }
    }
}
