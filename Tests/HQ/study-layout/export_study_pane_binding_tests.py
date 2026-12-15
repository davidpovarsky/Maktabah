#!/usr/bin/env python3
"""Export exact Study pane selection bodies into a focused native SwiftUI test.

The selection and group properties are copied verbatim from the production
pane. Reader preferences and pane-target lookup are explicit boundary doubles;
SwiftUI.Binding is real. This is not an application or rendered Picker test.
"""
from pathlib import Path
import argparse
import hashlib
import json


PRELUDE = r'''import XCTest
import SwiftUI

private struct PaneBoundaryPreferences: Equatable {
    var leftGroupID: String?
    var rightGroupID: String?
    var activeSourceLocator: String? = "source-anchor"
}

@MainActor private final class PaneBoundaryReader {
    var studyLayoutPreferences = PaneBoundaryPreferences()
}

@MainActor private final class PaneBoundaryModel {
    var requestKey = "fixture-source-1"
    var isCurrentSource = true
    var availableGroups: [String] = []
    func isCurrent(_ reader: PaneBoundaryReader) -> Bool { isCurrentSource }
    func selectedGroupIDs(_ preferences: PaneBoundaryPreferences) -> [String] { availableGroups }
    private(set) var followedGroups: [String] = []
    private(set) var followedSource: String?
    func paneTarget(for source: String?, groups: [String]) -> String? {
        followedSource = source
        followedGroups = groups
        return source.flatMap { groups.isEmpty ? nil : $0 }
    }
}

@MainActor private final class PaneBoundaryState {
    var selectedGroups: [String] = []
    var followsSource = false
    var visibleSourceID: String?
}

@MainActor private struct PaneSelectionProbe {
    enum Side { case left, right, all }
    let side: Side
    private let state = PaneBoundaryState()
    var selectedGroups: [String] {
        get { state.selectedGroups }
        nonmutating set { state.selectedGroups = newValue }
    }
    let reader = PaneBoundaryReader()
    let model = PaneBoundaryModel()
    var followsSource: Bool {
        get { state.followsSource }
        nonmutating set { state.followsSource = newValue }
    }
    var visibleSourceID: String? {
        get { state.visibleSourceID }
        nonmutating set { state.visibleSourceID = newValue }
    }
    private var preferences: PaneBoundaryPreferences { reader.studyLayoutPreferences }
    // The original selector cases hold the host-authority boundary current.
    // Separate exact-host controls cover its stale/publication transitions.
    private var sourceIsCurrent: () -> Bool { { true } }

    init(_ side: Side, groups: [String], left: String? = nil, right: String? = nil) {
        self.side = side
        selectedGroups = groups
        model.availableGroups = groups
        reader.studyLayoutPreferences.leftGroupID = left
        reader.studyLayoutPreferences.rightGroupID = right
    }

'''

EPILOGUE = r'''
    func currentBinding() -> Binding<String> { selection }
    var value: String { selection.wrappedValue }
    var displayedGroups: [String] { groupIDs }
    func choose(_ value: String) { selection.wrappedValue = value }
}

@MainActor final class StudyPaneBindingTests: XCTestCase {
    func testMissingLeftSelectionUsesAutomaticWithoutErasingSavedPreference() {
        let pane = PaneSelectionProbe(.left, groups: ["rashi", "ramban"], left: "ibn-ezra", right: "rashi")
        let saved = pane.reader.studyLayoutPreferences
        XCTAssertEqual(pane.value, "")
        XCTAssertEqual(pane.displayedGroups, ["ramban"])
        XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
    }

    func testMissingParallelSelectionUsesAllSelectedWithoutErasingSavedPreference() {
        let pane = PaneSelectionProbe(.all, groups: ["rashi", "ramban"], left: "ibn-ezra")
        let saved = pane.reader.studyLayoutPreferences
        XCTAssertEqual(pane.value, "")
        XCTAssertEqual(pane.displayedGroups, ["rashi", "ramban"])
        XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
    }

    func testDeselectionAndReappearanceKeepTheTabChoice() {
        for side in [PaneSelectionProbe.Side.left, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "ramban", right: "rashi")
            XCTAssertEqual(pane.value, "ramban")
            XCTAssertEqual(pane.displayedGroups, ["ramban"])
            pane.selectedGroups = ["rashi"]
            XCTAssertEqual(pane.value, "")
            XCTAssertEqual(pane.reader.studyLayoutPreferences.leftGroupID, "ramban")
            pane.selectedGroups = ["rashi", "ramban"]
            XCTAssertEqual(pane.value, "ramban")
            XCTAssertEqual(pane.displayedGroups, ["ramban"])
        }
    }

    func testNoAvailableGroupsUsesExistingEmptyTagAndPreservesTheChoice() {
        for side in [PaneSelectionProbe.Side.left, .all] {
            let pane = PaneSelectionProbe(side, groups: [], left: "rashi")
            XCTAssertEqual(pane.value, "")
            XCTAssertEqual(pane.displayedGroups, [])
            XCTAssertEqual(pane.reader.studyLayoutPreferences.leftGroupID, "rashi")
        }
    }

    func testValidExplicitAndDefaultValuesRetainTheirExistingSemantics() {
        for side in [PaneSelectionProbe.Side.left, .all] {
            let explicit = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi")
            XCTAssertEqual(explicit.value, "rashi")
            XCTAssertEqual(explicit.displayedGroups, ["rashi"])
            let automatic = PaneSelectionProbe(side, groups: ["rashi", "ramban"], right: "rashi")
            XCTAssertEqual(automatic.value, "")
            XCTAssertEqual(automatic.displayedGroups, side == .left ? ["ramban"] : ["rashi", "ramban"])
        }
    }

    func testRightPaneRetainsItsAvailableFallbackAndExplicitChoice() {
        let pane = PaneSelectionProbe(.right, groups: ["rashi", "ramban"], left: "ibn-ezra", right: "missing")
        XCTAssertEqual(pane.value, "rashi")
        XCTAssertEqual(pane.displayedGroups, ["rashi"])
        pane.reader.studyLayoutPreferences.rightGroupID = "ramban"
        XCTAssertEqual(pane.value, "ramban")
        XCTAssertEqual(pane.displayedGroups, ["ramban"])
        XCTAssertEqual(pane.reader.studyLayoutPreferences.leftGroupID, "ibn-ezra")
    }

    func testChoosingCommentaryUpdatesOnlyItsOwnSideAndFollowsTheRealAnchor() {
        for side in [PaneSelectionProbe.Side.left, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "missing", right: "rashi")
            pane.choose("ramban")
            XCTAssertEqual(pane.value, "ramban")
            XCTAssertEqual(pane.reader.studyLayoutPreferences.leftGroupID, "ramban")
            XCTAssertEqual(pane.reader.studyLayoutPreferences.rightGroupID, "rashi")
            XCTAssertTrue(pane.followsSource)
            XCTAssertEqual(pane.visibleSourceID, "source-anchor")
            XCTAssertEqual(pane.model.followedSource, "source-anchor")
            XCTAssertEqual(pane.model.followedGroups, ["ramban"])
        }
        let right = PaneSelectionProbe(.right, groups: ["rashi", "ramban"], left: "rashi")
        right.choose("ramban")
        XCTAssertEqual(right.reader.studyLayoutPreferences.rightGroupID, "ramban")
        XCTAssertEqual(right.reader.studyLayoutPreferences.leftGroupID, "rashi")
        XCTAssertEqual(right.model.followedGroups, ["ramban"])
    }

    func testChoosingAutomaticPersistsTheUsersExplicitReset() {
        for side in [PaneSelectionProbe.Side.left, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "ramban", right: "rashi")
            pane.choose("")
            XCTAssertNil(pane.reader.studyLayoutPreferences.leftGroupID)
            XCTAssertEqual(pane.reader.studyLayoutPreferences.rightGroupID, "rashi")
            XCTAssertEqual(pane.value, "")
            XCTAssertEqual(pane.model.followedGroups, side == .left ? ["ramban"] : ["rashi", "ramban"])
        }
    }

    func testOldMenuCannotWriteAfterTheSourceRequestChanges() {
        for side in [PaneSelectionProbe.Side.left, .right, .all] {
            for choice in ["ramban", ""] {
                let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi", right: "rashi")
                let binding = pane.currentBinding()
                let saved = pane.reader.studyLayoutPreferences
                pane.model.requestKey = "fixture-source-2"
                binding.wrappedValue = choice
                XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
                XCTAssertFalse(pane.followsSource)
                XCTAssertNil(pane.visibleSourceID)
                XCTAssertEqual(pane.model.followedGroups, [])
            }
        }
    }

    func testCurrentMenuCannotWriteWhileTheOriginalSourceIsNotCurrent() {
        for side in [PaneSelectionProbe.Side.left, .right, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi", right: "rashi")
            let saved = pane.reader.studyLayoutPreferences
            pane.model.isCurrentSource = false
            pane.choose("ramban")
            XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
            XCTAssertFalse(pane.followsSource)
            XCTAssertNil(pane.visibleSourceID)
            XCTAssertEqual(pane.model.followedGroups, [])
        }
    }

    func testOldGroupMenuCannotWriteAfterAvailableSelectionChanges() {
        for side in [PaneSelectionProbe.Side.left, .right, .all] {
            for groups in [[], ["rashi"], ["ramban", "rashi"]] {
                let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi", right: "rashi")
                let binding = pane.currentBinding()
                let saved = pane.reader.studyLayoutPreferences
                pane.model.availableGroups = groups
                binding.wrappedValue = "ramban"
                XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
                XCTAssertFalse(pane.followsSource)
                XCTAssertNil(pane.visibleSourceID)
                XCTAssertEqual(pane.model.followedGroups, [])
            }
        }
    }

    func testUnavailableCallbackCannotReplaceTheSavedCommentary() {
        for side in [PaneSelectionProbe.Side.left, .right, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi", right: "rashi")
            let saved = pane.reader.studyLayoutPreferences
            pane.choose("foreign-commentary")
            XCTAssertEqual(pane.reader.studyLayoutPreferences, saved)
            XCTAssertFalse(pane.followsSource)
            XCTAssertNil(pane.visibleSourceID)
            XCTAssertEqual(pane.model.followedGroups, [])
        }
    }

    func testFreshMenuAfterSourceChangeRetainsValidSelectionSemantics() {
        for side in [PaneSelectionProbe.Side.left, .right, .all] {
            let pane = PaneSelectionProbe(side, groups: ["rashi", "ramban"], left: "rashi", right: "rashi")
            pane.model.requestKey = "fixture-source-2"
            pane.choose("ramban")
            XCTAssertEqual(pane.value, "ramban")
            XCTAssertEqual(pane.displayedGroups, ["ramban"])
            XCTAssertEqual(pane.reader.studyLayoutPreferences.leftGroupID, side == .right ? "rashi" : "ramban")
            XCTAssertEqual(pane.reader.studyLayoutPreferences.rightGroupID, side == .right ? "ramban" : "rashi")
            XCTAssertTrue(pane.followsSource)
            XCTAssertEqual(pane.visibleSourceID, "source-anchor")
            XCTAssertEqual(pane.model.followedGroups, ["ramban"])
        }
    }
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    data = args.source.read_bytes()
    source = data.decode("utf-8")
    markers = ("    private var rightGroup: String? {", "    private var rows:",
               "    private var selection:", "    var body: some View {")
    for marker in markers:
        if source.count(marker) != 1:
            raise ValueError(f"Expected one production marker: {marker}")
    groups = source[source.index(markers[0]):source.index(markers[1])]
    binding = source[source.index(markers[2]):source.index(markers[3])]
    adapter = ""
    epilogue = EPILOGUE
    if "Binding<Data>" in binding:
        adapter = """    private var rawSelection: Binding<String> {
        let choice = selection
        return Binding(get: { String(decoding: choice.wrappedValue, as: UTF8.self) },
                       set: { choice.wrappedValue = Data($0.utf8) })
    }
"""
        epilogue = epilogue.replace("{ selection", "{ rawSelection")
    generated = PRELUDE + groups + binding + adapter + epilogue
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(generated, encoding="utf-8")
    receipt = {
        "source": str(args.source), "source_sha256": hashlib.sha256(data).hexdigest(),
        "group_properties_sha256": hashlib.sha256(groups.encode()).hexdigest(),
        "binding_property_sha256": hashlib.sha256(binding.encode()).hexdigest(),
        "generated_sha256": hashlib.sha256(generated.encode()).hexdigest(),
        "native_framework": "SwiftUI.Binding",
        "boundary_doubles": ["reader preferences", "pane target lookup",
                             "original source readiness and current group selection"],
        "native_execution": False, "rendered_picker_execution": False,
        "full_application_acceptance": False,
    }
    args.output.with_suffix(".json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt))


if __name__ == "__main__":
    main()
