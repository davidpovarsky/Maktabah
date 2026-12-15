#!/usr/bin/env python3
"""Run the original two Save Defaults callbacks against the original store.

Reader/presentation state are explicit boundaries. The original store's one
shared initializer is bound to its existing isolated UserDefaults initializer.
No persistence method, model, callback logic, or product implementation is
substituted. The historical 29 preferences/session tests are not replayed.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import uuid

CASES = (
    "work_equivalent_key", "category_equivalent_key", "work_current", "work_latest_preferences", "work_same_work_new_section",
    "work_same_work_new_category", "work_changed_work", "work_changed_backend",
    "work_missing_identity", "category_current", "category_latest_preferences",
    "category_same_work_new_section", "category_changed_work",
    "category_changed_backend", "category_changed_category",
    "category_missing_identity", "category_missing_category",
)
CONTROL = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
PREFERENCES = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
FIXTURE = "Tests/HQ/study-layout/StudyDefaultsOwnerControls.swift"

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
    parser.add_argument("--source-ref")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    out = Path(args.output)
    if not out.is_absolute() or out.exists():
        raise RuntimeError("A fresh absolute evidence path is required")
    out.mkdir(parents=True)
    if out.resolve() != out:
        raise RuntimeError("Aliased evidence root")
    def read(relative):
        if args.source_ref:
            return subprocess.check_output(["git", "-C", str(root), "show",
                                            args.source_ref + ":" + relative])
        return (root / relative).read_bytes()
    sources = {p: read(p) for p in (CONTROL, PREFERENCES, MODELS)}
    control = sources[CONTROL].decode()
    work = callback(control, 'Button(text("For This Book", "לספר הזה")) {')
    category = callback(control, 'Button(text("Layout and Size for This Category", "פריסה וגודל לקטגוריה הזאת")) {')
    models = sources[MODELS].decode()
    identity = models[:models.index("/// A canonical reader destination:")]
    prefs = sources[PREFERENCES].decode()
    original_shared = "    static let shared = LibraryStudyLayoutDefaults()"
    isolated_shared = ("    static let shared = LibraryStudyLayoutDefaults("
                       "defaults: TestDefaultsBoundary.defaults, "
                       "storageKey: TestDefaultsBoundary.storageKey)")
    if prefs.count(original_shared) != 1:
        raise RuntimeError("The original explicit shared initializer changed")
    isolated = prefs.replace(original_shared, isolated_shared)
    if isolated.replace(isolated_shared, original_shared) != prefs:
        raise RuntimeError("Unexpected store source change")
    template = (root / FIXTURE).read_text()
    for marker in ("/*__WORK_ACTION__*/", "/*__CATEGORY_ACTION__*/"):
        if template.count(marker) != 1:
            raise RuntimeError("Missing exact callback fixture marker")
    fixture = template.replace("/*__WORK_ACTION__*/", work).replace("/*__CATEGORY_ACTION__*/", category)
    generated = {
        "CanonicalIdentity.swift": identity,
        "OriginalPreferences.swift": isolated,
        "OriginalCallbackControls.swift": fixture,
    }
    for name, text in generated.items():
        (out / name).write_text(text)
    metadata = {
        "scope": "ORIGINAL_CALLBACKS_AND_FOUNDATION_DEFAULTS_NO_SWIFTUI_APP_ACCEPTANCE",
        "source_ref": args.source_ref or subprocess.check_output(
            ["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip(),
        "sources": {p: {"bytes": len(raw), "sha256": sha(raw)} for p, raw in sources.items()},
        "fixture_sha256": sha(template.encode()),
        "original_callback_sha256": {"work": sha(work.encode()), "category": sha(category.encode())},
        "identity_prefix_sha256": sha(identity.encode()),
        "generated_sha256": {name: sha(text.encode()) for name, text in generated.items()},
        "isolated_store_seam": {
            "original": original_shared, "replacement": isolated_shared,
            "inverse_exact": True, "methods_changed": 0,
            "original_constructor": "init(defaults:storageKey:)",
        },
        "boundary": ["Reader state", "Book category", "Localized status presentation"],
        "native_app": "NOT_RUN", "swiftui_rendering": "NOT_RUN",
    }
    write_json(out / "SOURCE.json", metadata)
    toolchain = subprocess.run(["xcrun", "swiftc", "--version"], text=True, capture_output=True)
    (out / "toolchain.txt").write_text(toolchain.stdout + toolchain.stderr)
    if toolchain.returncode:
        return toolchain.returncode
    executable = out / "StudyDefaultsOwnerChecks"
    module_cache = out.parent / "swift-module-cache"
    command = ["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6",
               "-strict-concurrency=complete", "-warnings-as-errors",
               "-module-cache-path", str(module_cache),
               *[str(out / x) for x in generated], "-o", str(executable)]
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
        suite = "OTZStudyDefaultsOwner." + str(uuid.uuid4())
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
    passed = sum(x["returncode"] == 0 and x.get("status") == "PASS" for x in results)
    receipt = {"status": "PASS" if passed == len(CASES) else "FAIL",
               "passed": passed, "failed": len(CASES) - passed, "total": len(CASES),
               "assertions": sum(x.get("assertions", 0) for x in results),
               "cases": results, "source": metadata, "compile_returncode": compiled.returncode,
               "native_app": "NOT_RUN", "swiftui_rendering": "NOT_RUN"}
    write_json(out / "RESULT.json", receipt)
    print(json.dumps({k:receipt[k] for k in ("status", "passed", "failed", "total", "assertions")}))
    return 0 if passed == len(CASES) else 1

if __name__ == "__main__":
    raise SystemExit(main())
