#!/usr/bin/env python3
"""Exercise exact Save Global/Restore callbacks against the original store.

Reader publication, Book and localized status presentation are explicit
boundaries. Only the original shared initializer is redirected to its existing
UserDefaults constructor in a fresh suite. No store/model/callback logic is
substituted. This is not a rendered SwiftUI, restart or application test.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import uuid

SCENARIOS = (
    "current", "latest_values", "same_work_new_section", "same_work_new_category",
    "work_changed", "backend_changed", "identity_removed", "identity_appeared",
    "no_identity_unchanged", "fresh_after_change", "independent_reader",
)
CASES = tuple(f"{consumer}_{case}" for consumer in ("global", "restore") for case in SCENARIOS) + ("global_future_version_refused",)
CONTROL = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
PREFERENCES = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/study-layout/StudyRemainingDefaultsOwnerControls.swift"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def callback(text, anchor):
    if text.count(anchor) != 1:
        raise RuntimeError("Original callback anchor is missing or ambiguous")
    start = text.index(anchor) + len(anchor)
    depth, quoted, escaped = 1, False, False
    for end in range(start, len(text)):
        ch = text[end]
        if quoted:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                quoted = False
        elif ch == '"':
            quoted = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[start:end]
    raise RuntimeError("Unclosed original callback")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True)
    parser.add_argument("--module-cache", required=True)
    parser.add_argument("--source-ref")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    out = Path(args.output)
    cache = Path(args.module_cache)
    if not out.is_absolute() or out.exists():
        raise RuntimeError("A fresh absolute evidence path is required")
    if not cache.is_absolute() or not cache.is_dir() or cache.resolve() != cache:
        raise RuntimeError("An existing private absolute module cache is required")
    cache.relative_to(root / "build")
    out.mkdir(parents=True)
    if out.resolve() != out:
        raise RuntimeError("Aliased evidence root")

    def read(relative):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show", args.source_ref + ":" + relative])
        return (root / relative).read_bytes()

    sources = {p: read(p) for p in (CONTROL, PREFERENCES, MODELS)}
    control = sources[CONTROL].decode()
    anchors = {
        "global": 'Button(text("Layout and Size for All Books", "פריסה וגודל לכל הספרים")) {',
        "restore": 'Button(text("Restore Saved Defaults", "שחזור ברירות המחדל השמורות")) {',
    }
    callbacks = {key: callback(control, value) for key, value in anchors.items()}
    options = control[control.index("struct LibraryStudyLayoutOptions:"):]
    capture = "    var body: some View {\n        let work = viewModel.studyLayoutWorkIdentity\n"
    if options.count(capture) != 1:
        raise RuntimeError("The existing options body must capture the actual work identity")
    models = sources[MODELS].decode()
    identity = models[:models.index("/// A canonical reader destination:")]
    prefs = sources[PREFERENCES].decode()
    original_shared = "    static let shared = LibraryStudyLayoutDefaults()"
    isolated_shared = ("    static let shared = LibraryStudyLayoutDefaults("
                       "defaults: TestDefaultsBoundary.defaults, "
                       "storageKey: TestDefaultsBoundary.storageKey)")
    if prefs.count(original_shared) != 1:
        raise RuntimeError("Original explicit shared initializer changed")
    isolated = prefs.replace(original_shared, isolated_shared)
    if isolated.replace(isolated_shared, original_shared) != prefs:
        raise RuntimeError("Unexpected store source change")
    template = (root / FIXTURE).read_text()
    fixture = template
    for key, body in callbacks.items():
        marker = "/*__" + key.upper() + "_ACTION__*/"
        if fixture.count(marker) != 1:
            raise RuntimeError("Missing exact callback fixture marker")
        fixture = fixture.replace(marker, body)
    generated = {"CanonicalIdentity.swift": identity, "OriginalPreferences.swift": isolated,
                 "OriginalCallbackControls.swift": fixture}
    for name, text in generated.items():
        (out / name).write_text(text)
    inputs = out / "inputs"
    inputs.mkdir()
    for path, raw in sources.items():
        (inputs / Path(path).name).write_bytes(raw)
    (inputs / Path(FIXTURE).name).write_text(template)
    runner = Path(__file__).read_bytes()
    (inputs / Path(__file__).name).write_bytes(runner)
    metadata = {
        "scope": "EXACT_ORIGINAL_CALLBACKS_AND_FOUNDATION_DEFAULTS_NO_RENDERED_APP_ACCEPTANCE",
        "source_ref": args.source_ref or subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip(),
        "sources": {p: {"bytes": len(raw), "sha256": sha(raw)} for p, raw in sources.items()},
        "fixture_sha256": sha(template.encode()), "runner_sha256": sha(runner),
        "original_callback_sha256": {key: sha(value.encode()) for key, value in callbacks.items()},
        "captured_work_in_original_body": True,
        "identity_prefix_sha256": sha(identity.encode()),
        "generated_sha256": {name: sha(text.encode()) for name, text in generated.items()},
        "isolated_store_seam": {"original": original_shared, "replacement": isolated_shared,
                                "inverse_exact": True, "methods_changed": 0,
                                "original_constructor": "init(defaults:storageKey:)"},
        "boundary": ["Reader publication", "Book category", "localized status presentation"],
        "native_app": "NOT_RUN", "swiftui_rendering": "NOT_RUN", "cold_restart": "NOT_RUN",
    }
    write_json(out / "SOURCE.json", metadata)
    if args.prepare_only:
        print(json.dumps({"status": "PREPARED_ONLY", "source": metadata}))
        return 0
    toolchain = subprocess.run(["xcrun", "swiftc", "--version"], text=True, capture_output=True)
    (out / "toolchain.txt").write_text(toolchain.stdout + toolchain.stderr)
    if toolchain.returncode:
        return toolchain.returncode
    executable = out / "StudyRemainingDefaultsOwnerChecks"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
               "-strict-concurrency=complete", "-warnings-as-errors", "-module-cache-path", str(cache),
               *[str(out / name) for name in generated], "-o", str(executable)]
    write_json(out / "compile-command.json", command)
    compiled = subprocess.run(command, text=True, capture_output=True)
    (out / "compile.stdout.log").write_text(compiled.stdout)
    (out / "compile.stderr.log").write_text(compiled.stderr)
    if compiled.returncode:
        write_json(out / "RESULT.json", {"status": "COMPILE_FAILED", "returncode": compiled.returncode,
                                        "cases_executed": 0, "source": metadata})
        return compiled.returncode
    results = []
    for name in CASES:
        suite = "OTZStudyRemainingDefaultsOwner." + str(uuid.uuid4())
        env = dict(os.environ, OTZ_STUDY_DEFAULTS_SUITE=suite)
        proc = subprocess.run([str(executable), name], text=True, capture_output=True, env=env, timeout=30)
        (out / (name + ".stdout.log")).write_text(proc.stdout)
        (out / (name + ".stderr.log")).write_text(proc.stderr)
        try:
            row = json.loads(proc.stdout.strip())
        except Exception:
            row = {"case": name, "status": "INVALID_OUTPUT", "assertions": 0}
        row["returncode"] = proc.returncode
        row["suite"] = suite
        if proc.returncode == 0 and row.get("status") != "PASS":
            raise RuntimeError("Case return/status mismatch")
        results.append(row)
    passed = sum(row["returncode"] == 0 and row.get("status") == "PASS" for row in results)
    receipt = {"status": "PASS" if passed == len(CASES) else "FAIL", "passed": passed,
               "failed": len(CASES) - passed, "total": len(CASES),
               "assertions": sum(row.get("assertions", 0) for row in results), "cases": results,
               "source": metadata, "compile_returncode": compiled.returncode,
               "native_app": "NOT_RUN", "swiftui_rendering": "NOT_RUN", "cold_restart": "NOT_RUN"}
    write_json(out / "RESULT.json", receipt)
    print(json.dumps({key: receipt[key] for key in ("status", "passed", "failed", "total", "assertions")}))
    return 0 if passed == len(CASES) else 1


if __name__ == "__main__":
    raise SystemExit(main())
