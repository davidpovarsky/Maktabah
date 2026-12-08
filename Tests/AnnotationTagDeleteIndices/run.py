#!/usr/bin/env python3
"""Qualify original annotation deletion indices through the real builder/queue.

The original consumer body uses an explicit NSOutlineView API-recording boundary.
No database, persistent defaults, rendered UI, App or SDK execution is performed.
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

TEST_ROOT = "Tests/AnnotationTagDeleteIndices"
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
EXPECTED_CASE_COUNT = 306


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
            "actual_execution": "Original Combine subscription, serial tree queue, full rebuild, deletion paths and diff publisher. Original sync root accessor drains each event. Exact consumer removal body constructs actual Foundation IndexSet and dispatches to an NSOutlineView method recorder. Independent captured pre-delete order is checked using real NSMutableArray removal.",
            "consumer_boundary": "Only applyTagModeRemovals is extracted verbatim into a declaration shell. RecordingOutlineView overrides the real AppKit method without super, window or visual transaction; this is API-input evidence, not rendered outline acceptance.",
            "store_reference": "Original AnnotationStore source is retained only to bind the emit(.deleted) caller; its initializer, repository writes and CloudKit are not compiled or executed.",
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

    consumer = original(OUTLINE, "    private func applyTagModeRemovals(")
    (generated / "OriginalRemovalConsumer.swift").write_text(
        "import Cocoa\n\n// Verbatim original member in an explicitly declared test-only shell.\n"
        "@MainActor\nfinal class OriginalRemovalConsumer {\n" + consumer +
        "\n    func apply(_ entries: [TagUpdateDiff.RemovedEntry], to outlineView: NSOutlineView) {\n"
        "        applyTagModeRemovals(entries: entries, in: outlineView)\n"
        "    }\n}\n"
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
            "-o", str(out / "annotation-tag-delete-controls"),
        ])
        compile_exit = compile_result.returncode
        final_exit = compile_exit
        if compile_exit == 0:
            runtime = run("run", [str(out / "annotation-tag-delete-controls"), str(out / "CASES.json")], timeout=30)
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
                    if (len(rows) != EXPECTED_CASE_COUNT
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
        "expected_check_count": EXPECTED_CASE_COUNT,
        "setup_errors": cases.get("setupErrors") if cases else None,
        "inputs_unchanged": unchanged, "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "manifest_sha256": sha((out / "MANIFEST.json").read_bytes()),
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    raise SystemExit(final_exit)


if __name__ == "__main__":
    main()
