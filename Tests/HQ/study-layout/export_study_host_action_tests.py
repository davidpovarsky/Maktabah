#!/usr/bin/env python3
"""Export four original Study Menu callbacks and moveGroup verbatim.

This is a native Swift closure/component test. It does not instantiate a Menu,
reader, simulator or provider. Original selection/getter code is copied;
reader state and source readiness are explicit boundaries.
"""
from pathlib import Path
import argparse
import hashlib
import json

PRELUDE = r'''import Foundation
import Darwin

private enum LibraryStudyLayoutMode { case book, integrated }
private struct LibraryStudyLayoutPreferences: Equatable {
    var mode = LibraryStudyLayoutMode.integrated
    var selectedGroupIDs: [String]?
    var leftGroupID: String? = "saved-left"
    var rightGroupID: String? = "saved-right"
    var commentaryFontSize: Double = 25
    var activeSourceLocator: String? = "saved-source"
}
@MainActor private final class MenuBoundaryReader {
    var studyLayoutPreferences = LibraryStudyLayoutPreferences() {
        didSet { writes += 1 }
    }
    var writes = 0
    var studyLayoutAvailable = true
    var sourceRequestKey: () -> String = { "source-1" }
}
__GROUP__
@MainActor private final class MenuBoundaryModel {
    var requestKey = "source-1"
    var isCurrentSource = true
    var groups: [LibraryStudyCommentaryGroup] = []
    func isCurrent(_ reader: MenuBoundaryReader) -> Bool { isCurrentSource }
    static func key(for reader: MenuBoundaryReader) -> String { reader.sourceRequestKey() }
__SELECTED__
}
private typealias LibraryStudyLayoutController = MenuBoundaryModel
@MainActor private struct MenuActionsProbe {
    private let retry = 0
    let viewModel = MenuBoundaryReader()
    let model = MenuBoundaryModel()
__PROPERTIES__
__MOVE__
    init(selected: [String]? = ["a", "b", "c", "d"],
         available: [String] = ["a", "b", "c", "d"]) {
        model.groups = available.map {
            LibraryStudyCommentaryGroup(id: $0, title: $0, category: "fixture", isCommentary: true, count: 1)
        }
        let originalModel = model
        viewModel.sourceRequestKey = { originalModel.requestKey }
        viewModel.studyLayoutPreferences.selectedGroupIDs = selected
        viewModel.writes = 0
    }
    func earlier(at index: Int) -> () -> Void {
        let id = selected[index]
        return __EARLIER__
    }
    func later(at index: Int) -> () -> Void {
        let id = selected[index]
        return __LATER__
    }
    func defaultAction() -> () -> Void { return __DEFAULT__ }
    func clearAction() -> () -> Void { return __CLEAR__ }
}
private struct CaseResult: Codable {
    let name: String
    let status: String
    let assertions: Int
    let failures: [String]
}
@MainActor private final class Assertions {
    var count = 0
    var failures: [String] = []
    func equal<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
        count += 1
        if actual != expected {
            failures.append("\(label): actual=\(String(describing: actual)); expected=\(String(describing: expected))")
        }
    }
}
'''

CASES = r'''
@main private struct StudyHostMenuActionsControls {
    @MainActor static func main() throws {
        var results: [CaseResult] = []
        func test(_ name: String, _ body: (Assertions) -> Void) {
            let a = Assertions()
            body(a)
            results.append(CaseResult(name: name, status: a.failures.isEmpty ? "PASS" : "FAIL",
                                      assertions: a.count, failures: a.failures))
        }
        func preference(_ probe: MenuActionsProbe, selected: [String]?) -> LibraryStudyLayoutPreferences {
            var p = probe.viewModel.studyLayoutPreferences
            p.selectedGroupIDs = selected
            return p
        }

        test("current_move_earlier_and_later") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let expected = preference(p, selected: earlier ? ["b", "a", "c", "d"] : ["a", "c", "b", "d"])
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                action()
                a.equal(p.viewModel.studyLayoutPreferences, expected, "current semantic target")
                a.equal(p.viewModel.writes, 1, "one mutation")
            }
        }
        test("boundary_moves_keep_preferences") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let saved = p.viewModel.studyLayoutPreferences
                let action = earlier ? p.earlier(at: 0) : p.later(at: 3)
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "boundary unchanged")
                a.equal(p.viewModel.writes, 0, "no boundary write")
            }
        }
        test("retained_move_follows_id_after_current_source_reorder") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                p.viewModel.studyLayoutPreferences.selectedGroupIDs = ["c", "a", "b", "d"]
                p.viewModel.writes = 0
                let expected = preference(p, selected: earlier ? ["c", "b", "a", "d"] : ["c", "a", "d", "b"])
                action()
                a.equal(p.viewModel.studyLayoutPreferences, expected, "move displayed b, not old index a")
                a.equal(p.viewModel.writes, 1, "valid current choice still mutates")
            }
        }
        test("retained_move_rejects_changed_source") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                let saved = p.viewModel.studyLayoutPreferences
                p.model.requestKey = "source-2"
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "old source action rejected")
                a.equal(p.viewModel.writes, 0, "no old source write")
            }
        }
        test("retained_move_rejects_noncurrent_reader") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                let saved = p.viewModel.studyLayoutPreferences
                p.model.isCurrentSource = false
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "noncurrent source action rejected")
                a.equal(p.viewModel.writes, 0, "no readiness write")
            }
        }
        test("retained_move_rejects_removed_target") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                let saved = p.viewModel.studyLayoutPreferences
                p.model.groups.removeAll { $0.id == "b" }
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "removed b cannot move c")
                a.equal(p.viewModel.writes, 0, "no removed-target write")
            }
        }
        test("repeated_move_uses_current_index_of_same_id") { a in
            let p = MenuActionsProbe(selected: ["a", "b", "c"], available: ["a", "b", "c"])
            let action = p.earlier(at: 2)
            action()
            a.equal(p.viewModel.studyLayoutPreferences.selectedGroupIDs, Optional(["a", "c", "b"]), "first c move")
            action()
            a.equal(p.viewModel.studyLayoutPreferences.selectedGroupIDs, Optional(["c", "a", "b"]), "second c move")
            action()
            a.equal(p.viewModel.studyLayoutPreferences.selectedGroupIDs, Optional(["c", "a", "b"]), "c boundary")
            a.equal(p.viewModel.writes, 2, "only two valid moves")
        }
        test("fresh_move_after_source_change_remains_valid") { a in
            for earlier in [true, false] {
                let p = MenuActionsProbe()
                p.model.requestKey = "source-2"
                let expected = preference(p, selected: earlier ? ["b", "a", "c", "d"] : ["a", "c", "b", "d"])
                let action = earlier ? p.earlier(at: 1) : p.later(at: 1)
                action()
                a.equal(p.viewModel.studyLayoutPreferences, expected, "fresh source move")
                a.equal(p.viewModel.writes, 1, "one fresh move")
            }
        }
        test("current_default_and_clear_keep_original_semantics") { a in
            for clear in [false, true] {
                let p = MenuActionsProbe()
                let expected = preference(p, selected: clear ? [] : nil)
                let action = clear ? p.clearAction() : p.defaultAction()
                action()
                a.equal(p.viewModel.studyLayoutPreferences, expected, "nil default or intentional empty")
                a.equal(p.viewModel.writes, 1, "one reset")
            }
        }
        test("retained_reset_rejects_changed_source") { a in
            for clear in [false, true] {
                let p = MenuActionsProbe()
                let action = clear ? p.clearAction() : p.defaultAction()
                let saved = p.viewModel.studyLayoutPreferences
                p.model.requestKey = "source-2"
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "old reset rejected")
                a.equal(p.viewModel.writes, 0, "no old reset write")
            }
        }
        test("retained_reset_rejects_noncurrent_reader") { a in
            for clear in [false, true] {
                let p = MenuActionsProbe()
                let action = clear ? p.clearAction() : p.defaultAction()
                let saved = p.viewModel.studyLayoutPreferences
                p.model.isCurrentSource = false
                action()
                a.equal(p.viewModel.studyLayoutPreferences, saved, "noncurrent reset rejected")
                a.equal(p.viewModel.writes, 0, "no noncurrent reset write")
            }
        }
        test("fresh_reset_preserves_latest_unrelated_preferences") { a in
            for clear in [false, true] {
                let p = MenuActionsProbe()
                p.model.requestKey = "source-2"
                let action = clear ? p.clearAction() : p.defaultAction()
                p.viewModel.studyLayoutPreferences.commentaryFontSize = 33
                p.viewModel.studyLayoutPreferences.leftGroupID = "new-side"
                p.viewModel.writes = 0
                let expected = preference(p, selected: clear ? [] : nil)
                action()
                a.equal(p.viewModel.studyLayoutPreferences, expected, "latest unrelated preferences")
                a.equal(p.viewModel.writes, 1, "one fresh reset")
            }
        }

        struct Report: Codable {
            let scope: String
            let passed: Int
            let failed: Int
            let assertions: Int
            let cases: [CaseResult]
            let rendered_menu: Bool
            let full_application_acceptance: Bool
        }
        let failed = results.filter { $0.status == "FAIL" }.count
        let report = Report(scope: "NATIVE_ORIGINAL_SWIFT_CALLBACK_COMPONENT_ONLY",
                            passed: results.count - failed, failed: failed,
                            assertions: results.reduce(0) { $0 + $1.assertions }, cases: results,
                            rendered_menu: false, full_application_acceptance: false)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        print(String(decoding: try encoder.encode(report), as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
'''

def declaration(source, marker):
    start = source.index(marker) if source.count(marker) == 1 else -1
    if start < 0:
        raise ValueError("Expected one original declaration: " + marker)
    brace = source.index("{", start)
    depth = 0
    for end in range(brace, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise ValueError("Unterminated original declaration")

def one(source, marker):
    if source.count(marker) != 1:
        raise ValueError(f"Expected one original marker: {marker}")
    return source.index(marker)

def action(source, label):
    start = one(source, 'Button(text("' + label + '",')
    start = source.index(" {", start) + 1
    depth = 0
    for end in range(start, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise ValueError("Unterminated original action")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--controller", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    raw = args.source.read_bytes()
    source = raw.decode()
    cr = args.controller.read_bytes()
    controller = cr.decode()
    group = controller[one(controller, "struct LibraryStudyCommentaryGroup: Identifiable {"):one(controller, "\n@MainActor @Observable")].rstrip()
    selected = controller[one(controller, "    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {"):one(controller, "    func links(for locator:")].rstrip()
    props = [
        "    private var preferences: LibraryStudyLayoutPreferences { viewModel.studyLayoutPreferences }",
        "    private var selected: [String] { model.selectedGroupIDs(preferences) }",
    ]
    for p in props:
        one(source, p)
    if "    private var loadKey:" in source and "    private func isCurrent(sourceKey:" in source:
        props.append(declaration(source, "    private var loadKey:"))
    fragments = {
        "__GROUP__": group, "__SELECTED__": selected, "__PROPERTIES__": "\n".join(props),
        "__MOVE__": source[one(source, "    private func moveGroup("):one(source, "    private func open(")].rstrip(),
        "__EARLIER__": action(source, "Move Earlier"), "__LATER__": action(source, "Move Later"),
        "__DEFAULT__": action(source, "Default Commentaries"), "__CLEAR__": action(source, "Clear Selection"),
    }
    generated = PRELUDE
    for marker, fragment in fragments.items():
        generated = generated.replace(marker, fragment)
    generated += CASES
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(generated)
    sha = lambda b: hashlib.sha256(b).hexdigest()
    receipt = {
        "source": str(args.source), "source_sha256": sha(raw),
        "controller": str(args.controller), "controller_sha256": sha(cr),
        "fragment_sha256": {k: sha(v.encode()) for k, v in fragments.items()},
        "case_bodies_sha256": sha(CASES.encode()), "generated_sha256": sha(generated.encode()),
        "case_count": 12, "original_actions_copied_verbatim": 4,
        "boundary_doubles": ["Reader preference state/write counting", "original current-source predicate", "tracked reader key follows the explicit model-key boundary; original loadKey/helper exported when present"],
        "scope": "NATIVE_ORIGINAL_SWIFT_CALLBACK_COMPONENT_ONLY",
        "execution_at_export": "NOT_RUN", "rendered_menu": False, "full_application_acceptance": False
    }
    args.output.with_suffix(".json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(json.dumps(receipt))

if __name__ == "__main__":
    main()
