#!/usr/bin/env python3
"""Execute the original low-form Delete callback and original error-handling method.

SwiftUI rendering, persistence and the native observer are explicit boundaries.
The action closure and deleteAnnotation method are extracted unchanged from Git.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import subprocess
import sys
import time

from run_saved_note_presentation_checks import function

SWIFT = r"""
import Foundation

struct Annotation { let id: Int64? }
struct RefusedDeletion: LocalizedError {
    let errorDescription: String? = "לא ניתן למחוק את ההערה מהספרייה שנסגרה."
}

@MainActor final class OriginalDeleteFixture {
    var annotation: Annotation
    var onDelete: (Int64) throws -> Void
    var operationErrorMessage: String?
    var dismissals = 0
    var nativeInvalidations = 0
    init(id: Int64?, onDelete: @escaping (Int64) throws -> Void) {
        annotation = .init(id: id)
        self.onDelete = onDelete
    }
    // Explicit view/observer boundaries. No UIKit or persistence is claimed.
    func dismiss() { dismissals += 1 }
    func nativeEditorStateWillChange() { nativeInvalidations += 1 }
    func tapLowDelete() {
        // __ORIGINAL_ACTION__
    }
    // __ORIGINAL_DELETE_METHOD__
}

@main @MainActor enum AnnotationDeleteChecks {
    static func main() {
        var passed = 0
        var failed = 0
        func check(_ value: Bool, _ name: String) {
            if value { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }

        do {
            var deleted: [Int64] = []
            let editor = OriginalDeleteFixture(id: 42) { deleted.append($0) }
            editor.tapLowDelete()
            check(deleted == [42] && editor.dismissals == 1 && editor.operationErrorMessage == nil,
                  "successful_original_callback_deletes_exact_id_once_then_closes")
        }
        do {
            var attempted: [Int64] = []
            let editor = OriginalDeleteFixture(id: 42) { attempted.append($0); throw RefusedDeletion() }
            editor.tapLowDelete()
            check(attempted == [42] && editor.dismissals == 0
                  && editor.operationErrorMessage == RefusedDeletion().errorDescription,
                  "refused_original_callback_keeps_editor_open_with_exact_hebrew_error")
        }
        do {
            var attempts = 0
            let editor = OriginalDeleteFixture(id: 42) { _ in
                attempts += 1
                if attempts == 1 { throw RefusedDeletion() }
            }
            editor.tapLowDelete()
            let stayedOpen = editor.dismissals == 0 && editor.operationErrorMessage != nil
            // The existing alert's OK boundary clears this state before retry.
            editor.operationErrorMessage = nil
            editor.tapLowDelete()
            check(stayedOpen && attempts == 2 && editor.dismissals == 1
                  && editor.operationErrorMessage == nil,
                  "retry_after_visible_failure_closes_only_after_success")
        }
        do {
            var attempted: [Int64] = []
            let editor = OriginalDeleteFixture(id: nil) { attempted.append($0); throw RefusedDeletion() }
            editor.tapLowDelete()
            check(attempted.isEmpty && editor.dismissals == 1 && editor.operationErrorMessage == nil,
                  "unsaved_draft_delete_retains_original_cancel_without_persistence")
        }

        print("RESULT \(passed) PASS / \(failed) FAIL")
        if failed != 0 { exit(1) }
    }
}
"""

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", required=True)
    args = parser.parse_args()
    root = args.root.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    path = "Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift"
    source = subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + path])
    text = source.decode()
    label = "Text(.Annotation.deleteAnnotation)"
    if text.count(label) != 1:
        raise ValueError("expected one original lower-form Delete label")
    label_offset = text.index(label)
    marker = "Button(role: .destructive, action:"
    start = text.rfind(marker, 0, label_offset)
    if start < 0:
        raise ValueError("original lower-form Delete callback was not found")
    action = function(text[start:], marker)
    action_body = action[action.index("{") + 1:-1]
    delete = function(text, "    private func deleteAnnotation(")
    complete = SWIFT.replace("// __ORIGINAL_ACTION__", action_body)
    complete = complete.replace("// __ORIGINAL_DELETE_METHOD__", delete)
    swift = output / "OriginalDeleteChecks.swift"
    swift.write_text(complete)
    binary = output / "checks"
    command = [args.swiftc, "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
               "-warnings-as-errors", "-module-cache-path", str(output / "module-cache"),
               str(swift), "-o", str(binary)]
    sha = lambda data: hashlib.sha256(data).hexdigest()
    report = {
        "schema": "otz-final05-original-editor-delete-controls/1",
        "sourceRef": args.source_ref,
        "sourcePath": path,
        "sourceBytes": len(source),
        "sourceSHA256": sha(source),
        "sourceGitBlob": subprocess.check_output(
            ["git", "-C", str(root), "rev-parse", args.source_ref + ":" + path]).decode().strip(),
        "originalActionSHA256": sha(action.encode()),
        "originalDeleteMethodSHA256": sha(delete.encode()),
        "runnerSHA256": sha(pathlib.Path(__file__).read_bytes()),
        "extractorSHA256": sha((root / "Tests/HQ/miniapps/run_saved_note_presentation_checks.py").read_bytes()),
        "compiledSwiftSHA256": sha(swift.read_bytes()),
        "command": command,
        "scope": "Actual extracted original low-form Delete closure and unchanged deleteAnnotation method. Explicit SwiftUI dismissal, native observer, alert-OK and persistence boundaries. No UIKit/native App/SQLite/SDK acceptance.",
        "startedAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    }
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, timeout=15)
    report["compilerVersion"] = version.stdout
    started = time.monotonic()
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=60)
    report.update(compileExit=compiled.returncode, compileSeconds=time.monotonic() - started)
    (output / "compile.stdout").write_text(compiled.stdout)
    (output / "compile.stderr").write_text(compiled.stderr)
    if compiled.returncode == 0:
        started = time.monotonic()
        result = subprocess.run([str(binary)], capture_output=True, text=True, timeout=15)
        (output / "run.stdout").write_text(result.stdout)
        (output / "run.stderr").write_text(result.stderr)
        report.update(runExit=result.returncode, runSeconds=time.monotonic() - started,
                      passed=sum(x.startswith("PASS ") for x in result.stdout.splitlines()),
                      failed=sum(x.startswith("FAIL ") for x in result.stdout.splitlines()))
    report["finishedAtUTC"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    (output / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))
    return 0 if report.get("runExit") == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
