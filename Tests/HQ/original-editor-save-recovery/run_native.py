#!/usr/bin/env python3
"""New G4 host-save recovery checks on an installed Mac SDK.

No accepted suite is replayed. Production Store/Session/persistence/SQLite are
whole files. Original native SDK capture and SwiftUI rendering are not executed.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import importlib.util
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
PREFIX = "Source/ChavrusaText/Annotations/LocalEditor/"
MOUNT = PREFIX + "AnnotationOriginalEditorMount.swift"
UI = PREFIX + "AnnotationOriginalEditorProductionUI.swift"
CATALOG = PREFIX + "OriginalAnnotationEditor.xcstrings"
ENVIRONMENT = "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataEnvironment.swift"
BASE = "b474116f4cb515190f7323c480e15d1b0ceb12cb"
CASES = [
    "actual_sqlite_busy_retains_one_capture_and_retries_original_intent",
    "uncertain_ack_replays_actual_durable_commit_without_duplicate_version",
    "same_source_conflict_stops_retry_and_preserves_current_saved_note",
    "newer_rich_head_is_never_rebased_by_retry",
    "retired_original_owner_cannot_adopt_fresh_session_for_retry",
    "repeated_transient_failures_keep_one_prepared_intent",
    "incomplete_capture_has_no_retry_or_canonical_write",
    "cancellation_after_capture_retains_exact_bytes_without_write",
    "retirement_while_capture_suspends_retains_late_capture_without_commit",
    "late_real_receipt_wins_after_cancellation_and_retirement",
    "overlapping_retry_calls_dispatch_one_original_write",
    "retry_classifier_accepts_only_exact_supported_sqlite_storage_errors",
    "cancelled_retry_does_not_dispatch_retained_intent",
    "actual_completed_without_ownership_is_success_and_never_retryable",
]
SOURCES = [
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/AnnotationChangeTypes.swift",
    "Source/Features/Annotations/Models/AnnotationEvent.swift",
    "Source/ChavrusaText/NotesSync/AnnotationSyncQueue.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
    "Source/Features/Annotations/Database/AnnotationStore.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataStorage.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaayanotUserDataFileLease.swift",
    "Source/Otzaria/Storage/ITorahAppGroupIdentifiers.swift",
    "Source/Core/CloudKit/SyncPendingStore.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    PREFIX + "AnnotationLocalEditorModels.swift",
    PREFIX + "AnnotationLocalEditorPersistence.swift",
    PREFIX + "AnnotationLocalEditorSession.swift",
    PREFIX + "AnnotationLocalEditorCloudOwnership.swift",
    PREFIX + "AnnotationLocalEditorCloudKit.swift",
    PREFIX + "AnnotationCloudEnvelope.swift",
    PREFIX + "AnnotationCloudEnvelopeStore.swift",
    PREFIX + "AnnotationCloudEnvelopeCloudKit.swift",
    "Source/Core/CloudKit/CloudKitCoreManager.swift",
    "Source/Core/CloudKit/CloudKitUploadDebouncer.swift",
    "Source/Core/CloudKit/CloudKitSyncable.swift",
    "Source/Core/CloudKit/AnnotationSyncHandler.swift",
    "Tests/HQ/local-annotation-cloud/LocalAnnotationCloudBoundary.swift",
    "Tests/HQ/sqlite/UnusedZstdBoundary.swift",
    "Tests/HQ/local-annotation-editor/LocalAnnotationEditorBoundary.swift",
    MOUNT,
    "Tests/HQ/original-editor-save-recovery/SaveRecoveryControls.swift",
]
FIXTURE = "Tests/HQ/local-annotation-editor/LocalAnnotationEditorAcceptance.swift"

def sha(data):
    return hashlib.sha256(data).hexdigest()

def dump(path, value):
    Path(path).write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n")

def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args], timeout=90)

def original(relative, revision=None):
    if revision is None and (ROOT / relative).is_file():
        return (ROOT / relative).read_bytes()
    return git("show", (revision or "HEAD") + ":" + relative)

def run(command, cwd, out, label, report, timeout=300, allowed=(0,)):
    record = {"label": label, "command": [str(x) for x in command],
              "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat()}
    report["commands"].append(record)
    started = time.monotonic()
    try:
        result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        record["returncode"] = result.returncode
        text = result.stdout + result.stderr
        (out / (label + ".log")).write_text(text)
        if result.returncode not in allowed:
            raise RuntimeError(label + " failed: " + str(result.returncode))
        return result.stdout
    except subprocess.TimeoutExpired as error:
        record["timed_out"] = True
        def as_text(value):
            return value.decode("utf-8", "replace") if isinstance(value, bytes) else value or ""
        (out / (label + ".log")).write_text(as_text(error.stdout) + as_text(error.stderr))
        raise
    finally:
        record["elapsed_seconds"] = time.monotonic() - started
        dump(out / "COMMANDS.json", report["commands"])

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--reuse-close-receipt", type=Path)
    parser.add_argument("--reuse-close-receipt-sha256")
    args = parser.parse_args()
    if bool(args.reuse_close_receipt) != bool(args.reuse_close_receipt_sha256):
        raise RuntimeError("Close receipt path and immutable hash must be supplied together")
    out = args.output.resolve()
    if out.exists():
        raise RuntimeError("Preserve previous result: output must not exist")
    if not str(out).startswith("/Users/m1/builds/otz-g4-save-recovery"):
        raise RuntimeError("Only the owned G4 fixture namespace is accepted")
    out.mkdir(parents=True)
    report = {"status": "NOT_RUN", "scope": "G4_ORIGINAL_HOST_SAVE_RECOVERY_COMPONENT",
              "commands": [], "source_inputs": {}, "source_after": {},
              "host": platform.node(), "platform": platform.platform(),
              "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "native_sdk_capture_executed": 0, "native_ui_executed": 0,
              "original_accepted_cases_replayed": 0, "cloud_transport_executed": 0,
              "persistent_draft_recovery_claimed": False,
              "original_editor_live_switch_claimed": False}
    captured = {}
    try:
        if sys.platform != "darwin":
            raise RuntimeError("Existing Apple SDK is required")
        report["source_commit"] = git("rev-parse", "HEAD").decode().strip()
        report["git_status_before"] = git("status", "--porcelain", "--untracked-files=all").decode()
        swift = shutil.which("swift")
        swiftc = shutil.which("swiftc")
        if not swift or not swiftc:
            raise RuntimeError("Existing Swift compiler required; no installation")
        report["swift"] = subprocess.check_output([swift, "--version"], text=True).strip()
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
        report["sdk"] = sdk
        package = out / "owned-package"
        target = package / "Sources/G4SaveRecovery"
        target.mkdir(parents=True)
        core = ROOT / "Source/Otzaria/Actions"
        if not (core / "Package.swift").is_file():
            raise RuntimeError("Original complete local ActionCore package must be checked out")
        tracked_core = git("ls-tree", "-r", "--name-only", "HEAD", "--", "Source/Otzaria/Actions").decode().splitlines()
        for path in tracked_core:
            if path.endswith((".swift", ".json", ".resolved")):
                captured[path] = original(path)
        all_inputs = SOURCES + [UI, CATALOG, FIXTURE, ENVIRONMENT,
            "Tests/HQ/original-editor-save-recovery/scoped_environment.py",
            "Tests/HQ/original-editor-save-recovery/close_shell.py",
            "Tests/HQ/original-editor-save-recovery/run_native.py"]
        if len({Path(p).name for p in SOURCES}) != len(SOURCES):
            raise RuntimeError("Whole-source filename collision")
        for path in all_inputs:
            captured[path] = original(path)
        for path, data in captured.items():
            report["source_inputs"][path] = {"bytes": len(data), "sha256": sha(data)}
        dump(out / "SOURCE-INPUTS.json", report["source_inputs"])
        for path in SOURCES:
            (target / Path(path).name).write_bytes(captured[path])
        environment_source = out / "original-MaayanotUserDataEnvironment.swift"
        environment_source.write_bytes(captured[ENVIRONMENT])
        environment_path = Path(__file__).with_name("scoped_environment.py")
        environment_spec = importlib.util.spec_from_file_location("g4_scoped_environment", environment_path)
        environment_module = importlib.util.module_from_spec(environment_spec)
        environment_spec.loader.exec_module(environment_module)
        report["fixture_group_boundary"] = environment_module.make_environment(
            environment_source, target / "OwnedUserDataEnvironment.swift",
            out / "FIXTURE-ENVIRONMENT-BINDING.json")
        marker = b"// The actual original SQLite driver calls this synchronous function"
        if captured[FIXTURE].count(marker) != 1:
            raise RuntimeError("Original fixture boundary changed")
        fixture_prefix = captured[FIXTURE].split(marker, 1)[0]
        if b"final class LocalCases" in fixture_prefix or b"@main" in fixture_prefix:
            raise RuntimeError("Accepted cases must not be selected")
        (target / "OriginalLocalFixturePrefix.swift").write_bytes(fixture_prefix)
        report["original_fixture_prefix"] = {"source": FIXTURE, "bytes": len(fixture_prefix),
                                             "sha256": sha(fixture_prefix), "accepted_cases_selected": 0}

        # Source-bound old/new close methods, in an explicit Foundation shell.
        shell_path = Path(__file__).with_name("close_shell.py")
        spec = importlib.util.spec_from_file_location("g4_close_shell", shell_path)
        shell = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(shell)
        baseline_ui = out / "baseline-ProductionUI.swift"
        baseline_ui.write_bytes(original(UI, BASE))
        candidate_ui = out / "candidate-ProductionUI.swift"
        candidate_ui.write_bytes(captured[UI])
        report["close_shells"] = {}
        prior = None
        prior_path = None
        if args.reuse_close_receipt:
            prior_path = args.reuse_close_receipt.resolve(strict=True)
            if not str(prior_path).startswith("/Users/m1/builds/otz-g4-save-recovery"):
                raise RuntimeError("Only the owned original close receipt may be reused")
            prior_bytes = prior_path.read_bytes()
            if sha(prior_bytes) != args.reuse_close_receipt_sha256:
                raise RuntimeError("Original close receipt changed")
            prior = json.loads(prior_bytes)
            if prior.get("scope") != report["scope"] or not prior.get("source_unchanged"):
                raise RuntimeError("Original close receipt has no unchanged source custody")
            if prior.get("host") != report["host"] or prior.get("swift") != report["swift"] or prior.get("sdk") != sdk:
                raise RuntimeError("Close receipt host/toolchain differs")
            for path in (UI, "Tests/HQ/original-editor-save-recovery/close_shell.py"):
                if prior["source_inputs"].get(path) != report["source_inputs"][path]:
                    raise RuntimeError("Accepted close source changed: " + path)
            previous_commands = {row["label"]: row for row in prior["commands"]}
            for label in ("baseline", "candidate"):
                if previous_commands[label + "-close-compile"].get("returncode") != 0:
                    raise RuntimeError("Original close compile did not pass")
                expected_exit = 1 if label == "baseline" else 0
                if previous_commands[label + "-close-run"].get("returncode") != expected_exit:
                    raise RuntimeError("Original close execution result differs")
            report["close_control_receipt"] = {
                "path": str(prior_path), "sha256": sha(prior_bytes),
                "source_commit": prior["source_commit"], "freshPass": False,
                "native_close_controls_replayed": 0,
                "scope": "exact unchanged close declarations and generated Foundation shell only"}
        for label, source in [("baseline", baseline_ui), ("candidate", candidate_ui)]:
            source_path = out / (label + "-close.swift")
            binding_path = out / (label + "-close-binding.json")
            binding = shell.make_shell(source, source_path, binding_path)
            binary = out / (label + "-close")
            if prior is not None:
                old = prior["close_shells"][label]
                old_root = prior_path.parent
                old_binding = json.loads((old_root / (label + "-close-binding.json")).read_text())
                rows = json.loads((old_root / (label + "-close-cases.json")).read_text())
                if binding != old["binding"] or old_binding != binding:
                    raise RuntimeError("Exact close method binding changed")
                if sha((old_root / (label + "-close.swift")).read_bytes()) != binding["shell_sha256"]:
                    raise RuntimeError("Original compiled close source changed")
                if sha((old_root / (label + "-close")).read_bytes()) != old["binary_sha256"]:
                    raise RuntimeError("Original executed close binary changed")
                if rows != old["cases"]:
                    raise RuntimeError("Original close execution rows changed")
                report["close_shells"][label] = dict(old, freshPass=False,
                    reused_from=str(prior_path), source_revalidated=True)
            else:
                run([swiftc, "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
                     "-sdk", sdk, "-target", "arm64-apple-macos15.0", str(source_path), "-o", str(binary)],
                    ROOT, out, label + "-close-compile", report, timeout=90)
                result_file = out / (label + "-close-cases.json")
                run([str(binary), str(result_file)], ROOT, out, label + "-close-run", report,
                    timeout=30, allowed=(0, 1) if label == "baseline" else (0,))
                rows = json.loads(result_file.read_text())
                report["close_shells"][label] = {"cases": rows,
                    "passed": sum(row["status"] == "PASS" for row in rows),
                    "failed": sum(row["status"] != "PASS" for row in rows),
                    "binding": binding, "binary_sha256": sha(binary.read_bytes()), "freshPass": True}
        if prior is not None:
            dump(out / "CLOSE-REUSE.json", {"receipt": report["close_control_receipt"],
                                           "close_shells": report["close_shells"]})
        expected_red = {"failed_save_programmatic_close_requires_explicit_discard",
                        "editing_programmatic_close_requires_explicit_discard",
                        "retained_window_callback_is_not_released_without_discard"}
        red = {row["name"] for row in report["close_shells"]["baseline"]["cases"] if row["status"] == "FAIL"}
        if red != expected_red:
            raise RuntimeError("Baseline close failures do not reproduce the exact observed defect")
        candidate = report["close_shells"]["candidate"]
        if candidate["failed"] or not all(candidate["binding"]["static_view_connections"].values()):
            raise RuntimeError("Candidate close/dismissal wiring incomplete")

        controls = captured["Tests/HQ/original-editor-save-recovery/SaveRecoveryControls.swift"].decode()
        names = re.findall(r'await run\("([a-z0-9_]+)"\)', controls)
        if names != CASES or len(set(names)) != len(CASES):
            raise RuntimeError("Required new named recovery cases changed")
        manifest = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "G4SaveRecovery", platforms: [.macOS(.v15)],
    dependencies: [.package(path: CORE_PATH)],
    targets: [.executableTarget(name: "G4SaveRecovery",
        dependencies: [.product(name: "OtzariaActionCore", package: "actions")],
        swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])],
        linkerSettings: [.linkedLibrary("sqlite3")])],
    swiftLanguageModes: [.v6])
""".replace("CORE_PATH", json.dumps(str(core)))
        (package / "Package.swift").write_text(manifest)
        command = [swift, "build", "--package-path", str(package),
                   "--scratch-path", str(out / "swift-build"), "-j", "1"]
        run(command, ROOT, out, "compile", report, timeout=480)
        bin_dir = run(command + ["--show-bin-path"], ROOT, out, "binary-path", report, timeout=30).strip()
        executable = Path(bin_dir) / "G4SaveRecovery"
        report["binary_sha256"] = sha(executable.read_bytes())
        fixture_root = out / "owned-fixtures"
        run([str(executable), str(fixture_root)], ROOT, out, "recovery-cases", report, timeout=120)
        rows = json.loads((fixture_root / "CASES.json").read_text())
        report["cases"] = rows
        report["summary"] = json.loads((fixture_root / "SUMMARY.json").read_text())
        report["scoped_storage"] = json.loads((fixture_root / "SCOPED-STORAGE.json").read_text())
        if [row["name"] for row in rows] != CASES or any(row["status"] != "PASS" for row in rows):
            raise RuntimeError("Missing or failing actual new recovery control")
        report["status"] = "PASS_APPLE_FOUNDATION_HOST_RECOVERY_AND_EXACT_CLOSE_BOUNDARY"
    except Exception as error:
        report["error"] = repr(error)
        report["status"] = "FAILED"
    finally:
        for path, data in captured.items():
            try:
                final = original(path)
                report["source_after"][path] = {"bytes": len(final), "sha256": sha(final)}
            except Exception as error:
                report["source_after"][path] = {"error": repr(error)}
        report["source_unchanged"] = report["source_inputs"] == report["source_after"]
        if not report["source_unchanged"]:
            report["status"] = "FAILED"
        for name in ("CASES.json", "SUMMARY.json", "SCOPED-STORAGE.json"):
            path = out / "owned-fixtures" / name
            if path.is_file():
                report[name] = json.loads(path.read_text())
        report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        dump(out / "RESULT.json", report)
        print(json.dumps({key: report.get(key) for key in ("status", "error", "source_commit", "source_unchanged", "summary")}))
    return 0 if report["status"].startswith("PASS_") else 1

if __name__ == "__main__":
    raise SystemExit(main())
