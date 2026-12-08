#!/usr/bin/env python3
"""Qualify original batch-tag updates through the whole original builder/queue.

All three original update/removal/addition consumer members are verbatim in an
explicit declaration shell. The NSOutlineView API-recording boundary does not
execute a rendered transaction. No database/import, persistent defaults, App or
SDK execution is performed.
"""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys
import time

TEST_ROOT = "Tests/AnnotationBatchTagIndices"
TREE = "Source/Features/Annotations/Database/AnnotationTreeBuilder.swift"
REPOSITORY = "Source/Features/Annotations/Database/AnnotationRepository.swift"
DEFAULTS = "Source/Core/Configuration/UserDefaults.swift"
VIEW_MODEL = "Source/Features/Annotations/ViewModel/AnnotationViewModel.swift"
CLEANING = "Source/Core/TextProcessing/String+TextCleaning.swift"
CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
OUTLINE = "Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDataSource.swift"
STORE_REFERENCE = "Source/Features/Annotations/Database/AnnotationStore.swift"
FULL_SOURCES = [
    TREE,
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Features/Annotations/Models/AnnotationSortOption.swift",
    "Source/Features/Annotations/Models/AnnotationChangeTypes.swift",
    "Source/Features/Annotations/Models/AnnotationEvent.swift",
    "Source/Extensions/RandomAccessCollection+Insertion.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
]
EXTRACTED_INPUTS = [REPOSITORY, DEFAULTS, VIEW_MODEL, CLEANING, OUTLINE]
EXPECTED_CASE_COUNT = 285
EXPECTED_SETUP_COUNT = 36
CASE_GROUPS = [
    "single two tag roots",
    "batch singleton two roots",
    "batch multiple children emptied",
    "adjacent emptied roots",
    "nonadjacent emptied roots",
    "mixed retained updates and additions",
    "existing expanded destination",
    "existing collapsed destination",
    "new and existing destinations",
    "untagged to tags",
    "metadata only single update",
    "partial multi-child removals",
    "original tag sanitizer",
    "true tag named Untagged"
]
CASE_NAMES = [
    "original update envelope",
    "final root order",
    "final children values and titles",
    "surviving parent identity",
    "surviving child identity",
    "unaffected values preserved",
    "removed exact membership",
    "removed original indices and parent flags",
    "inner child removal order",
    "retained updated identities and metadata",
    "added identities and creation flags",
    "consumer phase order and balance",
    "consumer visible updated row reloads",
    "consumer pre-update root IndexSet",
    "consumer original child removal groups",
    "consumer original addition and collapsed routes",
    "consumer original animation options",
    "independent pre-update root projection",
    "removed payloads retain original values",
    "consumer leaves model unchanged"
]
EXTRA_NAMES = [
    "nil diff: original full reload",
    "large batch: actual original diff exceeds threshold",
    "large batch: original full reload above threshold",
    "empty batch: original no-op",
    "nil ID single update: original rebuild and nil diff"
]
EXPECTED_NAMES = [group + ": " + name for group in CASE_GROUPS for name in CASE_NAMES] + EXTRA_NAMES
EXPECTED_SETUP_NAMES = [
    "process initially inactive",
    "process initially no windows",
    "single two tag roots: unattached outline",
    "single two tag roots: actual two columns",
    "batch singleton two roots: unattached outline",
    "batch singleton two roots: actual two columns",
    "batch multiple children emptied: unattached outline",
    "batch multiple children emptied: actual two columns",
    "adjacent emptied roots: unattached outline",
    "adjacent emptied roots: actual two columns",
    "nonadjacent emptied roots: unattached outline",
    "nonadjacent emptied roots: actual two columns",
    "mixed retained updates and additions: unattached outline",
    "mixed retained updates and additions: actual two columns",
    "existing expanded destination: unattached outline",
    "existing expanded destination: actual two columns",
    "existing collapsed destination: unattached outline",
    "existing collapsed destination: actual two columns",
    "new and existing destinations: unattached outline",
    "new and existing destinations: actual two columns",
    "untagged to tags: unattached outline",
    "untagged to tags: actual two columns",
    "metadata only single update: unattached outline",
    "metadata only single update: actual two columns",
    "partial multi-child removals: unattached outline",
    "partial multi-child removals: actual two columns",
    "original tag sanitizer: unattached outline",
    "original tag sanitizer: actual two columns",
    "true tag named Untagged: unattached outline",
    "true tag named Untagged: actual two columns",
    "nil diff: unattached outline",
    "nil diff: actual two columns",
    "large batch: unattached outline",
    "large batch: actual two columns",
    "process remains inactive",
    "process remains no windows"
]
assert len(EXPECTED_NAMES) == EXPECTED_CASE_COUNT
assert len(set(EXPECTED_NAMES)) == EXPECTED_CASE_COUNT
assert len(EXPECTED_SETUP_NAMES) == EXPECTED_SETUP_COUNT


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def member(source, marker):
    if source.count(marker) != 1:
        raise ValueError("Expected exactly one original declaration: " + marker)
    start = source.index(marker)
    end = source.index("\n    }\n", start) + len("\n    }\n")
    if end <= start:
        raise ValueError("Original declaration terminator absent")
    return source[start:end]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output-root", type=Path, required=True)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--base-commit", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("Original Apple Foundation, Combine, KVO and string tools require macOS")
    root = args.source_root.resolve()
    out = args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    generated = out / "generated"
    generated.mkdir()
    relatives = FULL_SOURCES + EXTRACTED_INPUTS + [
        CATALOG, STORE_REFERENCE, TEST_ROOT + "/Cases.swift", TEST_ROOT + "/MetadataBoundary.swift",
        TEST_ROOT + "/OutlineAPIBoundary.swift", TEST_ROOT + "/run.py",
    ]
    manifest = {
        "phase": args.phase, "base_commit": args.base_commit,
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "inputs": [], "extracted": [], "commands": [],
        "qualification": {
            "whole_original_sources": FULL_SOURCES,
            "original_resource": CATALOG,
            "whole_builder_unchanged_for_harness": True,
            "actual_execution": "Original Combine subscription, serial tree queue, full rebuild, updated and batchUpdated paths and diff publisher. Original sync root accessor drains each event. All three original consumer members perform reload/removal/addition dispatch into an NSOutlineView API recorder using actual Foundation IndexSet. An independent pre-event root snapshot is projected with real NSMutableArray removal and original final-root insertion indices.",
            "consumer_boundary": "handleTagModeUpdate, applyTagModeRemovals and applyTagModeAdditions are extracted verbatim into an explicit shell with original builder, weak outline reference and tag grouping state. RecordingOutlineView provides fixed pre-event row/expansion receivers and records actual AppKit API inputs without super or a rendered transaction. Original inner child-removal and whole-parent entry semantics are preserved. Cross-parent removal/updated visitation order is not an acceptance invariant; identities, values, phase ordering and final sorted state are checked.",
            "store_reference": "Original AnnotationStore source is retained only to bind updated and batchUpdated producer contracts; its initializer, repository writes and CloudKit are not compiled or executed. No batch-delete or storage acceptance is claimed.",
            "memory_boundaries": "Only Store.events/loadAnnotations and LibraryDataManager.getBook are in-memory ports. No original repository/store initializer or database method is compiled. Exact original pure tag sanitizer functions are retained in a declaration shell.",
            "defaults_boundary": "Four exact original annotation-default declarations and the original hideMissingBookAnnotations property. Only process-local NSArgumentDomain volatile values are set and restored; no persistent defaults writes.",
            "normalizer_boundary": "Exact original String.removingHarakat member closes the three whole original Arabic helper files.",
            "not_claimed": ["database or storage", "annotation import", "CloudKit", "rendered or mounted UI", "application", "SDK", "physical device or release acceptance"],
        },
    }
    for relative in relatives:
        data = (root / relative).read_bytes()
        target = inputs / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({"path": relative, "bytes": len(data), "sha256": sha(data), "git_blob": blob(data)})

    def original(path, marker):
        source = member((inputs / path).read_text(), marker)
        data = source.encode()
        manifest["extracted"].append({"path": path, "marker": marker, "bytes": len(data), "sha256": sha(data)})
        return source

    sanitizer = [
        original(REPOSITORY, "    func normalizedTagName("),
        original(REPOSITORY, "    func sanitizeTagNames("),
    ]
    (generated / "OriginalTagSanitizer.swift").write_text(
        "import Foundation\n\n// Only the two original pure members; no repository I/O.\n"
        "final class AnnotationRepository: @unchecked Sendable {\n"
        "    static let shared = AnnotationRepository()\n\n" + "\n".join(sanitizer) + "}\n"
    )
    defaults = [
        original(DEFAULTS, "    var selectedAnnSortField:"),
        original(DEFAULTS, "    var selectedAnnAscending:"),
        original(DEFAULTS, "    var selectedAnnGroupingMode:"),
        original(DEFAULTS, "    enum AnnotationsKeys {"),
        original(VIEW_MODEL, "    @objc dynamic var hideMissingBookAnnotations:"),
    ]
    (generated / "OriginalDefaults.swift").write_text(
        "import Foundation\n\nextension UserDefaults {\n" + "\n".join(defaults) + "}\n"
    )
    harakat = original(CLEANING, "    func removingHarakat() -> String")
    (generated / "OriginalRemovingHarakat.swift").write_text(
        "import Foundation\n\nextension String {\n" + harakat + "}\n"
    )

    consumers = [
        original(OUTLINE, "    private func handleTagModeUpdate("),
        original(OUTLINE, "    private func applyTagModeRemovals("),
        original(OUTLINE, "    private func applyTagModeAdditions("),
    ]
    (generated / "OriginalBatchConsumer.swift").write_text(
        "import Cocoa\n\n// Verbatim original members in an explicitly declared test-only shell.\n"
        "@MainActor\nfinal class OriginalBatchConsumer {\n"
        "    weak var outlineView: NSOutlineView?\n"
        "    let treeBuilder: AnnotationTreeBuilder\n"
        "    var groupingMode: AnnotationGroupingMode = .tag\n"
        "    init(outlineView: NSOutlineView, treeBuilder: AnnotationTreeBuilder) {\n"
        "        self.outlineView = outlineView\n"
        "        self.treeBuilder = treeBuilder\n"
        "    }\n\n" + "\n".join(consumers) +
        "\n    func apply(_ diff: TagUpdateDiff?) { handleTagModeUpdate(diff: diff) }\n}\n"
    )

    def run(name, command, timeout=120):
        started = time.time()
        result = subprocess.run(command, capture_output=True, text=True, timeout=timeout)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        manifest["commands"].append({
            "name": name, "command": command, "exit": result.returncode,
            "started": started, "seconds": round(time.time() - started, 6),
        })
        return result

    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    manifest["toolchain"] = {
        "swiftc": swiftc, "compiler_sha256": sha(Path(swiftc).read_bytes()),
        "swift": subprocess.check_output([swiftc, "--version"], text=True).strip(),
        "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "sdk": sdk, "host": platform.platform(), "target": "arm64-apple-macos15.0", "jobs": 1,
    }
    symbols_dir = generated / "symbols"
    symbols_dir.mkdir()
    symbols = run("symbols", [
        "xcrun", "xcstringstool", "generate-symbols", str(inputs / CATALOG),
        "--output-directory", str(symbols_dir), "--language", "swift",
    ])
    generated_files = sorted(generated.glob("*.swift")) + sorted(symbols_dir.glob("*.swift"))
    manifest["generated_files"] = [
        {"path": str(p.relative_to(generated)), "sha256": sha(p.read_bytes()), "bytes": p.stat().st_size}
        for p in generated_files
    ]
    compile_exit = None
    runtime_exit = None
    cases = None
    final_exit = symbols.returncode
    if symbols.returncode == 0 and list(symbols_dir.glob("*.swift")):
        compile_result = run("compile", [
            swiftc, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-parse-as-library", "-sdk", sdk, "-target", "arm64-apple-macos15.0",
            "-module-cache-path", str(out / "module-cache"),
            *[str(inputs / p) for p in FULL_SOURCES],
            *[str(p) for p in generated_files],
            str(inputs / TEST_ROOT / "MetadataBoundary.swift"),
            str(inputs / TEST_ROOT / "OutlineAPIBoundary.swift"),
            str(inputs / TEST_ROOT / "Cases.swift"),
            "-o", str(out / "annotation-batch-tag-controls"),
        ])
        compile_exit = compile_result.returncode
        final_exit = compile_exit
        if compile_exit == 0:
            runtime = run("run", [str(out / "annotation-batch-tag-controls"), str(out / "CASES.json")], timeout=30)
            runtime_exit = runtime.returncode
            final_exit = runtime_exit
            if (out / "CASES.json").exists():
                cases = json.loads((out / "CASES.json").read_text())
            if not isinstance(cases, dict) or not isinstance(cases.get("cases"), list):
                final_exit = final_exit or 2
            else:
                rows = cases["cases"]
                well_formed = all(
                    isinstance(row, dict) and isinstance(row.get("name"), str)
                    and type(row.get("passed")) is bool and isinstance(row.get("detail"), str)
                    for row in rows
                )
                if not well_formed:
                    final_exit = final_exit or 2
                else:
                    passed = sum(row["passed"] for row in rows)
                    failed = len(rows) - passed
                    setup_rows = cases.get("setupChecks")
                    setup_valid = (
                        isinstance(setup_rows, list)
                        and len(setup_rows) == EXPECTED_SETUP_COUNT
                        and all(isinstance(row, dict) and type(row.get("passed")) is bool
                                and row["passed"] and isinstance(row.get("detail"), str)
                                for row in setup_rows)
                        and [row.get("name") for row in setup_rows] == EXPECTED_SETUP_NAMES
                    )
                    if (len(rows) != EXPECTED_CASE_COUNT
                            or [row["name"] for row in rows] != EXPECTED_NAMES
                            or not setup_valid
                            or len({row["name"] for row in rows}) != EXPECTED_CASE_COUNT
                            or cases.get("passed") != passed or cases.get("failed") != failed
                            or failed != 0 or cases.get("setupErrors") != []):
                        final_exit = final_exit or 1
    elif symbols.returncode == 0:
        final_exit = 2

    after = {p: sha((root / p).read_bytes()) for p in relatives}
    unchanged = all(after[x["path"]] == x["sha256"] for x in manifest["inputs"])
    if not unchanged:
        final_exit = final_exit or 2
    manifest["source_after_sha256"] = after
    manifest["inputs_unchanged"] = unchanged
    (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    result = {
        "phase": args.phase, "symbols_exit": symbols.returncode,
        "compile_exit": compile_exit, "runtime_exit": runtime_exit, "wrapper_exit": final_exit,
        "passed": cases.get("passed") if cases else None, "failed": cases.get("failed") if cases else None,
        "expected_product_check_count": EXPECTED_CASE_COUNT,
        "expected_setup_check_count": EXPECTED_SETUP_COUNT,
        "setup_passed": sum(row.get("passed") is True for row in cases.get("setupChecks", [])) if cases else None,
        "setup_failed": sum(row.get("passed") is False for row in cases.get("setupChecks", [])) if cases else None,
        "setup_errors": cases.get("setupErrors") if cases else None,
        "inputs_unchanged": unchanged, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "manifest_sha256": sha((out / "MANIFEST.json").read_bytes()),
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    raise SystemExit(final_exit)


if __name__ == "__main__":
    main()
