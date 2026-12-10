#!/usr/bin/env python3
"""Run the complete original quick-editor lock control with explicit UIKit ports.

This is a source-component reproduction. It does not exercise native UIKit,
SwiftUI, storage, provider authority, process-durable drafts or an app host.
The same eleven behavioral cases run against each unchanged source variant.
"""
from pathlib import Path
import argparse, datetime, hashlib, json, subprocess, sys

CASES = [
    "same_owner_prior_flags",
    "same_owner_prior_disabled",
    "same_owner_source_edit",
    "replacement_view_is_untouched",
    "replacement_id_is_untouched",
    "old_token_cannot_unlock_next_operation",
    "same_view_remount_preserves_new_flags",
    "same_view_new_window_preserves_new_flags",
    "detached_view_preserves_current_flags",
    "reentrant_focus_drain_preserves_replacement_flags",
    "released_window_preserves_current_flags",
]

def sha(data):
    return hashlib.sha256(data).hexdigest()

def declaration(text, marker):
    start = text.index(marker)
    opening = text.index("{", start)
    depth, end = 1, opening + 1
    # These exact declarations contain balanced braces and no brace literals.
    while depth:
        if text[end] == "{":
            depth += 1
        elif text[end] == "}":
            depth -= 1
        end += 1
    return text[start:end], start, end

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=Path, required=True)
    ap.add_argument("--output", type=Path, required=True)
    ap.add_argument("--swiftc", type=Path, required=True)
    ap.add_argument("--module-cache", type=Path, required=True)
    a = ap.parse_args()
    source, out = a.source.resolve(), a.output.resolve()
    module_cache = a.module_cache.resolve(strict=True)
    if not module_cache.is_dir():
        raise ValueError("The existing private module cache must be a directory")
    out.mkdir(parents=True, exist_ok=False)
    version = subprocess.run([str(a.swiftc), "--version"], text=True, capture_output=True, check=True)
    (out / "swift-version.txt").write_text(version.stdout + version.stderr)
    contract = (source / "AnnotationEditorDraftSwitch.swift").read_text()
    common = []
    extractions = []
    for marker in (
        "enum AnnotationEditorSwitchError:",
        "struct AnnotationEditorPlainDraftSnapshot:",
        "@MainActor\nstruct AnnotationEditorPlainDraftAccess",
    ):
        body, start, end = declaration(contract, marker)
        common.append(body)
        extractions.append({"source": "AnnotationEditorDraftSwitch.swift",
            "sourceSHA256": sha(contract.encode()), "start": start, "end": end,
            "excerptSHA256": sha(body.encode()), "verbatim": True})
    controls = (source / "Controls.swift").read_text()
    assert controls.count("@MainActor @main") == 1
    results = {}
    inputs = {}
    for variant in ("baseline", "candidate"):
        original = (source / variant / "AnnotationOriginalEditorProductionUI.swift").read_text()
        body, start, end = declaration(original,
            "@MainActor @Observable\nfinal class AnnotationOriginalEditorPlainDraftControl")
        extractions.append({"source": variant + "/AnnotationOriginalEditorProductionUI.swift",
            "sourceSHA256": sha(original.encode()), "start": start, "end": end,
            "excerptSHA256": sha(body.encode()), "verbatim": True})
        target = out / variant
        target.mkdir()
        swift = target / "OriginalControlCases.swift"
        swift.write_text(controls + "\n\n" + "\n\n".join(common) + "\n\n" + body + "\n")
        binary = target / ("controls.exe" if sys.platform == "win32" else "controls")
        command = [str(a.swiftc), "-swift-version", "6", "-parse-as-library",
            "-module-cache-path", str(module_cache), str(swift), "-o", str(binary)]
        (target / "compile-command.json").write_text(json.dumps(command, indent=2) + "\n")
        started = datetime.datetime.now(datetime.timezone.utc).isoformat()
        compiler = subprocess.Popen(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        (target / "compiler-start.json").write_text(json.dumps({"pid": compiler.pid,
            "started_at": started, "command": command}, indent=2) + "\n")
        try:
            stdout, stderr = compiler.communicate(timeout=45)
        except subprocess.TimeoutExpired:
            compiler.terminate()
            try:
                stdout, stderr = compiler.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                compiler.kill()
                stdout, stderr = compiler.communicate(timeout=5)
            (target / "compile.stdout.log").write_text(stdout)
            (target / "compile.stderr.log").write_text(stderr)
            raise
        compile_result = subprocess.CompletedProcess(command, compiler.returncode, stdout, stderr)
        (target / "compiler-terminal.json").write_text(json.dumps({"pid": compiler.pid,
            "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "returncode": compiler.returncode}, indent=2) + "\n")
        (target / "compile.stdout.log").write_text(compile_result.stdout)
        (target / "compile.stderr.log").write_text(compile_result.stderr)
        cases = []
        if compile_result.returncode == 0:
            for case in CASES:
                run = subprocess.run([str(binary), case], text=True, capture_output=True, timeout=10)
                (target / (case + ".stdout.log")).write_text(run.stdout)
                (target / (case + ".stderr.log")).write_text(run.stderr)
                row = json.loads(run.stdout)
                row["returncode"] = run.returncode
                cases.append(row)
        results[variant] = {"compile_returncode": compile_result.returncode,
            "cases": cases, "passed": sum(x["status"] == "PASS" for x in cases),
            "failed": sum(x["status"] != "PASS" for x in cases),
            "assertions": sum(x["assertions"] for x in cases)}
        inputs[variant] = {"whole_original_source_sha256": sha(original.encode()),
            "complete_controller_sha256": sha(body.encode()),
            "generated_cases_sha256": sha(swift.read_bytes())}
    result = {"schema": "otz.original-quick-editor-unlock-controls/1",
        "scope": "COMPLETE_ORIGINAL_CONTROL_WITH_EXPLICIT_UIKIT_FIXTURE_BOUNDARY",
        "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "inputs": inputs, "results": results,
        "native_UI_or_app_acceptance": False,
        "original_storage_or_provider_authority_changed": False}
    (out / "EXTRACTIONS.json").write_text(json.dumps(extractions, indent=2, sort_keys=True) + "\n")
    (out / "RESULT.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps(result))
    expected_failures = set(CASES[6:])
    baseline = results["baseline"]
    candidate = results["candidate"]
    good = (baseline["compile_returncode"] == candidate["compile_returncode"] == 0
        and len(baseline["cases"]) == len(candidate["cases"]) == len(CASES)
        and {x["case"] for x in baseline["cases"] if x["status"] != "PASS"} == expected_failures
        and candidate["passed"] == len(CASES))
    raise SystemExit(0 if good else 1)

if __name__ == "__main__":
    main()
