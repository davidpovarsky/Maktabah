#!/usr/bin/env python3
"""Extract exact close admission methods into an explicit Foundation UI boundary.

This does not render SwiftUI, drive a gesture, or qualify an application.
Whole UI source and exact extracted bytes are recorded for both baseline/candidate.
"""
import hashlib
import json
from pathlib import Path

def declaration(text, start):
    at = text.index(start)
    opening = text.index("{", at)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[at:index + 1]
    raise ValueError("Unclosed exact declaration")

def make_shell(source, output, manifest):
    text = Path(source).read_text()
    model_text = text.split("final class AnnotationOriginalEditorProductionPresentation: Identifiable {", 1)[1]
    model_text = model_text.split("struct AnnotationOriginalEditorProductionView: View {", 1)[0]
    view_text = text.split("struct AnnotationOriginalEditorProductionView: View {", 1)[1]
    view_text = view_text.split("/// The source is frozen before authentication.", 1)[0]
    declarations = [declaration(model_text, "    var canClose: Bool")]
    candidate = "func close(discardingChanges:" in model_text
    if candidate:
        declarations += [
            declaration(model_text, "    var hasUnconfirmedSave: Bool"),
            declaration(model_text, "    var requiresDiscardConfirmation: Bool"),
            "@discardableResult\n" + declaration(model_text, "    func close(discardingChanges:"),
        ]
    else:
        declarations += [declaration(model_text, "    func close()")]
    view_close = declaration(view_text, "    private func closeOriginalEditor")
    invoke = ("closeOriginalEditor(discardingChanges: true)" if candidate else "closeOriginalEditor()")
    lines = [
        "import Foundation",
        "@MainActor final class MountProbe { var hasUnconfirmedSave = false }",
        "@MainActor final class CloseModelBoundary {",
        "enum Stage { case opening, editing, saving, saved, failed, closed }",
        "var stage: Stage = .opening",
        "var closed = false",
        "var mount: MountProbe? = MountProbe()",
        "var retireCalls = 0",
        *declarations,
        "func retire() { retireCalls += 1; closed = true; stage = .closed }",
        "}",
        "@MainActor final class CloseViewBoundary {",
        "let model: CloseModelBoundary",
        "var dismissCount = 0",
        "var retainedCloseCount = 0",
        "var closeRetainedPresentation: (() -> Void)?",
        "init(_ model: CloseModelBoundary) { self.model = model }",
        "func dismiss() { dismissCount += 1 }",
        view_close,
        "func requestClose(discard: Bool = false) {",
        "if discard { " + invoke + " } else { closeOriginalEditor() }",
        "}",
        "}",
        """
@main struct CloseBoundaryMain {
    struct Row: Codable { let name: String; let status: String }
    @MainActor static func main() throws {
        var rows: [Row] = []
        func check(_ name: String, _ value: Bool) {
            rows.append(.init(name: name, status: value ? "PASS" : "FAIL"))
            print("\\(value ? "PASS" : "FAIL") \\(name)")
        }
        func make(_ stage: CloseModelBoundary.Stage, draft: Bool)
            -> (CloseModelBoundary, CloseViewBoundary) {
            let model = CloseModelBoundary(); model.stage = stage
            model.mount?.hasUnconfirmedSave = draft
            return (model, CloseViewBoundary(model))
        }
        do {
            let (model, view) = make(.failed, draft: true)
            view.requestClose()
            check("failed_save_programmatic_close_requires_explicit_discard",
                  !model.closed && model.retireCalls == 0 && view.dismissCount == 0)
        }
        do {
            let (model, view) = make(.editing, draft: false)
            view.requestClose()
            check("editing_programmatic_close_requires_explicit_discard",
                  !model.closed && model.retireCalls == 0 && view.dismissCount == 0)
        }
        do {
            let (model, view) = make(.saving, draft: true)
            view.requestClose(discard: true)
            check("inflight_save_cannot_be_discarded", !model.closed && view.dismissCount == 0)
        }
        do {
            let (model, view) = make(.saved, draft: false)
            view.requestClose()
            check("confirmed_saved_note_can_close", model.closed && view.dismissCount == 1)
        }
        do {
            let (model, view) = make(.failed, draft: false)
            view.requestClose()
            check("failed_open_without_draft_can_close", model.closed && view.dismissCount == 1)
        }
        do {
            let (model, view) = make(.failed, draft: true)
            view.requestClose(discard: true)
            check("explicit_discard_closes_failed_draft", model.closed && view.dismissCount == 1)
        }
        do {
            let (model, view) = make(.failed, draft: true)
            var calls = 0
            view.closeRetainedPresentation = { calls += 1 }
            view.requestClose()
            check("retained_window_callback_is_not_released_without_discard",
                  !model.closed && calls == 0 && view.dismissCount == 0)
        }
        do {
            let (model, view) = make(.failed, draft: true)
            var calls = 0
            view.closeRetainedPresentation = { calls += 1 }
            view.requestClose(discard: true)
            check("explicit_discard_releases_original_retained_window",
                  model.closed && calls == 1 && view.dismissCount == 0)
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(rows).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        if rows.contains(where: { $0.status != "PASS" }) { exit(1) }
    }
}
""",
    ]
    Path(output).write_text("\n\n".join(lines) + "\n")
    checks = {
        "interactive_dismissal_is_disabled_for_unsaved_or_inflight":
            ".interactiveDismissDisabled(model.requiresDiscardConfirmation || !model.canClose)" in view_text,
        "visible_close_requires_discard_even_when_save_is_disabled":
            "if model.requiresDiscardConfirmation { showDiscardConfirmation = true }" in view_text,
        "destructive_button_passes_explicit_discard":
            "Button(role: .destructive) { closeOriginalEditor(discardingChanges: true) }" in view_text,
        "uncertain_discard_does_not_promise_unchanged_saved_note":
            'if model.hasUnconfirmedSave {\n                    Text("Saving has not been confirmed.' in view_text,
    }
    record = {
        "scope": "EXACT_PRODUCTION_CLOSE_METHODS_IN_DECLARED_FOUNDATION_UI_BOUNDARY",
        "source_sha256": hashlib.sha256(Path(source).read_bytes()).hexdigest(),
        "shell_sha256": hashlib.sha256(Path(output).read_bytes()).hexdigest(),
        "candidate_api": candidate,
        "exact_declarations": declarations + [view_close],
        "static_view_connections": checks,
        "native_ui_executed": 0,
        "gestures_executed": 0,
        "boundary": "Stage/mount state, retire/dismiss/window callbacks only; no rendering, SDK or database",
    }
    Path(manifest).write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n")
    return record
