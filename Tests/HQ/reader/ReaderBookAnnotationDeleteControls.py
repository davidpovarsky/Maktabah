#!/usr/bin/env python3
"""Original book-editor deletion callback and its real synchronous contract.

Compile two complete original value-model files and exact members from the
book view, its actual parent mount, Reader deletion, Sheet deletion/alert and
the original local-editor error enum. The class shells, in-memory throwing
Store, reload/refresh, UIKit feedback and Sheet state/dismissal are explicit
ports. This does not mount SwiftUI/UIKit, execute the DB/CloudKit/native editor
lifetime, or run the App/SDK. Original context-menu/helper behavior is retained.

The only executable-source observation wraps the original two Task expressions
to retain their actual handles, with an exact inverse recorded for each member.
The driver is MainActor-isolated, observes synchronous order before yielding,
then awaits every Task.value. No sleep, substituted scheduler or old PR112
campaign is executed. The accepted PR112 test is a source reference only.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import runpy
import subprocess
import sys
import time

BOOK = "Source/Features/Reader/iOS/Toolbar/iOSBookAnnotationsView.swift"
SHEET = "Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift"
PARENT = "Source/Features/Reader/iOS/iOSReaderView.swift"
READER = "Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift"
ERROR = "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift"
REFRESH = "Source/ChavrusaText/Annotations/ReaderAnnotationRefreshCoordinator.swift"
STORE = "Source/Features/Annotations/Database/AnnotationStore.swift"
MODELS = ["Source/Features/Annotations/Models/Annotation.swift",
          "Source/LibraryBackend/LibraryBackendModels.swift"]
EXTRACTOR = "Tests/HQ/miniapps/run_saved_note_presentation_checks.py"
PR112 = "Tests/HQ/annotations/AnnotationListDeleteErrorControls.py"
GUIDANCE = "PROJECT_AGENT_GUIDANCE.md"
RUNNER = "Tests/HQ/reader/ReaderBookAnnotationDeleteControls.py"
INPUTS = [BOOK, SHEET, PARENT, READER, ERROR, REFRESH, STORE, *MODELS, EXTRACTOR, PR112, GUIDANCE]

EXPECTED = [
    "direct_refusal.error_code", "direct_refusal.error_message",
    "direct_refusal.immediate_request", "direct_refusal.immediate_no_success",
    "direct_refusal.immediate_no_reload", "direct_refusal.immediate_no_refresh",
    "direct_refusal.immediate_feedback", "direct_refusal.immediate_order",
    "direct_refusal.settled_request_once", "direct_refusal.settled_no_success",
    "direct_refusal.settled_no_reload", "direct_refusal.settled_no_refresh",
    "direct_refusal.settled_feedback_once", "direct_refusal.settled_order",
    "sheet_refusal.immediate_open", "sheet_refusal.immediate_error",
    "sheet_refusal.immediate_draft", "sheet_refusal.immediate_request",
    "sheet_refusal.immediate_no_success", "sheet_refusal.immediate_no_reload",
    "sheet_refusal.immediate_no_refresh", "sheet_refusal.immediate_feedback",
    "sheet_refusal.immediate_notifications", "sheet_refusal.immediate_order",
    "sheet_refusal.settled_open", "sheet_refusal.settled_error",
    "sheet_refusal.settled_draft", "sheet_refusal.settled_order",
    "retry.first_open", "retry.first_error", "retry.first_draft", "retry.first_request",
    "retry.alert_clears_error", "retry.dismiss_once", "retry.requests_twice",
    "retry.success_once", "retry.reload_once", "retry.refresh_once", "retry.feedback",
    "retry.final_draft", "retry.final_error_nil", "retry.notifications", "retry.order",
    "success.immediate_full_id", "success.immediate_return", "success.immediate_reload",
    "success.immediate_refresh", "success.immediate_warning", "success.immediate_dismiss",
    "success.immediate_order", "success.immediate_no_error", "success.immediate_draft",
    "success.settled_request_once", "success.settled_dismiss_once", "success.settled_order",
    "missing_direct.original_error_case", "missing_direct.immediate_feedback",
    "missing_direct.no_request", "missing_direct.no_reload", "missing_direct.no_refresh",
    "missing_direct.settled_feedback",
    "missing_sheet.immediate_open", "missing_sheet.immediate_error_present",
    "missing_sheet.immediate_draft", "missing_sheet.immediate_feedback",
    "missing_sheet.immediate_notifications", "missing_sheet.immediate_order",
    "missing_sheet.no_request", "missing_sheet.no_reload", "missing_sheet.no_refresh",
    "missing_sheet.settled_open", "missing_sheet.settled_feedback",
    "independent.first_error", "independent.first_open", "independent.second_no_error",
    "independent.second_dismissed", "independent.first_draft", "independent.second_draft",
    "independent.requests", "independent.only_second_success", "independent.reload_once",
    "independent.refresh_once", "independent.feedback", "independent.order",
]
for _kind in ("success", "refusal", "nil"):
    EXPECTED += [f"context_{_kind}.{name}" for name in (
        "request", "success", "reload", "refresh", "feedback", "order", "actual_task_joined")]
QUALIFICATION_NAMES = [
    "main_actor_on_main_thread", "configured_memory_ports_only", "all_task_handles_joined",
    "no_pending_task_handles", "three_original_context_tasks_observed",
    "task_observation_errors_empty", "all_ten_scenarios_executed", "fixed_unique_product_inventory",
]

BOUNDARIES = r'''
import Foundation

struct RefusedDeletion: LocalizedError, Equatable {
    let code: Int
    let message: String
    var errorDescription: String? { message }
}

@MainActor final class EventTape {
    var events: [String] = []
}

// Passive ownership of the ORIGINAL Task handles. There is no replacement Task.
@MainActor enum FixtureTasks {
    static var pending: [(String, Task<Void, Never>)] = []
    static var launched: [String] = []
    static var joined: [String] = []
    static var errors: [String] = []
    static func observe(_ task: Task<Void, Never>, source: String) {
        pending.append((source, task)); launched.append(source)
    }
    static func drain() async {
        let handles = pending
        pending.removeAll()
        for (source, handle) in handles {
            await handle.value
            joined.append(source)
        }
        if !pending.isEmpty { errors.append("Unexpected descendant Task added during original helper execution") }
    }
}

enum StoreOutcome { case success; case failure(RefusedDeletion) }

// In-memory throwing boundary only; original repository/database is NOT run.
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    var outcomes: [StoreOutcome] = []
    var requests: [Int64] = []
    var returned: [Int64] = []
    var feedback: [String] = []
    var reloads = 0
    var refreshes = 0
    var tape = EventTape()
    var portErrors: [String] = []
    func configure(_ outcomes: [StoreOutcome], tape: EventTape) {
        if !FixtureTasks.pending.isEmpty { portErrors.append("Reconfigured before original tasks were drained") }
        self.outcomes = outcomes; self.tape = tape
        requests = []; returned = []; feedback = []; reloads = 0; refreshes = 0
    }
    func deleteAnnotation(id: Int64) throws {
        requests.append(id); tape.events.append("store.request:\(id)")
        guard !outcomes.isEmpty else {
            portErrors.append("Unconfigured Store request: \(id)")
            throw RefusedDeletion(code: -1, message: "Unconfigured fixture Store")
        }
        switch outcomes.removeFirst() {
        case .success:
            returned.append(id); tape.events.append("store.return:\(id)")
        case .failure(let error):
            tape.events.append("store.throw:\(id)"); throw error
        }
    }
    func qualifyConsumedOutcome() {
        if !outcomes.isEmpty { portErrors.append("Configured Store outcomes were not consumed after Task.value") }
    }
}

// Exact Reader deletion member executes below; reload/notification endpoints are
// memory records, not original DB reload or NotificationCenter observer effects.
@MainActor final class ReaderViewModel {
    let annotationStore = AnnotationStore.shared
    func loadAnnotations() {
        annotationStore.reloads += 1
        annotationStore.tape.events.append("reader.reload")
    }
// __ORIGINAL_READER_DELETE__
}

@MainActor final class ReaderAnnotationRefreshCoordinator {
    static let shared = ReaderAnnotationRefreshCoordinator()
    func notifyAnnotationMutated() {
        AnnotationStore.shared.refreshes += 1
        AnnotationStore.shared.tape.events.append("reader.refresh")
    }
}

// Records original requested UIKit feedback; no actual UIKit haptic occurs.
@MainActor struct UINotificationFeedbackGenerator {
    enum FeedbackType: String { case warning, success, error }
    func notificationOccurred(_ type: FeedbackType) {
        AnnotationStore.shared.feedback.append(type.rawValue)
        AnnotationStore.shared.tape.events.append("feedback.\(type.rawValue)")
    }
}

struct DraftSnapshot: Equatable {
    let annotation: Annotation
    let noteBytes: [UInt8]
    let colorBytes: [UInt8]
    let underline: Bool
    let tagBytes: [UInt8]
    let originalNoteBytes: [UInt8]
    let originalUUIDBytes: [UInt8]
}

// Unmounted receiver for exact Sheet action/alert members, not SwiftUI State,
// Environment, native custody, actual window dismissal or native notifications.
@MainActor final class OriginalSheetFixture {
    var annotation: Annotation
// __ORIGINAL_SHEET_ON_DELETE_DECLARATION__
    var operationErrorMessage: String?
    var noteText: String
    var selectedColorHex = "#137abc"
    var isUnderline = true
    var tagsText = "טיוטה, draft, אָ"
    var dismissals = 0
    var nativeNotifications = 0
    let name: String
    let tape: EventTape
    init(annotation: Annotation, name: String, tape: EventTape,
         onDelete: @escaping (Int64) throws -> Void) {
        self.annotation = annotation; self.name = name; self.tape = tape; self.onDelete = onDelete
        noteText = "Unsaved draft / טיוטה 📝 " + name
    }
    func snapshot() -> DraftSnapshot {
        .init(annotation: annotation, noteBytes: Array(noteText.utf8),
              colorBytes: Array(selectedColorHex.utf8), underline: isUnderline,
              tagBytes: Array(tagsText.utf8), originalNoteBytes: Array((annotation.note ?? "").utf8),
              originalUUIDBytes: Array((annotation.ckRecordId ?? "").utf8))
    }
    func nativeEditorStateWillChange() {
        nativeNotifications += 1; tape.events.append("native:\(name)")
    }
    func dismiss() { dismissals += 1; tape.events.append("dismiss:\(name)") }
}
'''

ORIGINAL = r'''
import Foundation

// Exact original enum only; unrelated local-editor/SDK lifetimes are not compiled.
// __ORIGINAL_ERROR_ENUM__

@MainActor func originalParentDeleteCallback(viewModel: ReaderViewModel) -> (Annotation) throws -> Void {
    return __ORIGINAL_PARENT_CALLBACK__
}

// Only receiver shell and public fixture entry points are test code.
@MainActor struct OriginalBookFixture {
// __ORIGINAL_BOOK_ON_DELETE_DECLARATION__
    init(onDelete: ((Annotation) throws -> Void)?) { self.onDelete = onDelete }
    func originalEditorCallback(ann: Annotation) -> (Int64) throws -> Void {
        return __ORIGINAL_EDITOR_CALLBACK__
    }
    func originalContextAction(ann: Annotation) {
// __ORIGINAL_CONTEXT_ACTION_BODY__
    }
// __ORIGINAL_BOOK_DELETE_HELPER__
}

extension OriginalSheetFixture {
// __ORIGINAL_SHEET_DELETE__
    func invokeDelete(_ id: Int64) { deleteAnnotation(id) }
    func invokeAlertOK() {
// __ORIGINAL_ALERT_OK_BODY__
    }
}
'''

DRIVER = r'''
import Foundation

@main @MainActor enum ReaderBookAnnotationDeleteChecks {
    static var rows: [[String: Any]] = []
    static var scenarios: [String] = []
    // The actor-isolated synchronous witness keeps Foundation's thread query
    // out of an async function without changing actor or scheduling behavior.
    static func mainThreadWitness() -> Bool { Thread.isMainThread }
    static func check(_ name: String, _ actual: Any, _ expected: Any) {
        let a = try! JSONSerialization.data(withJSONObject: actual, options: [.sortedKeys, .fragmentsAllowed])
        let b = try! JSONSerialization.data(withJSONObject: expected, options: [.sortedKeys, .fragmentsAllowed])
        rows.append(["name": name, "actual": actual, "expected": expected, "passed": a == b])
    }
    static func value(_ id: Int64, _ name: String) -> Annotation {
        Annotation(id: id, bkId: 17, contentId: 83,
                   range: NSRange(location: 2, length: 3), rangeDiacritics: NSRange(location: 2, length: 5),
                   colorHex: "#112233", type: .underline, note: "Stored note \(name) / אָ",
                   createdAt: 123456, context: "מקור", page: 4, part: 2, pageArb: "ד", partArb: "ב",
                   tags: ["old", "ישן"], ckRecordId: "opaque/\(name)/אָ", lastModified: 123457,
                   backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
                                               position: .canonicalRef("Genesis 1:2")))
    }
    static func book(_ connected: Bool = true) -> OriginalBookFixture {
        OriginalBookFixture(onDelete: connected ? originalParentDeleteCallback(viewModel: ReaderViewModel()) : nil)
    }
    static func sheet(_ id: Int64, _ name: String, _ tape: EventTape,
                      connected: Bool = true) -> OriginalSheetFixture {
        let ann = value(id, name)
        return OriginalSheetFixture(annotation: ann, name: name, tape: tape,
                                    onDelete: book(connected).originalEditorCallback(ann: ann))
    }
    static func settled() async {
        await FixtureTasks.drain()
        AnnotationStore.shared.qualifyConsumedOutcome()
    }
    static func context(_ kind: String, id: Int64, connected: Bool, outcomes: [StoreOutcome],
                        request: [Int64], returned: [Int64], reload: Int, feedback: [String],
                        order: [String]) async {
        scenarios.append("context_" + kind)
        let store = AnnotationStore.shared; let tape = EventTape(); store.configure(outcomes, tape: tape)
        let before = FixtureTasks.joined.filter { $0 == "context-menu" }.count
        book(connected).originalContextAction(ann: value(id, "context-" + kind))
        await settled()
        let prefix = "context_" + kind + "."
        check(prefix + "request", store.requests, request)
        check(prefix + "success", store.returned, returned)
        check(prefix + "reload", store.reloads, reload)
        check(prefix + "refresh", store.refreshes, reload)
        check(prefix + "feedback", store.feedback, feedback)
        check(prefix + "order", tape.events, order)
        check(prefix + "actual_task_joined", FixtureTasks.joined.filter { $0 == "context-menu" }.count - before, 1)
    }
    static func main() async throws {
        let store = AnnotationStore.shared
        let refusal = RefusedDeletion(code: 73, message: "המחיקה נדחתה: אָ / 📝 / library closed")
        do {
            scenarios.append("direct_refusal")
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let callback = book().originalEditorCallback(ann: value(42, "direct"))
            var caught: Error?
            do { try callback(42) } catch { caught = error }
            let order = ["store.request:42", "store.throw:42", "feedback.error"]
            check("direct_refusal.error_code", (caught as? RefusedDeletion)?.code ?? -999, 73)
            check("direct_refusal.error_message", caught?.localizedDescription ?? "<nil>", refusal.message)
            check("direct_refusal.immediate_request", store.requests, [Int64(42)])
            check("direct_refusal.immediate_no_success", store.returned, [Int64]())
            check("direct_refusal.immediate_no_reload", store.reloads, 0)
            check("direct_refusal.immediate_no_refresh", store.refreshes, 0)
            check("direct_refusal.immediate_feedback", store.feedback, ["error"])
            check("direct_refusal.immediate_order", tape.events, order)
            await settled()
            check("direct_refusal.settled_request_once", store.requests, [Int64(42)])
            check("direct_refusal.settled_no_success", store.returned, [Int64]())
            check("direct_refusal.settled_no_reload", store.reloads, 0)
            check("direct_refusal.settled_no_refresh", store.refreshes, 0)
            check("direct_refusal.settled_feedback_once", store.feedback, ["error"])
            check("direct_refusal.settled_order", tape.events, order)
        }
        do {
            scenarios.append("sheet_refusal")
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let editor = sheet(51, "single", tape); let draft = editor.snapshot()
            editor.invokeDelete(51)
            let order = ["native:single", "store.request:51", "store.throw:51", "feedback.error", "native:single"]
            check("sheet_refusal.immediate_open", editor.dismissals, 0)
            check("sheet_refusal.immediate_error", editor.operationErrorMessage ?? "<nil>", refusal.message)
            check("sheet_refusal.immediate_draft", editor.snapshot() == draft, true)
            check("sheet_refusal.immediate_request", store.requests, [Int64(51)])
            check("sheet_refusal.immediate_no_success", store.returned, [Int64]())
            check("sheet_refusal.immediate_no_reload", store.reloads, 0)
            check("sheet_refusal.immediate_no_refresh", store.refreshes, 0)
            check("sheet_refusal.immediate_feedback", store.feedback, ["error"])
            check("sheet_refusal.immediate_notifications", editor.nativeNotifications, 2)
            check("sheet_refusal.immediate_order", tape.events, order)
            await settled()
            check("sheet_refusal.settled_open", editor.dismissals, 0)
            check("sheet_refusal.settled_error", editor.operationErrorMessage ?? "<nil>", refusal.message)
            check("sheet_refusal.settled_draft", editor.snapshot() == draft, true)
            check("sheet_refusal.settled_order", tape.events, order)
        }
        do {
            scenarios.append("retry")
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let editor = sheet(62, "retry", tape); let draft = editor.snapshot()
            editor.invokeDelete(62); await settled()
            check("retry.first_open", editor.dismissals, 0)
            check("retry.first_error", editor.operationErrorMessage ?? "<nil>", refusal.message)
            check("retry.first_draft", editor.snapshot() == draft, true)
            check("retry.first_request", store.requests, [Int64(62)])
            editor.invokeAlertOK()
            check("retry.alert_clears_error", editor.operationErrorMessage == nil, true)
            store.outcomes = [.success]
            editor.invokeDelete(62); await settled()
            check("retry.dismiss_once", editor.dismissals, 1)
            check("retry.requests_twice", store.requests, [Int64(62), 62])
            check("retry.success_once", store.returned, [Int64(62)])
            check("retry.reload_once", store.reloads, 1)
            check("retry.refresh_once", store.refreshes, 1)
            check("retry.feedback", store.feedback, ["error", "warning"])
            check("retry.final_draft", editor.snapshot() == draft, true)
            check("retry.final_error_nil", editor.operationErrorMessage == nil, true)
            check("retry.notifications", editor.nativeNotifications, 5)
            check("retry.order", tape.events, ["native:retry", "store.request:62", "store.throw:62", "feedback.error", "native:retry",
                  "native:retry", "native:retry", "store.request:62", "store.return:62", "reader.reload", "reader.refresh",
                  "feedback.warning", "native:retry", "dismiss:retry"])
        }
        do {
            scenarios.append("success")
            let tape = EventTape(); store.configure([.success], tape: tape)
            let id = Int64.max; let editor = sheet(id, "success", tape); let draft = editor.snapshot()
            editor.invokeDelete(id)
            let order = ["native:success", "store.request:9223372036854775807", "store.return:9223372036854775807",
                         "reader.reload", "reader.refresh", "feedback.warning", "native:success", "dismiss:success"]
            check("success.immediate_full_id", store.requests, [Int64.max])
            check("success.immediate_return", store.returned, [Int64.max])
            check("success.immediate_reload", store.reloads, 1)
            check("success.immediate_refresh", store.refreshes, 1)
            check("success.immediate_warning", store.feedback, ["warning"])
            check("success.immediate_dismiss", editor.dismissals, 1)
            check("success.immediate_order", tape.events, order)
            check("success.immediate_no_error", editor.operationErrorMessage == nil, true)
            check("success.immediate_draft", editor.snapshot() == draft, true)
            await settled()
            check("success.settled_request_once", store.requests, [Int64.max])
            check("success.settled_dismiss_once", editor.dismissals, 1)
            check("success.settled_order", tape.events, order)
        }
        do {
            scenarios.append("missing_direct")
            let tape = EventTape(); store.configure([], tape: tape)
            let callback = book(false).originalEditorCallback(ann: value(71, "missing-direct"))
            var caught: Error?
            do { try callback(71) } catch { caught = error }
            check("missing_direct.original_error_case", (caught as? AnnotationLocalEditorError) == .noConnection, true)
            check("missing_direct.immediate_feedback", store.feedback, ["error"])
            check("missing_direct.no_request", store.requests, [Int64]())
            check("missing_direct.no_reload", store.reloads, 0)
            check("missing_direct.no_refresh", store.refreshes, 0)
            await settled()
            check("missing_direct.settled_feedback", store.feedback, ["error"])
        }
        do {
            scenarios.append("missing_sheet")
            let tape = EventTape(); store.configure([], tape: tape)
            let editor = sheet(72, "missing", tape, connected: false); let draft = editor.snapshot()
            editor.invokeDelete(72)
            check("missing_sheet.immediate_open", editor.dismissals, 0)
            check("missing_sheet.immediate_error_present", editor.operationErrorMessage?.isEmpty == false, true)
            check("missing_sheet.immediate_draft", editor.snapshot() == draft, true)
            check("missing_sheet.immediate_feedback", store.feedback, ["error"])
            check("missing_sheet.immediate_notifications", editor.nativeNotifications, 2)
            check("missing_sheet.immediate_order", tape.events, ["native:missing", "feedback.error", "native:missing"])
            check("missing_sheet.no_request", store.requests, [Int64]())
            check("missing_sheet.no_reload", store.reloads, 0)
            check("missing_sheet.no_refresh", store.refreshes, 0)
            await settled()
            check("missing_sheet.settled_open", editor.dismissals, 0)
            check("missing_sheet.settled_feedback", store.feedback, ["error"])
        }
        do {
            scenarios.append("independent")
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let a = sheet(84, "A", tape); let b = sheet(95, "B", tape)
            let draftA = a.snapshot(); let draftB = b.snapshot()
            a.invokeDelete(84); await settled()
            store.outcomes = [.success]
            b.invokeDelete(95); await settled()
            check("independent.first_error", a.operationErrorMessage ?? "<nil>", refusal.message)
            check("independent.first_open", a.dismissals, 0)
            check("independent.second_no_error", b.operationErrorMessage == nil, true)
            check("independent.second_dismissed", b.dismissals, 1)
            check("independent.first_draft", a.snapshot() == draftA, true)
            check("independent.second_draft", b.snapshot() == draftB, true)
            check("independent.requests", store.requests, [Int64(84), 95])
            check("independent.only_second_success", store.returned, [Int64(95)])
            check("independent.reload_once", store.reloads, 1)
            check("independent.refresh_once", store.refreshes, 1)
            check("independent.feedback", store.feedback, ["error", "warning"])
            check("independent.order", tape.events, ["native:A", "store.request:84", "store.throw:84", "feedback.error", "native:A",
                  "native:B", "store.request:95", "store.return:95", "reader.reload", "reader.refresh", "feedback.warning", "native:B", "dismiss:B"])
        }
        await context("success", id: 901, connected: true, outcomes: [.success],
                      request: [901], returned: [901], reload: 1, feedback: ["warning"],
                      order: ["store.request:901", "store.return:901", "reader.reload", "reader.refresh", "feedback.warning"])
        await context("refusal", id: 902, connected: true, outcomes: [.failure(refusal)],
                      request: [902], returned: [], reload: 0, feedback: ["error"],
                      order: ["store.request:902", "store.throw:902", "feedback.error"])
        await context("nil", id: 903, connected: false, outcomes: [],
                      request: [], returned: [], reload: 0, feedback: ["warning"], order: ["feedback.warning"])

        let names = rows.compactMap { $0["name"] as? String }
        let expected: [String] = __EXPECTED_NAMES__
        let onMainThread = mainThreadWitness()
        let qualification: [[String: Any]] = [
            ["name": "main_actor_on_main_thread", "actual": onMainThread, "expected": true, "passed": onMainThread],
            ["name": "configured_memory_ports_only", "actual": store.portErrors, "expected": [String](), "passed": store.portErrors.isEmpty],
            ["name": "all_task_handles_joined", "actual": FixtureTasks.launched == FixtureTasks.joined, "expected": true, "passed": FixtureTasks.launched == FixtureTasks.joined],
            ["name": "no_pending_task_handles", "actual": FixtureTasks.pending.count, "expected": 0, "passed": FixtureTasks.pending.isEmpty],
            ["name": "three_original_context_tasks_observed", "actual": FixtureTasks.joined.filter { $0 == "context-menu" }.count, "expected": 3,
             "passed": FixtureTasks.joined.filter { $0 == "context-menu" }.count == 3],
            ["name": "task_observation_errors_empty", "actual": FixtureTasks.errors, "expected": [String](), "passed": FixtureTasks.errors.isEmpty],
            ["name": "all_ten_scenarios_executed", "actual": scenarios, "expected": ["direct_refusal", "sheet_refusal", "retry", "success", "missing_direct", "missing_sheet", "independent", "context_success", "context_refusal", "context_nil"],
             "passed": scenarios == ["direct_refusal", "sheet_refusal", "retry", "success", "missing_direct", "missing_sheet", "independent", "context_success", "context_refusal", "context_nil"]],
            ["name": "fixed_unique_product_inventory", "actual": names == expected && Set(names).count == names.count, "expected": true,
             "passed": names == expected && Set(names).count == names.count],
        ]
        let failed = rows.filter { $0["passed"] as? Bool != true }.count
        let setupErrors = store.portErrors + FixtureTasks.errors
        let report: [String: Any] = ["schema": "otz-reader-book-delete-cases/1", "checks": rows,
            "passed": rows.count - failed, "failed": failed, "qualification": qualification,
            "setup_errors": setupErrors, "scenarios": scenarios,
            "task_observation": ["launched": FixtureTasks.launched, "joined": FixtureTasks.joined,
                                 "pending": FixtureTasks.pending.count]]
        let output = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("CASES.json")
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: output)
        let setupPassed = qualification.filter { $0["passed"] as? Bool == true }.count
        print("PRODUCT \(rows.count - failed) PASS / \(failed) FAIL; SETUP \(setupPassed)/\(qualification.count)")
        if !setupErrors.isEmpty || qualification.contains(where: { $0["passed"] as? Bool != true }) { exit(2) }
        if failed != 0 { exit(1) }
    }
}
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def same_json(a, b):
    return json.dumps(a, ensure_ascii=False, sort_keys=True, separators=(",", ":")) == json.dumps(b, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve(); out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    report = {"schema": "otz-reader-book-delete-result/1", "source_ref": args.source_ref,
              "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "prepare_only": args.prepare_only, "product_passed": 0, "product_failed": 0,
              "qualification_passed": 0, "qualification_failed": 0, "compile_exit": None,
              "run_exit": None, "setup_errors": [], "behavior_qualified": False, "steps": []}
    manifest = {"schema": "otz-reader-book-delete-inputs/1", "source_ref": args.source_ref,
                "inputs": [], "extractions": [], "transformations": [], "generated": [],
                "boundaries": __doc__, "debug": "DEBUG undefined; original debug-only file log branches are not executed."}

    def step(name, argv, timeout):
        t = time.monotonic()
        try:
            result = subprocess.run(argv, capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired as error:
            stdout, stderr = error.stdout or b"", error.stderr or b""
            (out / (name + ".stdout")).write_bytes(stdout)
            (out / (name + ".stderr")).write_bytes(stderr)
            report["steps"].append({"name": name, "argv": argv, "timeout_seconds": timeout,
                                    "timed_out": True, "stdout_sha256": digest(stdout),
                                    "stderr_sha256": digest(stderr), "seconds": time.monotonic() - t})
            raise
        (out / (name + ".stdout")).write_bytes(result.stdout)
        (out / (name + ".stderr")).write_bytes(result.stderr)
        report["steps"].append({"name": name, "argv": argv, "timeout_seconds": timeout,
                                "timed_out": False, "exit": result.returncode,
                                "stdout_sha256": digest(result.stdout), "stderr_sha256": digest(result.stderr),
                                "seconds": time.monotonic() - t})
        return result

    try:
        sources = {}
        for path in INPUTS:
            raw = (root / path).read_bytes()
            snapshot = out / "inputs" / path; snapshot.parent.mkdir(parents=True, exist_ok=True); snapshot.write_bytes(raw)
            sources[path] = raw.decode()
            manifest["inputs"].append({"path": path, "origin": str(root / path), "snapshot": str(snapshot.relative_to(out)),
                "bytes": len(raw), "sha256": digest(raw), "git_blob": blob(raw),
                "role": "whole_compiled_model" if path in MODELS else "original_extractor" if path == EXTRACTOR else
                        "contract_reference_only" if path in (STORE, REFRESH, PR112, GUIDANCE) else "member_source"})
        raw_runner = pathlib.Path(__file__).read_bytes()
        snapshot = out / "inputs" / RUNNER; snapshot.parent.mkdir(parents=True, exist_ok=True); snapshot.write_bytes(raw_runner)
        manifest["inputs"].append({"path": RUNNER, "origin": str(pathlib.Path(__file__).resolve()),
            "snapshot": str(snapshot.relative_to(out)), "bytes": len(raw_runner), "sha256": digest(raw_runner),
            "git_blob": blob(raw_runner), "role": "runner"})
        extract = runpy.run_path(str(out / "inputs" / EXTRACTOR), run_name="_otz_original_extractor_only")["function"]

        def member(path, marker, name):
            if sources[path].count(marker) != 1:
                raise ValueError("Expected one original member: " + marker)
            value = extract(sources[path], marker)
            destination = out / "extracted" / (name + ".txt"); destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_text(value)
            manifest["extractions"].append({"name": name, "source": path, "marker": marker,
                "snapshot": str(destination.relative_to(out)), "bytes": len(value.encode()), "sha256": digest(value.encode())})
            return value

        editor = member(BOOK, "onDelete: { _ in", "book_editor_callback")
        context = member(BOOK, "Button(role: .destructive)", "book_context_action")
        helper = member(BOOK, "    private func deleteAnnotation(", "book_delete_helper")
        parent = member(PARENT, "onDelete: { ann in", "parent_callback")
        reader = member(READER, "    func deleteAnnotation(id:", "reader_delete")
        sheet = member(SHEET, "    private func deleteAnnotation(", "sheet_delete")
        alert = member(SHEET, 'Button("OK", role: .cancel)', "sheet_alert_ok")
        error_enum = member(ERROR, "enum AnnotationLocalEditorError:", "original_error_enum")
        declarations = {"book": (BOOK, "    var onDelete: ((Annotation) throws -> Void)? = nil"),
                        "sheet": (SHEET, "    let onDelete: (Int64) throws -> Void")}
        manifest["callback_declarations"] = {}
        for label, (path, value) in declarations.items():
            if sources[path].splitlines().count(value) != 1:
                raise ValueError("Original callback declaration changed: " + label)
            manifest["callback_declarations"][label] = {"source": path, "text": value, "sha256": digest(value.encode())}

        def observe(original, label, permitted_counts):
            needle = "Task { await deleteAnnotation(ann) }"
            count = original.count(needle)
            if count not in permitted_counts:
                raise ValueError("Unexpected Task count in " + label)
            replacement = 'FixtureTasks.observe(' + needle + ', source: "' + label + '")'
            changed = original.replace(needle, replacement)
            inverse = changed.replace(replacement, needle)
            if inverse != original:
                raise ValueError("Task observation did not reverse exactly")
            manifest["transformations"].append({"name": "passive_task_handle_" + label,
                "original_sha256": digest(original.encode()), "compiled_sha256": digest(changed.encode()),
                "needle": needle, "replacement": replacement, "count": count, "inverse_exact": inverse == original,
                "qualification": "Retains the actual original Task handle only; original body/actor/scheduling unchanged."})
            return changed

        editor_observed = observe(editor, "editor", (0, 1))
        context_observed = observe(context, "context-menu", (1,))
        generated = {
            "Boundaries.swift": BOUNDARIES.replace("// __ORIGINAL_READER_DELETE__", reader)
                .replace("// __ORIGINAL_SHEET_ON_DELETE_DECLARATION__", declarations["sheet"][1]),
            "OriginalMembers.swift": ORIGINAL.replace("// __ORIGINAL_ERROR_ENUM__", error_enum)
                .replace("__ORIGINAL_PARENT_CALLBACK__", parent[parent.index("{"):])
                .replace("// __ORIGINAL_BOOK_ON_DELETE_DECLARATION__", declarations["book"][1])
                .replace("__ORIGINAL_EDITOR_CALLBACK__", editor_observed[editor_observed.index("{"):])
                .replace("// __ORIGINAL_CONTEXT_ACTION_BODY__", context_observed[context_observed.index("{") + 1:-1])
                .replace("// __ORIGINAL_BOOK_DELETE_HELPER__", helper)
                .replace("// __ORIGINAL_SHEET_DELETE__", sheet)
                .replace("// __ORIGINAL_ALERT_OK_BODY__", alert[alert.index("{") + 1:-1]),
            "Driver.swift": DRIVER.replace("__EXPECTED_NAMES__", json.dumps(EXPECTED)),
        }
        for name, text in generated.items():
            p = out / name; p.write_text(text)
            manifest["generated"].append({"path": name, "bytes": p.stat().st_size, "sha256": digest(p.read_bytes())})
        manifest["compiler_inputs"] = [str(out / "inputs" / path) for path in MODELS] + [str(out / name) for name in generated]
        manifest["expected_product_names"] = EXPECTED
        manifest["expected_qualification_names"] = QUALIFICATION_NAMES
        manifest["expected_product_count"] = len(EXPECTED)
        manifest["expected_qualification_count"] = len(QUALIFICATION_NAMES)
        write_json(out / "EXPECTED-INVENTORY.json", {"product": EXPECTED, "qualification": QUALIFICATION_NAMES,
            "product_count": len(EXPECTED), "qualification_count": len(QUALIFICATION_NAMES)})
        write_json(out / "MANIFEST.json", manifest)
        if args.prepare_only:
            report["status"] = "PREPARED_NO_COMPILER_OR_RUNTIME"
            report["wrapper_exit"] = 0
        else:
            if platform.system() != "Darwin":
                raise RuntimeError("Native component requires actual Apple Foundation; preparation-only is portable")
            version = step("compiler-version", [args.swiftc, "--version"], 20)
            report.update(compiler_version=version.stdout.decode(errors="replace"), compiler_version_exit=version.returncode,
                          compiler_sha256=digest(pathlib.Path(args.swiftc).read_bytes()),
                          platform=platform.platform(), uname=list(platform.uname()))
            if version.returncode != 0:
                raise RuntimeError("Compiler version probe failed")
            binary = out / "checks"
            command = [args.swiftc, "-j", "1", "-parse-as-library", "-swift-version", "6",
                "-strict-concurrency=complete", "-warnings-as-errors", "-module-name", "ReaderBookDeleteComponent",
                "-module-cache-path", str(out / "module-cache"), *manifest["compiler_inputs"], "-o", str(binary)]
            report["compile_command"] = command
            compiled = step("compile", command, 120); report["compile_exit"] = compiled.returncode
            if compiled.returncode != 0:
                raise RuntimeError("Compilation failed before runtime; no behavioral verdict")
            report["binary_sha256"] = digest(binary.read_bytes())
            command = [str(binary), str(out)]; report["run_command"] = command
            ran = step("runtime", command, 30); report["run_exit"] = ran.returncode
            case_path = out / "CASES.json"
            if not case_path.is_file():
                raise RuntimeError("Runtime produced no CASES.json; no complete behavioral verdict")
            cases = json.loads(case_path.read_text())
            rows, qualification = cases["checks"], cases["qualification"]
            for label, records, names in [("product", rows, EXPECTED), ("qualification", qualification, QUALIFICATION_NAMES)]:
                if [row["name"] for row in records] != names or len(set(names)) != len(names):
                    raise RuntimeError("Incomplete/duplicate/reordered " + label + " inventory")
                if any(type(row["passed"]) is not bool or row["passed"] != same_json(row["actual"], row["expected"]) for row in records):
                    raise RuntimeError("Invalid " + label + " verdict/oracle representation")
            passed = sum(row["passed"] for row in rows); failed = len(rows) - passed
            qp = sum(row["passed"] for row in qualification); qf = len(qualification) - qp
            if (cases["passed"], cases["failed"]) != (passed, failed):
                raise RuntimeError("Runtime counters disagree with complete product rows")
            report.update(product_passed=passed, product_failed=failed, qualification_passed=qp, qualification_failed=qf,
                          case_sha256=digest(case_path.read_bytes()), task_observation=cases["task_observation"])
            report["setup_errors"].extend(cases["setup_errors"])
            if ran.returncode != (2 if qf or cases["setup_errors"] else 1 if failed else 0):
                raise RuntimeError("Runtime exit disagrees with complete evidence")
            report["behavior_qualified"] = not qf and not cases["setup_errors"]
            report["wrapper_exit"] = 0 if report["behavior_qualified"] and not failed and ran.returncode == 0 else 1
    except Exception as error:
        report["setup_errors"].append(type(error).__name__ + ": " + str(error))
        report["wrapper_exit"] = 1
    report["source_unchanged_during_run"] = all(pathlib.Path(row["origin"]).exists() and
        digest(pathlib.Path(row["origin"]).read_bytes()) == row["sha256"] for row in manifest["inputs"])
    if not report["source_unchanged_during_run"]:
        report["setup_errors"].append("Input changed during execution")
        report["behavior_qualified"] = False; report["wrapper_exit"] = 1
    report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    write_json(out / "RESULT.json", report)
    print(json.dumps({k: report[k] for k in ("prepare_only", "compile_exit", "run_exit", "product_passed", "product_failed",
        "qualification_passed", "qualification_failed", "behavior_qualified", "setup_errors", "wrapper_exit")}))
    return report["wrapper_exit"]


if __name__ == "__main__":
    sys.exit(main())
