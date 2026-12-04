#!/usr/bin/env python3
"""Original annotation swipe/menu routing with real unmounted AppKit objects.

Five complete original Swift model/logger files and the original Annotation
catalog are used. Exact original delegate/menu/data-source members are placed
in a declared class shell. One reversible row-action factory-call substitution
captures the unchanged handler and returns a genuine NSTableViewRowAction.
The original Store is a source reference only: deletion requests terminate at
an explicit memory port. No DB, cloud, native gesture, editor or App is run.
"""
import argparse
import ast
import datetime
import hashlib
import json
import pathlib
import platform
import plistlib
import subprocess
import sys
import time

DELEGATE = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDelegate.swift"
MENU = "Source/Features/Annotations/macOS/OutlineView/AnnotationMenu.swift"
DATASOURCE = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDataSource.swift"
REUSABLE = "Source/Core/Configuration/ReusableFunc.swift"
STRINGS = "Source/Core/TextProcessing/StringExt.swift"
CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
STORE = "Source/Features/Annotations/Database/AnnotationStore.swift"
EXTRACTOR = "Tests/HQ/miniapps/run_saved_note_presentation_checks.py"
RUNNER = "Tests/HQ/annotations/AnnotationSwipeDeleteRoutingControls.py"
WHOLE = [
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/AnnotationSortOption.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Core/Configuration/AppLogger.swift",
]
REFERENCES = [DELEGATE, MENU, DATASOURCE, REUSABLE, STRINGS, STORE, EXTRACTOR, CATALOG]

PRODUCT_NAMES = [
    "routing.swipe_ids", "routing.first_payload_restored", "routing.after_refresh_rows",
    "routing.context_payload", "routing.context_ids", "routing.remaining_ids",
    "routing.final_payload", "routing.survivor_value",
    "multi.swipe_ids", "multi.current_selection", "multi.context_ids", "multi.remaining_ids",
    "prior_int.during_dispatch", "prior_int.request_ids", "prior_int.restored",
    "prior_object.during_dispatch", "prior_object.request_ids", "prior_object.same_identity",
    "no_outline.no_requests", "no_outline.same_prior_identity",
    "invalid_row.fallback_ids", "invalid_row.during_dispatch", "invalid_row.same_prior_identity",
    "nil_id.no_requests", "nil_id.same_prior_identity",
    "failure.request_ids", "failure.exact_error", "failure.no_success",
    "failure.same_prior_identity", "failure.handler_returned",
    "nested.ids", "nested.trace", "nested.return_order", "nested.same_prior_identity",
    "nested_failure.ids", "nested_failure.trace", "nested_failure.return_order",
    "nested_failure.exact_error", "nested_failure.final_nil",
    "retired.no_requests", "retired.prior_identity_unchanged", "retired.handler_returned",
    "leading.no_actions", "leading.no_factory_call", "leading.no_requests", "leading.prior_identity",
    "tag_group.no_actions", "tag_group.prior_identity",
    "untagged_group.no_actions", "untagged_group.prior_identity",
    "date_group.no_actions", "date_group.prior_identity",
    "book_group.original_children_ids", "book_group.final_nil",
    "repeated.ids", "repeated.first_nil", "repeated.second_nil", "repeated.remaining_ids",
    "tag_leaf.ids", "tag_leaf.final_nil", "tag_leaf.no_tag_deletion",
]
QUALIFICATION_NAMES = [
    "main_thread", "native_outline_setups", "all_outlines_unmounted",
    "native_row_action_factory", "native_menu_selector_wiring",
    "memory_ports_configured", "weak_owner_released", "native_menu_item_shared",
]

PORTS = r'''
import AppKit
import Foundation
import OSLog

// Test-only endpoints. No original Store/Repository/CloudKit is instantiated.
struct MemoryRefusal: LocalizedError {
    let code: Int
    let message: String
    var errorDescription: String? { message }
}

@MainActor final class BoundaryState {
    static let shared = BoundaryState()
    var errors: [String] = []
    var nativeSetups: [[String: Any]] = []
    var outlineWindows: [Bool] = []
    var nativeActions: [[String: Any]] = []
    var menuWiring: [Bool] = []
    var sharedItems: [Bool] = []
    var weakOwnerReleased = false
}

@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    var requests: [Int64] = []
    var returned: [Int64] = []
    var errors: [String] = []
    var onDelete: ((Int64) throws -> Void)?

    func reset(_ action: @escaping (Int64) throws -> Void = { _ in }) {
        requests = []; returned = []; errors = []; onDelete = action
    }

    func deleteAnnotation(id: Int64) throws {
        requests.append(id)
        guard let onDelete else {
            BoundaryState.shared.errors.append("Unconfigured Store request")
            throw MemoryRefusal(code: -1, message: "Unconfigured memory port")
        }
        do {
            try onDelete(id)
            returned.append(id)
        } catch {
            errors.append("\(id):\((error as? MemoryRefusal)?.code ?? -2):\(error.localizedDescription)")
            throw error
        }
    }
}

// Only the original data-source/menu's read values and unused tag endpoint.
@MainActor final class AnnotationViewModel {
    var groupingMode: AnnotationGroupingMode = .book
    var filteredNodes: [AnnotationNode] = []
    var tagRequests: [String] = []
    func deleteTag(named name: String) throws {
        tagRequests.append(name)
        BoundaryState.shared.errors.append("Unexpected tag mutation: \(name)")
        throw MemoryRefusal(code: -3, message: "Tag mutation outside this fixture")
    }
}

// AppKit exposes a constructor accepting the handler, but no public handler
// invoker. This factory changes ONLY that constructor call in the test copy,
// captures its exact handler and returns the genuine native row action.
@MainActor enum SwipeActionCapture {
    struct Captured {
        let action: NSTableViewRowAction
        let handler: (NSTableViewRowAction, Int) -> Void
    }
    static var captured: [Captured] = []
    static func reset() { captured.removeAll() }
    static func make(style: NSTableViewRowAction.Style, title: String,
                     handler: @escaping (NSTableViewRowAction, Int) -> Void) -> NSTableViewRowAction {
        let action = NSTableViewRowAction(style: style, title: title, handler: handler)
        captured.append(Captured(action: action, handler: handler))
        BoundaryState.shared.nativeActions.append([
            "style_preserved": action.style == style,
            "title_preserved": action.title == title,
            "native_class": action.isKind(of: NSTableViewRowAction.self),
            "main_thread": Thread.isMainThread,
        ])
        return action
    }
    static func invoke(_ action: NSTableViewRowAction, row: Int) {
        guard let entry = captured.first(where: { $0.action === action }) else {
            BoundaryState.shared.errors.append("Unknown native row action")
            return
        }
        entry.handler(action, row)
    }
}

// The whole original value models remain unchanged. Only view-model/store
// ownership and UI mounting are outside this isolated original-member shell.
@MainActor final class AnnotationOutlineDataSource: NSObject, NSOutlineViewDataSource,
                                                   NSOutlineViewDelegate, NSMenuDelegate {
    weak var outlineView: NSOutlineView?
    let viewModel = AnnotationViewModel()
    // __ORIGINAL_PROPERTIES__
    // __ORIGINAL_DATA_SOURCE_MEMBERS__

    // Selector declarations required by original menuNeedsUpdate; these other
    // original UI commands are not invoked or replaced as product behavior.
    @objc private func editAnnotationClicked(_ sender: NSMenuItem) { unexpected("edit") }
    @objc func copyClickedAnnotation(_ sender: NSMenuItem) { unexpected("copy") }
    @objc private func addTagClicked(_ sender: NSMenuItem) { unexpected("addTag") }
    @objc private func removeTagClicked(_ sender: NSMenuItem) { unexpected("removeTag") }
    @objc private func renameTagClicked(_ sender: NSMenuItem) { unexpected("renameTag") }
    private func unexpected(_ name: String) {
        BoundaryState.shared.errors.append("Unexecuted UI selector reached: " + name)
    }
    // __ORIGINAL_MENU_MEMBERS__
    // __ORIGINAL_ROW_ACTION__
}

private extension AnnotationOutlineDataSource {
    // __ORIGINAL_SELECTION_MEMBERS__
}

extension NSTableView {
    // __ORIGINAL_EFFECTIVE_ROWS__
}

extension String {
    // __ORIGINAL_LOCALIZED__
}
'''

DRIVER = r'''
import AppKit
import Foundation

@MainActor final class NativeFixture {
    let source = AnnotationOutlineDataSource()
    let outline = NSOutlineView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    let book: AnnotationNode
    let initialValues: [Annotation]

    init(_ name: String, ids: [Int64?] = [101, 202, 303],
         kind: AnnotationNodeKind = .book, grouping: AnnotationGroupingMode = .book) {
        AnnotationStore.shared.reset()
        SwipeActionCapture.reset()
        initialValues = ids.enumerated().map { index, id in
            Annotation(id: id, bkId: 17, contentId: 83,
                range: NSRange(location: index, length: 1),
                rangeDiacritics: NSRange(location: index, length: 1),
                colorHex: "#112233", type: .underline, note: "Note \(index)",
                createdAt: 1_700_000_000, context: "הערה \(index) 📝",
                page: index + 1, part: 1, tags: ["same-original-tag"])
        }
        book = AnnotationNode(title: "Original book", kind: kind, bookId: 17)
        book.children = initialValues.map { AnnotationNode(title: $0.displayTitle, kind: .annotation, annotation: $0) }
        source.viewModel.groupingMode = grouping
        source.viewModel.filteredNodes = [book]
        source.outlineView = outline
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("original-items"))
        column.width = 380
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.allowsMultipleSelection = true
        outline.dataSource = source
        outline.delegate = source
        source.setupOutlineMenu()
        outline.reloadData()
        outline.expandItem(book, expandChildren: true)
        let expected: [Int64] = ids.compactMap { $0 }
        let actual = rowIDs()
        BoundaryState.shared.nativeSetups.append([
            "name": name,
            "row_count": outline.numberOfRows,
            "expected_row_count": ids.count + 1,
            "actual_ids": actual,
            "expected_ids": expected,
            "native_rows_valid": actual == expected && outline.numberOfRows == ids.count + 1,
            "book_row": outline.row(forItem: book),
            "book_identity": (outline.item(atRow: 0) as? AnnotationNode) === book,
            "clicked_row": outline.clickedRow,
        ])
        BoundaryState.shared.outlineWindows.append(outline.window == nil)
        BoundaryState.shared.sharedItems.append(outline.menu === source.menu && source.menu.items.last === source.deleteMenuItem)
    }

    func rowIDs() -> [Int64] {
        (0..<outline.numberOfRows).compactMap { (outline.item(atRow: $0) as? AnnotationNode)?.annotation?.id }
    }

    // Explicit disposable-memory refresh after a completed original command.
    // This is not AnnotationStore/TreeBuilder/database execution. The actual
    // original data-source row members then expose the changed native rows.
    func applySuccessfulMemoryDeletes() {
        let ids = Set(AnnotationStore.shared.returned)
        book.children.removeAll { node in node.annotation?.id.map(ids.contains) ?? false }
        outline.reloadData()
        outline.expandItem(book, expandChildren: true)
    }

    func swipe(_ row: Int) -> NSTableViewRowAction? {
        let actions = source.tableView(outline, rowActionsForRow: row, edge: .trailing)
        if actions.count != 1 { BoundaryState.shared.errors.append("Expected one eligible action at row \(row)") }
        return actions.first
    }

    func invoke(_ action: NSTableViewRowAction?, row: Int) {
        guard let action else { return }
        SwipeActionCapture.invoke(action, row: row)
    }

    func prepareContext(_ rows: IndexSet) {
        outline.selectRowIndexes(rows, byExtendingSelection: false)
        source.menuNeedsUpdate(source.menu)
        BoundaryState.shared.menuWiring.append(
            source.deleteMenuItem.target === source &&
            source.deleteMenuItem.action == #selector(AnnotationOutlineDataSource.deleteItem(_:)) &&
            !source.deleteMenuItem.isHidden && outline.clickedRow == -1)
    }
}

@main @MainActor enum SwipeDeleteRoutingChecks {
    static var checks: [[String: Any]] = []
    static func check(_ value: Bool, _ name: String, _ actual: Any, _ expected: Any) {
        checks.append(["name": name, "passed": value, "actual": actual, "expected": expected])
    }
    static func payload(_ item: NSMenuItem, marker: NSObject? = nil) -> String {
        guard let value = item.representedObject else { return "nil" }
        if let marker, (value as AnyObject) === marker { return "marker" }
        if let row = value as? Int { return "row:\(row)" }
        return "other:\(String(describing: value))"
    }
    static func sameMarker(_ item: NSMenuItem, _ marker: NSObject) -> Bool {
        guard let value = item.representedObject else { return false }
        return (value as AnyObject) === marker
    }

    static func main() throws {
        let store = AnnotationStore.shared
        do {
            let f = NativeFixture("routing")
            let untouchedB = f.initialValues[1]
            f.invoke(f.swipe(1), row: 1)
            check(store.requests == [101], "routing.swipe_ids", store.requests, [101])
            check(f.source.deleteMenuItem.representedObject == nil, "routing.first_payload_restored", payload(f.source.deleteMenuItem), "nil")
            f.applySuccessfulMemoryDeletes()
            check(f.rowIDs() == [202,303], "routing.after_refresh_rows", f.rowIDs(), [202,303])
            f.prepareContext(IndexSet(integer: 2))
            check(f.source.deleteMenuItem.representedObject == nil, "routing.context_payload", payload(f.source.deleteMenuItem), "nil")
            f.source.deleteItem(f.source.deleteMenuItem)
            check(store.requests == [101,303], "routing.context_ids", store.requests, [101,303])
            f.applySuccessfulMemoryDeletes()
            check(f.rowIDs() == [202], "routing.remaining_ids", f.rowIDs(), [202])
            check(f.source.deleteMenuItem.representedObject == nil, "routing.final_payload", payload(f.source.deleteMenuItem), "nil")
            let survivor = f.book.children.first?.annotation
            check(survivor == untouchedB, "routing.survivor_value", survivor?.id ?? -1, 202)
        }
        do {
            let f = NativeFixture("multi", ids: [101,202,303,404])
            f.invoke(f.swipe(1), row: 1)
            check(store.requests == [101], "multi.swipe_ids", store.requests, [101])
            f.applySuccessfulMemoryDeletes()
            f.prepareContext(IndexSet([1,3]))
            check(Array(f.outline.selectedRowIndexes) == [1,3], "multi.current_selection", Array(f.outline.selectedRowIndexes), [1,3])
            f.source.deleteItem(f.source.deleteMenuItem)
            check(store.requests == [101,202,404], "multi.context_ids", store.requests, [101,202,404])
            f.applySuccessfulMemoryDeletes()
            check(f.rowIDs() == [303], "multi.remaining_ids", f.rowIDs(), [303])
        }
        do {
            let f = NativeFixture("prior_int")
            f.source.deleteMenuItem.representedObject = 0
            var seen = "not-called"
            store.onDelete = { _ in seen = payload(f.source.deleteMenuItem) }
            f.invoke(f.swipe(1), row: 1)
            check(seen == "row:1", "prior_int.during_dispatch", seen, "row:1")
            check(store.requests == [101], "prior_int.request_ids", store.requests, [101])
            check((f.source.deleteMenuItem.representedObject as? Int) == 0, "prior_int.restored", payload(f.source.deleteMenuItem), "row:0")
        }
        do {
            let f = NativeFixture("prior_object"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            var seen = "not-called"
            store.onDelete = { _ in seen = payload(f.source.deleteMenuItem, marker: marker) }
            f.invoke(f.swipe(1), row: 1)
            check(seen == "row:1", "prior_object.during_dispatch", seen, "row:1")
            check(store.requests == [101], "prior_object.request_ids", store.requests, [101])
            check(sameMarker(f.source.deleteMenuItem, marker), "prior_object.same_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("no_outline"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            let action = f.swipe(1)
            f.source.outlineView = nil
            f.invoke(action, row: 1)
            check(store.requests.isEmpty, "no_outline.no_requests", store.requests, [Int64]())
            check(sameMarker(f.source.deleteMenuItem, marker), "no_outline.same_prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("invalid_row"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            f.outline.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
            var seen = "not-called"
            store.onDelete = { _ in seen = payload(f.source.deleteMenuItem, marker: marker) }
            f.invoke(f.swipe(99), row: 99)
            check(store.requests == [303], "invalid_row.fallback_ids", store.requests, [303])
            check(seen == "row:99", "invalid_row.during_dispatch", seen, "row:99")
            check(sameMarker(f.source.deleteMenuItem, marker), "invalid_row.same_prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("nil_id", ids: [nil]); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            f.invoke(f.swipe(1), row: 1)
            check(store.requests.isEmpty, "nil_id.no_requests", store.requests, [Int64]())
            check(sameMarker(f.source.deleteMenuItem, marker), "nil_id.same_prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("failure"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            store.onDelete = { _ in throw MemoryRefusal(code: 23, message: "Original endpoint refused") }
            f.invoke(f.swipe(1), row: 1)
            check(store.requests == [101], "failure.request_ids", store.requests, [101])
            check(store.errors == ["101:23:Original endpoint refused"], "failure.exact_error", store.errors, ["101:23:Original endpoint refused"])
            check(store.returned.isEmpty, "failure.no_success", store.returned, [Int64]())
            check(sameMarker(f.source.deleteMenuItem, marker), "failure.same_prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
            check(true, "failure.handler_returned", "returned after original catch", "returned after original catch")
        }
        do {
            let f = NativeFixture("nested"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            let outer = f.swipe(1); let inner = f.swipe(3)
            var trace: [String] = []
            store.onDelete = { id in
                trace.append("\(id):" + payload(f.source.deleteMenuItem, marker: marker))
                if id == 101 {
                    f.invoke(inner, row: 3)
                    trace.append("after-inner:" + payload(f.source.deleteMenuItem, marker: marker))
                }
            }
            f.invoke(outer, row: 1)
            trace.append("after-outer:" + payload(f.source.deleteMenuItem, marker: marker))
            check(store.requests == [101,303], "nested.ids", store.requests, [101,303])
            let expected = ["101:row:1", "303:row:3", "after-inner:row:1", "after-outer:marker"]
            check(trace == expected, "nested.trace", trace, expected)
            check(store.returned == [303,101], "nested.return_order", store.returned, [303,101])
            check(sameMarker(f.source.deleteMenuItem, marker), "nested.same_prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("nested_failure")
            let outer = f.swipe(1); let inner = f.swipe(3)
            var trace: [String] = []
            store.onDelete = { id in
                trace.append("\(id):" + payload(f.source.deleteMenuItem))
                if id == 101 {
                    f.invoke(inner, row: 3)
                    trace.append("after-inner:" + payload(f.source.deleteMenuItem))
                } else { throw MemoryRefusal(code: 24, message: "Inner endpoint refused") }
            }
            f.invoke(outer, row: 1)
            trace.append("after-outer:" + payload(f.source.deleteMenuItem))
            check(store.requests == [101,303], "nested_failure.ids", store.requests, [101,303])
            let expected = ["101:row:1", "303:row:3", "after-inner:row:1", "after-outer:nil"]
            check(trace == expected, "nested_failure.trace", trace, expected)
            check(store.returned == [101], "nested_failure.return_order", store.returned, [101])
            check(store.errors == ["303:24:Inner endpoint refused"], "nested_failure.exact_error", store.errors, ["303:24:Inner endpoint refused"])
            check(f.source.deleteMenuItem.representedObject == nil, "nested_failure.final_nil", payload(f.source.deleteMenuItem), "nil")
        }
        do {
            store.reset(); SwipeActionCapture.reset()
            var owner: AnnotationOutlineDataSource? = AnnotationOutlineDataSource()
            weak var weakOwner = owner
            let outline = NSOutlineView(frame: .zero)
            let item = owner!.deleteMenuItem; let marker = NSObject()
            item.representedObject = marker
            let action = owner!.tableView(outline, rowActionsForRow: 1, edge: .trailing).first
            owner = nil
            BoundaryState.shared.weakOwnerReleased = weakOwner == nil
            if let action { SwipeActionCapture.invoke(action, row: 1) }
            else { BoundaryState.shared.errors.append("Retired owner did not produce native action") }
            check(store.requests.isEmpty, "retired.no_requests", store.requests, [Int64]())
            check(sameMarker(item, marker), "retired.prior_identity_unchanged", payload(item, marker: marker), "marker")
            check(true, "retired.handler_returned", "returned", "returned")
        }
        do {
            let f = NativeFixture("leading"); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            let actions = f.source.tableView(f.outline, rowActionsForRow: 1, edge: .leading)
            check(actions.isEmpty, "leading.no_actions", actions.count, 0)
            check(SwipeActionCapture.captured.isEmpty, "leading.no_factory_call", SwipeActionCapture.captured.count, 0)
            check(store.requests.isEmpty, "leading.no_requests", store.requests, [Int64]())
            check(sameMarker(f.source.deleteMenuItem, marker), "leading.prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        for (name, kind) in [("tag_group", AnnotationNodeKind.tag), ("untagged_group", .untagged), ("date_group", .dateBucket)] {
            let f = NativeFixture(name, kind: kind); let marker = NSObject()
            f.source.deleteMenuItem.representedObject = marker
            let actions = f.source.tableView(f.outline, rowActionsForRow: 0, edge: .trailing)
            check(actions.isEmpty, name + ".no_actions", actions.count, 0)
            check(sameMarker(f.source.deleteMenuItem, marker), name + ".prior_identity", payload(f.source.deleteMenuItem, marker: marker), "marker")
        }
        do {
            let f = NativeFixture("book_group", ids: [101,202])
            f.invoke(f.swipe(0), row: 0)
            check(store.requests == [101,202], "book_group.original_children_ids", store.requests, [101,202])
            check(f.source.deleteMenuItem.representedObject == nil, "book_group.final_nil", payload(f.source.deleteMenuItem), "nil")
        }
        do {
            let f = NativeFixture("repeated")
            f.invoke(f.swipe(1), row: 1)
            let first = payload(f.source.deleteMenuItem)
            f.applySuccessfulMemoryDeletes()
            f.invoke(f.swipe(2), row: 2)
            check(store.requests == [101,303], "repeated.ids", store.requests, [101,303])
            check(first == "nil", "repeated.first_nil", first, "nil")
            check(f.source.deleteMenuItem.representedObject == nil, "repeated.second_nil", payload(f.source.deleteMenuItem), "nil")
            f.applySuccessfulMemoryDeletes()
            check(f.rowIDs() == [202], "repeated.remaining_ids", f.rowIDs(), [202])
        }
        do {
            let f = NativeFixture("tag_leaf", kind: .tag, grouping: .tag)
            f.invoke(f.swipe(2), row: 2)
            check(store.requests == [202], "tag_leaf.ids", store.requests, [202])
            check(f.source.deleteMenuItem.representedObject == nil, "tag_leaf.final_nil", payload(f.source.deleteMenuItem), "nil")
            check(f.source.viewModel.tagRequests.isEmpty, "tag_leaf.no_tag_deletion", f.source.viewModel.tagRequests, [String]())
        }
        let state = BoundaryState.shared
        var qualification: [[String: Any]] = []
        func q(_ value: Bool, _ name: String, _ actual: Any, _ expected: Any) {
            qualification.append(["name": name, "passed": value, "actual": actual, "expected": expected])
        }
        q(Thread.isMainThread, "main_thread", Thread.isMainThread, true)
        let validRows = state.nativeSetups.allSatisfy {
            ($0["native_rows_valid"] as? Bool) == true && ($0["book_identity"] as? Bool) == true &&
            ($0["book_row"] as? Int) == 0 && ($0["clicked_row"] as? Int) == -1
        }
        q(!state.nativeSetups.isEmpty && validRows, "native_outline_setups", state.nativeSetups, "all real rows and original identities exact")
        q(state.outlineWindows.allSatisfy { $0 }, "all_outlines_unmounted", state.outlineWindows, "all true")
        let factoryOK = state.nativeActions.allSatisfy { $0.values.allSatisfy { ($0 as? Bool) == true } }
        q(!state.nativeActions.isEmpty && factoryOK, "native_row_action_factory", state.nativeActions, "all original handler constructors return native unchanged actions")
        q(state.menuWiring == [true,true], "native_menu_selector_wiring", state.menuWiring, [true,true])
        q(state.errors.isEmpty, "memory_ports_configured", state.errors, [String]())
        q(state.weakOwnerReleased, "weak_owner_released", state.weakOwnerReleased, true)
        q(!state.sharedItems.isEmpty && state.sharedItems.allSatisfy { $0 }, "native_menu_item_shared", state.sharedItems, "all true")
        let output: [String: Any] = ["product": checks, "qualification": qualification]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([10]))
        let unqualified = qualification.contains { ($0["passed"] as? Bool) != true }
        let failed = checks.contains { ($0["passed"] as? Bool) != true }
        exit(unqualified ? 2 : failed ? 1 : 0)
    }
}
'''


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def original_members(root):
    # Only this pure original extraction function is loaded. The original
    # saved-note test module/main (which has a separate DB scope) is NOT run.
    module = ast.parse((root / EXTRACTOR).read_text())
    fn = next(n for n in module.body if isinstance(n, ast.FunctionDef) and n.name == "function")
    namespace = {}
    exec(compile(ast.Module(body=[fn], type_ignores=[]), EXTRACTOR, "exec"), namespace)
    extract = namespace["function"]
    members = []

    def get(path, marker, suffix=""):
        source = (root / path).read_text()
        result = extract(source, marker)
        if suffix:
            start = source.index(result)
            assert source[start + len(result):start + len(result) + len(suffix)] == suffix
            result += suffix
        assert source.count(result) == 1
        members.append({"path": path, "marker": marker, "content": result,
                        "bytes": len(result.encode()), "sha256": sha(result.encode())})
        return result

    props = []
    source = (root / DATASOURCE).read_text()
    for declaration in ['    let menu = NSMenu()', '    private let threeDots = "..."']:
        assert source.count(declaration) == 1
        members.append({"path": DATASOURCE, "marker": declaration, "content": declaration,
                        "bytes": len(declaration.encode()), "sha256": sha(declaration.encode()), "kind": "declaration"})
        props.append(declaration)
    props.append(get(DATASOURCE, "    var groupingMode: AnnotationGroupingMode"))
    for name in ["editMenuItem", "deleteMenuItem", "copyMenuItem", "addTagMenuItem", "removeTagMenuItem", "renameTagMenuItem"]:
        props.append(get(DATASOURCE, "    lazy var " + name + ": NSMenuItem", "()"))
    data_source = [get(DATASOURCE, marker) for marker in [
        "    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item:",
        "    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item:",
        "    func outlineView(_ outlineView: NSOutlineView, child index:",
    ]]
    data_source.append(get(DELEGATE, "    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item:"))
    menu = [get(MENU, marker) for marker in [
        "    func menuNeedsUpdate(", "    private func updateDeleteMenuItemTitle(",
        "    private func hideMenuOnGroupRow(", "    func setupOutlineMenu(",
        "    @objc func deleteItem(", "    private func performDeleteTagRoots(",
        "    private func performDeleteAnnotations(", "    private func performDeleteBookRoots(",
    ]]
    selection = [get(MENU, marker) for marker in ["    func effectiveNodes(", "    func prepareContextMenuSelection("]]
    rows = get(REUSABLE, "    func effectiveRows()")
    localized = get(STRINGS, "    var localized: String")
    action = get(DELEGATE, "    func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge:")
    before = "NSTableViewRowAction(style: .destructive, title:"
    after = "SwipeActionCapture.make(style: .destructive, title:"
    assert action.count(before) == 1 and after not in action
    instrumented = action.replace(before, after)
    assert instrumented.replace(after, before) == action
    generated = PORTS
    replacements = {
        "// __ORIGINAL_PROPERTIES__": "\n\n".join(props),
        "// __ORIGINAL_DATA_SOURCE_MEMBERS__": "\n\n".join(data_source),
        "// __ORIGINAL_MENU_MEMBERS__": "\n\n".join(menu),
        "// __ORIGINAL_SELECTION_MEMBERS__": "\n\n".join(selection),
        "// __ORIGINAL_EFFECTIVE_ROWS__": rows,
        "// __ORIGINAL_LOCALIZED__": localized,
        "// __ORIGINAL_ROW_ACTION__": instrumented,
    }
    for token, value in replacements.items():
        assert generated.count(token) == 1
        generated = generated.replace(token, value)
    inverse = {"original_sha256": sha(action.encode()), "instrumented_sha256": sha(instrumented.encode()),
               "before": before, "after": after, "replacement_count": 1,
               "exact_inverse": instrumented.replace(after, before) == action,
               "boundary": "Only row-action constructor call recorder; actual original handler/body/consumer is unchanged."}
    return generated, members, inverse


def run_recorded(kind, command, out, timeout):
    start = time.monotonic()
    code, stdout, stderr, expired, launch_error = None, b"", b"", False, None
    try:
        r = subprocess.run(command, capture_output=True, timeout=timeout)
        code, stdout, stderr = r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired as e:
        expired = True
        stdout, stderr = e.stdout or b"", e.stderr or b""
    except OSError as e:
        launch_error = repr(e)
    if isinstance(stdout, str): stdout = stdout.encode()
    if isinstance(stderr, str): stderr = stderr.encode()
    (out / (kind + ".stdout")).write_bytes(stdout)
    (out / (kind + ".stderr")).write_bytes(stderr)
    return {"kind": kind, "argv": command, "exit": code, "seconds": time.monotonic() - start,
            "timeout": expired, "timeout_seconds": timeout, "launch_error": launch_error,
            "stdout_sha256": sha(stdout), "stderr_sha256": sha(stderr),
            "stdout_bytes": len(stdout), "stderr_bytes": len(stderr)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--swiftc")
    parser.add_argument("--sdk")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.prepare_only and (not args.swiftc or not args.sdk):
        parser.error("--swiftc and --sdk are required for execution")
    root, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    start = datetime.datetime.now(datetime.timezone.utc).isoformat()
    manifest = {"schema": "otz-annotation-swipe-routing-inputs/1", "source_ref": args.source_ref,
                "whole_originals": WHOLE, "references": REFERENCES, "inputs": [],
                "generated": [], "compiler_inputs": [], "resource_outputs": []}
    commands, errors, cases = [], [], None
    compile_exit = runtime_exit = None
    try:
        for path in WHOLE + REFERENCES:
            raw = (root / path).read_bytes()
            target = out / "inputs" / path
            target.parent.mkdir(parents=True, exist_ok=True); target.write_bytes(raw)
            manifest["inputs"].append({"path": path, "origin": str(root / path), "bytes": len(raw),
                "sha256": sha(raw), "blob": blob(raw),
                "role": "whole-original-compiled" if path in WHOLE else "catalog" if path == CATALOG else "original-member-or-read-only-reference"})
        raw = pathlib.Path(__file__).read_bytes()
        p = out / "inputs" / RUNNER; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(raw)
        manifest["inputs"].append({"path": RUNNER, "origin": str(pathlib.Path(__file__).resolve()),
            "bytes": len(raw), "sha256": sha(raw), "blob": blob(raw), "role": "frozen-runner"})
        generated, members, inverse = original_members(out / "inputs")
        (out / "OriginalComponent.swift").write_text(generated)
        (out / "Controls.swift").write_text(DRIVER)
        for name, value in [("ORIGINAL-MEMBERS.json", members), ("PROBE-INVERSE.json", inverse),
                            ("EXPECTED-INVENTORY.json", {"product": PRODUCT_NAMES, "qualification": QUALIFICATION_NAMES})]:
            (out / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
        generated_paths = [out / "OriginalComponent.swift", out / "Controls.swift"]
        if not args.prepare_only:
            bundle = out / "SwipeRoutingComponent.app"
            macos = bundle / "Contents/MacOS"; resources = bundle / "Contents/Resources"
            macos.mkdir(parents=True); resources.mkdir(parents=True)
            (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "org.otzaria.component.annotation-swipe-routing",
                "CFBundleName": "AnnotationSwipeRoutingComponent", "CFBundleExecutable": "controls",
                "CFBundlePackageType": "APPL", "LSUIElement": True,
            }, sort_keys=True))
            symbol_dir = out / "symbols"; symbol_dir.mkdir()
            steps = [
                ("symbols", ["xcrun", "xcstringstool", "generate-symbols", str(out / "inputs" / CATALOG),
                             "--output-directory", str(symbol_dir), "--language", "swift"]),
                ("catalog", ["xcrun", "xcstringstool", "compile", str(out / "inputs" / CATALOG),
                             "--output-directory", str(resources)]),
            ]
            for kind, command in steps:
                record = run_recorded(kind, command, out, 30); commands.append(record)
                if record["exit"] != 0:
                    raise RuntimeError(kind + " failed; no native product result")
            symbol_files = sorted(symbol_dir.glob("*.swift"))
            if not symbol_files: raise RuntimeError("Original catalog symbols missing")
            generated_paths += symbol_files
            inputs = [str(out / "inputs" / p) for p in WHOLE] + [str(p) for p in generated_paths]
            manifest["compiler_inputs"] = inputs
            command = [args.swiftc, "-j", "1", "-parse-as-library", "-swift-version", "6",
                "-strict-concurrency=complete", "-module-name", "Maktabah", "-sdk", args.sdk,
                "-target", "arm64-apple-macos15.0", "-module-cache-path", str(out / "module-cache"),
                *inputs, "-o", str(macos / "controls")]
            record = run_recorded("compile", command, out, 90); commands.append(record)
            compile_exit = record["exit"]
            if compile_exit == 0:
                record = run_recorded("runtime", [str(macos / "controls")], out, 20); commands.append(record)
                runtime_exit = record["exit"]
                if record["timeout"] or record["launch_error"]:
                    errors.append("Runtime timeout/launch failure; partial output retained")
                try:
                    cases = json.loads((out / "runtime.stdout").read_bytes())
                    (out / "CASES.json").write_text(json.dumps(cases, ensure_ascii=False, indent=2) + "\n")
                    for key, expected in [("product", PRODUCT_NAMES), ("qualification", QUALIFICATION_NAMES)]:
                        rows = cases[key]
                        if [r["name"] for r in rows] != expected or len(set(expected)) != len(expected):
                            errors.append("Actual " + key + " inventory mismatch")
                        if any(type(r.get("passed")) is not bool for r in rows):
                            errors.append("Invalid " + key + " verdict")
                    bad = any(not r["passed"] for r in cases["product"])
                    setup = any(not r["passed"] for r in cases["qualification"])
                    if runtime_exit != (2 if setup else 1 if bad else 0):
                        errors.append("Runtime exit does not match actual check verdicts")
                except Exception as e:
                    errors.append("Missing/invalid CASES: " + repr(e))
            else:
                errors.append("Original component compile failed; no qualified product RED")
            for p in sorted(resources.rglob("*")):
                if p.is_file():
                    raw = p.read_bytes(); manifest["resource_outputs"].append({"path": str(p.relative_to(resources)), "bytes": len(raw), "sha256": sha(raw)})
        for p in generated_paths:
            raw = p.read_bytes(); manifest["generated"].append({"path": str(p.relative_to(out)), "bytes": len(raw), "sha256": sha(raw), "blob": blob(raw)})
    except Exception as e:
        errors.append(repr(e))
    unchanged = all(pathlib.Path(r["origin"]).is_file() and sha(pathlib.Path(r["origin"]).read_bytes()) == r["sha256"] for r in manifest["inputs"])
    if not unchanged: errors.append("Source/runner input changed during this phase")
    count = lambda group, result: sum(r["passed"] is result for r in (cases or {}).get(group, []))
    qualified = not errors and compile_exit == 0 and cases is not None and count("qualification", False) == 0
    code = 0 if args.prepare_only and not errors else 0 if qualified and runtime_exit == 0 else 1
    result = {"schema": "otz-annotation-swipe-routing-result/1", "started_at": start,
        "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "host": platform.node(), "platform": platform.platform(), "prepare_only": args.prepare_only,
        "compile_exit": compile_exit, "runtime_exit": runtime_exit, "strict_wrapper_exit": code,
        "qualified": qualified, "product_pass": count("product", True), "product_fail": count("product", False),
        "qualification_pass": count("qualification", True), "qualification_fail": count("qualification", False),
        "product_expected": len(PRODUCT_NAMES), "qualification_expected": len(QUALIFICATION_NAMES),
        "inputs_unchanged": unchanged, "setup_errors": errors,
        "boundaries": "Real unmounted AppKit outline/menu/action; exact original members and five whole originals; one reversible action-constructor capture. Memory-only Store/view-model/refresh ports. No gesture, editor, DB, CloudKit, App, SDK or broad native acceptance."}
    for name, value in [("INPUTS.json", manifest), ("COMMANDS.json", commands), ("RESULT.json", result)]:
        (out / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
