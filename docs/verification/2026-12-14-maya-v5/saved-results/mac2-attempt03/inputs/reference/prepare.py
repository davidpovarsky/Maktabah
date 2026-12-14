#!/usr/bin/env python3
"""Freeze exact current manager, original helpers/models and explicit ports.

Preparation only. No Apple compiler or application is invoked here.
The original ResultWriter59 controls are a reference for the unmounted AppKit
bundle pattern; they are neither modified nor rerun by this component.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import plistlib
import re
import subprocess

BASE = "93639f34ff11bebf8ea6f892835edfadd9a83b3c"
PRODUCT = "Source/Features/Bookmarks/macOS/ResultsViewManager.swift"
BASELINE_SHA256 = "290e1328be1614fd7e19335ff569254a1b90e062da10014c2795348def0b14cb"
VM = "Source/Features/Bookmarks/ViewModel/ResultsViewModel.swift"
COMMON = [
    "Source/Features/Bookmarks/Models/FolderNode.swift",
    "Source/Features/Bookmarks/Models/ResultNode.swift",
    "Source/Features/Bookmarks/Models/SavedResultsItem.swift",
    "Source/Features/Bookmarks/Models/SearchResultWithPath.swift",
    "Source/Features/Bookmarks/Models/BookmarkTreeChange.swift",
    "Source/Features/Bookmarks/Protocols/ResultsDelegate.swift",
    "Source/Features/Bookmarks/ViewModel/Extensions/Results+Search.swift",
    "Source/Features/Bookmarks/ViewModel/Extensions/Results+Tree.swift",
    "Source/Extensions/Date+Formatting.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/UI/macOS/Add-On View/TableCellViews/CellIViewIdentifier.swift",
]
CASES = [
    "insert_root", "remove_root", "rename_out", "rename_in",
    "move_between_folders", "move_to_root", "move_from_root",
    "folder_rename_in", "folder_rename_out", "result_sort_refresh",
    "full_reload_new_objects", "nested_ancestor_visibility",
    "matching_parent_children", "folder_id_reuse", "unrelated_change",
    "writer_folder_visibility", "pending.applied_query_refresh", "pending.next_query_applies",
    "debounce.no_early_application", "debounce.initial_query_applies",
    "cancel.superseded_query", "reset.clears_filter",
    "reset.pending_query_stays_cancelled", "reset.tree_change_after_clear",
]
BASELINE_FAILURES = CASES[:14] + ["writer_folder_visibility", "pending.applied_query_refresh"]
QUALIFICATIONS = ["main_thread_at_start", "main_thread_after_async_cases",
                  "unmounted_without_windows", "explicit_nib_port_only"]


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def block(text, start, end):
    assert text.count(start) == text.count(end) == 1
    a = text.index(start)
    b = text.index(end, a)
    return text[a:b].rstrip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    root = args.repo.resolve()
    out = args.output.resolve()
    assert not out.exists(), "Preserve every earlier prepared input packet"
    here = Path(__file__).resolve().parent

    def original(path):
        return subprocess.check_output(["git", "--no-optional-locks", "-C", str(root),
                                        "show", BASE + ":" + path], timeout=15)

    baseline = original(PRODUCT)
    assert digest(baseline) == BASELINE_SHA256
    candidate = (root / PRODUCT).read_bytes()
    assert baseline != candidate
    for raw in (baseline, candidate):
        assert raw.count(b"Task.sleep(nanoseconds: 300_000_000)") == 1
    original_vm = original(VM).decode()
    state = block(original_vm, "    // sumber data\n", "\n    var allFolders:")
    notify = block(original_vm, "    var onTreeChange:", "\n    private var syncReloadTask:")
    template = (here / "Ports.swift").read_text()
    assert template.count("    // __ORIGINAL_STATE__") == template.count("    // __ORIGINAL_NOTIFY__") == 1
    ports = template.replace("    // __ORIGINAL_STATE__", state).replace("    // __ORIGINAL_NOTIFY__", notify)
    controls = (here / "Controls.swift").read_bytes()
    assert re.findall(r'check\("([^\"]+)"', controls.decode()) == CASES
    assert re.findall(r'qualify\("([^\"]+)"', controls.decode()) == QUALIFICATIONS
    assert len(CASES) == len(set(CASES)) == 24 and len(BASELINE_FAILURES) == 16

    out.mkdir(parents=True)
    inputs = {}

    def put(relative, raw, role, source=None):
        path = out / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
        inputs[relative] = {"bytes": len(raw), "sha256": digest(raw), "role": role,
                            "source": source}

    for name, raw in [("baseline", baseline), ("candidate", candidate)]:
        put(name + "/ResultsViewManager.swift", raw, "whole_product", PRODUCT)
    for path in COMMON:
        put("common/" + Path(path).name, original(path), "whole_original_helper_or_model", path)
    put("reference/ResultsViewModel.swift", original_vm.encode(), "receiver_reference_only", VM)
    put("generated/Ports.swift", ports.encode(), "explicit_ports_with_verbatim_receiver_members")
    put("generated/Controls.swift", controls, "new_original_manager_regression_controls")
    put("reference/Ports.template.swift", template.encode(), "explicit_port_template")
    put("reference/prepare.py", Path(__file__).read_bytes(), "preparation_control")
    put("run.py", (here / "run.py").read_bytes(), "bounded_execution_control")
    oracle = {"cases": CASES, "baseline_failures": BASELINE_FAILURES,
              "baseline_passes": [name for name in CASES if name not in BASELINE_FAILURES],
              "candidate_all_pass": True, "qualification": QUALIFICATIONS}
    put("ORACLE.json", (json.dumps(oracle, indent=2) + "\n").encode(), "frozen_oracle_before_execution")
    info = {"CFBundleIdentifier": "org.otzaria.validation.saved-results-search",
            "CFBundleExecutable": "controls", "CFBundlePackageType": "APPL",
            "NSPrincipalClass": "NSApplication", "LSUIElement": True}
    put("Info.plist", plistlib.dumps(info), "unmounted_component_bundle_metadata")
    manifest = {"schema": "OTZ-SAVED-RESULTS-SEARCH-CONTROLS/1", "base": BASE,
                "created_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                "product": PRODUCT, "baseline_sha256": digest(baseline), "candidate_sha256": digest(candidate),
                "receiver_state_sha256": digest(state.encode()), "notify_member_sha256": digest(notify.encode()),
                "inputs": inputs, "original_helper_count": len(COMMON), "cases": 24,
                "expected_baseline_pass": 8, "expected_baseline_fail": 16, "expected_candidate_pass": 24,
                "qualification_count": 4, "source_debounce_ns": 300_000_000,
                "native_ui": False, "database": False, "full_application": False, "executed": False}
    raw = (json.dumps(manifest, indent=2) + "\n").encode()
    (out / "MANIFEST.json").write_bytes(raw)
    print(json.dumps({"output": str(out), "manifest_sha256": digest(raw),
                      "candidate_sha256": digest(candidate), "files": len(inputs), "executed": False}))


if __name__ == "__main__":
    main()
