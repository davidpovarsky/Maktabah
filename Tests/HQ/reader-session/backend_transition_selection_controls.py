#!/usr/bin/env python3
"""Original backend transaction with isolated filesystem/defaults and explicit UI receivers.

No existing acceptance suite is rerun. The entire original adapter, coordinator,
session DTO, repair, book model and neutral source closure are compiled. Eight
original navigation methods plus ReaderTab/activeTab are extracted verbatim.
Only the two shared owner constructors are reversibly scoped to fresh fixture
roots/defaults. No application, renderer, transport or UIKit result is claimed.
"""
import argparse
import hashlib
import json
import os
import pathlib
import platform
import signal
import subprocess
import time

NAV = "Source/UI/iOS/Managers/iOSNavigationManager.swift"
CLEAN = "Source/Core/TextProcessing/String+TextCleaning.swift"
SOURCES = [
    "Source/ChavrusaText/Navigation/BackendNavigationAdapter.swift",
    "Source/LibraryBackend/BackendCoordinator.swift",
    "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
    "Source/ChavrusaText/Navigation/ReaderSessionRestoreCoordinator.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/Core/AppCoordinator/AppMode.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
]
METHODS = [
    "    func prepareTransition(from currentBackend:",
    "    func prepareTransitionAsync(from currentBackend:",
    "    func publishTransition(to targetBackend:",
    "    func completeTransition(to targetBackend:",
    "    func abortTransition(from currentBackend:",
    "    private func clearTabsForBackendSwitch() {",
    "    private func createTabSessions(from tabs:",
    "    func persistCurrentSession(immediate:",
]
CASES = [
    "roundtrip-remote", "roundtrip-embedded", "roundtrip-reverse",
    "missing-active", "stale-active", "empty-target", "invalid-mode", "clean-target",
    "late-resolve", "participant-failure", "third-participant-failure", "cancelled",
    "flush-rollback", "default-adapter-contract",
]
SEAMS = {
    SOURCES[0]: (
        "static let shared = BackendNavigationAdapter()",
        "static let shared = BackendNavigationAdapter(storageDirectory: FixtureEnvironment.backendSnapshots)"),
    SOURCES[1]: (
        "static let shared = BackendCoordinator()",
        "static let shared = BackendCoordinator(defaults: FixtureEnvironment.defaults, sessionSnapshots: BackendNavigationAdapter.shared)"),
}
def digest(data):
    return hashlib.sha256(data).hexdigest()

def declaration(text, marker):
    assert text.count(marker) == 1, (marker, text.count(marker))
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise ValueError("unclosed declaration " + marker)

def run_owned(argv, stdout_path, stderr_path, timeout):
    started = time.time()
    with stdout_path.open("wb") as stdout, stderr_path.open("wb") as stderr:
        process = subprocess.Popen(argv, stdout=stdout, stderr=stderr, start_new_session=True)
        timed_out = False
        try:
            rc = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                rc = process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                rc = process.wait(timeout=3)
    try:
        os.killpg(process.pid, 0)
        group_empty = False
    except ProcessLookupError:
        group_empty = True
    return {"argv": argv, "pid": process.pid, "started_at": started, "finished_at": time.time(),
            "returncode": rc, "timed_out": timed_out, "owned_process_group_empty": group_empty}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    args.repo = args.repo.absolute()
    args.output = args.output.absolute()
    args.swiftc = args.swiftc.absolute()
    args.output.mkdir(parents=True, exist_ok=False)
    if hasattr(os, "sched_getaffinity"):
        affinity = sorted(os.sched_getaffinity(0))
        os.sched_setaffinity(0, {affinity[0]})
    else:
        affinity = None
    test_root = pathlib.Path(__file__).absolute().parent
    driver_file = test_root / "BackendTransitionSelectionControls.swift"
    boundary_file = test_root / "BackendTransitionSelectionBoundary.swift.in"
    originals = {path: (args.repo / path).read_bytes() for path in [*SOURCES, NAV, CLEAN]}
    original_hashes = {path: {"bytes": len(data), "sha256": digest(data)} for path, data in originals.items()}
    compiled = []
    seam_records = []
    for source in SOURCES:
        data = originals[source]
        unit = data
        if source in SEAMS:
            before, after = SEAMS[source]
            assert data.count(before.encode()) == 1
            unit = data.replace(before.encode(), after.encode())
            assert unit.replace(after.encode(), before.encode()) == data
            seam_records.append({"path": source, "before": before, "after": after,
                                 "original_sha256": digest(data), "compiled_sha256": digest(unit),
                                 "inverse_byte_exact": True})
        original_path = args.output / "original-source" / source
        original_path.parent.mkdir(parents=True, exist_ok=True)
        original_path.write_bytes(data)
        output = args.output / "compiled-source" / source
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(unit)
        compiled.append(output)
    nav = originals[NAV].decode()
    methods = {marker: declaration(nav, marker) for marker in METHODS}
    reader_tab = declaration(nav, "    struct ReaderTab:")
    active_tab = declaration(nav, "    var activeTab:")
    boundary = boundary_file.read_text()
    for marker, value in [("__READER_TAB__", reader_tab), ("__ACTIVE_TAB__", active_tab),
                           ("__METHODS__", "\n\n".join(methods.values()))]:
        assert boundary.count(marker) == 1
        boundary = boundary.replace(marker, value)
    projected = args.output / "OriginalNavigationProjection.swift"
    projected.write_text(boundary)
    compiled.append(projected)
    helper = declaration(originals[CLEAN].decode(), "    func removingHarakat() -> String {")
    helper_path = args.output / "OriginalTextHelper.swift"
    helper_path.write_text("import Foundation\nextension String {\n" + helper + "\n}\n")
    compiled.append(helper_path)
    for path in [NAV, CLEAN]:
        output = args.output / "original-source" / path
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(originals[path])
    driver_out = args.output / driver_file.name
    driver_out.write_bytes(driver_file.read_bytes())
    compiled.append(driver_out)
    compiler = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, check=True)
    executable = args.output / "backend-transition-selection-controls"
    command = [str(args.swiftc), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-module-cache-path", str(args.output / "module-cache"),
               *map(str, compiled), "-o", str(executable)]
    source_head = subprocess.check_output(["git", "-C", str(args.repo), "rev-parse", "HEAD"], text=True).strip()
    inputs = {"source_head": source_head, "whole_inputs": original_hashes, "constructor_seams": seam_records,
              "original_navigation_members": {k: {"bytes": len(v.encode()), "sha256": digest(v.encode())}
                                               for k, v in methods.items()},
              "reader_tab_sha256": digest(reader_tab.encode()), "active_tab_sha256": digest(active_tab.encode()),
              "text_helper_sha256": digest(helper.encode()), "navigation_projection_sha256": digest(boundary.encode()),
              "driver_sha256": digest(driver_file.read_bytes()), "boundary_template_sha256": digest(boundary_file.read_bytes()),
              "runner_sha256": digest(pathlib.Path(__file__).read_bytes()), "cases": CASES}
    (args.output / "INPUTS.json").write_text(json.dumps(inputs, indent=2, sort_keys=True) + "\n")
    build = run_owned(command, args.output / "compile.stdout", args.output / "compile.stderr", 120)
    result = {"platform": platform.platform(), "compiler": str(args.swiftc), "compiler_version": compiler.stdout,
              "compiler_sha256": digest(args.swiftc.read_bytes()), "cpu_affinity": affinity[:1] if affinity else None,
              "source_head": source_head, "compile": build, "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
              "boundary": "14 whole original production files (12 unchanged compilation units and two exact reversible singleton-constructor seams), complete original iOS session/book/repair/rollback/coordinator data, eight verbatim original navigation methods plus complete ReaderTab/activeTab declarations, and the original text-normalization helper. Provider catalog/transport, UIKit/ReaderViewModel state and global iOS persistence output are explicit receivers. Backend adapter snapshot files and UserDefaults are real and newly isolated. No real user data, full navigation manager, UI observer, rendered scene, Apple platform or full app acceptance."}
    if build["returncode"] == 0:
        result["binary_sha256"] = digest(executable.read_bytes())
        result["binary_bytes"] = executable.stat().st_size
        for case in CASES:
            fixture = args.output / "fixtures" / case
            evidence = args.output / (case + ".json")
            terminal = run_owned([str(executable), str(fixture), case, str(evidence)],
                                 args.output / (case + ".stdout"), args.output / (case + ".stderr"), 15)
            child = json.loads(evidence.read_text()) if evidence.exists() else {"scenario": case, "checks": [], "setupError": "Missing runtime result"}
            terminal["evidence"] = child
            result["cases"].append(terminal)
            result["passed"] += sum(x["passed"] for x in child["checks"])
            result["failed"] += sum(not x["passed"] for x in child["checks"])
            if child.get("setupError"):
                result["setup_errors"].append({"scenario": case, "error": child["setupError"]})
    result["inputs_unchanged"] = all((args.repo / path).read_bytes() == data for path, data in originals.items())
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    inventory = []
    for path in sorted(args.output.rglob("*")):
        if path.is_file() and "module-cache" not in path.parts:
            inventory.append({"path": str(path.relative_to(args.output)), "bytes": path.stat().st_size,
                              "sha256": digest(path.read_bytes())})
    (args.output / "FILES.json").write_text(json.dumps(inventory, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"compile_returncode": build["returncode"], "passed": result["passed"], "failed": result["failed"],
                      "case_count": len(result["cases"]), "setup_errors": result["setup_errors"],
                      "inputs_unchanged": result["inputs_unchanged"],
                      "result_sha256": digest((args.output / "RESULT.json").read_bytes())}))
    success = (build["returncode"] == 0 and not build["timed_out"] and build["owned_process_group_empty"]
               and len(result["cases"]) == len(CASES) and not result["failed"] and not result["setup_errors"]
               and result["inputs_unchanged"]
               and all(c["returncode"] == 0 and c["owned_process_group_empty"] and not c["timed_out"] for c in result["cases"]))
    raise SystemExit(0 if success else 1)

if __name__ == "__main__":
    main()
