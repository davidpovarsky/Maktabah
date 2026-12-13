#!/usr/bin/env python3
"""Focused exact-source Hanlin note-selection controls; explicit UI boundaries.

Reads the producer's --source checkout, including uncommitted source, and uses
git HEAD only for files omitted by that checkout's sparse configuration. No app,
native SDK, renderer, persistence, system dispatch or release acceptance is given.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = "Tests/HQ/navigation/HanlinNoteDraftSelectionFixtures.swift"
SESSION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift"
BINDINGS = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift"
COMPONENT = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeComponentBinding.swift"
SELECTION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeReaderToolSource.swift"
OBSERVATION = "Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift"
WORKSPACE = "Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
PROTOCOLS = "Source/LibraryBackend/LibraryBackendProtocols.swift"
COORDINATOR = "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift"
INITIAL = "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift"
PAGING = "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift"
ACTION = "Source/Otzaria/Actions/Sources/OtzariaActionCore/"
DRAFT = ACTION + "Contracts/ActionNoteDraft.swift"
REFS = ACTION + "Contracts/ActionReferences.swift"
JSON = ACTION + "Contracts/ActionJSON.swift"
REQUEST = ACTION + "Contracts/ActionRequest.swift"
PORTS = ACTION + "Ports/ActionPorts.swift"
IDENTITY = "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift"
WINDOW = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWindowObservation.swift"
ROOT_PUBLICATION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSearchEntry.swift"
WORKSPACE_OWNER = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeWorkspaceOwner.swift"
EXPECTED = [
    "original_finish_handoff_retain_apply_setter_allows_live_selection",
    "capture_requires_live_matching_non_nil_chat",
    "capture_rejects_pending_initial_content",
    "capture_rejects_selection_without_original_anchor",
    "handoff_before_actual_dismissal_permanently_retires",
    "premature_selection_validation_permanently_retires",
    "duplicate_handoff_retires_the_existing_selection_fence",
    "pre_handoff_chat_A_B_nil_cannot_revive_A",
    "post_handoff_chat_nil_B_nil_cannot_revive_selection",
    "selection_range_ABA_is_one_way_before_handoff",
    "source_text_ABA_is_one_way_after_handoff",
    "same_initial_content_start_and_cancel_retires_captured_source",
    "initial_content_replacement_after_handoff_retires_source",
    "detach_reattach_equal_owner_id_reader_before_handoff_rejected",
    "detach_reattach_equal_owner_id_reader_after_handoff_rejected",
    "manager_replacement_with_same_reader_and_tab_rejected",
    "mounted_foreground_ABA_retires_lifetime",
    "original_note_publication_ABA_before_handoff_rejected",
    "owner_getter_reentry_retires_outer_handoff_even_when_caught",
    "presentation_getter_reentry_retires_outer_handoff_even_when_caught",
    "reader_getter_reentry_retires_selection_even_when_caught",
    "original_root_settings_setter_ABA_before_handoff_rejected",
    "original_root_selection_setter_ABA_before_handoff_rejected",
    "original_window_source_detach_reattach_same_window_rejected",
    "original_workspace_owner_replace_ABA_before_handoff_rejected",
    "original_search_publication_restored_false_before_handoff_rejected",
    "original_annotation_publication_restored_false_before_handoff_rejected",
    "workspace_attachment_observation_ABA_before_handoff_rejected",
    "original_history_is_captured_before_first_owner_getter",
    "capture_requires_original_root_window_and_authoritative_workspace",
    "final_annotation_callback_original_root_settings_ABA_during_capture_rejected",
    "final_annotation_callback_original_root_settings_ABA_during_handoff_rejected",
    "final_annotation_callback_original_window_history_during_handoff_rejected",
    "final_annotation_callback_original_workspace_owner_ABA_during_handoff_rejected",
    "final_annotation_callback_original_search_history_during_handoff_rejected",
    "final_annotation_callback_own_annotation_history_during_handoff_rejected",
    "cancelled_capture_never_returns_a_request",
    "cancelled_handoff_cannot_be_retried_uncancelled",
    "cancelled_selection_cannot_be_retried_uncancelled",
    "canonical_anchor_without_rendered_segment_survives_original_full_note_path",
    "canonical_rendered_selection_preserves_original_no_anchor_path",
    "canonical_note_fallback_rejects_wrong_anchor_book_id",
    "canonical_note_fallback_requires_exact_line_index",
    "canonical_note_fallback_requires_exact_original_range",
    "canonical_note_fallback_keeps_original_utf16_scalar_boundary_guard"
]


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def block(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Require one exact original declaration: " + marker)
    start = text.index(marker)
    end = text.index("{", start) + 1
    depth = 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--artifacts-dir", type=Path, required=True)
    parser.add_argument("--expected-session-sha256", required=True)
    parser.add_argument("--session-input", type=Path,
                        help="Explicit immutable historical SceneSession snapshot; all other inputs use --source")
    parser.add_argument("--swiftc", default=shutil.which("swiftc"))
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9a-f]{64}", args.expected_session_sha256):
        raise SystemExit("Exact reviewed producer file SHA-256 is required")
    if not args.swiftc:
        raise SystemExit("Use the existing portable Swift compiler")
    source = args.source.resolve()
    out = args.artifacts_dir.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        raise SystemExit("Preserve prior evidence; use an empty artifacts directory")
    inputs_dir = out / "original-inputs"
    inputs_dir.mkdir()
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=source, text=True).strip()
    report = {"status": "RUNNING", "source_root": str(source), "source_head": head,
              "started_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "source_inputs": {}, "extractions": {}, "native_passes": 0}

    def save():
        (out / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    raw_inputs = {}

    def read(path):
        physical = source / path
        if path == SESSION and args.session_input is not None:
            raw = args.session_input.resolve().read_bytes()
            origin = "retained snapshot: " + str(args.session_input.resolve())
        elif physical.is_file():
            raw = physical.read_bytes()
            origin = "worktree"
        else:
            tracked = subprocess.check_output(["git", "ls-files", "-t", "--", path], cwd=source, text=True)
            if tracked != "S " + path + "\n":
                raise SystemExit("Refuse missing input that is not an exact sparse omission: " + path)
            raw = subprocess.check_output(["git", "show", head + ":" + path], cwd=source)
            origin = "sparse-checkout HEAD"
        raw_inputs[path] = raw
        report["source_inputs"][path] = {"sha256": digest(raw), "bytes": len(raw), "origin": origin}
        retained = inputs_dir / path
        retained.parent.mkdir(parents=True, exist_ok=True)
        retained.write_bytes(raw)
        return raw.decode("utf-8")

    def extract(path, marker):
        text = texts[path]
        value = block(text, marker)
        report["extractions"][marker] = {"source": path, "sha256": digest(value.encode()), "bytes": len(value.encode())}
        return value

    paths = (SESSION, BINDINGS, COMPONENT, SELECTION, OBSERVATION, WORKSPACE,
             MODELS, PROTOCOLS, COORDINATOR, INITIAL, PAGING, DRAFT, REFS, JSON, REQUEST, PORTS, IDENTITY,
             WINDOW, ROOT_PUBLICATION, WORKSPACE_OWNER)
    texts = {path: read(path) for path in paths}
    if digest(raw_inputs[SESSION]) != args.expected_session_sha256:
        raise SystemExit("Producer differs from the reviewed exact source")
    fixture = (ROOT / FIXTURE).read_text(encoding="utf-8")
    expected = re.findall(r'check(?:Async)?\("([^\"]+)"', fixture)
    if expected != EXPECTED or len(expected) != len(set(expected)):
        raise SystemExit("Declare distinct focused controls")
    units = ["import Foundation", "import Observation", "import Synchronization"]
    for marker in ("enum BackendID:", "struct BackendCapabilities:", "enum TextPosition:",
                   "struct TextLocator:", "struct LibraryReaderDestination:", "enum LibraryReaderTextMode:"):
        units.append(extract(MODELS, marker))
    units += [extract(PROTOCOLS, "struct LibraryTextVersionSelection:"),
              extract(PAGING, "enum ReaderScrollTarget:"), texts[COORDINATOR], texts[INITIAL], texts[JSON]]
    for path, marker in ((REQUEST, "public enum ActionBackendID:"),
                         (PORTS, "public enum ActionPortError:"),
                         (REFS, "public enum ActionTextPosition:"),
                         (REFS, "public struct ActionTextRef:"),
                         (DRAFT, "public struct ActionNoteDraftRequest:"),
                         (DRAFT, "public enum ActionNoteDraftSelection"),
                         (IDENTITY, "enum ActionAppIdentityBridge"),
                         (OBSERVATION, "@MainActor\npublic final class NativeComponentSourcePublication"),
                         (OBSERVATION, "public final class NativeComponentSourceObservation"),
                         (COMPONENT, "@MainActor final class MaktabahNativeComponentSourceObservation"),
                         (BINDINGS, "@MainActor final class MaktabahNativeInspectorBinding"),
                         (BINDINGS, "@MainActor final class MaktabahNativeNoteEditorOwner"),
                         (BINDINGS, "@MainActor final class MaktabahNativeNoteDraftBinding"),
                         (SELECTION, "@MainActor final class MaktabahNativeReaderToolSelection"),
                         (SESSION, "@MainActor final class MaktabahNativeWindowSource"),
                         (WINDOW, "@MainActor\nfinal class MaktabahNativeWindowObservation"),
                         (ROOT_PUBLICATION, "@MainActor\nfinal class MaktabahNativeRootPublicationSource"),
                         (WORKSPACE_OWNER, "@MainActor protocol MaktabahNativeWorkspaceOwnerObserver:"),
                         (WORKSPACE_OWNER, "@MainActor @Observable final class MaktabahNativeWorkspaceOwner"),
                         (WORKSPACE_OWNER, "@MainActor final class MaktabahNativeWorkspaceProjectionSource")):
        units.append(extract(path, marker))
    scene_markers = (
        "    func captureHanlinNoteDraftSelection(", "    func beginStudyChatPresentation(",
        "    func finishStudyChatPresentation(", "    func isStudyChatContextReady(",
        "    var isPresentationReady: Bool", "    func canPrepareNoteDraft(",
        "    func retainNoteDraft(", "    private func advanceReaderToolEditorPublication(",
        "    func originalNoteEditorStateWillChange(", "    func attachNoteEditor(",
        "    func detachNoteEditor(",
        "    func captureHistoryReaderWindow()",
        "    private func captureHistoryReaderWindow(annotationEditorOwner:",
        "    private func captureHistoryReaderWindow(searchPresentation:",
        "    private func retainHistorySearchPresentationObservation(",
        "    func retainOriginalAnnotationPresentationObservation(",
        "    private func retainOriginalAnnotationEditorPresentationObservation(",
        "    func retainOriginalWindowObservation(",
        "    func attachWindowSource(",
        "    func observeAnnotationPresentation(",
        "    func originalAnnotationPresentationWillChange(",
        "    func removeAnnotationPresentation(",
        "    private func advanceOriginalAnnotationPresentationPublication(",
        "    func observeSearchPresentation(",
        "    func originalSearchPresentationWillChange(",
        "    func removeSearchPresentation(",
        "    private func advanceOriginalSearchPresentationPublication(",
        "    private var hasOriginalAnnotationPresentation:")
    scene_methods = "\n\n".join(extract(SESSION, marker) for marker in scene_markers)
    setter = extract(WORKSPACE, "    private func setEditingAnnotation(")
    # Access widening in the explicit fixture only; the original body is exact.
    setter = setter.replace("    private func ", "    func ", 1)
    report["compiled_setter_sha256"] = digest(setter.encode())
    counter = [line for line in texts[SESSION].splitlines() if "var studyChatPresentationRevision:" in line]
    if len(counter) > 1:
        raise SystemExit("Ambiguous original chat revision declaration")
    counter = counter[0] if counter else ""
    report["chat_revision_declaration_sha256"] = digest(counter.encode()) if counter else None
    history_fields = []
    for name in ("windowSource", "windowSourceRevision", "annotationPresentationOwner",
                 "annotationPresentationBlocked", "annotationPresentationPublicationRevision",
                 "searchPresentationOwner", "searchPresentationPublicationRevision", "searchPresentationBlocked"):
        lines = [line for line in texts[SESSION].splitlines() if "var " + name + ":" in line]
        if len(lines) != 1:
            raise SystemExit("Require exact original history field: " + name)
        history_fields.append(lines[0])
    history_fields = "\n".join(history_fields)
    report["history_field_declarations_sha256"] = digest(history_fields.encode())
    for marker, body in (("// ORIGINAL_SCENE_METHODS", scene_methods), ("// ORIGINAL_WORKSPACE_SETTER", setter),
                         ("// ORIGINAL_CHAT_REVISION_DECLARATION", counter),
                         ("// ORIGINAL_HISTORY_DECLARATIONS", history_fields)):
        if fixture.count(marker) != 1:
            raise SystemExit("Require one fixture insertion point")
        fixture = fixture.replace(marker, body)
    unit = out / "ExactHanlinNoteDraftSelection.swift"
    unit.write_text("\n\n".join(units) + "\n\n" + fixture, encoding="utf-8")
    exe = out / "HanlinNoteDraftSelectionControls"
    report.update(expected=expected, expected_count=len(expected),
                  fixture_sha256=digest((ROOT / FIXTURE).read_bytes()),
                  driver_sha256=digest(Path(__file__).read_bytes()), generated_unit_sha256=digest(unit.read_bytes()),
                  compiler=subprocess.check_output([args.swiftc, "--version"], text=True).strip(),
                  boundary="Exact producer and original scene methods including the complete captureHistoryReaderWindow helper chain, original search/annotation publication methods, complete original root publication source, window source/observation, workspace owner/projection, ReaderToolSelection, InspectorBinding, NoteDraftBinding, NoteEditorOwner, one-shot observation/wrapper, ReaderContentLoadCoordinator/InitialContentRequest, Action selection/identity types and workspace setter body. Explicit observable scene/reader/manager/StudyWorkspaceNavigationAdapter, UIKit, Binding, Combine publisher, inactive TOC parent, visibility/factory boundary doubles. Original root/window/workspace-owner histories execute; synthetic workspace mapping inputs are not native mapping authority. No native presentation, actual renderer execution, SDK/Core permission, storage, provider or OS acceptance.")
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library", str(unit), "-o", str(exe)]
    report["command"] = command
    save()
    start = time.monotonic()
    with (out / "compile.log").open("w", encoding="utf-8") as log:
        child = subprocess.Popen(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)
        report["compiler_pid"] = child.pid
        save()
        try:
            report["compile_exit"] = child.wait(timeout=120)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()
            report.update(compile_exit=124, compile_timeout=True)
    report["compile_seconds"] = round(time.monotonic() - start, 3)
    report["compiler_warnings"] = (out / "compile.log").read_text(errors="replace").count("warning:")
    text = ""
    if report["compile_exit"] == 0:
        start = time.monotonic()
        result = subprocess.run([str(exe)], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", timeout=30)
        text = result.stdout + result.stderr
        (out / "tests.log").write_text(text, encoding="utf-8")
        report.update(test_exit=result.returncode, test_seconds=round(time.monotonic() - start, 3), executable_sha256=digest(exe.read_bytes()))
    report["executed"] = re.findall(r"^(?:PASS|FAIL) (\S+)", text, re.M)
    report["passed"] = re.findall(r"^PASS (\S+)$", text, re.M)
    report["failed"] = re.findall(r"^FAIL (\S+)", text, re.M)
    unchanged = True
    for path, raw in raw_inputs.items():
        origin = report["source_inputs"][path]["origin"]
        current = (args.session_input.resolve().read_bytes() if origin.startswith("retained snapshot:")
                   else (source / path).read_bytes() if origin == "worktree"
                   else subprocess.check_output(["git", "show", head + ":" + path], cwd=source))
        unchanged = unchanged and current == raw
    report["source_inputs_unchanged"] = unchanged
    ok = report["compile_exit"] == 0 and report.get("test_exit") == 0 and report["executed"] == expected and not report["failed"] and unchanged
    report.update(status="PASS_SOURCE_METHODS_ONLY" if ok else "FAIL", finished_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
    save()
    print(json.dumps(report))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
