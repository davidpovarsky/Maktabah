#!/usr/bin/env python3
"""Qualified original annotation RTF selection component; no App or database."""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import subprocess
import sys
import time

FULL = [
    "Source/Features/Annotations/macOS/OutlineView/AnnotationRTFExporter.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Extensions/Date+Formatting.swift",
    "Source/Extensions/PlatformColor+Hex.swift",
]
SHARE = "Source/Features/Annotations/macOS/AnVC+Share.swift"
MENU = "Source/Features/Annotations/macOS/OutlineView/AnnotationMenu.swift"
OUTLINE = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDataSource.swift"
MOUNT = "Source/Features/Annotations/macOS/AnnotationsVC.swift"
CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
SNAPSHOT = FULL + [SHARE, MENU, OUTLINE, MOUNT, CATALOG]
TEST_NAMES = ["ComponentBoundaries.swift", "MetadataBoundaries.swift", "Cases.swift", "run.py"]
TEST_ROOT = "Tests/AnnotationRTFSelection"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def member(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Expected exactly one original member: " + marker)
    start = text.index(marker)
    brace = text.index("{", start)
    depth = 0
    for index in range(brace, len(text)):
        if text[index] == "{":
            depth += 1
        elif text[index] == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise ValueError("Unbalanced original member: " + marker)

def run_logged(command, directory, stem, timeout):
    result = subprocess.run(command, capture_output=True, timeout=timeout)
    (directory / (stem + ".stdout")).write_bytes(result.stdout)
    (directory / (stem + ".stderr")).write_bytes(result.stderr)
    return result

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--label", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("This component requires the actual Apple AppKit/RTF runtime.")
    args.out.mkdir(parents=True, exist_ok=False)
    started = time.monotonic()
    inputs = []
    for name in SNAPSHOT + [TEST_ROOT + "/" + n for n in TEST_NAMES]:
        data = (args.source_root / name).read_bytes()
        destination = args.out / "inputs" / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        kind = ("whole-original-production-file" if name in FULL else
                "whole-original-resource" if name == CATALOG else
                "original-mount-provenance-not-compiled" if name == MOUNT else
                "original-member-extraction-input" if name in [SHARE, MENU, OUTLINE] else
                "declared-harness")
        inputs.append({"path": name, "sha256": digest(data), "bytes": len(data), "kind": kind})
    captured = args.out / "inputs"
    generated = args.out / "generated"
    generated.mkdir()
    extracted = []
    def take(path, marker):
        text = (captured / path).read_text()
        body = member(text, marker)
        extracted.append({"path": path, "marker": marker,
                          "sha256": digest(body.encode()), "bytes": len(body.encode()),
                          "source_sha256": digest(text.encode())})
        return body
    selected = take(SHARE, "    func selectedOrEffectiveNodes() -> [AnnotationNode] {")
    action = take(SHARE, "    @IBAction func saveRTFToFile(_ sender: Any?) {")
    export = take(MENU, "    func exportToRTF(nodes: [AnnotationNode]? = nil) -> Data? {")
    number = take(OUTLINE, "    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {")
    expandable = take(OUTLINE, "    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {")
    child = take(OUTLINE, "    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {")
    generated_source = """import AppKit
import Foundation
import OSLog
import UniformTypeIdentifiers

extension AnnotationsVC {
""" + selected + "\n\n" + action + """
}

@MainActor
final class AnnotationOutlineDataSource: NSObject, NSOutlineViewDataSource {
    weak var outlineView: NSOutlineView?
    let viewModel: OutlineFixtureModel
    let calendar = Calendar.current
    init(nodes: [AnnotationNode]) {
        viewModel = OutlineFixtureModel(nodes)
        super.init()
    }

""" + "\n\n".join([export, number, expandable, child]) + "\n}\n"
    members = generated / "OriginalMembers.swift"
    members.write_text(generated_source)
    (args.out / "EXTRACTIONS.json").write_text(json.dumps(extracted, indent=2) + "\n")
    swift = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    symbols_command = ["xcrun", "xcstringstool", "generate-symbols", str(captured / CATALOG),
                       "--output-directory", str(generated), "--language", "swift"]
    symbols = run_logged(symbols_command, args.out, "symbols", 30)
    full_files = [str(captured / n) for n in FULL]
    fixture_files = [str(captured / TEST_ROOT / n) for n in TEST_NAMES if n.endswith(".swift")]
    generated_files = sorted(str(p) for p in generated.glob("*.swift"))
    executable = args.out / "AnnotationRTFSelectionCases"
    command = [swift, "-swift-version", "6", "-parse-as-library", "-j", "1",
               "-sdk", sdk, "-target", platform.machine() + "-apple-macosx15.0",
               "-module-cache-path", str(args.out / "module-cache"),
               *full_files, *fixture_files, *generated_files, "-o", str(executable)]
    manifest = {
        "label": args.label, "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "sources": inputs, "extractions": extracted,
        "generated": [{"path": str(p.relative_to(args.out)), "sha256": digest(p.read_bytes())}
                      for p in sorted(generated.glob("*.swift"))],
        "swift_invocation": swift, "swift_binary_sha256": digest(pathlib.Path(swift).resolve().read_bytes()),
        "toolchain": subprocess.check_output([swift, "--version"], text=True).strip(),
        "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "macOS": subprocess.check_output(["sw_vers", "-productVersion"], text=True).strip(),
        "sdk": sdk, "target": platform.machine() + "-apple-macosx15.0", "jobs": 1,
        "symbols_command": symbols_command, "compile_command": command,
        "scope": "Seven whole original production files, actual original catalog symbols; six byte-exact original action/export/outline members. Native NSOutlineView and RTF. Explicit unmounted dialog, outline model shell/read-only metadata. Own export files only; no store/import/App/SDK/OS-dialog acceptance."
    }
    manifest_path = args.out / "MANIFEST.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    result = {"label": args.label, "symbols_exit": symbols.returncode,
              "manifest_sha256": digest(manifest_path.read_bytes()), "state": "NOT_RUN"}
    code = symbols.returncode
    if not code:
        compilation = run_logged(command, args.out, "compile", 60)
        result["compile_exit"] = compilation.returncode
        code = compilation.returncode
    if not code:
        execution = run_logged([str(executable), str(args.out / "export-output")],
                               args.out, "run", 30)
        result["run_exit"] = execution.returncode
        result["executable_sha256"] = digest(executable.read_bytes())
        code = execution.returncode
        try:
            cases = json.loads(execution.stdout)
            checks = cases["checks"]
            if not isinstance(checks, list) or not checks:
                raise ValueError("Missing actual check rows")
            names = [v["name"] for v in checks]
            if len(set(names)) != len(names) or any(type(v.get("passed")) is not bool for v in checks):
                raise ValueError("Duplicate names or invalid check rows")
            passed = sum(v["passed"] for v in checks)
            failed = len(checks) - passed
            if cases["passed"] != passed or cases["failed"] != failed:
                raise ValueError("Declared counts disagree with actual rows")
            required = ["two-notes.context-1", "two-books.context-3", "ancestor-and-child.actual-parent",
                        "select-all.context-3", "distinct-tag-groups.HEADER-TAG-TWO",
                        "noncontiguous-order.outline-order", "deselected-after-command.native-empty",
                        "selection-changed-after-command.context-0", "single-note.context-2",
                        "cancel.no-file", "no-url.no-file", "retired-owner.released",
                        "no-selection.no-file", "write-failure.original-error-branch",
                        "no-foreground-window-before", "no-foreground-window-after"]
            if not all(n in names for n in required):
                raise ValueError("A required scenario did not execute")
            result.update({"passed": passed, "failed": failed, "check_count": len(checks),
                           "failed_checks": [v["name"] for v in checks if not v["passed"]],
                           "state": "EXECUTED_PASS" if not failed and not code else "EXECUTED_FAIL"})
            if failed:
                code = code or 1
        except (ValueError, KeyError, TypeError) as error:
            result.update({"state": "INVALID_OR_MISSING_CASES", "validation_error": str(error)})
            code = code or 2
    result["wrapper_exit"] = code
    result["seconds"] = round(time.monotonic() - started, 3)
    result["diagnostics"] = {p.name: {"bytes": p.stat().st_size, "sha256": digest(p.read_bytes())}
                             for p in args.out.glob("*.stderr")}
    result["retained_inputs_unchanged"] = all(
        digest((captured / v["path"]).read_bytes()) == v["sha256"] for v in inputs)
    if not result["retained_inputs_unchanged"]:
        code = result["wrapper_exit"] = 3
    (args.out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return code

if __name__ == "__main__":
    sys.exit(main())
