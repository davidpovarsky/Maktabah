#!/usr/bin/env python3
"""Export the original Study host commentary Binding into native SwiftUI tests.

Both the baseline inline Binding and candidate helper body are copied verbatim.
The original available-selection method and group descriptor are also copied.
Reader state and current-source readiness are explicit boundary doubles. No
rendered Menu, simulator, application, or provider acceptance is claimed.
"""
from pathlib import Path
import argparse
import hashlib
import json

PRELUDE = r'''import XCTest
import SwiftUI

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

__ORIGINAL_GROUP__

@MainActor private final class MenuBoundaryModel {
    var requestKey = "source-1"
    var isCurrentSource = true
    var groups: [LibraryStudyCommentaryGroup] = []
    func isCurrent(_ reader: MenuBoundaryReader) -> Bool { isCurrentSource }
    static func key(for reader: MenuBoundaryReader) -> String { reader.sourceRequestKey() }

__ORIGINAL_SELECTED__
}

private typealias LibraryStudyLayoutController = MenuBoundaryModel
@MainActor private struct MenuSelectionProbe {
    private let retry = 0
    let viewModel = MenuBoundaryReader()
    let model = MenuBoundaryModel()

__ORIGINAL_PROPERTIES__
__ORIGINAL_BINDING__

    init(selected: [String]? = nil, available: [String] = ["a", "b", "c", "d"]) {
        model.groups = available.map { Self.group($0) }
        let originalModel = model
        viewModel.sourceRequestKey = { originalModel.requestKey }
        viewModel.studyLayoutPreferences.selectedGroupIDs = selected
        viewModel.writes = 0
    }

    static func group(_ id: String, commentary: Bool = true) -> LibraryStudyCommentaryGroup {
        .init(id: id, title: id, category: "fixture", isCommentary: commentary, count: 1)
    }
    func binding(_ id: String) -> Binding<Bool> { commentarySelection(for: Self.group(id)) }
}
'''

TESTS = r'''
@MainActor final class StudyHostSelectionBindingTests: XCTestCase {
    func testCurrentEnableAppendsUsingTheOriginalOrder() {
        let probe = MenuSelectionProbe(selected: ["b", "c"])
        var expected = probe.viewModel.studyLayoutPreferences
        expected.selectedGroupIDs = ["b", "c", "a"]
        probe.binding("a").wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences, expected)
        XCTAssertEqual(probe.viewModel.writes, 1)
    }

    func testCurrentDisablePersistsAnIntentionalEmptySelection() {
        let probe = MenuSelectionProbe(selected: ["a"])
        var expected = probe.viewModel.studyLayoutPreferences
        expected.selectedGroupIDs = []
        probe.binding("a").wrappedValue = false
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences, expected)
        XCTAssertEqual(probe.viewModel.writes, 1)
        XCTAssertFalse(probe.binding("a").wrappedValue)
    }

    func testDefaultSelectionRetainsTheOriginalFirstThreeCommentaries() {
        let probe = MenuSelectionProbe()
        probe.model.groups.insert(MenuSelectionProbe.group("related", commentary: false), at: 0)
        XCTAssertTrue(probe.binding("a").wrappedValue)
        XCTAssertTrue(probe.binding("c").wrappedValue)
        XCTAssertFalse(probe.binding("d").wrappedValue)
        probe.binding("d").wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["a", "b", "c", "d"])
        XCTAssertEqual(probe.viewModel.writes, 1)
    }

    func testCurrentEnablePreservesTheOriginalDeduplicationAndReordering() {
        let probe = MenuSelectionProbe(selected: ["a", "b", "a", "c"])
        probe.binding("a").wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b", "c", "a"])
        XCTAssertEqual(probe.viewModel.writes, 1)
    }

    func testRetainedCurrentBindingCanToggleRepeatedly() {
        let probe = MenuSelectionProbe(selected: ["b"])
        let binding = probe.binding("a")
        binding.wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b", "a"])
        binding.wrappedValue = false
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b"])
        binding.wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b", "a"])
        XCTAssertEqual(probe.viewModel.writes, 3)
    }

    func testOtherCurrentSelectionsDoNotInvalidateARetainedBinding() {
        let probe = MenuSelectionProbe(selected: ["b"])
        let retained = probe.binding("a")
        probe.binding("c").wrappedValue = true
        retained.wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b", "c", "a"])
        XCTAssertEqual(probe.viewModel.writes, 2)
    }

    func testChangedSourceRequestRejectsBothRetainedCallbacks() {
        for enabled in [false, true] {
            let probe = MenuSelectionProbe(selected: ["a", "b"])
            let binding = probe.binding("a")
            let saved = probe.viewModel.studyLayoutPreferences
            probe.model.requestKey = "source-2"
            binding.wrappedValue = enabled
            XCTAssertEqual(probe.viewModel.studyLayoutPreferences, saved)
            XCTAssertEqual(probe.viewModel.writes, 0)
        }
    }

    func testChangedSourceReadinessOrBytesRejectBothCallbacks() {
        for enabled in [false, true] {
            let probe = MenuSelectionProbe(selected: ["a", "b"])
            let binding = probe.binding("a")
            let saved = probe.viewModel.studyLayoutPreferences
            probe.model.isCurrentSource = false
            binding.wrappedValue = enabled
            XCTAssertEqual(probe.viewModel.studyLayoutPreferences, saved)
            XCTAssertEqual(probe.viewModel.writes, 0)
        }
    }

    func testRemovedGroupCannotBeRestoredByAnOldMenuCallback() {
        for enabled in [false, true] {
            let probe = MenuSelectionProbe(selected: ["a", "b"])
            let binding = probe.binding("a")
            let saved = probe.viewModel.studyLayoutPreferences
            probe.model.groups.removeAll { $0.id == "a" }
            binding.wrappedValue = enabled
            XCTAssertEqual(probe.viewModel.studyLayoutPreferences, saved)
            XCTAssertEqual(probe.viewModel.writes, 0)
        }
    }

    func testUnknownGroupNeverWritesTheCurrentPreferences() {
        for enabled in [false, true] {
            let probe = MenuSelectionProbe(selected: ["a", "b"])
            let saved = probe.viewModel.studyLayoutPreferences
            probe.binding("foreign-group").wrappedValue = enabled
            XCTAssertEqual(probe.viewModel.studyLayoutPreferences, saved)
            XCTAssertEqual(probe.viewModel.writes, 0)
        }
    }

    func testFreshBindingAfterSourceChangeCanSelectTheCurrentGroup() {
        let probe = MenuSelectionProbe(selected: ["a", "b"])
        probe.model.requestKey = "source-2"
        probe.model.groups = ["a", "c"].map { MenuSelectionProbe.group($0) }
        probe.viewModel.studyLayoutPreferences.selectedGroupIDs = ["c"]
        probe.viewModel.writes = 0
        probe.binding("a").wrappedValue = true
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["c", "a"])
        XCTAssertEqual(probe.viewModel.writes, 1)
    }

    func testGetterTracksCurrentSelectionWithoutWriting() {
        let probe = MenuSelectionProbe(selected: ["a", "missing"])
        let binding = probe.binding("a")
        XCTAssertTrue(binding.wrappedValue)
        probe.viewModel.studyLayoutPreferences.selectedGroupIDs = ["b"]
        probe.viewModel.writes = 0
        XCTAssertFalse(binding.wrappedValue)
        XCTAssertFalse(probe.binding("missing").wrappedValue)
        XCTAssertEqual(probe.viewModel.studyLayoutPreferences.selectedGroupIDs, ["b"])
        XCTAssertEqual(probe.viewModel.writes, 0)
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

def only(source, marker):
    if source.count(marker) != 1:
        raise ValueError(f"Expected one exact original marker: {marker}")
    return source.index(marker)

def export(source_path, controller_path, output):
    raw = source_path.read_bytes()
    source = raw.decode()
    controller_raw = controller_path.read_bytes()
    controller = controller_raw.decode()
    start = only(controller, "struct LibraryStudyCommentaryGroup: Identifiable {")
    end = only(controller, "\n@MainActor @Observable")
    group = controller[start:end].rstrip()
    start = only(controller, "    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {")
    end = only(controller, "    func links(for locator:")
    selected = controller[start:end].rstrip()
    prop_markers = (
        "    private var preferences: LibraryStudyLayoutPreferences { viewModel.studyLayoutPreferences }",
        "    private var selected: [String] { model.selectedGroupIDs(preferences) }",
    )
    for marker in prop_markers:
        only(source, marker)
    properties = "\n".join(prop_markers)
    if "    private func isCurrent(sourceKey:" in source:
        properties += "\n" + declaration(source, "    private var loadKey:")
        properties += "\n" + declaration(source, "    private func isCurrent(sourceKey:")
    helper = "    private func commentarySelection(for group: LibraryStudyCommentaryGroup) -> Binding<Bool> {"
    if helper in source:
        start = only(source, helper)
        end = only(source, "    private func contextBar(effective:")
        binding = source[start:end].rstrip()
        only(source, "                    Toggle(isOn: commentarySelection(for: group)) {")
        shape = "whole-original-private-helper"
    else:
        start = only(source, "                    Toggle(isOn: Binding(get:")
        start += len("                    Toggle(isOn: ")
        closing = "\n                    })) {"
        end = source.index(closing, start) + len("\n                    })")
        expression = source[start:end]
        binding = helper + "\n        " + expression + "\n    }"
        shape = "verbatim-original-inline-binding-with-test-only-function-signature"
    generated = PRELUDE.replace("__ORIGINAL_GROUP__", group).replace("__ORIGINAL_SELECTED__", selected).replace("__ORIGINAL_PROPERTIES__", properties).replace("__ORIGINAL_BINDING__", binding) + TESTS
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(generated)
    digest = lambda data: hashlib.sha256(data).hexdigest()
    receipt = {
        "source": str(source_path), "source_sha256": digest(raw),
        "controller": str(controller_path), "controller_sha256": digest(controller_raw),
        "extraction_shape": shape, "binding_sha256": digest(binding.encode()),
        "original_group_sha256": digest(group.encode()),
        "original_selected_method_sha256": digest(selected.encode()),
        "original_host_properties_sha256": digest(properties.encode()),
        "tests_sha256": digest(TESTS.encode()), "generated_sha256": digest(generated.encode()),
        "case_count": 12, "native_framework": "SwiftUI.Binding",
        "boundary_doubles": ["Reader preference storage and write count", "original source readiness predicate", "tracked reader key follows the explicit model-key boundary; original loadKey/helper exported when present"],
        "execution_at_export": "NOT_RUN", "rendered_menu_acceptance": False,
        "provider_acceptance": False, "full_application_acceptance": False
    }
    output.with_suffix(".json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(json.dumps(receipt))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--controller", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    export(args.source, args.controller, args.output)

if __name__ == "__main__":
    main()
