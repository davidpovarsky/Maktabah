#!/usr/bin/env python3
"""Run original search-filter update methods with explicit memory-only UI ports.

The production inputs are retained in full. Only the listed declarations are
compiled verbatim; no UIKit, SwiftUI lifecycle, rendering, engine, or storage
acceptance is claimed. Snapshot/indexPath/apply and structural category delivery
are recording ports, not replacement production implementations.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import time


PATHS = {
    "filter": "Source/Features/Search/iOS/iOSSearchFilterViewController.swift",
    "base": "Source/UI/iOS/Views/Common/BaseHierarchicalListViewController.swift",
    "parent": "Source/UI/iOS/Views/Common/iOSHierarchicalCollectionViewController.swift",
    "session": "Source/ZayitSearch/UnifiedSearchSessionController.swift",
    "execution": "Source/Features/Search/ViewModel/Extensions/Search+Execution.swift",
    "caller": "Source/UI/iOS/Views/iPadLayout.swift",
}


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def declaration(text: str, marker: str) -> str:
    """The selected original bodies contain no braces in string literals."""
    if text.count(marker) != 1:
        raise ValueError(f"Expected exactly one declaration: {marker!r}")
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for i in range(opening, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start : i + 1]
    raise ValueError(f"Unclosed declaration: {marker!r}")


PORTS = r"""
import Foundation

// Explicit boundaries: original UIKit receiver and SwiftUI Context are not
// compiled. The ports record calls and expose controlled snapshot/index data.
@MainActor
final class SearchViewModel {
    var selectedBookIds: Set<Int> = []
__SET_SELECTED__
}

@MainActor
final class UnifiedSearchSessionController {
    var selectedBookIds: Set<Int> = []
    var searchViewModel: SearchViewModel?
__CLEAR_FILTER__
}

struct SnapshotPort<Item: Hashable & Sendable> {
    var itemIdentifiers: [Item]
    var requestedReconfigurations: [Item] = []
    mutating func reconfigureItems(_ items: [Item]) {
        requestedReconfigurations = items
    }
}

@MainActor
final class DataSourcePort<Item: Hashable & Sendable> {
    struct Applied {
        let itemIdentifiers: [Item]
        let requestedReconfigurations: [Item]
        let animated: Bool
    }
    var current: SnapshotPort<Item>
    var indexable: Set<Item>
    var snapshotReads = 0
    var indexQueries: [Item] = []
    var applied: [Applied] = []
    var onApply: (() -> Void)?

    init(items: [Item], indexable: Set<Item>) {
        current = SnapshotPort(itemIdentifiers: items)
        self.indexable = indexable
    }
    func snapshot() -> SnapshotPort<Item> {
        snapshotReads += 1
        return current
    }
    func indexPath(for item: Item) -> Int? {
        indexQueries.append(item)
        return indexable.contains(item) ? 0 : nil
    }
    func apply(_ snapshot: SnapshotPort<Item>, animatingDifferences: Bool) {
        applied.append(Applied(itemIdentifiers: snapshot.itemIdentifiers,
                               requestedReconfigurations: snapshot.requestedReconfigurations,
                               animated: animatingDifferences))
        current = snapshot
        onApply?()
    }
}

@MainActor
class BaseHierarchicalListViewController<ItemType: Hashable & Sendable> {
    var isViewLoaded = true
    var dataSource: DataSourcePort<ItemType>!
__RECONFIGURE_ITEMS__
}

@MainActor
final class iOSSearchFilterViewController: BaseHierarchicalListViewController<String> {
__SELECTED_PROPERTY__
__SELECTION_CALLBACK__
    // Book metadata and category values are deliberately opaque recording ports.
    var onShowBookInfo: ((Int) -> Void)?
    var structuralCategories: [[String]] = []
    var selectionAtStructuralApply: [[Int]] = []
    func applyCategories(_ categories: [String]) {
        structuralCategories.append(categories)
        selectionAtStructuralApply.append(selectedBookIds.sorted())
    }
}

@MainActor
struct SearchFilterUIKitView {
    var viewModel: SearchViewModel
    var displayedCategories: [String]
    var updateTrigger: Int
    var onTap: () -> Void
    var onShowBookInfo: ((Int) -> Void)?
    struct Context { let coordinator: Coordinator }
    final class Coordinator {
        var lastTrigger: Int = -1
        var onTap: () -> Void
        init(onTap: @escaping () -> Void) { self.onTap = onTap }
__HAS_CHANGED__
    }
__UPDATE__
}

@MainActor
final class Journal {
    var selectionCallbacks = 0
    var oldTap = 0
    var newTap = 0
    var oldBookInfo: [Int] = []
    var newBookInfo: [Int] = []
    var selectedAtSnapshotApply: [[Int]] = []
}

@MainActor
final class Fixture {
    let model = SearchViewModel()
    let session = UnifiedSearchSessionController()
    let controller = iOSSearchFilterViewController()
    let journal = Journal()
    let dataSource: DataSourcePort<String>
    let coordinator: SearchFilterUIKitView.Coordinator
    var view: SearchFilterUIKitView

    init(selection: [Int], items: [String], indexable: [String]? = nil, trigger: Int = 7) {
        let journal = journal
        model.setSelectedBooks(Set(selection))
        session.selectedBookIds = Set(selection)
        session.searchViewModel = model
        controller.selectedBookIds = Set(selection)
        dataSource = DataSourcePort(items: items, indexable: Set(indexable ?? items))
        controller.dataSource = dataSource
        controller.onSelectionChanged = { _ in journal.selectionCallbacks += 1 }
        controller.onShowBookInfo = { journal.oldBookInfo.append($0) }
        coordinator = SearchFilterUIKitView.Coordinator(onTap: { journal.oldTap += 1 })
        // Same initial trigger established by original makeUIViewController.
        coordinator.lastTrigger = trigger
        view = SearchFilterUIKitView(viewModel: model, displayedCategories: ["root"],
            updateTrigger: trigger, onTap: { journal.newTap += 1 },
            onShowBookInfo: { journal.newBookInfo.append($0) })
        let controller = controller
        dataSource.onApply = { [weak controller] in
            journal.selectedAtSnapshotApply.append(controller?.selectedBookIds.sorted() ?? [-999])
        }
    }
    func update() {
        view.updateUIViewController(controller, context: .init(coordinator: coordinator))
    }
}

struct CaseRecord: Codable {
    let name: String
    let passed: Bool
    let expected: String
    let actual: String
}

@MainActor
final class Checks {
    var records: [CaseRecord] = []
    func equal<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
        precondition(!records.contains(where: { $0.name == name }), "duplicate case name")
        records.append(CaseRecord(name: name, passed: actual == expected,
            expected: String(reflecting: expected), actual: String(reflecting: actual)))
    }
}
"""


CASES = r"""
@main
enum Main {
    @MainActor
    static func main() throws {
        let c = Checks()
        let currentIDs = ["category:A", "book:11/A", "book:11/B", "category:B",
                          "book:22/B", "book:99/collapsed", "load-more"]
        let displayedIDs = ["category:A", "book:11/A", "book:11/B", "category:B",
                            "book:22/B", "load-more"]

        // The genuine original sidebar route clears session and model first.
        // Controller identity, trigger, and catalog remain stable.
        let clear = Fixture(selection: [11, 22], items: currentIDs, indexable: displayedIDs)
        let originalController = ObjectIdentifier(clear.controller)
        clear.session.clearFilter()
        c.equal("clear.session", clear.session.selectedBookIds.sorted(), [])
        c.equal("clear.model", clear.model.selectedBookIds.sorted(), [])
        c.equal("clear.before_update_controller_retains_old_selection",
                clear.controller.selectedBookIds.sorted(), [11, 22])
        clear.update()
        c.equal("clear.same_controller", ObjectIdentifier(clear.controller) == originalController, true)
        c.equal("clear.controller_selection", clear.controller.selectedBookIds.sorted(), [])
        c.equal("clear.unchanged_trigger", clear.coordinator.lastTrigger, 7)
        c.equal("clear.no_structural_apply", clear.controller.structuralCategories.count, 0)
        c.equal("clear.no_selection_callback", clear.journal.selectionCallbacks, 0)
        c.equal("clear.current_snapshot_ids_queried", clear.dataSource.indexQueries, currentIDs)
        c.equal("clear.one_snapshot_apply", clear.dataSource.applied.count, 1)
        c.equal("clear.exact_valid_ids",
                clear.dataSource.applied.last?.requestedReconfigurations ?? [], displayedIDs)
        c.equal("clear.snapshot_structure_preserved",
                clear.dataSource.applied.last?.itemIdentifiers ?? [], currentIDs)
        c.equal("clear.nonanimated_apply", clear.dataSource.applied.map(\.animated), [false])
        c.equal("clear.selection_published_before_apply",
                clear.journal.selectedAtSnapshotApply, [[]])

        // Repeated SwiftUI updates with equal sets must remain cheap no-ops.
        let readsBefore = clear.dataSource.snapshotReads
        let appliesBefore = clear.dataSource.applied.count
        clear.model.setSelectedBooks([])
        clear.update()
        c.equal("equal.no_additional_snapshot_reads", clear.dataSource.snapshotReads - readsBefore, 0)
        c.equal("equal.no_additional_apply", clear.dataSource.applied.count - appliesBefore, 0)
        c.equal("equal.no_structural_apply", clear.controller.structuralCategories.count, 0)
        c.equal("equal.no_selection_callback", clear.journal.selectionCallbacks, 0)

        // Independent external replacement uses the CURRENT snapshot, not
        // original categories, integer book IDs, cached items, or a stale copy.
        let replace = Fixture(selection: [11], items: ["obsolete-row"])
        let replacementIDs = ["category:חדש", "book:32/first", "book:32/second", "book:33"]
        replace.dataSource.current = SnapshotPort(itemIdentifiers: replacementIDs)
        replace.dataSource.indexable = Set(replacementIDs)
        replace.model.setSelectedBooks([32, 33])
        replace.update()
        c.equal("replace.controller_selection", replace.controller.selectedBookIds.sorted(), [32, 33])
        c.equal("replace.current_snapshot_ids", replace.dataSource.indexQueries, replacementIDs)
        c.equal("replace.exact_reconfiguration",
                replace.dataSource.applied.last?.requestedReconfigurations ?? [], replacementIDs)
        c.equal("replace.one_apply", replace.dataSource.applied.count, 1)
        c.equal("replace.two_original_snapshot_reads", replace.dataSource.snapshotReads, 2)
        c.equal("replace.nonanimated_apply", replace.dataSource.applied.map(\.animated), [false])
        c.equal("replace.selection_before_apply", replace.journal.selectedAtSnapshotApply, [[32, 33]])
        c.equal("replace.no_structural_apply", replace.controller.structuralCategories.count, 0)
        c.equal("replace.no_selection_callback", replace.journal.selectionCallbacks, 0)

        // The existing structure-change branch remains the only category apply.
        let structure = Fixture(selection: [11], items: ["old"])
        structure.model.setSelectedBooks([55])
        structure.view.displayedCategories = ["new-root", "new-child"]
        structure.view.updateTrigger = 8
        structure.update()
        c.equal("structure.selection", structure.controller.selectedBookIds.sorted(), [55])
        c.equal("structure.applied_categories",
                structure.controller.structuralCategories, [["new-root", "new-child"]])
        c.equal("structure.selection_before_categories",
                structure.controller.selectionAtStructuralApply, [[55]])
        c.equal("structure.trigger_advanced", structure.coordinator.lastTrigger, 8)
        c.equal("structure.no_extra_snapshot_request", structure.dataSource.snapshotReads, 0)
        c.equal("structure.no_extra_reconfiguration", structure.dataSource.applied.count, 0)
        c.equal("structure.no_selection_callback", structure.journal.selectionCallbacks, 0)

        // Set order/duplicate input does not manufacture a selection change.
        let setEqual = Fixture(selection: [1, 2], items: ["category", "book"])
        setEqual.model.setSelectedBooks(Set([2, 1, 2]))
        setEqual.update()
        c.equal("set_equal.no_snapshot_request", setEqual.dataSource.snapshotReads, 0)
        c.equal("set_equal.no_apply", setEqual.dataSource.applied.count, 0)
        c.equal("set_equal.no_structural_apply", setEqual.controller.structuralCategories.count, 0)
        c.equal("set_equal.no_selection_callback", setEqual.journal.selectionCallbacks, 0)
        setEqual.coordinator.onTap()
        setEqual.controller.onShowBookInfo?(91)
        c.equal("callbacks.updated_tap", setEqual.journal.newTap, 1)
        c.equal("callbacks.old_tap_retired", setEqual.journal.oldTap, 0)
        c.equal("callbacks.updated_book_info", setEqual.journal.newBookInfo, [91])
        c.equal("callbacks.old_book_info_retired", setEqual.journal.oldBookInfo, [])

        // Empty catalog is valid: publish the selection, request no invalid apply.
        let empty = Fixture(selection: [1], items: [])
        empty.session.clearFilter()
        empty.update()
        c.equal("empty.selection", empty.controller.selectedBookIds.sorted(), [])
        c.equal("empty.current_snapshot_read", empty.dataSource.snapshotReads, 1)
        c.equal("empty.no_index_queries", empty.dataSource.indexQueries, [])
        c.equal("empty.no_snapshot_apply", empty.dataSource.applied.count, 0)
        c.equal("empty.no_structural_apply", empty.controller.structuralCategories.count, 0)
        c.equal("empty.no_callback", empty.journal.selectionCallbacks, 0)

        // Qualify the original parent primitive through controlled index ports.
        let stale = Fixture(selection: [1], items: ["collapsed-A", "collapsed-B"], indexable: [])
        stale.model.setSelectedBooks([2])
        stale.update()
        c.equal("stale.selection", stale.controller.selectedBookIds.sorted(), [2])
        c.equal("stale.all_current_ids_queried",
                stale.dataSource.indexQueries, ["collapsed-A", "collapsed-B"])
        c.equal("stale.no_invalid_apply", stale.dataSource.applied.count, 0)
        c.equal("stale.no_structural_apply", stale.controller.structuralCategories.count, 0)
        c.equal("stale.no_callback", stale.journal.selectionCallbacks, 0)

        let guarded = BaseHierarchicalListViewController<String>()
        let guardedData = DataSourcePort(items: ["present"], indexable: Set(["present"]))
        guarded.dataSource = guardedData
        guarded.isViewLoaded = false
        guarded.reconfigureItems(["present"])
        c.equal("parent.unloaded_no_snapshot", guardedData.snapshotReads, 0)
        c.equal("parent.unloaded_no_index_query", guardedData.indexQueries, [])
        c.equal("parent.unloaded_no_apply", guardedData.applied.count, 0)
        guarded.isViewLoaded = true
        guarded.dataSource = nil
        guarded.reconfigureItems(["present"])
        c.equal("parent.nil_data_source_returns", guarded.dataSource == nil, true)
        guarded.dataSource = guardedData
        guarded.reconfigureItems(["absent", "present"])
        c.equal("parent.filters_absent_id",
                guardedData.applied.last?.requestedReconfigurations ?? [], ["present"])
        c.equal("parent.original_nonanimated", guardedData.applied.map(\.animated), [false])

        let data = try JSONEncoder().encode(c.records)
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        let failed = c.records.filter { !$0.passed }.count
        print("RESULT \(c.records.count - failed) PASS / \(failed) FAIL")
        exit(failed == 0 ? 0 : 1)
    }
}
"""


def execute(argv: list[str], directory: Path, label: str) -> dict:
    started = time.monotonic()
    result = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    (directory / f"{label}.stdout.txt").write_bytes(result.stdout)
    (directory / f"{label}.stderr.txt").write_bytes(result.stderr)
    return {"argv": argv, "exit": result.returncode, "seconds": time.monotonic() - started,
            "stdoutSHA256": sha(result.stdout), "stderrSHA256": sha(result.stderr)}


def run() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--swiftc", required=True, type=Path)
    args = parser.parse_args()
    root = args.repo.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    inputs_dir = output / "inputs"
    inputs_dir.mkdir()

    text = {}
    inputs = {}
    for key, relative in PATHS.items():
        data = (root / relative).read_bytes()
        target = inputs_dir / f"{key}.swift"
        target.write_bytes(data)
        text[key] = data.decode("utf-8")
        inputs[key] = {"path": relative, "bytes": len(data), "sha256": sha(data),
                       "retained": str(target.relative_to(output))}
    runner = Path(__file__).read_bytes()
    (inputs_dir / "runner.py").write_bytes(runner)
    inputs["runner"] = {"bytes": len(runner), "sha256": sha(runner),
                        "retained": "inputs/runner.py"}

    wrapper = text["filter"].split("struct SearchFilterUIKitView:", 1)[1].split(
        "// MARK: - Search Filter Modal View", 1)[0]
    selected = "    var selectedBookIds: Set<Int> = []"
    callback = "    var onSelectionChanged: ((Set<Int>) -> Void)?"
    if text["filter"].count(selected) != 1 or text["filter"].count(callback) != 1:
        raise ValueError("Original selected property/callback provenance changed")
    extracted = {
        "update": declaration(wrapper,
            "    func updateUIViewController(_ uiViewController: iOSSearchFilterViewController, context: Context)"),
        "has_changed": declaration(wrapper, "        func hasChanged(trigger: Int)"),
        "set_selected": declaration(text["execution"], "    func setSelectedBooks(_ bookIds: Set<Int>)"),
        "clear_filter": declaration(text["session"], "    func clearFilter()"),
        "reconfigure_items": declaration(text["base"], "    func reconfigureItems(_ items: [ItemType])"),
        "selected_property": selected,
        "selection_callback": callback,
    }
    # The real current caller and loaded-controller precondition are source
    # witnesses, not compiled UI/lifecycle acceptance.
    for witness in [
        "SearchFilterUIKitView(", "bManager.unifiedSearchSession.clearFilter()",
        "updateTrigger: bManager.searchViewModel.updateTrigger",
    ]:
        if witness not in text["caller"]:
            raise ValueError(f"Original iPad caller witness missing: {witness}")
    for witness in [
        "vc.view.addGestureRecognizer(tap)",
        "context.coordinator.lastTrigger = updateTrigger",
        "vc.applyCategories(displayedCategories)",
    ]:
        if witness not in wrapper:
            raise ValueError(f"Original makeUIViewController witness missing: {witness}")
    generated = PORTS
    for key, value in extracted.items():
        marker = "__" + key.upper() + "__"
        if generated.count(marker) != 1:
            raise ValueError(f"Probe marker missing/duplicated: {marker}")
        generated = generated.replace(marker, value)
    generated += CASES
    swift = output / "OriginalMethods.swift"
    swift.write_text(generated, encoding="utf-8")
    manifest = {
        "scope": "verbatim original method/state dispatch; explicit memory-only UIKit/SwiftUI receivers",
        "noClaims": ["UIKit rendering", "SwiftUI representable lifecycle", "App/engine/database/native campaign"],
        "inputs": inputs,
        "extractions": {k: {"sha256": sha(v.encode()), "text": v} for k, v in extracted.items()},
        "generatedSHA256": sha(swift.read_bytes()),
        "boundaries": [
            "Original complete files retained; only seven named declarations execute.",
            "Context/coordinator storage and model receivers are memory-only declarations.",
            "Snapshot/indexPath/apply are recording ports with fixture-supplied current IDs.",
            "Book-info metadata and category arrays are opaque callback/delivery ports.",
            "No port computes a visual checkbox outcome; assertions inspect original dispatch/state effects.",
        ],
    }
    (output / "INPUTS.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    # Preserve the swiftc driver name even when it is a symlink to swift-driver.
    compiler = args.swiftc.absolute()
    result = {
        "hostname": platform.node(), "platform": platform.platform(),
        "python": sys.executable, "runnerSHA256": sha(runner),
        "compiler": str(compiler), "compilerResolvedPath": str(compiler.resolve()),
        "compilerSHA256": sha(compiler.read_bytes()),
        "generatedSHA256": manifest["generatedSHA256"],
    }
    result["version"] = execute([str(compiler), "--version"], output, "version")
    binary = output / "original-filter-controls"
    result["compile"] = execute(
        [str(compiler), "-swift-version", "6", "-parse-as-library", "-j", "1",
         "-module-cache-path", str(output / "module-cache"),
         str(swift), "-o", str(binary)], output, "compile")
    if result["compile"]["exit"] == 0:
        result["runtime"] = execute([str(binary), str(output / "CASES.json")], output, "runtime")
        if (output / "CASES.json").is_file():
            rows = json.loads((output / "CASES.json").read_text())
            result["caseCount"] = len(rows)
            result["passed"] = sum(r["passed"] for r in rows)
            result["failed"] = sum(not r["passed"] for r in rows)
    exit_code = result["compile"]["exit"]
    if exit_code == 0:
        exit_code = result.get("runtime", {}).get("exit", 1)
    if result["version"]["exit"] != 0 and exit_code == 0:
        exit_code = result["version"]["exit"]
    result["inputHashesUnchanged"] = all(
        sha((root / relative).read_bytes()) == inputs[key]["sha256"]
        for key, relative in PATHS.items())
    if not result["inputHashesUnchanged"] and exit_code == 0:
        exit_code = 1
    result["wrapperExit"] = exit_code
    (output / "RESULT.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps({"output": str(output), "compileExit": result["compile"]["exit"],
                      "runtimeExit": result.get("runtime", {}).get("exit"),
                      "passed": result.get("passed"), "failed": result.get("failed"),
                      "wrapperExit": exit_code}))
    return exit_code


if __name__ == "__main__":
    sys.exit(run())
