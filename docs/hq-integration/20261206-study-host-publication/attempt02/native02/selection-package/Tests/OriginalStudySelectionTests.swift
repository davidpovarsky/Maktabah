import XCTest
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

struct LibraryStudyCommentaryGroup: Identifiable {
    let id: String
    let title: String
    let category: String
    let isCommentary: Bool
    let count: Int
}

@MainActor private final class MenuBoundaryModel {
    var requestKey = "source-1"
    var isCurrentSource = true
    var groups: [LibraryStudyCommentaryGroup] = []
    func isCurrent(_ reader: MenuBoundaryReader) -> Bool { isCurrentSource }
    static func key(for reader: MenuBoundaryReader) -> String { reader.sourceRequestKey() }

    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {
        let available = Set(groups.map(\.id))
        return preferences.selectedGroupIDs?.filter(available.contains)
            ?? Array(groups.filter(\.isCommentary).prefix(3).map(\.id))
    }
}

private typealias LibraryStudyLayoutController = MenuBoundaryModel
@MainActor private struct MenuSelectionProbe {
    private let retry = 0
    let viewModel = MenuBoundaryReader()
    let model = MenuBoundaryModel()

    private var preferences: LibraryStudyLayoutPreferences { viewModel.studyLayoutPreferences }
    private var selected: [String] { model.selectedGroupIDs(preferences) }
    private var loadKey: String {
        "\(preferences.mode == .book)|\(LibraryStudyLayoutController.key(for: viewModel))|\(retry)"
    }
    private func isCurrent(sourceKey: String) -> Bool {
        sourceKey == loadKey && preferences.mode != .book
            && viewModel.studyLayoutAvailable && model.isCurrent(viewModel)
    }
    private func commentarySelection(for group: LibraryStudyCommentaryGroup) -> Binding<Bool> {
        Binding(get: { selected.contains(group.id) }, set: { [sourceKey = loadKey] enabled in
                        guard isCurrent(sourceKey: sourceKey),
                              model.groups.contains(where: { $0.id == group.id }) else { return }
                        var next = preferences
                        var ids = selected.filter { $0 != group.id }
                        if enabled { ids.append(group.id) }
                        next.selectedGroupIDs = ids
                        viewModel.studyLayoutPreferences = next
                    })
    }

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
