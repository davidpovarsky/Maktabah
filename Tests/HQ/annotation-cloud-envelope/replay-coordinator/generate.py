#!/usr/bin/env python3
"""Extract exact replay scheduling/close methods with explicit SDK/DB doubles.

This generates a source-bound Foundation control. It never qualifies a genuine
Anytype account, original renderer, CloudKit service or application relaunch.
The actual original SQLite inventory is independently exercised whole-source.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re


def function(source, declaration):
    marker = "    " + declaration
    if source.count(marker) != 1:
        raise ValueError("Unique exact declaration required: " + declaration)
    start = source.index(marker)
    brace = source.index("{", start)
    depth, end = 1, brace + 1
    while depth:
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
        end += 1
    return source[start:end] + "\n"


def generate(root, output):
    base = Path("Source/ChavrusaText/Annotations/LocalEditor")
    replay_path = base / "AnnotationOriginalEditorReplay.swift"
    revision_path = base / "AnnotationOriginalEditorRevision.swift"
    inventory_path = base / "AnnotationOriginalEditorReplayInventory.swift"
    replay, revision, inventory = [(root / p).read_text() for p in (replay_path, revision_path, inventory_path)]
    selected = {
        "replay": {name: function(replay, name) for name in (
            "private func selected(", "func setForeground(", "func resume()",
            "private func scheduleBackoff(", "func pickerDisappeared()",
            "func closeAndWait()", "private func retireNote()", "func close(")},
        "coordinator": {name: function(replay, name) for name in (
            "private init()", "func refresh(", "func prepareForOriginalEditor()")},
        "history": {name: function(revision, name) for name in (
            "func durableOutcome()", "func recordedOutcomeIfDrained()")},
        "attempt": {"func drainAdmittedOutcome()": function(revision, "func drainAdmittedOutcome()")},
    }
    stages = re.findall(r"    enum Stage \{[^\n]+\}", replay)
    if len(stages) != 1:
        raise ValueError("Unique actual replay Stage required")
    notification = re.search(r"extension Notification.Name \{\n[^}]+\}", inventory)
    if notification is None:
        raise ValueError("Actual original network notification declaration required")
    here = Path(__file__).resolve().parent
    template = (here / "Boundary.swift.in").read_text()
    replacements = {"__STAGE__": stages[0], "__NOTIFICATION__": notification.group(0)}
    replacements.update({"__" + key.upper() + "__": "\n".join(methods.values()) for key, methods in selected.items()})
    for key, value in replacements.items():
        if template.count(key) != 1:
            raise ValueError("Unique extraction slot required: " + key)
        template = template.replace(key, value)
    if re.search(r"__[A-Z_]+__", template):
        raise ValueError("Unresolved extraction slot")
    output.mkdir(parents=True, exist_ok=False)
    (output / "Boundary.swift").write_text(template)
    (output / "Acceptance.swift").write_bytes((here / "Acceptance.swift").read_bytes())
    inputs = [replay_path, revision_path, inventory_path,
        here.relative_to(root) / "generate.py", here.relative_to(root) / "Boundary.swift.in",
        here.relative_to(root) / "Acceptance.swift"]
    receipt = {
        "scope": "EXACT_PRODUCTION_REPLAY_METHODS_EXPLICIT_SDK_DATABASE_BOUNDARIES",
        "native_execution": False, "provider_execution": False,
        "sqlite_inventory_execution": False, "cloudkit_service_execution": False,
        "source_inputs": {str(p): hashlib.sha256((root / p).read_bytes()).hexdigest() for p in inputs},
        "methods": {key: {name: hashlib.sha256(value.encode()).hexdigest() for name, value in methods.items()}
                    for key, methods in selected.items()},
        "output": {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(output.iterdir())},
        "boundaries": ["Genuine SDK account and Presentation are explicit test doubles",
            "Original row inventory is a controlled immutable-row observation double",
            "Per-note operation is an explicit asynchronous admission boundary",
            "Actual consumer durableOutcome and drainAdmittedOutcome methods are unchanged",
            "Source/profile validation is an explicit retirement boundary",
            "Actual original network NotificationCenter observer and scheduler methods are unchanged"],
    }
    (output / "SOURCE_METHODS.json").write_text(json.dumps(receipt, indent=2) + "\n")
    return receipt


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = generate(args.source_root.resolve(), args.output.resolve())
    print(json.dumps({"methods": sum(len(v) for v in result["methods"].values()),
                      "inputs": len(result["source_inputs"]), "native_execution": False}))
