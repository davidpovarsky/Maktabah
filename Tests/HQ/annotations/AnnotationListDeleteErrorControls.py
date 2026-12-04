#!/usr/bin/env python3
"""Exercise the original saved-editor List callback, VM and Sheet delete members.

Two whole original value-model files are compiled. The existing PR60 extractor
is reused without running its old tests. Store, feedback, dismissal and mutable
view state are explicit memory ports; this does not mount SwiftUI/UIKit or run
the repository, database, CloudKit, original native observer, App or SDK.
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

LIST = "Source/Features/Annotations/iOS/AnnotationListView.swift"
VM = "Source/Features/Annotations/ViewModel/AnnotationViewModel.swift"
SHEET = "Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift"
STORE = "Source/Features/Annotations/Database/AnnotationStore.swift"
MODELS = ["Source/Features/Annotations/Models/Annotation.swift",
          "Source/LibraryBackend/LibraryBackendModels.swift"]
EXTRACTOR = "Tests/HQ/miniapps/run_saved_note_presentation_checks.py"
RUNNER = "Tests/HQ/annotations/AnnotationListDeleteErrorControls.py"
INPUTS = [LIST, VM, SHEET, STORE, *MODELS, EXTRACTOR]

EXPECTED = [
    "direct_refusal.exact_error", "direct_refusal.exact_message",
    "direct_refusal.request_once", "direct_refusal.no_success",
    "direct_refusal.no_warning", "direct_refusal.exact_order",
    "sheet_refusal.no_dismiss", "sheet_refusal.exact_message",
    "sheet_refusal.no_warning", "sheet_refusal.exact_order",
    "sheet_refusal.draft_snapshot", "sheet_refusal.request_once",
    "sheet_refusal.native_notifications",
    "retry.first_stays_open", "retry.first_exact_message",
    "retry.first_draft_same", "retry.alert_clears_error",
    "retry.dismiss_once", "retry.warn_once", "retry.requests_twice",
    "retry.success_once", "retry.final_draft_same", "retry.exact_order",
    "retry.final_error_nil", "retry.native_notifications",
    "success.full_int64_id", "success.return_once", "success.warn_once",
    "success.dismiss_once", "success.exact_order", "success.no_error",
    "success.draft_snapshot",
    "repeated_refusal.second_message", "repeated_refusal.no_dismiss",
    "repeated_refusal.no_warning", "repeated_refusal.requests_twice",
    "repeated_refusal.no_success", "repeated_refusal.draft_snapshot",
    "repeated_refusal.exact_order",
    "independent.first_error", "independent.first_open",
    "independent.second_no_error", "independent.second_dismissed",
    "independent.first_draft", "independent.second_draft",
    "independent.requests", "independent.only_second_success",
    "independent.one_warning", "independent.exact_order",
]

BOUNDARIES = r'''
import Foundation
import OSLog

// The VM's original log statement uses the genuine OSLog implementation.
extension Logger {
    static let annotations = Logger(subsystem: "OTZ.AnnotationListDeleteError.Component",
                                    category: "original-vm-error")
}

struct RefusedDeletion: LocalizedError, Equatable {
    let code: Int
    let message: String
    var errorDescription: String? { message }
}

@MainActor final class EventTape {
    var events: [String] = []
}

enum StoreOutcome {
    case success
    case failure(RefusedDeletion)
}

// Explicit throwing endpoint only. No real Store/Repository/DB is executed.
@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    var outcomes: [StoreOutcome] = []
    var requests: [Int64] = []
    var returned: [Int64] = []
    var feedback: [String] = []
    var tape = EventTape()
    var portErrors: [String] = []

    func configure(_ outcomes: [StoreOutcome], tape: EventTape) {
        self.outcomes = outcomes
        self.tape = tape
        requests = []; returned = []; feedback = []
    }

    func deleteAnnotation(id: Int64) throws {
        requests.append(id)
        tape.events.append("store.request:\(id)")
        guard !outcomes.isEmpty else {
            portErrors.append("Unconfigured Store invocation for \(id)")
            throw RefusedDeletion(code: -1, message: "Fixture Store invocation was not configured")
        }
        switch outcomes.removeFirst() {
        case .success:
            returned.append(id)
            tape.events.append("store.return:\(id)")
        case .failure(let error):
            tape.events.append("store.throw:\(id)")
            throw error
        }
    }
}

// Records only the original requested feedback; no UIKit haptic is performed.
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

// Class shell for exact original members. These fields represent unmounted
// mutable state, not SwiftUI State/Environment/Focus or a real native lifetime.
@MainActor final class OriginalSheetFixture {
    var annotation: Annotation
    // __ORIGINAL_ON_DELETE_DECLARATION__
    var operationErrorMessage: String?
    var noteText: String
    var selectedColorHex = "#137abc"
    var isUnderline = true
    var tagsText = "טיוטה, draft, א\u{05B8}"
    var dismissals = 0
    var nativeNotifications = 0
    let name: String
    let tape: EventTape

    init(annotation: Annotation, name: String, tape: EventTape,
         onDelete: @escaping (Int64) throws -> Void) {
        self.annotation = annotation
        self.name = name
        self.tape = tape
        self.onDelete = onDelete
        noteText = "Unsaved draft / טיוטה 📝 " + name
    }

    func snapshot() -> DraftSnapshot {
        .init(annotation: annotation, noteBytes: Array(noteText.utf8),
              colorBytes: Array(selectedColorHex.utf8), underline: isUnderline,
              tagBytes: Array(tagsText.utf8),
              originalNoteBytes: Array((annotation.note ?? "").utf8),
              originalUUIDBytes: Array((annotation.ckRecordId ?? "").utf8))
    }

    func nativeEditorStateWillChange() {
        nativeNotifications += 1
        tape.events.append("native:\(name)")
    }
    func dismiss() {
        dismissals += 1
        tape.events.append("dismiss:\(name)")
    }
}
'''

ORIGINAL = r'''
import Foundation
import OSLog

// Only the class shell/actor context is a fixture; member bytes are original.
@MainActor final class AnnotationViewModel {
// __ORIGINAL_VM_DELETE__
}

@MainActor func originalListDeleteCallback(viewModel: AnnotationViewModel)
    -> (Int64) throws -> Void {
    return __ORIGINAL_LIST_CLOSURE__
}

extension OriginalSheetFixture {
// __ORIGINAL_SHEET_DELETE__

    // Public test bridge reaches the unchanged private original action.
    func invokeDelete(_ id: Int64) { deleteAnnotation(id) }

    // The actual existing alert-OK action, without its SwiftUI Button shell.
    func invokeAlertOK() {
// __ORIGINAL_ALERT_OK_BODY__
    }
}
'''

DRIVER = r'''
import Foundation

@main @MainActor enum AnnotationListDeleteErrorChecks {
    static var rows: [[String: Any]] = []
    static func check(_ value: Bool, _ name: String, _ actual: Any, _ expected: Any) {
        rows.append(["name": name, "passed": value, "actual": actual, "expected": expected])
    }
    static func exact(_ a: String?, _ b: String?) -> Bool {
        a.map { Array($0.utf8) } == b.map { Array($0.utf8) }
    }
    static func value(_ id: Int64, _ name: String) -> Annotation {
        Annotation(id: id, bkId: 17, contentId: 83,
                   range: NSRange(location: 2, length: 3),
                   rangeDiacritics: NSRange(location: 2, length: 5),
                   colorHex: "#112233", type: .underline,
                   note: "Stored note \(name) / א\u{05B8}", createdAt: 123456,
                   context: "מקור", page: 4, part: 2,
                   pageArb: "ד", partArb: "ב", tags: ["old", "ישן"],
                   ckRecordId: "opaque/\(name)/א\u{05B8}", lastModified: 123457,
                   backendLocator: TextLocator(backend: .sefariaEmbedded,
                                               workKey: "Genesis",
                                               position: .canonicalRef("Genesis 1:2")))
    }
    static func editor(_ id: Int64, _ name: String, _ tape: EventTape) -> OriginalSheetFixture {
        OriginalSheetFixture(annotation: value(id, name), name: name, tape: tape,
                             onDelete: originalListDeleteCallback(viewModel: AnnotationViewModel()))
    }
    static func main() throws {
        let store = AnnotationStore.shared
        let refusal = RefusedDeletion(code: 73, message: "המחיקה נדחתה: א\u{05B8} / 📝 / library closed")
        let second = RefusedDeletion(code: 91, message: "Second refusal — לא נמחק / \"quoted\" / \\path")

        do {
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let callback = originalListDeleteCallback(viewModel: AnnotationViewModel())
            var caught: Error?
            do { try callback(42) } catch { caught = error }
            check((caught as? RefusedDeletion) == refusal, "direct_refusal.exact_error",
                  (caught as? RefusedDeletion)?.code ?? -999, refusal.code)
            check(exact(caught?.localizedDescription, refusal.localizedDescription), "direct_refusal.exact_message",
                  caught?.localizedDescription ?? "<nil>", refusal.localizedDescription)
            check(store.requests == [42], "direct_refusal.request_once", store.requests, [42])
            check(store.returned.isEmpty, "direct_refusal.no_success", store.returned, [Int64]())
            check(store.feedback.isEmpty, "direct_refusal.no_warning", store.feedback, [String]())
            let order = ["store.request:42", "store.throw:42"]
            check(tape.events == order, "direct_refusal.exact_order", tape.events, order)
        }
        do {
            let tape = EventTape(); store.configure([.failure(refusal)], tape: tape)
            let sheet = editor(51, "single", tape); let draft = sheet.snapshot()
            sheet.invokeDelete(51)
            check(sheet.dismissals == 0, "sheet_refusal.no_dismiss", sheet.dismissals, 0)
            check(exact(sheet.operationErrorMessage, refusal.localizedDescription), "sheet_refusal.exact_message",
                  sheet.operationErrorMessage ?? "<nil>", refusal.localizedDescription)
            check(store.feedback.isEmpty, "sheet_refusal.no_warning", store.feedback, [String]())
            let order = ["native:single", "store.request:51", "store.throw:51", "native:single"]
            check(tape.events == order, "sheet_refusal.exact_order", tape.events, order)
            check(sheet.snapshot() == draft, "sheet_refusal.draft_snapshot", sheet.snapshot() == draft, true)
            check(store.requests == [51], "sheet_refusal.request_once", store.requests, [51])
            check(sheet.nativeNotifications == 2, "sheet_refusal.native_notifications", sheet.nativeNotifications, 2)
        }
        do {
            let tape = EventTape(); store.configure([.failure(refusal), .success], tape: tape)
            let sheet = editor(62, "retry", tape); let draft = sheet.snapshot()
            sheet.invokeDelete(62)
            check(sheet.dismissals == 0, "retry.first_stays_open", sheet.dismissals, 0)
            check(exact(sheet.operationErrorMessage, refusal.localizedDescription), "retry.first_exact_message",
                  sheet.operationErrorMessage ?? "<nil>", refusal.localizedDescription)
            check(sheet.snapshot() == draft, "retry.first_draft_same", sheet.snapshot() == draft, true)
            sheet.invokeAlertOK()
            check(sheet.operationErrorMessage == nil, "retry.alert_clears_error", sheet.operationErrorMessage ?? "<nil>", "<nil>")
            sheet.invokeDelete(62)
            check(sheet.dismissals == 1, "retry.dismiss_once", sheet.dismissals, 1)
            check(store.feedback == ["warning"], "retry.warn_once", store.feedback, ["warning"])
            check(store.requests == [62, 62], "retry.requests_twice", store.requests, [62, 62])
            check(store.returned == [62], "retry.success_once", store.returned, [62])
            check(sheet.snapshot() == draft, "retry.final_draft_same", sheet.snapshot() == draft, true)
            let order = ["native:retry", "store.request:62", "store.throw:62", "native:retry", "native:retry",
                         "native:retry", "store.request:62", "store.return:62", "feedback.warning", "native:retry", "dismiss:retry"]
            check(tape.events == order, "retry.exact_order", tape.events, order)
            check(sheet.operationErrorMessage == nil, "retry.final_error_nil", sheet.operationErrorMessage ?? "<nil>", "<nil>")
            check(sheet.nativeNotifications == 5, "retry.native_notifications", sheet.nativeNotifications, 5)
        }
        do {
            let tape = EventTape(); store.configure([.success], tape: tape)
            let id = Int64.max; let sheet = editor(id, "success", tape); let draft = sheet.snapshot()
            sheet.invokeDelete(id)
            check(store.requests == [id], "success.full_int64_id", store.requests, [id])
            check(store.returned == [id], "success.return_once", store.returned, [id])
            check(store.feedback == ["warning"], "success.warn_once", store.feedback, ["warning"])
            check(sheet.dismissals == 1, "success.dismiss_once", sheet.dismissals, 1)
            let order = ["native:success", "store.request:\(id)", "store.return:\(id)", "feedback.warning", "native:success", "dismiss:success"]
            check(tape.events == order, "success.exact_order", tape.events, order)
            check(sheet.operationErrorMessage == nil, "success.no_error", sheet.operationErrorMessage ?? "<nil>", "<nil>")
            check(sheet.snapshot() == draft, "success.draft_snapshot", sheet.snapshot() == draft, true)
        }
        do {
            let tape = EventTape(); store.configure([.failure(refusal), .failure(second)], tape: tape)
            let sheet = editor(73, "repeat", tape); let draft = sheet.snapshot()
            sheet.invokeDelete(73); sheet.invokeAlertOK(); sheet.invokeDelete(73)
            check(exact(sheet.operationErrorMessage, second.localizedDescription), "repeated_refusal.second_message",
                  sheet.operationErrorMessage ?? "<nil>", second.localizedDescription)
            check(sheet.dismissals == 0, "repeated_refusal.no_dismiss", sheet.dismissals, 0)
            check(store.feedback.isEmpty, "repeated_refusal.no_warning", store.feedback, [String]())
            check(store.requests == [73, 73], "repeated_refusal.requests_twice", store.requests, [73, 73])
            check(store.returned.isEmpty, "repeated_refusal.no_success", store.returned, [Int64]())
            check(sheet.snapshot() == draft, "repeated_refusal.draft_snapshot", sheet.snapshot() == draft, true)
            let order = ["native:repeat", "store.request:73", "store.throw:73", "native:repeat", "native:repeat",
                         "native:repeat", "store.request:73", "store.throw:73", "native:repeat"]
            check(tape.events == order, "repeated_refusal.exact_order", tape.events, order)
        }
        do {
            let tape = EventTape(); store.configure([.failure(refusal), .success], tape: tape)
            let a = editor(84, "A", tape); let b = editor(95, "B", tape)
            let draftA = a.snapshot(); let draftB = b.snapshot()
            a.invokeDelete(84); b.invokeDelete(95)
            check(exact(a.operationErrorMessage, refusal.localizedDescription), "independent.first_error",
                  a.operationErrorMessage ?? "<nil>", refusal.localizedDescription)
            check(a.dismissals == 0, "independent.first_open", a.dismissals, 0)
            check(b.operationErrorMessage == nil, "independent.second_no_error", b.operationErrorMessage ?? "<nil>", "<nil>")
            check(b.dismissals == 1, "independent.second_dismissed", b.dismissals, 1)
            check(a.snapshot() == draftA, "independent.first_draft", a.snapshot() == draftA, true)
            check(b.snapshot() == draftB, "independent.second_draft", b.snapshot() == draftB, true)
            check(store.requests == [84, 95], "independent.requests", store.requests, [84, 95])
            check(store.returned == [95], "independent.only_second_success", store.returned, [95])
            check(store.feedback == ["warning"], "independent.one_warning", store.feedback, ["warning"])
            let order = ["native:A", "store.request:84", "store.throw:84", "native:A",
                         "native:B", "store.request:95", "store.return:95", "feedback.warning", "native:B", "dismiss:B"]
            check(tape.events == order, "independent.exact_order", tape.events, order)
        }
        let names = rows.compactMap { $0["name"] as? String }
        let expected: [String] = __EXPECTED_NAMES__
        let qualification: [[String: Any]] = [
            ["name": "main_actor_on_main_thread", "passed": Thread.isMainThread],
            ["name": "configured_memory_ports_only", "passed": store.portErrors.isEmpty,
             "actual": store.portErrors],
        ]
        var setupErrors = store.portErrors
        if names != expected || Set(names).count != names.count { setupErrors.append("Product check inventory mismatch") }
        let passed = rows.filter { $0["passed"] as? Bool == true }.count
        let failed = rows.count - passed
        let report: [String: Any] = ["schema": "otz-annotation-list-delete-cases/1", "checks": rows,
                                    "passed": passed, "failed": failed,
                                    "qualification": qualification, "setup_errors": setupErrors]
        let out = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("CASES.json")
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: out)
        let qualified = qualification.filter { $0["passed"] as? Bool == true }.count
        print("PRODUCT \(passed) PASS / \(failed) FAIL; QUALIFICATION \(qualified)/\(qualification.count)")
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    report = {"schema": "otz-annotation-list-delete-result/1", "source_ref": args.source_ref,
              "started_at": started, "prepare_only": args.prepare_only, "product_passed": 0,
              "product_failed": 0, "qualification_passed": 0, "qualification_failed": 0,
              "compile_exit": None, "run_exit": None, "setup_errors": [], "behavior_qualified": False}
    manifest = {"schema": "otz-annotation-list-delete-inputs/1", "source_ref": args.source_ref,
                "inputs": [], "extractions": [], "generated": [], "compiler_inputs": [],
                "boundaries": __doc__, "debug_compilation": "DEBUG is not defined; original debug-only file logging is not executed."}
    try:
        sources = {}
        for path in INPUTS:
            raw = (root / path).read_bytes()
            target = out / "inputs" / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(raw)
            sources[path] = raw.decode("utf-8")
            manifest["inputs"].append({"path": path, "origin": str(root / path),
                                       "snapshot": str(target.relative_to(out)), "bytes": len(raw),
                                       "sha256": digest(raw), "git_blob": blob(raw),
                                       "role": "whole_compiled_model" if path in MODELS else
                                               "contract_reference_only" if path == STORE else
                                               "original_extractor" if path == EXTRACTOR else "member_source"})
        raw_runner = pathlib.Path(__file__).read_bytes()
        runner_snapshot = out / "inputs" / RUNNER
        runner_snapshot.parent.mkdir(parents=True, exist_ok=True)
        runner_snapshot.write_bytes(raw_runner)
        manifest["inputs"].append({"path": RUNNER, "origin": str(pathlib.Path(__file__).resolve()),
                                   "snapshot": str(runner_snapshot.relative_to(out)), "bytes": len(raw_runner),
                                   "sha256": digest(raw_runner), "git_blob": blob(raw_runner), "role": "runner"})
        # The existing helper has only imports/definitions and a guarded main.
        # Importing with this distinct name does not execute its old controls.
        extract = runpy.run_path(str(out / "inputs" / EXTRACTOR), run_name="_otz_original_extractor_only")["function"]
        def member(path, marker, name):
            text = sources[path]
            if text.count(marker) != 1:
                raise ValueError("Expected one original marker: " + marker)
            value = extract(text, marker)
            target = out / "extracted" / (name + ".txt")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(value)
            manifest["extractions"].append({"name": name, "source": path, "marker": marker,
                                            "snapshot": str(target.relative_to(out)),
                                            "bytes": len(value.encode()), "sha256": digest(value.encode())})
            return value
        callback = member(LIST, "onDelete: { id in", "list_on_delete")
        vm = member(VM, "    func deleteAnnotation(id:", "vm_delete")
        sheet = member(SHEET, "    private func deleteAnnotation(", "sheet_delete")
        alert = member(SHEET, 'Button("OK", role: .cancel)', "sheet_alert_ok")
        declaration = "    let onDelete: (Int64) throws -> Void"
        if sources[SHEET].splitlines().count(declaration) != 1:
            raise ValueError("Original throwing callback declaration changed")
        manifest["callback_declaration"] = {"source": SHEET, "text": declaration,
                                             "sha256": digest(declaration.encode())}
        generated = {
            "Boundaries.swift": BOUNDARIES.replace("    // __ORIGINAL_ON_DELETE_DECLARATION__", declaration),
            "OriginalMembers.swift": ORIGINAL.replace("// __ORIGINAL_VM_DELETE__", vm)
                .replace("__ORIGINAL_LIST_CLOSURE__", callback[callback.index("{"):])
                .replace("// __ORIGINAL_SHEET_DELETE__", sheet)
                .replace("// __ORIGINAL_ALERT_OK_BODY__", alert[alert.index("{") + 1:-1]),
            "Driver.swift": DRIVER.replace("__EXPECTED_NAMES__", json.dumps(EXPECTED)),
        }
        for name, text in generated.items():
            p = out / name; p.write_text(text)
            manifest["generated"].append({"path": name, "bytes": p.stat().st_size,
                                           "sha256": digest(p.read_bytes())})
        compiler_inputs = [str(out / "inputs" / p) for p in MODELS] + [str(out / n) for n in generated]
        manifest["compiler_inputs"] = compiler_inputs
        manifest["expected_product_names"] = EXPECTED
        manifest["expected_qualification_names"] = ["main_actor_on_main_thread", "configured_memory_ports_only"]
        write_json(out / "MANIFEST.json", manifest)
        if args.prepare_only:
            report["status"] = "PREPARED_NO_COMPILER_OR_RUNTIME"
            report["wrapper_exit"] = 0
        else:
            if platform.system() != "Darwin":
                raise RuntimeError("This component requires genuine Apple Foundation/OSLog; preparation-only is portable")
            # Preserve the provided swiftc invocation identity; do not resolve its symlink.
            version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, timeout=20)
            (out / "compiler-version.stdout").write_text(version.stdout)
            (out / "compiler-version.stderr").write_text(version.stderr)
            report.update(compiler_version=version.stdout, compiler_version_exit=version.returncode,
                          platform=platform.platform(), uname=list(platform.uname()))
            if version.returncode != 0:
                raise RuntimeError("Compiler version probe failed")
            binary = out / "checks"
            command = [args.swiftc, "-j", "1", "-parse-as-library", "-swift-version", "6",
                       "-strict-concurrency=complete", "-warnings-as-errors", "-module-name", "AnnotationListDeleteErrorComponent",
                       "-module-cache-path", str(out / "module-cache"), *compiler_inputs, "-o", str(binary)]
            report["compile_command"] = command
            t = time.monotonic()
            compiled = subprocess.run(command, capture_output=True, text=True, timeout=120)
            (out / "compile.stdout").write_text(compiled.stdout)
            (out / "compile.stderr").write_text(compiled.stderr)
            report.update(compile_exit=compiled.returncode, compile_seconds=time.monotonic() - t)
            if compiled.returncode == 0:
                report["binary_sha256"] = digest(binary.read_bytes())
                command = [str(binary), str(out)]
                report["run_command"] = command
                t = time.monotonic()
                ran = subprocess.run(command, capture_output=True, text=True, timeout=30)
                (out / "runtime.stdout").write_text(ran.stdout)
                (out / "runtime.stderr").write_text(ran.stderr)
                report.update(run_exit=ran.returncode, run_seconds=time.monotonic() - t)
                cases_path = out / "CASES.json"
                if not cases_path.exists():
                    raise RuntimeError("Runtime did not produce CASES.json")
                cases = json.loads(cases_path.read_text())
                rows = cases["checks"]; qual = cases["qualification"]
                if [r["name"] for r in rows] != EXPECTED or any(type(r["passed"]) is not bool for r in rows):
                    raise RuntimeError("Missing, duplicate, reordered or malformed product checks")
                if [r["name"] for r in qual] != manifest["expected_qualification_names"] or any(type(r["passed"]) is not bool for r in qual):
                    raise RuntimeError("Missing or malformed qualification checks")
                passed = sum(r["passed"] for r in rows); failed = len(rows) - passed
                qp = sum(r["passed"] for r in qual); qf = len(qual) - qp
                if (cases["passed"], cases["failed"]) != (passed, failed):
                    raise RuntimeError("Runtime counters disagree with original check rows")
                report.update(product_passed=passed, product_failed=failed,
                              qualification_passed=qp, qualification_failed=qf,
                              case_sha256=digest(cases_path.read_bytes()))
                report["setup_errors"].extend(cases["setup_errors"])
                if ran.returncode != (2 if qf or cases["setup_errors"] else 1 if failed else 0):
                    raise RuntimeError("Runtime exit does not agree with its complete checks")
                report["behavior_qualified"] = qf == 0 and not cases["setup_errors"]
            else:
                report["setup_errors"].append("Compilation failed before runtime; no behavioral verdict")
            report["wrapper_exit"] = 0 if report["behavior_qualified"] and report["product_failed"] == 0 and report["run_exit"] == 0 else 1
    except Exception as error:
        report["setup_errors"].append(type(error).__name__ + ": " + str(error))
        report["wrapper_exit"] = 1
    report["source_unchanged_during_run"] = all(
        pathlib.Path(row["origin"]).exists() and digest(pathlib.Path(row["origin"]).read_bytes()) == row["sha256"]
        for row in manifest["inputs"])
    if not report["source_unchanged_during_run"]:
        report["setup_errors"].append("Input changed during execution")
        report["behavior_qualified"] = False; report["wrapper_exit"] = 1
    report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    write_json(out / "RESULT.json", report)
    print(json.dumps({k: report[k] for k in ["prepare_only", "compile_exit", "run_exit", "product_passed", "product_failed",
                                            "qualification_passed", "qualification_failed", "behavior_qualified", "setup_errors", "wrapper_exit"]}))
    return report["wrapper_exit"]


if __name__ == "__main__":
    sys.exit(main())
