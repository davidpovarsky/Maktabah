#!/usr/bin/env python3
"""Original AppKit saved-results writer and original serialization, bounded ports.

The complete original ResultWriter and eleven value/helper files are compiled.
The original nib is compiled unchanged and loaded without a window. Exact
original producer members and saveSearchResults/ResultSaveOptions are embedded
in explicit receiver shells. Two reversible producer constructor substitutions
capture a real writer subclass and an unmounted popover boundary. Original
writer behavior, serialization and result models are never replaced. Persistence,
folder presentation, alert and dismissal requests terminate at explicit memory
ports. viewDidAppear and its detached folder-loading task are not invoked.
No database, engine, mounted popover, application or SDK acceptance is claimed.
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

PRODUCT = "Source/Features/Bookmarks/macOS/ResultWriter.swift"
OPS = "Source/Features/Bookmarks/ViewModel/Extensions/Results+ResultOps.swift"
HANDLER = "Source/Features/Bookmarks/Database/ResultsHandler.swift"
MANAGER = "Source/Features/Bookmarks/macOS/ResultsViewManager.swift"
PRODUCER = "Source/Features/Search/macOS/OptionSearchVC.swift"
SEARCH_MODEL = "Source/Features/Search/ViewModel/SearchViewModel.swift"
NIB = "Source/UI/macOS/XIB/Base.lproj/ResultWriter.xib"
EXTRACTOR = "Tests/HQ/miniapps/run_saved_note_presentation_checks.py"
RUNNER = "Tests/HQ/bookmarks/ResultWriterQuerySnapshotControls.py"
WHOLE = [
    PRODUCT,
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/Features/Search/Models/CopyableResult.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Narrator/Models/TarjamahResult.swift",
    "Source/Features/Narrator/Models/TarjamahMen.swift",
    "Source/Extensions/NSAttributedString+Archiving.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Features/Bookmarks/Models/GroupedResult.swift",
    "Source/Features/Bookmarks/Models/FolderNode.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/Core/Configuration/AppLogger.swift",
]
REFERENCES = [OPS, HANDLER, MANAGER, PRODUCER, SEARCH_MODEL, NIB, EXTRACTOR]

# Literal ordered inventory, independent of the runtime output and Swift driver.
PRODUCT_NAMES = [
    "captured.producer_query", "captured.producer_results", "captured.producer_model",
    "captured.global_before", "captured.payload", "captured.dismiss", "captured.order",
    "captured.global_after", "captured.draft",
    "cleared_global.producer_query", "cleared_global.payload", "cleared_global.dismiss",
    "cleared_global.global_after", "cleared_global.alerts",
    "empty_capture.requests", "empty_capture.dismiss", "empty_capture.alerts", "empty_capture.draft",
    "equal.payload", "equal.dismiss", "equal.global_after",
    "two_writers.distinct", "two_writers.queries", "two_writers.first_payload",
    "two_writers.second_payload", "two_writers.dismissals", "two_writers.global_after",
    "invalid_name.requests", "invalid_name.dismiss", "invalid_name.alerts", "invalid_name.draft",
    "folder.selection", "folder.payload", "folder.draft", "folder.global_after", "folder.dismiss",
    "deselected.selection", "deselected.payload", "deselected.dismiss",
    "error_retry.failed_payload", "error_retry.exact_error", "error_retry.alerts",
    "error_retry.failed_dismiss", "error_retry.failed_state", "error_retry.failed_order",
    "error_retry.retry_payload", "error_retry.request_count", "error_retry.alert_count",
    "error_retry.retry_dismiss", "error_retry.final_order", "error_retry.final_state",
    "empty_results.payload", "empty_results.dismiss",
    "reentry.payload_query", "reentry.writer_query", "reentry.global_after",
    "reentry.stored_snapshot", "reentry.dismiss", "reentry.draft",
]
QUALIFICATION_NAMES = [
    "main_thread", "original_nib_available", "real_writer_factory",
    "original_nib_outlets", "native_action_delivery", "native_outline_identity",
    "all_views_unmounted", "appearance_tasks_not_started",
    "explicit_popover_boundary", "no_window_or_activation",
]
assert len(PRODUCT_NAMES) == len(set(PRODUCT_NAMES)) == 59
assert len(QUALIFICATION_NAMES) == len(set(QUALIFICATION_NAMES)) == 10

PORTS = r'''
import AppKit
import Foundation
import OSLog

// Explicit memory-only storage endpoint. The original ResultsHandler and its
// database/global initializer are NOT instantiated. The original value below
// and original serialization member retain their exact source bytes.
// __ORIGINAL_OPTIONS__

struct MemorySaveError: LocalizedError {
    var errorDescription: String? { "fixture insert refused" }
}

@MainActor enum ObservationBoundary {
    static var events: [String] = []
    static var alerts: [[String: Any]] = []
    static var errors: [String] = []
    static var nativeSetups: [[String: Bool]] = []
    static var actionDeliveries: [Bool] = []
    static var outlineSelections: [Bool] = []
    static var popoverRecords: [[String: Bool]] = []
    static var getFoldersCalls = 0
    static var progressCalls = 0
    static func resetCase() {
        events = []; alerts = []; errors = []
        ResultsHandler.shared.calls = []
        ResultsHandler.shared.failNext = false
        ResultsHandler.shared.onInsert = nil
    }
}

@MainActor final class ResultsHandler {
    static let shared = ResultsHandler()
    struct Call {
        let groups: [String: GroupedResult]
        let options: ResultSaveOptions
        var json: [String: Any] {
            let values = groups.mapValues { g -> [String: Any] in
                ["archive": g.archive, "book": g.bkId, "ids": g.contentIds]
            }
            return ["groups": values, "query": options.query, "name": options.name,
                    "folder": options.folderId.map { NSNumber(value: $0) as Any } ?? NSNull(),
                    "mode": options.searchMode, "distance": options.nearDistance]
        }
    }
    var calls: [Call] = []
    var failNext = false
    var onInsert: ((Call) -> Void)?
    func insertResults(_ groups: [String: GroupedResult], options: ResultSaveOptions) throws {
        let call = Call(groups: groups, options: options)
        calls.append(call)
        ObservationBoundary.events.append("insert")
        onInsert?(call)
        if failNext {
            failNext = false
            let error = MemorySaveError()
            ObservationBoundary.errors.append(error.localizedDescription)
            ObservationBoundary.events.append("throw")
            throw error
        }
        ObservationBoundary.events.append("stored")
    }
}

// Receiver shell only. No original singleton registration, notifications,
// database lifetime or folder task is recreated. The serializer is verbatim.
@MainActor final class ResultsViewModel {
    static let shared = ResultsViewModel()
    let db = ResultsHandler.shared
    // __ORIGINAL_SERIALIZER__
    func getFolders() async {
        ObservationBoundary.getFoldersCalls += 1
        fatalError("Unexecuted appearance/folder-loading port")
    }
    func addRootFolder(name: String) throws { fatalError("Unexecuted create-folder port") }
    func addSubFolder(parentNode: FolderNode, name: String) throws { fatalError("Unexecuted create-subfolder port") }
}

// Original source model is retained as a reference. Only its value-facing
// query/mode/results/distance inputs are provided here; no engine, connection,
// defaults persistence or observer is constructed.
@MainActor final class SearchViewModel {
    var query = ""
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
    var results: [SearchResultItem] = []
}

// Folder presentation input port. The real original writer assigns this object
// to the real nib outline. Native selection/item lookup run on NSOutlineView.
// Original ResultsViewManager presentation/bindings are NOT tested here.
@MainActor final class ResultsViewManager: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var rows: [FolderNode] = []
    weak var outline: NSOutlineView?
    init(outlineView: NSOutlineView!) { outline = outlineView; super.init() }
    // __ORIGINAL_ERROR_CONSTANTS__
    static func showAlertCreateFolderError(subFolder: Bool = false) {
        fatalError("Unexecuted create-folder alert port")
    }
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? rows.count : 0
    }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { rows[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { false }
}

@MainActor final class ReusableFunc {
    static func showAlert(title: String, message: String, style: NSAlert.Style = .warning) {
        ObservationBoundary.alerts.append(["title": title, "message": message, "style": style.rawValue])
        ObservationBoundary.events.append("alert")
    }
    static func showProgressWindow(_ view: NSView) {
        ObservationBoundary.progressCalls += 1
        fatalError("viewDidAppear must not be invoked by this unmounted component")
    }
    static func closeProgressWindow(_ view: NSView) {
        ObservationBoundary.progressCalls += 1
        fatalError("Unexecuted appearance/progress port")
    }
}

// Only dismissal requests are recorded; the original superclass/window-close
// body is compiled but not executed. This does not assert a real popover close.
@MainActor final class CapturedResultWriter: ResultWriter {
    var dismissCount = 0
    override func dismiss(_ sender: Any?) {
        dismissCount += 1
        ObservationBoundary.events.append("dismiss")
    }
}

@MainActor enum WriterFactoryBoundary {
    static var captured: [CapturedResultWriter] = []
    static func make() -> ResultWriter {
        let writer = CapturedResultWriter(nibName: "ResultWriter", bundle: .main)
        _ = writer.view // loads the unchanged compiled nib and original viewDidLoad
        captured.append(writer)
        let outlets = writer.queryTextField != nil && writer.textField != nil &&
            writer.okButton != nil && writer.xButton != nil && writer.outlineView != nil
        ObservationBoundary.nativeSetups.append([
            "outlets": outlets,
            "original_viewDidLoad": writer.textField.focusRingType == .none && writer.resultsVM != nil,
            "dataSource": (writer.outlineView.dataSource as AnyObject?) === writer.resultsVM,
            "delegate": (writer.outlineView.delegate as AnyObject?) === writer.resultsVM,
            "button_target": (writer.okButton.target as AnyObject?) === writer,
            "button_selector": writer.okButton.action == #selector(ResultWriter.saveClicked(_:)),
            "unmounted": writer.view.window == nil && writer.outlineView.window == nil,
        ])
        return writer
    }
}

// Original producer constructs this memory presentation boundary only in the
// test copy. It records the original values and does not invoke appearance,
// NSWindow, a presentation service or a detached task.
@MainActor final class PopoverBoundary {
    var contentViewController: NSViewController?
    var behavior: NSPopover.Behavior = .applicationDefined
    func show(relativeTo: NSRect, of sender: NSView, preferredEdge: NSRectEdge) {
        ObservationBoundary.popoverRecords.append([
            "real_writer": contentViewController is CapturedResultWriter,
            "original_behavior": behavior == .semitransient,
            "original_edge": preferredEdge == .minY,
            "original_bounds": relativeTo == sender.bounds,
            "unmounted_sender": sender.window == nil,
        ])
    }
}

@MainActor final class OptionSearchVC: NSObject {
    let searchField = NSSearchField(frame: NSRect(x: 0, y: 0, width: 180, height: 24))
    // __ORIGINAL_PRODUCER_PROPERTIES__
    // __ORIGINAL_PRODUCER_ACTION__
}
'''

DRIVER = r'''
import AppKit
import Foundation
import Darwin

@main @MainActor enum ResultWriterQueryControls {
    static var checks: [[String: Any]] = []
    static func canonical(_ value: Any) -> Data {
        try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
    }
    static func check(_ name: String, _ actual: Any, _ expected: Any) {
        checks.append(["name": name, "actual": actual, "expected": expected,
                       "passed": canonical(actual) == canonical(expected)])
    }
    static let groupsA: [String: Any] = [
        "2_31": ["archive": 2, "book": 31, "ids": ["101", "102"]],
        "3_7": ["archive": 3, "book": 7, "ids": ["201"]],
    ]
    static let groupsB: [String: Any] = ["9_44": ["archive": 9, "book": 44, "ids": ["901"]]]
    static func item(_ archive: String, _ table: String, _ id: Int) -> SearchResultItem {
        SearchResultItem(archive: archive, tableName: table, bookId: id,
                         bookTitle: "Original result", page: 8, part: 2,
                         attributedText: NSAttributedString(string: "גוף النص"))
    }
    static func sourceA() -> [SearchResultItem] {
        [item("2", "b31", 101), item("2", "31", 102), item("2", "b31", 101),
         item("3", "b7", 201), item("bad", "b31", 999), item("2", "invalid", 998)]
    }
    static func sourceB() -> [SearchResultItem] { [item("9", "b44", 901)] }
    static func expected(_ query: String, _ name: String, folder: Int64? = nil,
                         mode: Int = 0, distance: Int = 10, groups: [String: Any] = groupsA) -> [String: Any] {
        ["query": query, "name": name, "folder": folder.map { NSNumber(value: $0) as Any } ?? NSNull(),
         "mode": mode, "distance": distance, "groups": groups]
    }
    static func actual(_ index: Int) -> Any {
        let calls = ResultsHandler.shared.calls
        return calls.indices.contains(index) ? calls[index].json : NSNull()
    }
    static func controller(_ query: String, results: [SearchResultItem], mode: SearchMode = .phrase,
                           distance: Int = 10) -> OptionSearchVC {
        let c = OptionSearchVC()
        c.searchField.stringValue = query
        c.searchText = query // exact original didSet updates class-wide and instance state
        c.viewModel.results = results; c.viewModel.searchMode = mode; c.viewModel.nearDistance = distance
        return c
    }
    static func writer(_ c: OptionSearchVC, name: String) -> CapturedResultWriter {
        c.saveResults(NSButton(frame: NSRect(x: 0, y: 0, width: 90, height: 24)))
        let w = WriterFactoryBoundary.captured.last!
        // Display/edited-name inputs only. Appearance is deliberately unexecuted.
        w.textField.stringValue = name
        w.queryTextField.stringValue = w.query
        return w
    }
    static func deliver(_ w: CapturedResultWriter) {
        ObservationBoundary.actionDeliveries.append(w.okButton.sendAction(w.okButton.action, to: w.okButton.target))
    }
    static func select(_ w: CapturedResultWriter, folder: FolderNode) {
        w.resultsVM.rows = [folder]
        w.outlineView.reloadData()
        w.outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        ObservationBoundary.outlineSelections.append(w.outlineView.numberOfRows == 1 &&
            w.outlineView.selectedRow == 0 && (w.outlineView.item(atRow: 0) as? FolderNode) === folder)
    }
    static func draft(_ w: CapturedResultWriter) -> [String: Any] {
        ["query": w.query, "display": w.queryTextField.stringValue, "name": w.textField.stringValue,
         "ids": w.results.map(\.bookId), "mode": w.searchMode.rawValue,
         "distance": w.searchViewModel?.nearDistance ?? 10,
         "selection": w.outlineView.selectedRow]
    }
    static func main() throws {
        _ = NSApplication.shared
        let endpoint = ResultsHandler.shared
        do {
            ObservationBoundary.resetCase()
            let a = controller("alpha captured", results: sourceA())
            _ = controller("beta elsewhere", results: sourceB())
            let w = writer(a, name: "Alpha saved")
            check("captured.producer_query", w.query, "alpha captured")
            check("captured.producer_results", w.results.map(\.bookId), [101,102,101,201,999,998])
            check("captured.producer_model", w.searchViewModel === a.viewModel, true)
            check("captured.global_before", OptionSearchVC.query, "beta elsewhere")
            let before = draft(w)
            deliver(w)
            check("captured.payload", actual(0), expected("alpha captured", "Alpha saved"))
            check("captured.dismiss", w.dismissCount, 1)
            check("captured.order", ObservationBoundary.events, ["insert","stored","dismiss"])
            check("captured.global_after", OptionSearchVC.query, "beta elsewhere")
            check("captured.draft", draft(w), before)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("שאלה נשמרת", results: sourceA())
            _ = controller("", results: [])
            let w = writer(a, name: "Hebrew saved")
            check("cleared_global.producer_query", w.query, "שאלה נשמרת")
            deliver(w)
            check("cleared_global.payload", actual(0), expected("שאלה נשמרת", "Hebrew saved"))
            check("cleared_global.dismiss", w.dismissCount, 1)
            check("cleared_global.global_after", OptionSearchVC.query, "")
            check("cleared_global.alerts", ObservationBoundary.alerts.count, 0)
        }
        do {
            ObservationBoundary.resetCase()
            let empty = controller("", results: sourceA())
            _ = controller("foreign nonempty", results: sourceB())
            let w = writer(empty, name: "Empty captured")
            let before = draft(w)
            deliver(w)
            check("empty_capture.requests", endpoint.calls.count, 0)
            check("empty_capture.dismiss", w.dismissCount, 0)
            check("empty_capture.alerts", ObservationBoundary.alerts.count, 0)
            check("empty_capture.draft", draft(w), before)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("same", results: sourceA(), mode: .contains)
            let w = writer(a, name: "Same saved")
            w.searchViewModel = nil // original nil receiver default remains ten
            deliver(w)
            check("equal.payload", actual(0), expected("same", "Same saved", mode: 1))
            check("equal.dismiss", w.dismissCount, 1)
            check("equal.global_after", OptionSearchVC.query, "same")
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("first query", results: sourceA())
            let w1 = writer(a, name: "First")
            let b = controller("second query", results: sourceB(), mode: .or, distance: 27)
            let w2 = writer(b, name: "Second")
            _ = controller("third global", results: [])
            check("two_writers.distinct", w1 !== w2, true)
            check("two_writers.queries", [w1.query,w2.query], ["first query","second query"])
            deliver(w1); deliver(w2)
            check("two_writers.first_payload", actual(0), expected("first query", "First"))
            check("two_writers.second_payload", actual(1), expected("second query", "Second", mode: 2, distance: 27, groups: groupsB))
            check("two_writers.dismissals", [w1.dismissCount,w2.dismissCount], [1,1])
            check("two_writers.global_after", OptionSearchVC.query, "third global")
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("valid", results: sourceA())
            let w = writer(a, name: " \t  ")
            let before = draft(w)
            deliver(w)
            check("invalid_name.requests", endpoint.calls.count, 0)
            check("invalid_name.dismiss", w.dismissCount, 0)
            check("invalid_name.alerts", ObservationBoundary.alerts.count, 0)
            check("invalid_name.draft", draft(w), before)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("near words", results: sourceA(), mode: .near, distance: 37)
            let w = writer(a, name: "  Named folder result \t")
            let folder = FolderNode(id: 42, name: "Selected folder")
            select(w, folder: folder)
            _ = controller("wrong folder query", results: [])
            check("folder.selection", (w.outlineView.item(atRow: w.outlineView.selectedRow) as? FolderNode)?.id ?? -1, 42)
            let before = draft(w)
            deliver(w)
            check("folder.payload", actual(0), expected("near words", "Named folder result", folder: 42, mode: 3, distance: 37))
            check("folder.draft", draft(w), before)
            check("folder.global_after", OptionSearchVC.query, "wrong folder query")
            check("folder.dismiss", w.dismissCount, 1)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("root again", results: sourceB())
            let w = writer(a, name: "Root")
            select(w, folder: FolderNode(id: 77, name: "Old selection"))
            w.outlineView.deselectAll(nil)
            check("deselected.selection", w.outlineView.selectedRow, -1)
            deliver(w)
            check("deselected.payload", actual(0), expected("root again", "Root", groups: groupsB))
            check("deselected.dismiss", w.dismissCount, 1)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("draft query", results: sourceA(), mode: .near, distance: 51)
            let w = writer(a, name: "  Retry name  ")
            select(w, folder: FolderNode(id: 71, name: "Retained folder"))
            _ = controller("foreign before failure", results: [])
            let before = draft(w)
            endpoint.failNext = true
            deliver(w)
            let payload = expected("draft query", "Retry name", folder: 71, mode: 3, distance: 51)
            check("error_retry.failed_payload", actual(0), payload)
            check("error_retry.exact_error", ObservationBoundary.errors, ["fixture insert refused"])
            check("error_retry.alerts", ObservationBoundary.alerts,
                  [["title":"errorSaveResultTitle","message":"errorSaveResultDesc","style":2]])
            check("error_retry.failed_dismiss", w.dismissCount, 0)
            check("error_retry.failed_state", draft(w), before)
            check("error_retry.failed_order", ObservationBoundary.events, ["insert","throw","alert"])
            _ = controller("foreign before retry", results: [])
            deliver(w)
            check("error_retry.retry_payload", actual(1), payload)
            check("error_retry.request_count", endpoint.calls.count, 2)
            check("error_retry.alert_count", ObservationBoundary.alerts.count, 1)
            check("error_retry.retry_dismiss", w.dismissCount, 1)
            check("error_retry.final_order", ObservationBoundary.events, ["insert","throw","alert","insert","stored","dismiss"])
            check("error_retry.final_state", draft(w), before)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("no rows", results: [])
            let w = writer(a, name: "Empty results")
            deliver(w)
            check("empty_results.payload", actual(0), expected("no rows", "Empty results", groups: [:]))
            check("empty_results.dismiss", w.dismissCount, 1)
        }
        do {
            ObservationBoundary.resetCase()
            let a = controller("entry query", results: sourceB())
            let w = writer(a, name: "Entry")
            _ = controller("foreign at entry", results: [])
            endpoint.onInsert = { _ in
                w.query = "later instance query"
                OptionSearchVC.query = "later global query"
            }
            deliver(w)
            check("reentry.payload_query", endpoint.calls.first?.options.query ?? "<missing>", "entry query")
            check("reentry.writer_query", w.query, "later instance query")
            check("reentry.global_after", OptionSearchVC.query, "later global query")
            check("reentry.stored_snapshot", actual(0), expected("entry query", "Entry", groups: groupsB))
            check("reentry.dismiss", w.dismissCount, 1)
            check("reentry.draft", [w.textField.stringValue,w.queryTextField.stringValue], ["Entry","entry query"])
            endpoint.onInsert = nil
        }
        var qualification: [[String: Any]] = []
        func q(_ name: String, _ value: Bool, _ actual: Any, _ expected: Any) {
            qualification.append(["name":name,"passed":value,"actual":actual,"expected":expected])
        }
        let setups = ObservationBoundary.nativeSetups
        q("main_thread", Thread.isMainThread, Thread.isMainThread, true)
        let nib = Bundle.main.url(forResource: "ResultWriter", withExtension: "nib") != nil
        q("original_nib_available", nib, nib, true)
        q("real_writer_factory", WriterFactoryBoundary.captured.count == 12 &&
            setups.allSatisfy { $0["original_viewDidLoad"] == true }, setups, "12 original-class/nib instances with original viewDidLoad")
        q("original_nib_outlets", setups.allSatisfy { $0["outlets"] == true && $0["dataSource"] == true && $0["delegate"] == true }, setups, "all original outlets and assigned native outline ports")
        q("native_action_delivery", ObservationBoundary.actionDeliveries.count == 13 &&
            ObservationBoundary.actionDeliveries.allSatisfy { $0 } &&
            setups.allSatisfy { $0["button_target"] == true && $0["button_selector"] == true },
            ObservationBoundary.actionDeliveries, "13 real NSButton action deliveries to original selector")
        q("native_outline_identity", ObservationBoundary.outlineSelections == [true,true,true],
            ObservationBoundary.outlineSelections, [true,true,true])
        q("all_views_unmounted", setups.allSatisfy { $0["unmounted"] == true } &&
            WriterFactoryBoundary.captured.allSatisfy { $0.view.window == nil }, setups, "all views have nil windows")
        q("appearance_tasks_not_started", ObservationBoundary.getFoldersCalls == 0 && ObservationBoundary.progressCalls == 0,
            [ObservationBoundary.getFoldersCalls,ObservationBoundary.progressCalls], [0,0])
        q("explicit_popover_boundary", ObservationBoundary.popoverRecords.count == 12 &&
            ObservationBoundary.popoverRecords.allSatisfy { $0.values.allSatisfy { $0 } },
            ObservationBoundary.popoverRecords, "12 original producer captures; memory-only presentation")
        q("no_window_or_activation", NSApp.windows.isEmpty && !NSApp.isActive,
            ["windows":NSApp.windows.count,"active":NSApp.isActive], ["windows":0,"active":false])
        let result: [String: Any] = ["product":checks,"qualification":qualification]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys]))
        FileHandle.standardOutput.write(Data([10]))
        exit(qualification.contains { ($0["passed"] as? Bool) != true } ? 2 :
             checks.contains { ($0["passed"] as? Bool) != true } ? 1 : 0)
    }
}
'''


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def original_members(root):
    # Load only the pure original function extractor. Its module/main and
    # original saved-note/SQLite test producer are never executed.
    tree = ast.parse((root / EXTRACTOR).read_text())
    fn = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "function")
    scope = {}
    exec(compile(ast.Module(body=[fn], type_ignores=[]), EXTRACTOR, "exec"), scope)
    members = []

    def get(path, marker, declaration=False):
        source = (root / path).read_text()
        result = marker if declaration else scope["function"](source, marker)
        assert source.count(result) == 1, (path, marker)
        members.append({"path":path,"marker":marker,"content":result,"bytes":len(result.encode()),
                        "sha256":sha(result.encode()),"kind":"declaration" if declaration else "member"})
        return result

    options = get(HANDLER, "struct ResultSaveOptions: Sendable")
    serializer = get(OPS, "    func saveSearchResults(results:")
    constants = [get(MANAGER, line, True) for line in [
        '    static let saveResultErrorTitle = NSLocalizedString("errorSaveResultTitle", comment: "")',
        '    static let saveResultErrorDesc = NSLocalizedString("errorSaveResultDesc", comment: "")',
    ]]
    properties = [get(PRODUCER, "    lazy var viewModel: SearchViewModel = .init()", True),
                  get(PRODUCER, "    var results: [SearchResultItem]"),
                  get(PRODUCER, "    static var query: String = .init()", True),
                  get(PRODUCER, "    var searchText: String = .init()")]
    action = get(PRODUCER, "    @IBAction func saveResults(_ sender: NSButton)")
    substitutions = [("let sr = ResultWriter()", "let sr = WriterFactoryBoundary.make()"),
                     ("let popover = NSPopover()", "let popover = PopoverBoundary()")]
    instrumented = action
    for before, after in substitutions:
        assert instrumented.count(before) == 1 and after not in instrumented
        instrumented = instrumented.replace(before, after)
    inverse = instrumented
    for before, after in reversed(substitutions):
        inverse = inverse.replace(after, before)
    assert inverse == action
    generated = PORTS
    for token, value in {
        "// __ORIGINAL_OPTIONS__": options,
        "// __ORIGINAL_SERIALIZER__": serializer,
        "// __ORIGINAL_ERROR_CONSTANTS__": "\n".join(constants),
        "// __ORIGINAL_PRODUCER_PROPERTIES__": "\n\n".join(properties),
        "// __ORIGINAL_PRODUCER_ACTION__": instrumented,
    }.items():
        assert generated.count(token) == 1
        generated = generated.replace(token, value)
    return generated, members, {"substitutions":substitutions,"original_sha256":sha(action.encode()),
        "instrumented_sha256":sha(instrumented.encode()),"exact_inverse":True,
        "boundary":"Two producer factories only; original assignments/order/body unchanged, whole ResultWriter unchanged."}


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
    return {"kind":kind,"argv":command,"exit":code,"seconds":time.monotonic()-start,
            "timeout":expired,"timeout_seconds":timeout,"launch_error":launch_error,
            "stdout_sha256":sha(stdout),"stderr_sha256":sha(stderr),
            "stdout_bytes":len(stdout),"stderr_bytes":len(stderr)}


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
        parser.error("--swiftc and --sdk required for execution")
    root, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    manifest = {"schema":"otz-result-writer-query-inputs/1","source_ref":args.source_ref,
                "whole_originals":WHOLE,"references":REFERENCES,"inputs":[],
                "generated":[],"compiler_inputs":[],"resource_outputs":[]}
    commands, errors, cases = [], [], None
    compile_exit = runtime_exit = None
    generated_paths = []
    try:
        for path in WHOLE + REFERENCES:
            raw = (root/path).read_bytes()
            target = out/"inputs"/path
            target.parent.mkdir(parents=True, exist_ok=True); target.write_bytes(raw)
            manifest["inputs"].append({"path":path,"origin":str(root/path),"bytes":len(raw),
                "sha256":sha(raw),"blob":blob(raw),"role":"whole-original-compiled" if path in WHOLE else "resource" if path == NIB else "original-member-or-read-only-reference"})
        raw = pathlib.Path(__file__).read_bytes()
        p = out/"inputs"/RUNNER; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(raw)
        manifest["inputs"].append({"path":RUNNER,"origin":str(pathlib.Path(__file__).resolve()),"bytes":len(raw),
            "sha256":sha(raw),"blob":blob(raw),"role":"frozen-runner"})
        generated, members, inverse = original_members(out/"inputs")
        (out/"OriginalComponent.swift").write_text(generated)
        (out/"Controls.swift").write_text(DRIVER)
        for name, value in [("ORIGINAL-MEMBERS.json",members),("PRODUCER-INVERSE.json",inverse),
                            ("EXPECTED-INVENTORY.json",{"product":PRODUCT_NAMES,"qualification":QUALIFICATION_NAMES})]:
            (out/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+"\n")
        generated_paths = [out/"OriginalComponent.swift",out/"Controls.swift"]
        if not args.prepare_only:
            bundle = out/"ResultWriterQueryComponent.app"
            macos = bundle/"Contents/MacOS"; resources = bundle/"Contents/Resources"
            macos.mkdir(parents=True); resources.mkdir(parents=True)
            (bundle/"Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier":"org.otzaria.component.result-writer-query",
                "CFBundleName":"ResultWriterQueryComponent","CFBundleExecutable":"controls",
                "CFBundlePackageType":"APPL","LSUIElement":True,"CFBundleDevelopmentRegion":"en",
            },sort_keys=True))
            record = run_recorded("nib",["xcrun","ibtool","--compile",str(resources/"ResultWriter.nib"),str(out/"inputs"/NIB)],out,30)
            commands.append(record)
            if record["exit"] != 0: raise RuntimeError("Original nib compilation failed; no product result")
            inputs = [str(out/"inputs"/p) for p in WHOLE]+[str(p) for p in generated_paths]
            manifest["compiler_inputs"] = inputs
            command = [args.swiftc,"-j","1","-parse-as-library","-swift-version","6",
                "-strict-concurrency=complete","-module-name","Maktabah","-sdk",args.sdk,
                "-target","arm64-apple-macos15.0","-module-cache-path",str(out/"module-cache"),
                *inputs,"-o",str(macos/"controls")]
            record = run_recorded("compile",command,out,90);commands.append(record);compile_exit=record["exit"]
            if compile_exit == 0:
                record = run_recorded("runtime",[str(macos/"controls")],out,20)
                commands.append(record);runtime_exit=record["exit"]
                if record["timeout"] or record["launch_error"]: errors.append("Runtime timeout/launch failure; partial diagnostics retained")
                try:
                    cases=json.loads((out/"runtime.stdout").read_bytes())
                    (out/"CASES.json").write_text(json.dumps(cases,ensure_ascii=False,indent=2)+"\n")
                    for key,expected in [("product",PRODUCT_NAMES),("qualification",QUALIFICATION_NAMES)]:
                        rows=cases[key]
                        if [r["name"] for r in rows] != expected: errors.append("Actual "+key+" inventory mismatch")
                        if any(type(r.get("passed")) is not bool for r in rows): errors.append("Invalid "+key+" verdict")
                        for row in rows:
                            if row["passed"] != (row["actual"] == row["expected"]) and key == "product":
                                errors.append("Product Boolean differs from actual/expected equality: "+row["name"])
                    bad=any(not r["passed"] for r in cases["product"])
                    setup=any(not r["passed"] for r in cases["qualification"])
                    if runtime_exit != (2 if setup else 1 if bad else 0): errors.append("Runtime exit/verdict mismatch")
                except Exception as e: errors.append("Missing/invalid CASES: "+repr(e))
            else: errors.append("Original component compile failed; no qualified product RED")
            for p in sorted(resources.rglob("*")):
                if p.is_file():
                    raw=p.read_bytes();manifest["resource_outputs"].append({"path":str(p.relative_to(resources)),"bytes":len(raw),"sha256":sha(raw)})
        for p in generated_paths:
            raw=p.read_bytes();manifest["generated"].append({"path":str(p.relative_to(out)),"bytes":len(raw),"sha256":sha(raw),"blob":blob(raw)})
    except Exception as e: errors.append(repr(e))
    unchanged=all(pathlib.Path(r["origin"]).is_file() and sha(pathlib.Path(r["origin"]).read_bytes())==r["sha256"] for r in manifest["inputs"])
    if not unchanged: errors.append("Source/runner input changed during phase")
    count=lambda group,value:sum(r["passed"] is value for r in (cases or {}).get(group,[]))
    qualified=not errors and compile_exit==0 and cases is not None and count("qualification",False)==0
    code=0 if args.prepare_only and not errors else 0 if qualified and runtime_exit==0 else 1
    result={"schema":"otz-result-writer-query-result/1","started_at":started,
        "finished_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "host":platform.node(),"platform":platform.platform(),"prepare_only":args.prepare_only,
        "source_ref":args.source_ref,"qualified":qualified,"errors":errors,
        "product_pass":count("product",True),"product_fail":count("product",False),
        "qualification_pass":count("qualification",True),"qualification_fail":count("qualification",False),
        "compile_exit":compile_exit,"runtime_exit":runtime_exit,"runner_exit":code,"inputs_unchanged":unchanged}
    for name,value in [("INPUTS.json",manifest),("COMMANDS.json",commands),("RESULT.json",result)]:
        (out/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(result,ensure_ascii=False))
    return code


if __name__ == "__main__":
    sys.exit(main())
