import AppKit
import Foundation

@MainActor
private final class SubmissionRecorder {
    var calls: [(String, [String], [Int64])] = []
}

@MainActor
private final class Suite {
    var passed = 0
    var failed = 0
    var checks: [[String: Any]] = []
    var observations: [[String: Any]] = []

    func check(_ name: String, _ condition: Bool, expected: Any, actual: Any) {
        checks.append(["name": name, "pass": condition, "expected": expected, "actual": actual])
        if condition { passed += 1 } else { failed += 1 }
    }

    func run(
        _ name: String,
        mode: AnnotationTagVC.Mode,
        available: [String],
        existing: [String] = [],
        selected: [Int]
    ) {
        let recorder = SubmissionRecorder()
        let controller = AnnotationTagVC()
        controller.mode = mode
        controller.annotationIDs = [31, 44, 92]
        controller.availableTags = available
        controller.tokenField.objectValue = existing
        controller.onSubmit = { actualMode, tags, ids in
            recorder.calls.append((actualMode == .add ? "add" : "remove", tags, ids))
        }

        _ = controller.view
        controller.view.layoutSubtreeIfNeeded()
        let before = available.filter { !Set(existing).contains($0) }
        let selectedTags = selected.map { before[$0] }
        var expectedTokens = existing
        for tag in selectedTags where !expectedTokens.contains(tag) { expectedTokens.append(tag) }
        let expectedRemaining = available.filter { !Set(expectedTokens).contains($0) }

        check(name + "/original-native-table",
              controller.tableView.allowsMultipleSelection &&
              controller.tableView.delegate === controller &&
              controller.tableView.dataSource === controller,
              expected: true, actual: controller.tableView.allowsMultipleSelection)
        check(name + "/initial-rows", controller.tableView.numberOfRows == before.count,
              expected: before.count, actual: controller.tableView.numberOfRows)

        if !before.isEmpty {
            let cell = controller.tableView(
                controller.tableView,
                viewFor: controller.tableView.tableColumns.first,
                row: 0
            ) as? NSTableCellView
            check(name + "/original-nib-cell",
                  cell?.textField is BundledArabicTextField &&
                  cell?.textField?.stringValue == before[0],
                  expected: before[0],
                  actual: cell?.textField?.stringValue ?? "<nil original nib>")
        }

        // Native NSTableView drives the unchanged original delegate chain.
        // No selection or token synchronization method is copied into this test.
        controller.tableView.selectRowIndexes(IndexSet(selected), byExtendingSelection: false)

        let tokens = controller.tokenField.objectValue as? [String] ?? []
        check(name + "/all-selected-tags-retained", tokens == expectedTokens,
              expected: expectedTokens, actual: tokens)

        let remaining = (0..<controller.tableView.numberOfRows).compactMap { row -> String? in
            let cell = controller.tableView(
                controller.tableView,
                viewFor: controller.tableView.tableColumns.first,
                row: row
            ) as? NSTableCellView
            return cell?.textField?.stringValue
        }
        check(name + "/remaining-visible-tags", remaining == expectedRemaining,
              expected: expectedRemaining, actual: remaining)

        let actionSent = controller.tokenField.sendAction(
            controller.tokenField.action, to: controller.tokenField.target
        )
        check(name + "/original-apply-action", actionSent, expected: true, actual: actionSent)
        if expectedTokens.isEmpty {
            check(name + "/empty-selection-no-submit", recorder.calls.isEmpty,
                  expected: 0, actual: recorder.calls.count)
        } else {
            check(name + "/submit-once", recorder.calls.count == 1,
                  expected: 1, actual: recorder.calls.count)
            let sent = recorder.calls.first
            check(name + "/submit-exact-tags", sent?.1 == expectedTokens,
                  expected: expectedTokens, actual: sent?.1 ?? [])
            check(name + "/submit-original-mode-and-identities",
                  sent?.0 == (mode == .add ? "add" : "remove") && sent?.2 == [31, 44, 92],
                  expected: [mode == .add ? "add" : "remove", "31,44,92"],
                  actual: [sent?.0 ?? "<nil>", (sent?.2 ?? []).map(String.init).joined(separator: ",")])
        }
        observations.append([
            "name": name,
            "requestedNativeIndices": selected,
            "requestedTags": selectedTags,
            "existingTokens": existing,
            "actualTokens": tokens,
            "remainingVisibleTags": remaining,
            "submitted": recorder.calls.map { ["mode": $0.0, "tags": $0.1, "ids": $0.2] as [String: Any] }
        ])
        controller.onSubmit = nil
    }
}

@main
private struct AnnotationTagSelectionMain {
    @MainActor
    static func main() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        let suite = Suite()
        let tags = ["אחד", "שניים", "ثلاثة", "four", "café", "שבת🙂"]
        for mode in [AnnotationTagVC.Mode.add, .remove] {
            let prefix = mode == .add ? "add" : "remove"
            suite.run(prefix + "/empty", mode: mode, available: tags, selected: [])
            suite.run(prefix + "/single", mode: mode, available: tags, selected: [2])
            suite.run(prefix + "/discontiguous", mode: mode, available: tags, selected: [0, 2, 4])
            suite.run(prefix + "/range", mode: mode, available: tags, selected: [1, 2, 3])
            suite.run(prefix + "/all", mode: mode, available: tags, selected: Array(tags.indices))
            suite.run(prefix + "/existing-draft", mode: mode, available: tags,
                      existing: ["draft", "שניים"], selected: [0, 2, 4])
        }
        let result: [String: Any] = [
            "passed": suite.passed, "failed": suite.failed,
            "scenarios": suite.observations.count, "checks": suite.checks,
            "observations": suite.observations,
            "bundlePath": Bundle.main.bundlePath,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "<nil>",
            "originalNib": Bundle.main.path(forResource: "Tag", ofType: "nib") ?? "<nil>",
            "qualification": "Full original AppKit controller, table, token field, native selection/action and original nib. In-memory submit recorder only; no annotation store/database, mounted application, pointer automation or full product acceptance."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        print("AnnotationTagSelection: \(suite.passed) PASS / \(suite.failed) FAIL")
        if suite.failed != 0 { exit(1) }
    }
}
